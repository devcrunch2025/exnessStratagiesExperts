//+------------------------------------------------------------------+
//| V_Small_StuckOrderOpposite.mqh                                   |
//| Automatic 1-Per-Parent Opposite Recovery Hedge (LIVE 7067)       |
//|                                                                  |
//| When any single open market order moves >= InpStuckOppTriggerRaw |
//| ($2,000) against entry (and is in net loss), opens strictly 1    |
//| opposite market order (0.01 * mult) tagged:                      |
//|   - Parent BUY  -> STKOPP_S_<parentRoot> (OP_SELL)               |
//|   - Parent SELL -> STKOPP_B_<parentRoot> (OP_BUY)                |
//|                                                                  |
//| Behavior:                                                        |
//|   - Delta-freezes the losing parent near -$20 (for 0.01L @ 1X)   |
//|     regardless of further adverse trend moves.                   |
//|   - Recognized by IsAnyRecoveryOrder(), so profit ladders,       |
//|     generic scalps, PL50, and StalledRescue never prematurely    |
//|     strip the hedge or spawn recursive hedges on STKOPP_*.       |
//|   - Closes Parent + STKOPP pair when combined net >= pairTarget. |
//|   - If Parent closes separately, trails/locks an orphan STKOPP   |
//|     winner (BE+$15 at Fav>=$50, trail $100 past Fav>=$200).      |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_STUCK_ORDER_OPPOSITE_MQH__
#define __V_SMALL_STUCK_ORDER_OPPOSITE_MQH__

#define SO_SEEN_BUF_SIZE 1024

int      g_soUsedParents[];
int      g_soSeenTkts[SO_SEEN_BUF_SIZE];
int      g_soSeenHead          = 0;
int      g_soSeenCount         = 0;
int      g_soLastHistTotal     = -1;
datetime g_soBaselineTime      = 0;
datetime g_soLastProfitCloseT  = 0;
datetime g_soLastOpenTime      = 0;
datetime g_soLastPairTime      = 0;
int      g_soOpenCount         = 0;
int      g_soRearmCount        = 0;
int      g_soPairCloseCount    = 0;
double   g_soLastBuyOpenPx     = 0.0;
double   g_soLastSellOpenPx    = 0.0;
datetime g_soLastGapLogT       = 0;
datetime g_soLastSslLogT       = 0;
datetime g_soLastSpikeLogT     = 0;
bool     g_soStartupCaptured   = false;
int      g_soPrevSslDir        = 0;
bool     g_soPrevBuyMom        = false;
bool     g_soPrevSellMom       = false;
bool     g_soPrevBuyV          = false;
bool     g_soPrevSellV         = false;
bool     g_soNewBuyReady       = false;
bool     g_soNewSellReady      = false;

string StuckOppPriceGvKey(int oppType)
  {
   return StringFormat("STKOPP_LPX_%s_%d_%d", (oppType == OP_BUY ? "B" : "S"), AccountNumber(), MagicNumber);
  }

void StuckOppRecordOpenPrice(int oppType, double openPx)
  {
   if(openPx <= 0.0)
      return;
   if(oppType == OP_BUY)
      g_soLastBuyOpenPx = openPx;
   else if(oppType == OP_SELL)
      g_soLastSellOpenPx = openPx;
   if(!IsTesting())
      GlobalVariableSet(StuckOppPriceGvKey(oppType), openPx);
  }

string StuckOppGvKey(int parentRoot)
  {
   return StringFormat("STKOPP_P_%d_%d_%d", AccountNumber(), MagicNumber, parentRoot);
  }

void ResetStuckOrderOppositeState()
  {
   ArrayResize(g_soUsedParents, 0);
   ArrayInitialize(g_soSeenTkts, 0);
   g_soSeenHead         = 0;
   g_soSeenCount        = 0;
   g_soLastHistTotal    = OrdersHistoryTotal();
   g_soBaselineTime     = IsTesting() ? 0 : TimeCurrent();
   g_soLastProfitCloseT = 0;
   g_soLastOpenTime     = 0;
   g_soLastPairTime     = 0;
   g_soOpenCount        = 0;
   g_soRearmCount       = 0;
   g_soPairCloseCount   = 0;
   g_soLastGapLogT      = 0;
   g_soLastSslLogT      = 0;
   g_soLastSpikeLogT    = 0;
   g_soStartupCaptured  = false;
   g_soPrevSslDir       = 0;
   g_soPrevBuyMom       = false;
   g_soPrevSellMom      = false;
   g_soPrevBuyV         = false;
   g_soPrevSellV        = false;
   g_soNewBuyReady      = false;
   g_soNewSellReady     = false;
   if(IsTesting())
     {
      g_soLastBuyOpenPx  = 0.0;
      g_soLastSellOpenPx = 0.0;
     }
   else
     {
      g_soLastBuyOpenPx  = GlobalVariableCheck(StuckOppPriceGvKey(OP_BUY))  ? GlobalVariableGet(StuckOppPriceGvKey(OP_BUY))  : 0.0;
      g_soLastSellOpenPx = GlobalVariableCheck(StuckOppPriceGvKey(OP_SELL)) ? GlobalVariableGet(StuckOppPriceGvKey(OP_SELL)) : 0.0;
     }
  }

void StuckOppMarkTicketSeen(int ticket)
  {
   if(ticket <= 0)
      return;
   for(int i = 0; i < g_soSeenCount; i++)
     {
      if(g_soSeenTkts[i] == ticket)
         return;
     }
   g_soSeenTkts[g_soSeenHead] = ticket;
   g_soSeenHead = (g_soSeenHead + 1) % SO_SEEN_BUF_SIZE;
   if(g_soSeenCount < SO_SEEN_BUF_SIZE)
      g_soSeenCount++;
  }

bool StuckOppIsTicketSeen(int ticket)
  {
   if(ticket <= 0)
      return true;
   for(int i = 0; i < g_soSeenCount; i++)
     {
      if(g_soSeenTkts[i] == ticket)
         return true;
     }
   return false;
  }

void StuckOppUnmarkParentUsed(int parentRoot)
  {
   if(parentRoot <= 0)
      return;
   int n = ArraySize(g_soUsedParents);
   int keep = 0;
   for(int i = 0; i < n; i++)
     {
      if(g_soUsedParents[i] == parentRoot)
         continue;
      if(keep != i)
         g_soUsedParents[keep] = g_soUsedParents[i];
      keep++;
     }
   if(keep != n)
      ArrayResize(g_soUsedParents, keep);
   if(!IsTesting() && GlobalVariableCheck(StuckOppGvKey(parentRoot)))
      GlobalVariableDel(StuckOppGvKey(parentRoot));
  }

bool StuckOppIsParentUsed(int parentRoot)
  {
   if(parentRoot <= 0)
      return true;
   int n = ArraySize(g_soUsedParents);
   for(int i = 0; i < n; i++)
     {
      if(g_soUsedParents[i] == parentRoot)
         return true;
     }
   if(!IsTesting() && GlobalVariableCheck(StuckOppGvKey(parentRoot)))
     {
      ArrayResize(g_soUsedParents, n + 1);
      g_soUsedParents[n] = parentRoot;
      return true;
     }
   return false;
  }

void StuckOppMarkParentUsed(int parentRoot)
  {
   if(parentRoot <= 0)
      return;
   if(!StuckOppIsParentUsed(parentRoot))
     {
      int n = ArraySize(g_soUsedParents);
      ArrayResize(g_soUsedParents, n + 1);
      g_soUsedParents[n] = parentRoot;
     }
   if(!IsTesting())
      GlobalVariableSet(StuckOppGvKey(parentRoot), (double)TimeCurrent());
  }

int StuckOppExtractParentRoot(string cmt)
  {
   int pos = StringFind(cmt, "STKOPP_B_", 0);
   if(pos < 0)
      pos = StringFind(cmt, "STKOPP_S_", 0);
   if(pos < 0)
      return -1;
   string tail = StringSubstr(cmt, pos + 9);
   int sp = StringFind(tail, " ", 0);
   if(sp > 0)
      tail = StringSubstr(tail, 0, sp);
   int br = StringFind(tail, "[", 0);
   if(br > 0)
      tail = StringSubstr(tail, 0, br);
   return (int)StringToInteger(tail);
  }

bool IsStuckOppOrderComment(string cmt)
  {
   return (StringFind(cmt, "STKOPP_B_", 0) == 0 || StringFind(cmt, "STKOPP_S_", 0) == 0);
  }

int StuckOppCountActiveByParent(int parentRoot)
  {
   int cnt = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int t = OrderType();
      if(t != OP_BUY && t != OP_SELL)
         continue;
      string eff = GetEffectiveOrderComment(OrderTicket(), OrderComment());
      if(!IsStuckOppOrderComment(eff))
         continue;
      if(parentRoot <= 0 || StuckOppExtractParentRoot(eff) == parentRoot)
         cnt++;
     }
   return cnt;
  }

void StuckOppScanClosedProfits()
  {
   if(!InpStuckOppReopenOnProfit)
      return;

   int histTotal = OrdersHistoryTotal();
   if(g_soLastHistTotal < 0)
     {
      g_soLastHistTotal = histTotal;
      return;
     }
   if(histTotal == g_soLastHistTotal)
      return;

   int startIdx = (histTotal > g_soLastHistTotal) ? g_soLastHistTotal : 0;
   for(int i = startIdx; i < histTotal; i++)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      int tkt = OrderTicket();
      if(StuckOppIsTicketSeen(tkt))
         continue;

      datetime closeT = OrderCloseTime();
      if(g_soBaselineTime > 0 && closeT < g_soBaselineTime)
        {
         StuckOppMarkTicketSeen(tkt);
         continue;
        }

      string eff = GetEffectiveOrderComment(tkt, OrderComment());
      StuckOppMarkTicketSeen(tkt);

      if(!IsStuckOppOrderComment(eff))
         continue;

      StuckOppRecordOpenPrice(oType, OrderOpenPrice());

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      int    pRoot = StuckOppExtractParentRoot(eff);
      if(pRoot <= 0)
         continue;

      if(netPL > 0.0)
        {
         StuckOppUnmarkParentUsed(pRoot);
         g_soLastProfitCloseT = TimeCurrent();
         g_soRearmCount++;
         LogEAEvent("INFO", "STUCK_OPP_REARMED",
                    StringFormat("Closed=#%d '%s' Profit=+$%.2f -> Re-armed Parent=#%d for next STKOPP (Rearms=%d)",
                                 tkt, eff, netPL, pRoot, g_soRearmCount));
         PrintFormat(">>> [STUCK OPP REARMED] Closed=#%d '%s' Profit=+$%.2f -> Parent=#%d unlocked for new STKOPP order",
                     tkt, eff, netPL, pRoot);
        }
     }

   g_soLastHistTotal = histTotal;
  }

bool StuckOppUpdateFreshSignals(int curSsl, bool curBuyMom, bool curSellMom, bool curBuyV, bool curSellV)
  {
   if(!g_soStartupCaptured)
     {
      g_soStartupCaptured = true;
      g_soPrevSslDir      = curSsl;
      g_soPrevBuyMom      = curBuyMom;
      g_soPrevSellMom     = curSellMom;
      g_soPrevBuyV        = curBuyV;
      g_soPrevSellV       = curSellV;
      g_soNewBuyReady     = false;
      g_soNewSellReady    = false;
      LogEAEvent("INFO", "STUCK_OPP_WAIT_NEW_SIG",
                 StringFormat("Startup baseline captured (SSL=%+d BuyMom=%d SellMom=%d BuyV=%d SellV=%d) -> Waiting for NEW signal before opening STKOPP",
                              curSsl, (curBuyMom ? 1 : 0), (curSellMom ? 1 : 0), (curBuyV ? 1 : 0), (curSellV ? 1 : 0)));
      return false;
     }

   bool freshBuySsl  = (curSsl == 1 && g_soPrevSslDir != 1);
   bool freshSellSsl = (curSsl == -1 && g_soPrevSslDir != -1);
   bool freshBuyMom  = (InpStuckOppAllowMomSignal && curBuyMom && !g_soPrevBuyMom);
   bool freshSellMom = (InpStuckOppAllowMomSignal && curSellMom && !g_soPrevSellMom);
   bool freshBuyV    = (InpStuckOppAllowVSignal && curBuyV && !g_soPrevBuyV);
   bool freshSellV   = (InpStuckOppAllowVSignal && curSellV && !g_soPrevSellV);

   if(freshBuySsl || freshBuyMom || freshBuyV)
     {
      g_soNewBuyReady = true;
      LogEAEvent("INFO", "STUCK_OPP_NEW_SIGNAL",
                 StringFormat("NEW BUY signal armed (SSL=%d MOM=%d V=%d)",
                              (freshBuySsl ? 1 : 0), (freshBuyMom ? 1 : 0), (freshBuyV ? 1 : 0)));
     }
   if(freshSellSsl || freshSellMom || freshSellV)
     {
      g_soNewSellReady = true;
      LogEAEvent("INFO", "STUCK_OPP_NEW_SIGNAL",
                 StringFormat("NEW SELL signal armed (SSL=%d MOM=%d V=%d)",
                              (freshSellSsl ? 1 : 0), (freshSellMom ? 1 : 0), (freshSellV ? 1 : 0)));
     }

   g_soPrevSslDir  = curSsl;
   g_soPrevBuyMom  = curBuyMom;
   g_soPrevSellMom = curSellMom;
   g_soPrevBuyV    = curBuyV;
   g_soPrevSellV   = curSellV;
   return true;
  }

void ManageStuckOrderOpposite()
  {
   if(!InpEnableStuckOppRecovery)
      return;
   if(!IsConnected() || TradeOperationFailedThisTick)
      return;

   int  curSslDirAll  = GetCurrentSSLDirection();
   bool curBuyMomAll  = IsStrongMomentum(OP_BUY, 1);
   bool curSellMomAll = IsStrongMomentum(OP_SELL, 1);
   bool curBuyVAll    = GlobalVShapeBuy;
   bool curSellVAll   = GlobalVShapeSell;
   bool startupReady  = StuckOppUpdateFreshSignals(curSslDirAll, curBuyMomAll, curSellMomAll, curBuyVAll, curSellVAll);

   StuckOppScanClosedProfits();

   int totalEA = GetTotalEAOrders();
   if(totalEA <= 0)
      return;

   RefreshRates();
   datetime nowT       = TimeCurrent();
   double   mult       = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double   trigGap    = MathMax(200.0, InpStuckOppTriggerRawGap);
   double   minPairNet = MathMax(0.10, InpStuckOppPairCloseNetUSD) * mult;
   double   minStop    = MathMax(Point * 10.0, GetRequiredStopDistance());
   double   slGapMin   = GetEffectiveMinSLModifyGap();

   // Snapshot open market orders safely
   int    tkts[];
   int    roots[];
   int    types[];
   double lots[];
   double opens[];
   double sls[];
   double tps[];
   double pls[];
   string cmts[];
   bool   isSO[];
   int    activeSOCnt = 0;

   int total = OrdersTotal();
   for(int i = 0; i < total; i++)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      int    tkt   = OrderTicket();
      string cmt   = OrderComment();
      if(IsAiPatternOrder(cmt))
         continue;
      string eff   = GetEffectiveOrderComment(tkt, cmt);
      bool   flagSO = IsStuckOppOrderComment(eff);
      int    root  = flagSO ? StuckOppExtractParentRoot(eff) : PayoffJarResolveRoot(tkt, cmt);
      int    n     = ArraySize(tkts);

      ArrayResize(tkts,  n + 1);
      ArrayResize(roots, n + 1);
      ArrayResize(types, n + 1);
      ArrayResize(lots,  n + 1);
      ArrayResize(opens, n + 1);
      ArrayResize(sls,   n + 1);
      ArrayResize(tps,   n + 1);
      ArrayResize(pls,   n + 1);
      ArrayResize(cmts,  n + 1);
      ArrayResize(isSO,  n + 1);

      tkts[n]  = tkt;
      roots[n] = root;
      types[n] = oType;
      lots[n]  = OrderLots();
      opens[n] = OrderOpenPrice();
      sls[n]   = OrderStopLoss();
      tps[n]   = OrderTakeProfit();
      pls[n]   = OrderProfit() + OrderSwap() + OrderCommission();
      cmts[n]  = eff;
      isSO[n]  = flagSO;
      if(flagSO)
         activeSOCnt++;
     }

   int cnt = ArraySize(tkts);
   bool spikeSignalActive = (InpStuckOppPauseDuringSpike && (IsType3SpikeActive(false) || s_spikeLifecycleState == 1));
   if(spikeSignalActive && (g_soLastSpikeLogT == 0 || (nowT - g_soLastSpikeLogT) >= 60 || nowT < g_soLastSpikeLogT))
     {
      g_soLastSpikeLogT = nowT;
      Print(">>> [STUCK OPP SPIKE PAUSE] Spike signal active -> skipping STKOPP create & pair-close");
     }

   // Pass 1: Manage existing STKOPP_* hedges (paired exit or orphan BE+/trail)
   for(int i = 0; i < cnt; i++)
     {
      if(!isSO[i])
         continue;

      int    hTkt    = tkts[i];
      int    pRoot   = roots[i];
      int    hType   = types[i];
      double hOpen   = opens[i];
      double hSL     = sls[i];
      double hTP     = tps[i];
      double hPL     = pls[i];
      bool   hIsBuy  = (hType == OP_BUY);

      int    pIdx    = -1;
      for(int j = 0; j < cnt; j++)
        {
         if(j == i || pRoot <= 0)
            continue;
         if(!isSO[j] && roots[j] == pRoot)
           {
            pIdx = j;
            break;
           }
         if(isSO[j] && tkts[j] == pRoot)
           {
            pIdx = j;
            break;
           }
        }

      // Case 1: Parent still open -> close pair when combined net >= minPairNet (paused during active Spike signal)
      if(pIdx >= 0)
        {
         if(spikeSignalActive)
            continue;
         double pairNet = pls[pIdx] + hPL;
         if(pairNet >= minPairNet && (g_soLastPairTime == 0 || (nowT - g_soLastPairTime) >= 3 || nowT < g_soLastPairTime))
           {
            int pTkt = tkts[pIdx];
            string hReason = StringFormat("StuckOpp pair close vs #%d (HedgePL=$%.2f ParentPL=$%.2f PairNet=$%.2f >= $%.2f)",
                                          pTkt, hPL, pls[pIdx], pairNet, minPairNet);
            if(SafeOrderCloseMarket(hTkt, lots[i], Slippage, clrGold, "StuckOppPairHedge", hReason))
              {
               double realH = GetOrderRealizedNetPLFromHistory(hTkt, hPL);
               double liveP = pls[pIdx];
               if(OrderSelect(pTkt, SELECT_BY_TICKET, MODE_TRADES))
                  liveP = OrderProfit() + OrderSwap() + OrderCommission();
               if((realH + liveP) >= (minPairNet - 0.50 * mult))
                 {
                  string pReason = StringFormat("StuckOpp pair close with #%d (RealHedge=$%.2f ParentPL=$%.2f Net=$%.2f)",
                                                hTkt, realH, liveP, realH + liveP);
                  if(SafeOrderCloseMarket(pTkt, lots[pIdx], Slippage, clrOrange, "StuckOppPairParent", pReason))
                     g_soPairCloseCount++;
                 }
               g_soLastPairTime = TimeCurrent();
               LogEAEvent("INFO", "STUCK_OPP_PAIR_CLOSE",
                          StringFormat("Hedge=#%d Parent=#%d | RealHedge=$%.2f ParentPL=$%.2f Net=$%.2f",
                                       hTkt, pTkt, realH, liveP, realH + liveP));
               return;
              }
           }
         continue;
        }

      // Case 2: Parent already closed -> protect orphan STKOPP profit via BE+ / trail
      if(!InpStuckOppAutoTrailHedge)
         continue;

      double favRaw = hIsBuy ? (Bid - hOpen) : (hOpen - Ask);
      if(favRaw < 50.0 || hPL < (0.25 * mult))
         continue;

      double targetSL = 0.0;
      if(favRaw >= 200.0)
         targetSL = hIsBuy ? NormalizeDouble(Bid - 100.0, Digits) : NormalizeDouble(Ask + 100.0, Digits);
      else
         targetSL = hIsBuy ? NormalizeDouble(hOpen + 15.0, Digits) : NormalizeDouble(hOpen - 15.0, Digits);

      if(hIsBuy)
        {
         double maxValid = NormalizeDouble(Bid - minStop, Digits);
         if(targetSL > maxValid)
            targetSL = maxValid;
         if(targetSL <= hOpen + Point * 0.5)
            continue;
         if(hSL > 0.0 && targetSL < hSL + slGapMin)
            continue;
        }
      else
        {
         double minValid = NormalizeDouble(Ask + minStop, Digits);
         if(targetSL < minValid)
            targetSL = minValid;
         if(targetSL >= hOpen - Point * 0.5)
            continue;
         if(hSL > 0.0 && targetSL > hSL - slGapMin)
            continue;
        }

      string trReason = StringFormat("Orphan STKOPP protect (Fav=$%.0f PL=+$%.2f -> SL=%s)",
                                     favRaw, hPL, DoubleToString(targetSL, Digits));
      if(SafeOrderModify(hTkt, hOpen, targetSL, hTP, 0, clrAqua, "StuckOppOrphanTrailSL", trReason))
         PrintFormat(">>> [STUCK OPP ORPHAN TRAIL] #%d SL %s -> %s (%s)",
                     hTkt, DoubleToString(hSL, Digits), DoubleToString(targetSL, Digits), trReason);
     }

   // Pass 2: Open at most 1 opposite STKOPP_* order per tick when a parent hits >= TriggerRawGap
   if(spikeSignalActive)
      return;
   if(InpStuckOppRequireNewSignal && !startupReady)
      return;
   if(InpStuckOppMaxActiveTotal > 0 && activeSOCnt >= InpStuckOppMaxActiveTotal)
      return;
   if(g_soLastOpenTime > 0 && (nowT - g_soLastOpenTime) < 3 && nowT >= g_soLastOpenTime)
      return;
   int reopenWait = (InpStuckOppReopenCooldownSec > 0) ? InpStuckOppReopenCooldownSec : 0;
   if(reopenWait > 0 && g_soLastProfitCloseT > 0 && (nowT - g_soLastProfitCloseT) < reopenWait && nowT >= g_soLastProfitCloseT)
      return;

   for(int i = 0; i < cnt; i++)
     {
      bool isOrphanSO = false;
      if(isSO[i])
        {
         if(!InpStuckOppAllowOrphanHedge)
            continue;
         // Strictly allow only when this STKOPP_* order's parent is ALREADY CLOSED
         bool parentLive = false;
         for(int pj = 0; pj < cnt; pj++)
           {
            if(pj == i || roots[i] <= 0)
               continue;
            if((!isSO[pj] && roots[pj] == roots[i]) || (isSO[pj] && tkts[pj] == roots[i]))
              {
               parentLive = true;
               break;
              }
           }
         if(parentLive)
            continue;
         isOrphanSO = true;
        }
      if(pls[i] >= 0.0)
         continue;
      if(!isOrphanSO && IsAnyRecoveryOrder(tkts[i], cmts[i]))
         continue;

      bool   pIsBuy = (types[i] == OP_BUY);
      double advRaw = pIsBuy ? (opens[i] - Bid) : (Ask - opens[i]);
      if(advRaw < trigGap)
         continue;

      int pRoot = isOrphanSO ? PayoffJarResolveRoot(tkts[i], cmts[i]) : roots[i];
      if(pRoot <= 0)
         continue;
      if(InpStuckOppMaxPerParent > 0 && StuckOppIsParentUsed(pRoot))
         continue;
      if(StuckOppCountActiveByParent(pRoot) >= MathMax(1, InpStuckOppMaxPerParent))
         continue;

      int    oppType = pIsBuy ? OP_SELL : OP_BUY;
      string hCmt    = StringFormat("STKOPP_%s_%d", (pIsBuy ? "S" : "B"), pRoot);
      double hLot    = NormalizeLots(((InpStuckOppLotBase > 0.0) ? InpStuckOppLotBase : 0.01) * mult);
      if(hLot <= 0.0)
         continue;

      bool newReady = (!InpStuckOppRequireNewSignal || ((oppType == OP_BUY) ? g_soNewBuyReady : g_soNewSellReady));
      if(!newReady)
        {
         if(g_soLastSslLogT == 0 || (nowT - g_soLastSslLogT) >= 60 || nowT < g_soLastSslLogT)
           {
            g_soLastSslLogT = nowT;
            PrintFormat(">>> [STUCK OPP NEW-SIG WAIT] '%s' waiting for NEW signal (current SSL=%+d | Parent=#%d Adv=$%.0f)",
                        hCmt, curSslDirAll, tkts[i], advRaw);
           }
         continue;
        }

      if(InpStuckOppRequireSslSignal)
        {
         int  reqSslDir  = (oppType == OP_BUY) ? 1 : -1;
         bool sslAligned = (curSslDirAll == reqSslDir);
         bool momAligned = (InpStuckOppAllowMomSignal && ((oppType == OP_BUY) ? curBuyMomAll : curSellMomAll));
         bool vAligned   = (InpStuckOppAllowVSignal && ((oppType == OP_BUY) ? curBuyVAll : curSellVAll));
         if(!sslAligned && !momAligned && !vAligned)
           {
            if(g_soLastSslLogT == 0 || (nowT - g_soLastSslLogT) >= 60 || nowT < g_soLastSslLogT)
              {
               g_soLastSslLogT = nowT;
               PrintFormat(">>> [STUCK OPP SSL/MOM/V SKIP] '%s' waiting for SSL=%+d%s%s (current SSL=%+d | Parent=#%d Adv=$%.0f)",
                           hCmt, reqSslDir,
                           (InpStuckOppAllowMomSignal ? " or MOM" : ""),
                           (InpStuckOppAllowVSignal ? " or V" : ""),
                           curSslDirAll, tkts[i], advRaw);
              }
            continue;
           }
        }

      double entryPx = NormalizeDouble(oppType == OP_BUY ? Ask : Bid, Digits);
      double anyGap  = (InpStuckOppAnySameSideGapRaw > 0.0) ? InpStuckOppAnySameSideGapRaw : 0.0;
      if(anyGap > 0.0)
        {
         bool   nearBlocked = false;
         double nearRefPx   = 0.0;
         int    nearTkt     = 0;
         string nearCmt     = "";
         for(int k = 0; k < cnt; k++)
           {
            if(types[k] != oppType)
               continue;
            if(MathAbs(entryPx - opens[k]) < anyGap)
              {
               nearBlocked = true;
               nearRefPx   = opens[k];
               nearTkt     = tkts[k];
               nearCmt     = cmts[k];
               break;
              }
           }
         if(nearBlocked)
           {
            if(g_soLastGapLogT == 0 || (nowT - g_soLastGapLogT) >= 60 || nowT < g_soLastGapLogT)
              {
               g_soLastGapLogT = nowT;
               PrintFormat(">>> [STUCK OPP NEARBY GAP SKIP] '%s' @ %s within $%.0f raw of open same-side #%d '%s' @ %s (Gap=$%.1f)",
                           hCmt, DoubleToString(entryPx, Digits), anyGap, nearTkt, nearCmt,
                           DoubleToString(nearRefPx, Digits), MathAbs(entryPx - nearRefPx));
              }
            continue;
           }
        }
      double minGap  = (InpStuckOppMinPriceGapRaw > 0.0) ? InpStuckOppMinPriceGapRaw : 0.0;
      if(minGap > 0.0)
        {
         bool   gapBlocked = false;
         double refPx      = 0.0;
         for(int k = 0; k < cnt; k++)
           {
            if(!isSO[k] || types[k] != oppType)
               continue;
            if(MathAbs(entryPx - opens[k]) < minGap)
              {
               gapBlocked = true;
               refPx      = opens[k];
               break;
              }
           }
         if(!gapBlocked)
           {
            double lastPx = (oppType == OP_BUY) ? g_soLastBuyOpenPx : g_soLastSellOpenPx;
            if(lastPx > 0.0 && MathAbs(entryPx - lastPx) < minGap)
              {
               gapBlocked = true;
               refPx      = lastPx;
              }
           }
         if(gapBlocked)
           {
            if(g_soLastGapLogT == 0 || (nowT - g_soLastGapLogT) >= 60 || nowT < g_soLastGapLogT)
              {
               g_soLastGapLogT = nowT;
               PrintFormat(">>> [STUCK OPP GAP SKIP] '%s' @ %s within $%.0f raw of prior/open same-side STKOPP @ %s (Gap=$%.1f)",
                           hCmt, DoubleToString(entryPx, Digits), minGap, DoubleToString(refPx, Digits), MathAbs(entryPx - refPx));
              }
            continue;
           }
        }

      double slDist  = GetDynamicStopLossRawPriceGap(hCmt);
      double slPx    = (slDist > 0.0) ? NormalizeDouble(oppType == OP_BUY ? (entryPx - slDist) : (entryPx + slDist), Digits) : 0.0;
      if(slPx > 0.0 && !PrepareStopLossForOrder(oppType, entryPx, slPx))
         slPx = 0.0;

      string why = StringFormat("%s hedge for stuck #%d (Root=#%d Adv=$%.0f ParentPL=$%.2f)",
                                (isOrphanSO ? "Orphan STKOPP opposite" : "Opposite"),
                                tkts[i], pRoot, advRaw, pls[i]);
      int hTicket = SafeOrderSend(Symbol(), oppType, hLot, entryPx, Slippage, slPx, 0.0, hCmt, MagicNumber,
                                  (oppType == OP_BUY ? clrAqua : clrMagenta), "ManageStuckOrderOpposite", why);
      if(hTicket > 0)
        {
         StuckOppMarkParentUsed(pRoot);
         StuckOppRecordOpenPrice(oppType, entryPx);
         if(oppType == OP_BUY)
            g_soNewBuyReady = false;
         else
            g_soNewSellReady = false;
         g_soLastOpenTime = TimeCurrent();
         g_soOpenCount++;
         LogEAEvent("INFO", "STUCK_OPP_OPENED",
                    StringFormat("#%d %s %.2fL '%s' @ %s | %sParent=#%d (Root=#%d) Adv=$%.0f ParentPL=$%.2f | SL=%s | Active=%d",
                                 hTicket, (oppType == OP_BUY ? "BUY" : "SELL"), hLot, hCmt, DoubleToString(entryPx, Digits),
                                 (isOrphanSO ? "[ORPHAN] " : ""),
                                 tkts[i], pRoot, advRaw, pls[i], DoubleToString(slPx, Digits), activeSOCnt + 1));
         PrintFormat(">>> [STUCK OPP HEDGE OPENED] #%d %s %.2fL '%s' @ %s | Parent=#%d Adv=$%.0f ParentPL=$%.2f",
                     hTicket, (oppType == OP_BUY ? "BUY" : "SELL"), hLot, hCmt, DoubleToString(entryPx, Digits),
                     tkts[i], advRaw, pls[i]);
         return;
        }
     }
  }

#endif
//+------------------------------------------------------------------+
