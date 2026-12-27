//+------------------------------------------------------------------+
//| V_Small_ProfitPayoffJar.mqh                                      |
//| Profit-Payoff Jar + 50% Retrace Auto-Clear (ALL market orders)   |
//|                                                                  |
//| Concept (LIVE 7064):                                             |
//|   When a strong trend/spike pushes BTC $2,000-$5,000 against an  |
//|   open order, price often only retraces 40%-50% (never returning |
//|   to breakeven). This module banks a % of every closed winning   |
//|   trade into a persistent PayoffPool while any order is stuck    |
//|   >= InpPayoffJarStuckRawGap raw from OpenPrice, and uses that   |
//|   banked profit to close (or 0.01L-trim) the stuck order:        |
//|     1) Priority 1 - Retrace Clear (cheaper):                     |
//|        MaxAdv >= StuckRawGap AND Retrace >= RetracePct (40-50%)  |
//|        AND Pool >= abs(sliceLoss) + buffer -> PayoffJarRetraceClear
//|     2) Priority 2 - Direct Clear (if enabled):                   |
//|        Stuck order AND Pool >= abs(sliceLoss) + buffer           |
//|        -> PayoffJarDirectClear                                   |
//|                                                                  |
//| Safety:                                                          |
//|   - Never opens extra losing/Martingale orders.                  |
//|   - Zero double-counting of closed wins (history cursor + seen   |
//|     ring buffer + Live/Demo baseline timestamp).                 |
//|   - Persists Pool via GlobalVariables in Live/Demo; resets clean |
//|     in Strategy Tester on OnInit().                              |
//|   - Deducts ONLY verified realized loss from MODE_HISTORY.       |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_PROFIT_PAYOFF_JAR_MQH__
#define __V_SMALL_PROFIT_PAYOFF_JAR_MQH__

#define PJ_SEEN_BUF_SIZE 1024

double   g_pjPoolUSD           = 0.0;
double   g_pjTotalDepositedUSD = 0.0;
double   g_pjTotalSpentUSD     = 0.0;
int      g_pjTotalCloses       = 0;
int      g_pjRetraceCloses     = 0;
int      g_pjDirectCloses      = 0;
int      g_pjDepositCount      = 0;
datetime g_pjBaselineTime      = 0;
int      g_pjLastHistTotal     = -1;
datetime g_pjLastClearTime     = 0;
datetime g_pjLastDepositLogT   = 0;
datetime g_pjLastBalSkipLogT   = 0;

int      g_pjRootTkts[];
double   g_pjMaxAdv[];

int      g_pjSeenTkts[PJ_SEEN_BUF_SIZE];
int      g_pjSeenHead          = 0;
int      g_pjSeenCount         = 0;

string PayoffJarGvKey(string suffix)
  {
   return StringFormat("PJ_%s_%d_%d", suffix, AccountNumber(), MagicNumber);
  }

void PayoffJarSavePersistent()
  {
   if(IsTesting())
      return;
   GlobalVariableSet(PayoffJarGvKey("POOL"),   MathMax(0.0, g_pjPoolUSD));
   GlobalVariableSet(PayoffJarGvKey("DEP"),    MathMax(0.0, g_pjTotalDepositedUSD));
   GlobalVariableSet(PayoffJarGvKey("SPENT"),  MathMax(0.0, g_pjTotalSpentUSD));
   GlobalVariableSet(PayoffJarGvKey("CLOSES"), (double)g_pjTotalCloses);
   GlobalVariableSet(PayoffJarGvKey("RETCLS"), (double)g_pjRetraceCloses);
   GlobalVariableSet(PayoffJarGvKey("DIRCLS"), (double)g_pjDirectCloses);
   GlobalVariableSet(PayoffJarGvKey("BASE"),   (double)g_pjBaselineTime);
  }

void PayoffJarMarkTicketSeen(int ticket)
  {
   if(ticket <= 0)
      return;
   for(int i = 0; i < g_pjSeenCount; i++)
     {
      if(g_pjSeenTkts[i] == ticket)
         return;
     }
   g_pjSeenTkts[g_pjSeenHead] = ticket;
   g_pjSeenHead = (g_pjSeenHead + 1) % PJ_SEEN_BUF_SIZE;
   if(g_pjSeenCount < PJ_SEEN_BUF_SIZE)
      g_pjSeenCount++;
  }

bool PayoffJarIsTicketSeen(int ticket)
  {
   if(ticket <= 0)
      return true;
   for(int i = 0; i < g_pjSeenCount; i++)
     {
      if(g_pjSeenTkts[i] == ticket)
         return true;
     }
   return false;
  }

void ResetProfitPayoffJarState()
  {
   ArrayResize(g_pjRootTkts, 0);
   ArrayResize(g_pjMaxAdv, 0);
   ArrayInitialize(g_pjSeenTkts, 0);
   g_pjSeenHead        = 0;
   g_pjSeenCount       = 0;
   g_pjLastClearTime   = 0;
   g_pjLastDepositLogT = 0;
   g_pjLastBalSkipLogT = 0;
   g_pjDepositCount    = 0;

   if(IsTesting())
     {
      g_pjPoolUSD           = 0.0;
      g_pjTotalDepositedUSD = 0.0;
      g_pjTotalSpentUSD     = 0.0;
      g_pjTotalCloses       = 0;
      g_pjRetraceCloses     = 0;
      g_pjDirectCloses      = 0;
      g_pjBaselineTime      = 0;
      g_pjLastHistTotal     = OrdersHistoryTotal();
      return;
     }

   // Live / Demo: restore persisted Pool & counters; advance baseline to TimeCurrent()
   // so pre-restart closed wins are never double-credited after reload.
   g_pjPoolUSD           = GlobalVariableCheck(PayoffJarGvKey("POOL"))   ? MathMax(0.0, GlobalVariableGet(PayoffJarGvKey("POOL")))   : 0.0;
   g_pjTotalDepositedUSD = GlobalVariableCheck(PayoffJarGvKey("DEP"))    ? MathMax(0.0, GlobalVariableGet(PayoffJarGvKey("DEP")))    : 0.0;
   g_pjTotalSpentUSD     = GlobalVariableCheck(PayoffJarGvKey("SPENT"))  ? MathMax(0.0, GlobalVariableGet(PayoffJarGvKey("SPENT")))  : 0.0;
   g_pjTotalCloses       = GlobalVariableCheck(PayoffJarGvKey("CLOSES")) ? (int)MathMax(0.0, GlobalVariableGet(PayoffJarGvKey("CLOSES"))) : 0;
   g_pjRetraceCloses     = GlobalVariableCheck(PayoffJarGvKey("RETCLS")) ? (int)MathMax(0.0, GlobalVariableGet(PayoffJarGvKey("RETCLS"))) : 0;
   g_pjDirectCloses      = GlobalVariableCheck(PayoffJarGvKey("DIRCLS")) ? (int)MathMax(0.0, GlobalVariableGet(PayoffJarGvKey("DIRCLS"))) : 0;

   datetime savedBase = GlobalVariableCheck(PayoffJarGvKey("BASE")) ? (datetime)GlobalVariableGet(PayoffJarGvKey("BASE")) : 0;
   datetime nowT      = TimeCurrent();
   g_pjBaselineTime   = (savedBase > nowT) ? savedBase : nowT;
   g_pjLastHistTotal  = OrdersHistoryTotal();
   PayoffJarSavePersistent();
  }

int PayoffJarResolveRoot(int ticket, string cmt)
  {
   int baseTkt = ResolveRootTicketFromPartialChain(ticket, cmt);
   if(baseTkt <= 0)
      baseTkt = GetOriginalTicket(ticket, cmt);
   if(baseTkt <= 0)
      baseTkt = ticket;
   return baseTkt;
  }

int PayoffJarFindOrAddRoot(int rootTkt, double advRaw)
  {
   int n = ArraySize(g_pjRootTkts);
   for(int i = 0; i < n; i++)
     {
      if(g_pjRootTkts[i] == rootTkt)
        {
         if(advRaw > g_pjMaxAdv[i])
            g_pjMaxAdv[i] = advRaw;
         return i;
        }
     }
   ArrayResize(g_pjRootTkts, n + 1);
   ArrayResize(g_pjMaxAdv, n + 1);
   g_pjRootTkts[n] = rootTkt;
   g_pjMaxAdv[n]   = MathMax(0.0, advRaw);
   return n;
  }

void PayoffJarPruneClosedRoots(const int &openRoots[])
  {
   int openCnt = ArraySize(openRoots);
   int curCnt  = ArraySize(g_pjRootTkts);
   int keep    = 0;
   for(int i = 0; i < curCnt; i++)
     {
      bool stillOpen = false;
      for(int j = 0; j < openCnt; j++)
        {
         if(g_pjRootTkts[i] == openRoots[j])
           {
            stillOpen = true;
            break;
           }
        }
      if(stillOpen)
        {
         if(keep != i)
           {
            g_pjRootTkts[keep] = g_pjRootTkts[i];
            g_pjMaxAdv[keep]   = g_pjMaxAdv[i];
           }
         keep++;
        }
     }
   if(keep != curCnt)
     {
      ArrayResize(g_pjRootTkts, keep);
      ArrayResize(g_pjMaxAdv, keep);
     }
  }

void PayoffJarScanClosedHistory(int stuckCount)
  {
   int histTotal = OrdersHistoryTotal();
   if(g_pjLastHistTotal < 0)
     {
      g_pjLastHistTotal = histTotal;
      return;
     }
   if(histTotal == g_pjLastHistTotal)
      return;

   // Handle Terminal history filter shrinking cleanly without skipping future trades
   int startIdx = (histTotal > g_pjLastHistTotal) ? g_pjLastHistTotal : 0;
   bool isDeepTrap = (InpPayoffJarDeepTrapStuckCount > 0 && stuckCount >= InpPayoffJarDeepTrapStuckCount);
   double allocPct = isDeepTrap ? InpPayoffJarDeepTrapAllocPct : InpPayoffJarAllocPct;
   if(allocPct < 1.0)
      allocPct = 1.0;
   if(allocPct > 100.0)
      allocPct = 100.0;

   bool poolChanged = false;
   datetime nowT    = TimeCurrent();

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
      if(PayoffJarIsTicketSeen(tkt))
         continue;

      datetime closeT = OrderCloseTime();
      if(g_pjBaselineTime > 0 && closeT < g_pjBaselineTime)
        {
         PayoffJarMarkTicketSeen(tkt);
         continue;
        }

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      PayoffJarMarkTicketSeen(tkt);

      if(netPL <= 0.0)
         continue;
      if(InpPayoffJarOnlyWhenStuckOpen && stuckCount <= 0)
         continue;

      double addUSD = NormalizeDouble(netPL * (allocPct / 100.0), 2);
      if(addUSD < 0.01)
         continue;

      g_pjPoolUSD           = NormalizeDouble(g_pjPoolUSD + addUSD, 2);
      g_pjTotalDepositedUSD = NormalizeDouble(g_pjTotalDepositedUSD + addUSD, 2);
      g_pjDepositCount++;
      poolChanged = true;

      if(g_pjLastDepositLogT == 0 || (nowT - g_pjLastDepositLogT) >= 60 || nowT < g_pjLastDepositLogT)
        {
         g_pjLastDepositLogT = nowT;
         LogEAEvent("INFO", "PAYOFF_JAR_DEPOSIT",
                    StringFormat("+#%d Win=$%.2f -> +$%.2f (%.0f%%%s, Stuck=%d) | Pool=$%.2f | TotalDep=$%.2f | TotalSpent=$%.2f | Clears=%d",
                                 tkt, netPL, addUSD, allocPct, (isDeepTrap ? " DEEP" : ""), stuckCount,
                                 g_pjPoolUSD, g_pjTotalDepositedUSD, g_pjTotalSpentUSD, g_pjTotalCloses));
        }
     }

   g_pjLastHistTotal = histTotal;
   if(poolChanged)
      PayoffJarSavePersistent();
  }

// Pure read-only lookup of the active daily equity target balance
// (avoids mutating g_dailyEquityFixedTargetEquity or writing GVs every tick).
double PayoffJarGetTargetBalance()
  {
   double mult     = GetDailyEquityAmountMultiplier();
   double openBase = (g_dayOpeningBalance > 0.0) ? g_dayOpeningBalance : AccountBalance();
   double calcTgt  = openBase + (DailyEquityStopUSD * mult);
   if(g_dailyEquityFixedTargetEquity > 0.0 && g_dailyEquityTargetHitToday)
      return MathMax(g_dailyEquityFixedTargetEquity, calcTgt);
   return calcTgt;
  }

void ManageProfitPayoffJar()
  {
   if(!InpEnableProfitPayoffJar)
      return;
   if(!IsConnected() || TradeOperationFailedThisTick)
      return;

   double stuckGap   = MathMax(200.0, InpPayoffJarStuckRawGap);
   double minRetrace = MathMax(5.0, MathMin(95.0, InpPayoffJarRetracePct));
   double mult       = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double bufferUSD  = MathMax(0.0, InpPayoffJarMinBufferUSD) * mult;
   double minLot     = MarketInfo(Symbol(), MODE_MINLOT);
   double lotStep    = MarketInfo(Symbol(), MODE_LOTSTEP);
   if(minLot <= 0.0)
      minLot = 0.01;
   if(lotStep <= 0.0)
      lotStep = 0.01;

   int totalOrders = GetTotalEAOrders();
   if(totalOrders <= 0)
     {
      if(ArraySize(g_pjRootTkts) > 0)
        {
         ArrayResize(g_pjRootTkts, 0);
         ArrayResize(g_pjMaxAdv, 0);
        }
      PayoffJarScanClosedHistory(0);
      return;
     }

   RefreshRates();
   datetime nowT = TimeCurrent();

   // Pass 1: Track worst adverse excursion per root ticket & count stuck orders
   int      openRoots[];
   int      stuckCount = 0;

   int      bestRetTkt       = -1;
   datetime bestRetOpenT     = 0;
   double   bestRetMaxAdv    = 0.0;
   double   bestRetCurAdv    = 0.0;
   double   bestRetPct       = 0.0;
   double   bestRetLots      = 0.0;
   double   bestRetSliceLot  = 0.0;
   double   bestRetSliceLoss = 0.0;
   double   bestRetNetPL     = 0.0;
   string   bestRetCmt       = "";

   int      bestDirTkt       = -1;
   datetime bestDirOpenT     = 0;
   double   bestDirMaxAdv    = 0.0;
   double   bestDirCurAdv    = 0.0;
   double   bestDirPct       = 0.0;
   double   bestDirLots      = 0.0;
   double   bestDirSliceLot  = 0.0;
   double   bestDirSliceLoss = 0.0;
   double   bestDirNetPL     = 0.0;
   string   bestDirCmt       = "";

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

      int      tkt     = OrderTicket();
      double   openPx  = OrderOpenPrice();
      double   lots    = OrderLots();
      datetime openT   = OrderOpenTime();
      string   cmt     = OrderComment();
      double   netPL   = OrderProfit() + OrderSwap() + OrderCommission();
      double   advRaw  = (oType == OP_BUY) ? (openPx - Bid) : (Ask - openPx);
      if(advRaw < 0.0)
         advRaw = 0.0;

      int rootTkt = PayoffJarResolveRoot(tkt, cmt);
      int rIdx    = PayoffJarFindOrAddRoot(rootTkt, advRaw);
      double maxAdv = g_pjMaxAdv[rIdx];

      int oSz = ArraySize(openRoots);
      ArrayResize(openRoots, oSz + 1);
      openRoots[oSz] = rootTkt;

      bool isStuck = (netPL < 0.0 && (maxAdv >= stuckGap || advRaw >= stuckGap));
      if(isStuck)
         stuckCount++;
     }

   PayoffJarPruneClosedRoots(openRoots);

   // Pass 2: Ingest newly closed winning trades into PayoffPool (100% in deep trap >= 3 stuck)
   PayoffJarScanClosedHistory(stuckCount);

   if(InpPayoffJarPauseCloseDuringSpike && (IsType3SpikeActive(false) || s_spikeLifecycleState == 1))
      return;
   if(stuckCount <= 0 || g_pjPoolUSD <= bufferUSD)
      return;
   if(g_pjLastClearTime > 0 && (nowT - g_pjLastClearTime) < 3 && nowT >= g_pjLastClearTime)
      return;

   // Pass 3: Select oldest affordable stuck order (Priority 1: Retrace >= RetracePct, Priority 2: Direct)
   // LIVE 9003: Require projected post-close AccountBalance() > active daily target for BOTH Retrace & Direct clears.
   double curBalance    = AccountBalance();
   double targetBalance = PayoffJarGetTargetBalance();
   int    balSkipTkt    = -1;
   double balSkipLoss   = 0.0;
   double balSkipAfter  = 0.0;
   string balSkipMode   = "";

   for(int i = 0; i < total; i++)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      int      tkt    = OrderTicket();
      double   openPx = OrderOpenPrice();
      double   lots   = OrderLots();
      datetime openT  = OrderOpenTime();
      string   cmt    = OrderComment();
      double   netPL  = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL >= 0.0 || lots <= 0.0)
         continue;

      // LIVE 7076: Hold recovering stuck order while EMADirection favors it;
      // only clear once EMADirection turns against it (BUY -> EMA=-1, SELL -> EMA=+1).
      if(InpPayoffJarOnlyWhenEmaAgainst)
        {
         bool emaAgainst = (oType == OP_BUY) ? (EMADirection == -1) : (EMADirection == 1);
         if(!emaAgainst)
            continue;
        }

      double advRaw = (oType == OP_BUY) ? (openPx - Bid) : (Ask - openPx);
      if(advRaw < 0.0)
         advRaw = 0.0;

      int    rootTkt = PayoffJarResolveRoot(tkt, cmt);
      int    rIdx    = PayoffJarFindOrAddRoot(rootTkt, advRaw);
      double maxAdv  = g_pjMaxAdv[rIdx];
      if(maxAdv < stuckGap && advRaw < stuckGap)
         continue;

      double sliceLot = lots;
      if(InpPayoffJarAllowPartial001 && lots > (minLot + 0.000001))
        {
         double normMin = NormalizeDouble(MathCeil(0.01 / lotStep - 0.0000001) * lotStep, 2);
         if(normMin < minLot)
            normMin = minLot;
         if((lots - normMin) >= (minLot - 0.000001))
            sliceLot = normMin;
        }

      double sliceLoss = MathAbs(netPL) * (sliceLot / lots);
      if(g_pjPoolUSD < (sliceLoss + bufferUSD))
         continue;

      double retracePct = (maxAdv > 0.0) ? ((maxAdv - advRaw) / maxAdv * 100.0) : 0.0;
      if(retracePct < 0.0)
         retracePct = 0.0;

      bool qualifiesRetrace = (maxAdv >= stuckGap && retracePct >= minRetrace);
      bool qualifiesDirect  = (!qualifiesRetrace && InpPayoffJarClearWithoutRetrace);
      if(!qualifiesRetrace && !qualifiesDirect)
         continue;

      if(InpPayoffJarRequireBalAboveTarget)
        {
         double balAfterClose = curBalance - sliceLoss;
         if(balAfterClose <= targetBalance)
           {
            if(balSkipTkt < 0)
              {
               balSkipTkt   = tkt;
               balSkipLoss  = sliceLoss;
               balSkipAfter = balAfterClose;
               balSkipMode  = qualifiesRetrace ? "RETRACE" : "DIRECT";
              }
            continue;
           }
        }

      if(qualifiesRetrace)
        {
         if(bestRetTkt < 0 || openT < bestRetOpenT || (openT == bestRetOpenT && maxAdv > bestRetMaxAdv))
           {
            bestRetTkt       = tkt;
            bestRetOpenT     = openT;
            bestRetMaxAdv    = maxAdv;
            bestRetCurAdv    = advRaw;
            bestRetPct       = retracePct;
            bestRetLots      = lots;
            bestRetSliceLot  = sliceLot;
            bestRetSliceLoss = sliceLoss;
            bestRetNetPL     = netPL;
            bestRetCmt       = cmt;
           }
        }
      else
        {
         if(bestDirTkt < 0 || openT < bestDirOpenT || (openT == bestDirOpenT && advRaw > bestDirCurAdv))
           {
            bestDirTkt       = tkt;
            bestDirOpenT     = openT;
            bestDirMaxAdv    = maxAdv;
            bestDirCurAdv    = advRaw;
            bestDirPct       = retracePct;
            bestDirLots      = lots;
            bestDirSliceLot  = sliceLot;
            bestDirSliceLoss = sliceLoss;
            bestDirNetPL     = netPL;
            bestDirCmt       = cmt;
           }
        }
     }

   bool   isRetrace   = (bestRetTkt > 0);
   int    targetTkt   = isRetrace ? bestRetTkt       : bestDirTkt;
   if(targetTkt <= 0)
     {
      if(balSkipTkt > 0 && (g_pjLastBalSkipLogT == 0 || (nowT - g_pjLastBalSkipLogT) >= 60 || nowT < g_pjLastBalSkipLogT))
        {
         g_pjLastBalSkipLogT = nowT;
         LogEAEvent("INFO", "PAYOFF_JAR_BAL_SKIP",
                    StringFormat("#%d [%s] skipped: Bal=$%.2f - Loss=$%.2f -> $%.2f <= Target=$%.2f (Pool=$%.2f)",
                                 balSkipTkt, balSkipMode, curBalance, balSkipLoss, balSkipAfter, targetBalance, g_pjPoolUSD));
        }
      return;
     }

   double tMaxAdv     = isRetrace ? bestRetMaxAdv    : bestDirMaxAdv;
   double tCurAdv     = isRetrace ? bestRetCurAdv    : bestDirCurAdv;
   double tRetPct     = isRetrace ? bestRetPct       : bestDirPct;
   double tLots       = isRetrace ? bestRetLots      : bestDirLots;
   double tSliceLot   = isRetrace ? bestRetSliceLot  : bestDirSliceLot;
   double tSliceLoss  = isRetrace ? bestRetSliceLoss : bestDirSliceLoss;
   string tCmt        = isRetrace ? bestRetCmt       : bestDirCmt;

   string closeCaller = isRetrace ? "PayoffJarRetraceClear" : "PayoffJarDirectClear";
   double poolBefore  = g_pjPoolUSD;
   double estAfter    = MathMax(0.0, poolBefore - tSliceLoss);
   string modeTag     = isRetrace ? "RETRACE" : "DIRECT";
   string closeReason = StringFormat(
                           "PayoffJar %s clear %.2f/%.2fL (Loss=-$%.2f MaxAdv=$%.0f CurAdv=$%.0f Retrace=%.0f%% Pool=$%.2f->$%.2f Bal=$%.2f->$%.2f Tgt=$%.2f)",
                           modeTag, tSliceLot, tLots, tSliceLoss, tMaxAdv, tCurAdv, tRetPct, poolBefore, estAfter,
                           curBalance, (curBalance - tSliceLoss), targetBalance);

   bool ok = SafeOrderCloseMarket(targetTkt, tSliceLot, Slippage, clrOrangeRed, closeCaller, closeReason);
   if(!ok)
      return;

   double realizedNet  = GetOrderRealizedNetPLFromHistory(targetTkt, -tSliceLoss);
   double spentUSD     = (realizedNet < 0.0) ? MathAbs(realizedNet) : 0.0;
   PayoffJarMarkTicketSeen(targetTkt);

   g_pjPoolUSD       = NormalizeDouble(MathMax(0.0, poolBefore - spentUSD), 2);
   g_pjTotalSpentUSD = NormalizeDouble(g_pjTotalSpentUSD + spentUSD, 2);
   g_pjTotalCloses++;
   if(isRetrace)
      g_pjRetraceCloses++;
   else
      g_pjDirectCloses++;
   g_pjLastClearTime = TimeCurrent();
   PayoffJarSavePersistent();

   LogEAEvent("INFO", "PAYOFF_JAR_CLEAR",
              StringFormat("#%d [%s] %.2f/%.2fL '%s' | Realized=$%.2f | MaxAdv=$%.0f CurAdv=$%.0f Retrace=%.0f%% | Pool=$%.2f->$%.2f | Bal=$%.2f->$%.2f Tgt=$%.2f | Dep=$%.2f Spent=$%.2f Clears=%d (Ret=%d Dir=%d)",
                           targetTkt, modeTag, tSliceLot, tLots, tCmt, realizedNet, tMaxAdv, tCurAdv, tRetPct,
                           poolBefore, g_pjPoolUSD, curBalance, AccountBalance(), targetBalance,
                           g_pjTotalDepositedUSD, g_pjTotalSpentUSD,
                           g_pjTotalCloses, g_pjRetraceCloses, g_pjDirectCloses));
   PrintFormat(">>> [PAYOFF JAR %s CLEAR] #%d %.2f/%.2fL '%s' | Realized=$%.2f | MaxAdv=$%.0f CurAdv=$%.0f Retrace=%.0f%% | Pool=$%.2f->$%.2f | Bal=$%.2f->$%.2f Tgt=$%.2f",
               modeTag, targetTkt, tSliceLot, tLots, tCmt, realizedNet, tMaxAdv, tCurAdv, tRetPct, poolBefore, g_pjPoolUSD,
               curBalance, AccountBalance(), targetBalance);
  }

#endif
//+------------------------------------------------------------------+
