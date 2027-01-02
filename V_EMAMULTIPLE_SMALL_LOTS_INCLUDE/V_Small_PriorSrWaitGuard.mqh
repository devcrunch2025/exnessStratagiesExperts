//+------------------------------------------------------------------+
//| V_Small_PriorSrWaitGuard.mqh                                     |
//| Prior E-LOW/E-HIGH & EQL-G/EQH-R Proximity Wait Guard (LIVE 7079)|
//|                                                                  |
//| Blocks SSL / MOM / ReEntry orders pushing INTO recent (24h)      |
//| chart support/resistance levels until breakout confirmation:     |
//|   - SELL waits within +/-$200 raw of E-LOW / L-LOW / EQL-G       |
//|   - BUY  waits within +/-$200 raw of E-HIGH / H-HIGH / EQH-R     |
//|   - Unlocks immediately when:                                    |
//|       * 2 consecutive closed M1 candles close past the level, OR |
//|       * 1 closed M1 candle closes >= $250 raw past the level.    |
//|   - SPIKE / FALL / HIKE / RISE / M7_ / SPK_REV_ ALWAYS exempt.   |
//|   - Pure in-memory RAM arrays (works in non-visual Tester too).  |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_PRIOR_SR_WAIT_GUARD_MQH__
#define __V_SMALL_PRIOR_SR_WAIT_GUARD_MQH__

#define MAX_PRIOR_SR_LEVELS 512
#define MAX_P1P2_TRACKED    64

double   g_srLvlPrice[MAX_PRIOR_SR_LEVELS];
datetime g_srLvlTime[MAX_PRIOR_SR_LEVELS];
bool     g_srLvlIsSupport[MAX_PRIOR_SR_LEVELS];
string   g_srLvlTag[MAX_PRIOR_SR_LEVELS];
bool     g_srLvlBroken[MAX_PRIOR_SR_LEVELS];
bool     g_srLvlAllowBlock[MAX_PRIOR_SR_LEVELS];
int      g_srLvlCount    = 0;
datetime g_srLastLogTime = 0;
int      g_srProfLockCnt = 0;

// LIVE 8018: Track tickets locked by P1 / P2 / PriorSrProfitSL_Sig so SL close places same-direction pending STOP
int      g_p1p2Tkt[MAX_P1P2_TRACKED];
bool     g_p1p2IsBuy[MAX_P1P2_TRACKED];
double   g_p1p2SL[MAX_P1P2_TRACKED];
double   g_p1p2Lots[MAX_P1P2_TRACKED];
string   g_p1p2Tier[MAX_P1P2_TRACKED];
int      g_p1p2LockEmaDir[MAX_P1P2_TRACKED];
int      g_p1p2Count     = 0;

void ResetPriorSrWaitGuardState()
  {
   ArrayInitialize(g_srLvlPrice, 0.0);
   ArrayInitialize(g_srLvlTime, 0);
   ArrayInitialize(g_srLvlIsSupport, false);
   ArrayInitialize(g_srLvlBroken, false);
   ArrayInitialize(g_srLvlAllowBlock, false);
   for(int i = 0; i < MAX_PRIOR_SR_LEVELS; i++)
      g_srLvlTag[i] = "";
   g_srLvlCount    = 0;
   g_srLastLogTime = 0;
   g_srProfLockCnt = 0;

   ArrayInitialize(g_p1p2Tkt, 0);
   ArrayInitialize(g_p1p2IsBuy, false);
   ArrayInitialize(g_p1p2SL, 0.0);
   ArrayInitialize(g_p1p2Lots, 0.0);
   ArrayInitialize(g_p1p2LockEmaDir, 0);
   for(int p = 0; p < MAX_P1P2_TRACKED; p++)
      g_p1p2Tier[p] = "";
   g_p1p2Count = 0;
  }

void TrackPriorSrProfitSLTicket(int tkt, bool isBuy, double newSL, double lots, string tierTag)
  {
   if(tkt <= 0 || newSL <= 0.0)
      return;
   for(int i = 0; i < g_p1p2Count; i++)
     {
      if(g_p1p2Tkt[i] == tkt)
        {
         g_p1p2IsBuy[i]      = isBuy;
         g_p1p2SL[i]         = newSL;
         g_p1p2Lots[i]       = lots;
         g_p1p2Tier[i]       = tierTag;
         g_p1p2LockEmaDir[i] = EMADirection;
         return;
        }
     }
   if(g_p1p2Count >= MAX_P1P2_TRACKED)
     {
      for(int k = 1; k < MAX_P1P2_TRACKED; k++)
        {
         g_p1p2Tkt[k - 1]        = g_p1p2Tkt[k];
         g_p1p2IsBuy[k - 1]      = g_p1p2IsBuy[k];
         g_p1p2SL[k - 1]         = g_p1p2SL[k];
         g_p1p2Lots[k - 1]       = g_p1p2Lots[k];
         g_p1p2Tier[k - 1]       = g_p1p2Tier[k];
         g_p1p2LockEmaDir[k - 1] = g_p1p2LockEmaDir[k];
        }
      g_p1p2Count = MAX_P1P2_TRACKED - 1;
     }
   g_p1p2Tkt[g_p1p2Count]        = tkt;
   g_p1p2IsBuy[g_p1p2Count]      = isBuy;
   g_p1p2SL[g_p1p2Count]         = newSL;
   g_p1p2Lots[g_p1p2Count]       = lots;
   g_p1p2Tier[g_p1p2Count]       = tierTag;
   g_p1p2LockEmaDir[g_p1p2Count] = EMADirection;
   g_p1p2Count++;
  }

int CountActiveP1P2ReEntryPendings(bool wantBuy)
  {
   string pfx  = wantBuy ? "P1P2_RE_BUY_" : "P1P2_RE_SELL_";
   int    type = wantBuy ? OP_BUYSTOP     : OP_SELLSTOP;
   int    cnt  = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != type)
         continue;
      if(StringFind(OrderComment(), pfx, 0) == 0)
         cnt++;
     }
   return cnt;
  }

void CheckPriorSrReEntryOnClosedOrders()
  {
   int curSslDir = (GlobalSSLDirection != 0) ? GlobalSSLDirection : GetCurrentSSLDirection();

   // LIVE 8019: Cancel unfilled P1P2_RE_ pending orders if active SSL signal changed direction
   if(InpPriorSrReEntryRequireSameSignal && curSslDir != 0 && IsConnected() && IsTradeAllowed())
     {
      for(int p = OrdersTotal() - 1; p >= 0; p--)
        {
         if(!OrderSelect(p, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         int pt = OrderType();
         if(pt != OP_BUYSTOP && pt != OP_SELLSTOP)
            continue;
         string pcmt = OrderComment();
         if(StringFind(pcmt, "P1P2_RE_", 0) != 0)
            continue;
         int pendDir = (pt == OP_BUYSTOP) ? 1 : -1;
         if(curSslDir != pendDir)
            SafeOrderDelete(OrderTicket(), clrOrange, "PriorSrReEntryCancelSigFlip",
                            StringFormat("Cancelled '%s': active SSL signal changed (%+d -> %+d)", pcmt, pendDir, curSslDir));
        }
     }

   if(g_p1p2Count <= 0)
      return;

   for(int i = g_p1p2Count - 1; i >= 0; i--)
     {
      int    tkt        = g_p1p2Tkt[i];
      bool   isBuy      = g_p1p2IsBuy[i];
      double trkSL      = g_p1p2SL[i];
      double trkLot     = g_p1p2Lots[i];
      string tier       = g_p1p2Tier[i];
      int    lockEmaDir = g_p1p2LockEmaDir[i];

      if(OrderSelect(tkt, SELECT_BY_TICKET, MODE_TRADES) && OrderCloseTime() == 0)
         continue; // Still open

      // Closed (or gone) — remove from tracking array immediately so it can never fire twice
      for(int k = i; k < g_p1p2Count - 1; k++)
        {
         g_p1p2Tkt[k]        = g_p1p2Tkt[k + 1];
         g_p1p2IsBuy[k]      = g_p1p2IsBuy[k + 1];
         g_p1p2SL[k]         = g_p1p2SL[k + 1];
         g_p1p2Lots[k]       = g_p1p2Lots[k + 1];
         g_p1p2Tier[k]       = g_p1p2Tier[k + 1];
         g_p1p2LockEmaDir[k] = g_p1p2LockEmaDir[k + 1];
        }
      g_p1p2Count--;

      if(!InpEnablePriorSrReEntryPending)
         continue;
      if(!OrderSelect(tkt, SELECT_BY_TICKET, MODE_HISTORY) || OrderCloseTime() <= 0)
         continue;

      double histSL  = OrderStopLoss();
      string histCmt = OrderComment();
      double closePx = OrderClosePrice();
      bool   slMatch = (histSL > 0.0 && MathAbs(histSL - trkSL) <= Point * 10.0);
      bool   hitBySL = (StringFind(histCmt, "[sl]") >= 0 ||
                        (isBuy ? (closePx <= histSL + Point * 25.0) : (closePx >= histSL - Point * 25.0)));
      if(!slMatch || !hitBySL)
         continue;

      // LIVE 8019: Require active signal unchanged (SSL still matches trade dir & EMA did not flip since lock)
      if(InpPriorSrReEntryRequireSameSignal)
        {
         int reqDir = isBuy ? 1 : -1;
         if(curSslDir != reqDir)
           {
            PrintFormat(">>> [P1/P2 RE-ENTRY SKIPPED] #%d %s | Signal changed (CurSSL=%+d != %+d)",
                        tkt, (isBuy ? "BUY" : "SELL"), curSslDir, reqDir);
            continue;
           }
         if(lockEmaDir != 0 && EMADirection != 0 && EMADirection != lockEmaDir)
           {
            PrintFormat(">>> [P1/P2 RE-ENTRY SKIPPED] #%d %s | EMA flipped since lock (%+d -> %+d)",
                        tkt, (isBuy ? "BUY" : "SELL"), lockEmaDir, EMADirection);
            continue;
           }
        }

      if(!EnableTrading || g_dailyEquityTradingBlocked || g_manualTradingPaused ||
         IsDubaiTradingPauseHour() || InpOnlySpikeOrders ||
         !IsConnected() || !IsTradeAllowed() || TradeOperationFailedThisTick ||
         GetTotalEAOrders() >= MaxOpenOrders)
         continue;

      if(InpPriorSrReEntryMaxPendPerSide > 0 &&
         CountActiveP1P2ReEntryPendings(isBuy) >= InpPriorSrReEntryMaxPendPerSide)
         continue;

      RefreshRates();
      double minStop = GetRequiredStopDistance();
      double gapRaw  = MathMax(minStop, MathMax(20.0, InpPriorSrReEntryGapRaw));
      int    pType   = isBuy ? OP_BUYSTOP : OP_SELLSTOP;
      double pendPx  = NormalizeDouble(isBuy ? (Ask + gapRaw) : (Bid - gapRaw), Digits);
      string pendCmt = (isBuy ? "P1P2_RE_BUY_" : "P1P2_RE_SELL_") + IntegerToString(tkt);

      int    mult = (balancelomultipler > 0) ? balancelomultipler : 1;
      double lots = ClampNewOrderMaxLot(NormalizeLots(trkLot > 0.0 ? trkLot : (0.01 * mult)), pendCmt, pType);
      if(lots <= 0.0)
         continue;

      double slDist = GetDynamicStopLossRawPriceGap(pendCmt);
      if(slDist <= 0.0 && StopLossRawPriceGap > 0.0)
         slDist = StopLossRawPriceGap;
      double tpDist = GetDynamicTakeProfitRawPriceGap(pendCmt);
      double slPx   = (slDist > 0.0) ? NormalizeDouble(isBuy ? (pendPx - slDist) : (pendPx + slDist), Digits) : 0.0;
      double tpPx   = (tpDist > 0.0) ? NormalizeDouble(isBuy ? (pendPx + tpDist) : (pendPx - tpDist), Digits) : 0.0;

      string reason = StringFormat("Closed #%d by %s SL @ %s -> %s STOP @ %s (Gap=$%.0f)",
                                   tkt, tier, DoubleToString(closePx, Digits),
                                   (isBuy ? "BUY" : "SELL"), DoubleToString(pendPx, Digits), gapRaw);
      int pTkt = SafeOrderSend(Symbol(), pType, lots, pendPx, Slippage, slPx, tpPx,
                               pendCmt, MagicNumber, (isBuy ? clrLimeGreen : clrTomato),
                               "PriorSrReEntryPending", reason);
      if(pTkt > 0)
         PrintFormat(">>> [P1/P2 RE-ENTRY PENDING] #%d %s %.2fL @ %s | %s",
                     pTkt, (isBuy ? "BUY STOP" : "SELL STOP"), lots, DoubleToString(pendPx, Digits), reason);
     }
  }

void RecordPriorSrLevel(double price, datetime lvlTime, bool isSupport, string tag, bool allowEntryBlock = true)
  {
   if(price <= 0.0 || lvlTime <= 0)
      return;

   datetime nowT = TimeCurrent();
   int lookSec = MathMax(1, InpPriorSrLookbackHours) * 3600;
   if(nowT > lvlTime && (nowT - lvlTime) > lookSec)
      return;

   // Deduplicate same-side levels within $20 raw.
   // Never downgrade or extend an entry-blocking S/R slot with a profit-SL-only V/V-R line.
   for(int i = 0; i < g_srLvlCount; i++)
     {
      if(g_srLvlIsSupport[i] == isSupport && MathAbs(g_srLvlPrice[i] - price) <= 20.0)
        {
         if(g_srLvlAllowBlock[i] && !allowEntryBlock)
            return;

         if(!g_srLvlAllowBlock[i] && allowEntryBlock)
           {
            g_srLvlPrice[i]      = price;
            g_srLvlTime[i]       = lvlTime;
            g_srLvlTag[i]        = tag;
            g_srLvlBroken[i]     = false;
            g_srLvlAllowBlock[i] = true;
            return;
           }

         if(lvlTime >= g_srLvlTime[i])
           {
            bool curIsEq = (g_srLvlTag[i] == "EQH-R" || g_srLvlTag[i] == "EQL-G");
            bool newIsEq = (tag == "EQH-R" || tag == "EQL-G");
            // Never downgrade a major E-HIGH/H-HIGH/E-LOW/L-LOW blocker to a fresh EQH-R/EQL-G tag
            if(!curIsEq && newIsEq)
               return;
            g_srLvlPrice[i]      = price;
            g_srLvlTime[i]       = lvlTime;
            g_srLvlTag[i]        = tag;
            g_srLvlBroken[i]     = false;
            g_srLvlAllowBlock[i] = allowEntryBlock;
           }
         return;
        }
     }

   // Compact expired entries if array is near full
   if(g_srLvlCount >= MAX_PRIOR_SR_LEVELS)
     {
      int keep = 0;
      for(int i = 0; i < g_srLvlCount; i++)
        {
         if(g_srLvlTime[i] > 0 && (nowT <= g_srLvlTime[i] || (nowT - g_srLvlTime[i]) <= lookSec))
           {
            if(keep != i)
              {
               g_srLvlPrice[keep]      = g_srLvlPrice[i];
               g_srLvlTime[keep]       = g_srLvlTime[i];
               g_srLvlIsSupport[keep]  = g_srLvlIsSupport[i];
               g_srLvlTag[keep]        = g_srLvlTag[i];
               g_srLvlBroken[keep]     = g_srLvlBroken[i];
               g_srLvlAllowBlock[keep] = g_srLvlAllowBlock[i];
              }
            keep++;
           }
        }
      g_srLvlCount = keep;
     }

   // If still full, overwrite the oldest entry (prefer evicting profit-only V/V-R before S/R blockers)
   int dst = g_srLvlCount;
   if(dst >= MAX_PRIOR_SR_LEVELS)
     {
      int oldestIdx = -1;
      datetime oldestT = 0;
      if(allowEntryBlock)
        {
         for(int i = 0; i < MAX_PRIOR_SR_LEVELS; i++)
           {
            if(!g_srLvlAllowBlock[i] && (oldestIdx < 0 || g_srLvlTime[i] < oldestT))
              {
               oldestT = g_srLvlTime[i];
               oldestIdx = i;
              }
           }
        }
      if(oldestIdx < 0)
        {
         oldestIdx = 0;
         oldestT = g_srLvlTime[0];
         for(int i = 1; i < MAX_PRIOR_SR_LEVELS; i++)
           {
            if(g_srLvlTime[i] < oldestT)
              {
               oldestT = g_srLvlTime[i];
               oldestIdx = i;
              }
           }
        }
      dst = oldestIdx;
     }
   else
     {
      g_srLvlCount++;
     }

   g_srLvlPrice[dst]      = price;
   g_srLvlTime[dst]       = lvlTime;
   g_srLvlIsSupport[dst]  = isSupport;
   g_srLvlTag[dst]        = tag;
   g_srLvlBroken[dst]     = false;
   g_srLvlAllowBlock[dst] = allowEntryBlock;
  }

// LIVE 9023: Forget all older E-LOW/L-LOW (or E-HIGH/H-HIGH) slots and store only the single 24h extreme.
void ReplacePriorSrExtremeLevel(bool isSupport, double price, datetime lvlTime, string tag)
  {
   if(price <= 0.0 || lvlTime <= 0)
      return;
   string tag1 = isSupport ? "E-LOW" : "E-HIGH";
   string tag2 = isSupport ? "L-LOW" : "H-HIGH";
   int keep = 0;
   for(int i = 0; i < g_srLvlCount; i++)
     {
      bool isOldExtreme = (g_srLvlIsSupport[i] == isSupport &&
                           (g_srLvlTag[i] == tag1 || g_srLvlTag[i] == tag2));
      if(isOldExtreme)
         continue;
      if(keep != i)
        {
         g_srLvlPrice[keep]      = g_srLvlPrice[i];
         g_srLvlTime[keep]       = g_srLvlTime[i];
         g_srLvlIsSupport[keep]  = g_srLvlIsSupport[i];
         g_srLvlTag[keep]        = g_srLvlTag[i];
         g_srLvlBroken[keep]     = g_srLvlBroken[i];
         g_srLvlAllowBlock[keep] = g_srLvlAllowBlock[i];
        }
      keep++;
     }
   g_srLvlCount = keep;
   RecordPriorSrLevel(price, lvlTime, isSupport, tag, true);
  }

bool IsPriorSrWaitGatedOrder(string comment)
  {
   // SPIKE orders are ALWAYS exempt (special spike signal)
   if(IsSpikeOrderCommentForActiveGate(comment))
      return false;
   if(IsAnyRecoveryOrder(0, comment))
      return false;

   return (StringFind(comment, "SSL Long", 0) == 0 ||
           StringFind(comment, "SSL Short", 0) == 0 ||
           StringFind(comment, "SSL Profit ReEntry", 0) == 0 ||
           IsMomOrderComment(comment) ||
           StringFind(comment, "MOM", 0) >= 0);
  }

bool IsPriorSrLevelBroken(int idx, double breakoutRaw, int confirmCloses)
  {
   if(idx < 0 || idx >= g_srLvlCount)
      return true;
   if(g_srLvlBroken[idx])
      return true;

   double   lvl     = g_srLvlPrice[idx];
   datetime lvlTime = g_srLvlTime[idx];
   bool     isSup   = g_srLvlIsSupport[idx];
   if(lvl <= 0.0 || Bars < 3)
      return false;

   // Condition 1: Single strong M1 close >= breakoutRaw beyond level (strictly after level formed)
   if(breakoutRaw > 0.0 && Time[1] > lvlTime)
     {
      if(isSup && Close[1] <= (lvl - breakoutRaw))
        {
         g_srLvlBroken[idx] = true;
         return true;
        }
      if(!isSup && Close[1] >= (lvl + breakoutRaw))
        {
         g_srLvlBroken[idx] = true;
         return true;
        }
     }

   // Condition 2: N consecutive closed M1 candles past the level (strictly after level formed)
   int req = (confirmCloses >= 1) ? confirmCloses : 2;
   if(Bars > (req + 1) && Time[req] > lvlTime)
     {
      bool allPast = true;
      for(int b = 1; b <= req; b++)
        {
         if(isSup && Close[b] >= lvl)
           {
            allPast = false;
            break;
           }
         if(!isSup && Close[b] <= lvl)
           {
            allPast = false;
            break;
           }
        }
      if(allPast)
        {
         g_srLvlBroken[idx] = true;
         return true;
        }
     }

   return false;
  }

// LIVE 8032: Check if live price is relaxing within +/- InpStaircaseHLineRelaxZoneRaw of an unbroken H-line ahead
//   isBuy == true  -> checks resistance (EQH-R / E-HIGH / H-HIGH)
//   isBuy == false -> checks support    (EQL-G / E-LOW  / L-LOW)
bool IsStaircaseRelaxingAtHLine(bool isBuy, string &outTag, double &outLvl)
  {
   outTag = "";
   outLvl = 0.0;
   if(!InpStaircaseUseHLineRelaxZone || g_srLvlCount <= 0)
      return false;

   double zoneRaw     = MathMax(25.0, InpStaircaseHLineRelaxZoneRaw);
   double breakoutRaw = (InpPriorSrBreakoutRaw > 0.0) ? InpPriorSrBreakoutRaw : 250.0;
   int    confirmBars = (InpPriorSrConfirmCloses >= 1) ? InpPriorSrConfirmCloses : 2;
   int    lookSec     = MathMax(1, InpPriorSrLookbackHours) * 3600;
   int    eqMinAgeSec = MathMax(0, InpPriorSrEqMinAgeMinutes) * 60;
   datetime nowT      = TimeCurrent();
   double livePx      = isBuy ? Ask : Bid;
   bool   needSupport = !isBuy;
   double bestDist    = DBL_MAX;

   for(int i = g_srLvlCount - 1; i >= 0; i--)
     {
      if(!g_srLvlAllowBlock[i] || g_srLvlIsSupport[i] != needSupport)
         continue;
      if(g_srLvlPrice[i] <= 0.0 || g_srLvlTime[i] <= 0)
         continue;
      if(nowT > g_srLvlTime[i] && (nowT - g_srLvlTime[i]) > lookSec)
         continue;
      if(eqMinAgeSec > 0 &&
         (g_srLvlTag[i] == "EQH-R" || g_srLvlTag[i] == "EQL-G") &&
         nowT >= g_srLvlTime[i] && (nowT - g_srLvlTime[i]) < eqMinAgeSec)
         continue;
      if(IsPriorSrLevelBroken(i, breakoutRaw, confirmBars))
         continue;

      double d = MathAbs(livePx - g_srLvlPrice[i]);
      if(d <= zoneRaw && d < bestDist)
        {
         bestDist = d;
         outLvl   = g_srLvlPrice[i];
         outTag   = (g_srLvlTag[i] != "") ? g_srLvlTag[i] : (needSupport ? "E-LOW" : "E-HIGH");
        }
     }
   return (outLvl > 0.0);
  }

// LIVE 8032: Find nearest unbroken H-line ahead of live price in staircase flow direction (revisit magnet target)
bool GetStaircaseRevisitTargetHLine(int sFlow, string &outTag, double &outLvl)
  {
   outTag = "";
   outLvl = 0.0;
   if(sFlow == 0 || g_srLvlCount <= 0)
      return false;

   double breakoutRaw = (InpPriorSrBreakoutRaw > 0.0) ? InpPriorSrBreakoutRaw : 250.0;
   int    confirmBars = (InpPriorSrConfirmCloses >= 1) ? InpPriorSrConfirmCloses : 2;
   int    lookSec     = MathMax(1, InpPriorSrLookbackHours) * 3600;
   int    eqMinAgeSec = MathMax(0, InpPriorSrEqMinAgeMinutes) * 60;
   datetime nowT      = TimeCurrent();
   bool   needSupport = (sFlow == -1);
   double livePx      = needSupport ? Bid : Ask;
   double bestDist    = DBL_MAX;

   for(int i = g_srLvlCount - 1; i >= 0; i--)
     {
      if(!g_srLvlAllowBlock[i] || g_srLvlIsSupport[i] != needSupport)
         continue;
      if(g_srLvlPrice[i] <= 0.0 || g_srLvlTime[i] <= 0)
         continue;
      if(nowT > g_srLvlTime[i] && (nowT - g_srLvlTime[i]) > lookSec)
         continue;
      if(eqMinAgeSec > 0 &&
         (g_srLvlTag[i] == "EQH-R" || g_srLvlTag[i] == "EQL-G") &&
         nowT >= g_srLvlTime[i] && (nowT - g_srLvlTime[i]) < eqMinAgeSec)
         continue;
      if(IsPriorSrLevelBroken(i, breakoutRaw, confirmBars))
         continue;
      if(needSupport && g_srLvlPrice[i] >= livePx)
         continue;
      if(!needSupport && g_srLvlPrice[i] <= livePx)
         continue;

      double d = MathAbs(livePx - g_srLvlPrice[i]);
      if(d < bestDist)
        {
         bestDist = d;
         outLvl   = g_srLvlPrice[i];
         outTag   = (g_srLvlTag[i] != "") ? g_srLvlTag[i] : (needSupport ? "E-LOW" : "E-HIGH");
        }
     }
   return (outLvl > 0.0);
  }

// LIVE 9028: Hard +/-$100 range block around E-LOW (blocks ALL SELL) & E-HIGH (blocks ALL BUY).
// Exempts ONLY Spike orders. Never bypassed by staircase, sideways, SSL 30m, or STKOPP_.
bool IsBlockedByELowEHigh100Zone(int orderType, double proposedPrice, string comment)
  {
   if(!InpEnableELowEHigh100Block || InpELowEHighBlockRangeRaw <= 0.0)
      return false;
   if(IsPriorSrSpikeExemptOrder(comment))
      return false;

   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);
   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   if(!isBuy && !isSell)
      return false;

   double rangeRaw = InpELowEHighBlockRangeRaw;
   double livePx   = isBuy ? Ask : Bid;
   double checkPx  = (proposedPrice > 0.0) ? proposedPrice : livePx;
   double lvl      = isSell
                     ? ((g_single24hELowPrice > 0.0) ? g_single24hELowPrice : g_rngRevLowLevel)
                     : ((g_single24hEHighPrice > 0.0) ? g_single24hEHighPrice : g_rngRevHighLevel);
   if(lvl <= 0.0)
      return false;

   double dLive  = MathAbs(livePx - lvl);
   double dCheck = MathAbs(checkPx - lvl);
   if(dLive <= rangeRaw || dCheck <= rangeRaw)
     {
      string sideStr = isBuy ? "BUY" : "SELL";
      string tag     = isSell ? "E-LOW" : "E-HIGH";
      string banner  = StringFormat("%s BLOCKED | %s $%.0f RANGE", sideStr, tag, rangeRaw);
      string reason  = StringFormat("Lvl=%.2f (Dist=$%.0f <= $%.0f) | '%s' (Spike exempt)",
                                    lvl, MathMin(dLive, dCheck), rangeRaw, comment);
      static datetime s_lastEhEl100LogT = 0;
      datetime nowT = TimeCurrent();
      if(s_lastEhEl100LogT == 0 || (nowT - s_lastEhEl100LogT) >= 60 || nowT < s_lastEhEl100LogT)
        {
         s_lastEhEl100LogT = nowT;
         RecordLastOrderCreationBlock(banner, reason, orderType, comment);
         PrintFormat(">>> [E-LOW/E-HIGH $%.0f BLOCK] %s | %s", rangeRaw, banner, reason);
        }
      return true;
     }
   return false;
  }

bool IsBlockedByPriorSrWaitGuard(int orderType, double proposedPrice, string comment)
  {
   if(!InpEnablePriorSrWaitGuard)
      return false;
   if(!IsPriorSrWaitGatedOrder(comment))
      return false;

   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);
   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   if(!isBuy && !isSell)
      return false;

   // LIVE 8028/8029: Double-confirm against staircase flow before blocking (no EMA angle needed)
   if(IsStaircaseConfirmingBypassBlock(orderType, comment, "PRIOR_SR"))
      return false;

   double zoneRaw      = (InpPriorSrZoneRaw > 0.0) ? InpPriorSrZoneRaw : 200.0;
   double breakoutRaw  = (InpPriorSrBreakoutRaw > 0.0) ? InpPriorSrBreakoutRaw : 250.0;
   int    confirmBars  = (InpPriorSrConfirmCloses >= 1) ? InpPriorSrConfirmCloses : 2;
   int    lookSec      = MathMax(1, InpPriorSrLookbackHours) * 3600;
   int    eqMinAgeSec  = MathMax(0, InpPriorSrEqMinAgeMinutes) * 60;
   datetime nowT       = TimeCurrent();
   double livePx       = isBuy ? Ask : Bid;
   double checkPx      = (proposedPrice > 0.0) ? proposedPrice : livePx;
   bool   needSupport  = isSell; // SELL blocked by prior support; BUY blocked by prior resistance

   for(int i = g_srLvlCount - 1; i >= 0; i--)
     {
      if(!g_srLvlAllowBlock[i])
         continue;
      if(g_srLvlIsSupport[i] != needSupport)
         continue;
      if(g_srLvlPrice[i] <= 0.0 || g_srLvlTime[i] <= 0)
         continue;
      if(nowT > g_srLvlTime[i] && (nowT - g_srLvlTime[i]) > lookSec)
         continue;
      if(eqMinAgeSec > 0 &&
         (g_srLvlTag[i] == "EQH-R" || g_srLvlTag[i] == "EQL-G") &&
         nowT >= g_srLvlTime[i] && (nowT - g_srLvlTime[i]) < eqMinAgeSec)
         continue;
      // LIVE 9028/9044: Never block E-LOW / E-HIGH via PriorSrWaitGuard (defensive SL=$500 + 2x gaps handle them)
      if((InpEnableELowEHigh100Block || InpEnableELowEHighDefensiveMode) &&
         (g_srLvlTag[i] == "E-LOW" || g_srLvlTag[i] == "E-HIGH"))
         continue;
      if(IsPriorSrLevelBroken(i, breakoutRaw, confirmBars))
         continue;

      double dLive  = MathAbs(livePx - g_srLvlPrice[i]);
      double dCheck = MathAbs(checkPx - g_srLvlPrice[i]);
      if(dLive <= zoneRaw || dCheck <= zoneRaw)
        {
         string sideStr = isBuy ? "BUY" : "SELL";
         string tag     = (g_srLvlTag[i] != "") ? g_srLvlTag[i] : (needSupport ? "E-LOW" : "E-HIGH");
         double unlockPx = needSupport ? (g_srLvlPrice[i] - breakoutRaw) : (g_srLvlPrice[i] + breakoutRaw);
         string banner   = StringFormat("%s BLOCKED | NEAR PRIOR %s", sideStr, tag);
         string reason   = StringFormat("Lvl=%.2f (Dist=$%.0f <= $%.0f) | Wait %d closes %s %.2f or 1 close %s %.2f | '%s'",
                                        g_srLvlPrice[i], MathMin(dLive, dCheck), zoneRaw,
                                        confirmBars, (needSupport ? "<" : ">"), g_srLvlPrice[i],
                                        (needSupport ? "<" : ">"), unlockPx, comment);
         RecordLastOrderCreationBlock(banner, reason, orderType, comment);
         if(g_srLastLogTime == 0 || (nowT - g_srLastLogTime) >= 60 || nowT < g_srLastLogTime)
           {
            g_srLastLogTime = nowT;
            PrintFormat(">>> [PRIOR SR WAIT] %s | %s", banner, reason);
           }
         return true;
        }
     }

   return false;
  }

//+------------------------------------------------------------------+
//| ManagePriorSrProfitStopLoss (LIVE 7080 / 7081 / 8006):           |
//| Priority 1 (profit > $0.50 * mult): ratchet SL strictly into     |
//| profit at tightest E-HIGH/H-HIGH/E-LOW/L-LOW/EQH-R/EQL-G/V/V-R   |
//| level with live-$50 clearance.                                   |
//| Priority 2 fallback (profit > $0.20 * mult, when P1 didn't lock):|
//| ratchet SL at tightest S/R/V level using broker min stop         |
//| distance (no $50 gap), or OpenPrice breakeven if no S/R fits.    |
//| Never widens SL and never places SL on the loss side.            |
//+------------------------------------------------------------------+
double FindBestPriorSrProfitLevel(bool isBuy, double openPx, double liveGapRaw, double minStopDist, int lookSec, datetime nowT, string &outTag)
  {
   outTag = "";
   double effGap  = MathMax(minStopDist, MathMax(0.0, liveGapRaw));
   double bestLvl = 0.0;

   for(int j = 0; j < g_srLvlCount; j++)
     {
      if(!InpPriorSrProfitSLIncludeVLines && !g_srLvlAllowBlock[j])
         continue;
      double lvl = g_srLvlPrice[j];
      if(lvl <= 0.0 || g_srLvlTime[j] <= 0)
         continue;
      if(nowT > g_srLvlTime[j] && (nowT - g_srLvlTime[j]) > lookSec)
         continue;

      if(isBuy)
        {
         // Strict profit side of Open, safely below live Bid, tightest (highest) level wins
         if(lvl <= (openPx + Point) || lvl > (Bid - effGap))
            continue;
         if(bestLvl <= 0.0 || lvl > bestLvl)
           {
            bestLvl = lvl;
            outTag  = (g_srLvlTag[j] != "") ? g_srLvlTag[j] : (g_srLvlIsSupport[j] ? "E-LOW" : "E-HIGH");
           }
        }
      else
        {
         // Strict profit side of Open, safely above live Ask, tightest (lowest) level wins
         if(lvl >= (openPx - Point) || lvl < (Ask + effGap))
            continue;
         if(bestLvl <= 0.0 || lvl < bestLvl)
           {
            bestLvl = lvl;
            outTag  = (g_srLvlTag[j] != "") ? g_srLvlTag[j] : (g_srLvlIsSupport[j] ? "E-LOW" : "E-HIGH");
           }
        }
     }
   return bestLvl;
  }

bool IsPriorSrSpikeExemptOrder(string cmt)
  {
   return (StringFind(cmt, "SPIKE") >= 0 ||
           StringFind(cmt, "SPK_REV_", 0) == 0 ||
           IsSpikeFallOrHikeOrderComment(cmt));
  }

// LIVE 9007: Exempt STKOPP_* rescue hedges from P1/P2/P1-SIG so they can ride to offset their stuck parent.
bool IsPriorSrStuckOppExemptOrder(string cmt)
  {
   if(!InpPriorSrExemptStuckOppHedge)
      return false;
   return (IsStuckOppOrderComment(cmt) || StringFind(cmt, "STKOPP_") >= 0);
  }

bool IsPriorSrProfitSLBlockedByEmaAngle()
  {
   if(!InpPriorSrProfitSLDisableInAngleBand)
      return false;
   // LIVE 8020: Always keep P1 & P2 active when EMA is WEAK, at any angle
   if(IsEmaWEAKDistanceReduced50PercentFromPeak())
      return false;
   double curEmaAng = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   double absAng = MathAbs(curEmaAng);
   double minA = MathMin(InpPriorSrProfitSLDisableAngleMin, InpPriorSrProfitSLDisableAngleMax);
   double maxA = MathMax(InpPriorSrProfitSLDisableAngleMin, InpPriorSrProfitSLDisableAngleMax);
   return (absAng >= minA && absAng <= maxA);
  }

// LIVE 9026: Exempt STAIR_* orders from ALL PriorSrProfitSL (P1, P2-SR, P2-BE, P1-SIG)
bool IsPriorSrStaircaseExemptOrder(string cmt)
  {
   if(!InpPriorSrExemptStaircaseOrders)
      return false;
   return (StringFind(cmt, "STAIR_", 0) == 0);
  }

// LIVE 9012/9013/9026: Allowed while Sideways Box is active OR while ONLY L1/H1 staircase exists (neither ladder past step 1).
bool IsPriorSrProfitSLAllowedContext()
  {
   if(!InpPriorSrProfitSLOnlyInSideways)
      return true;
   if(g_sdwActive)
      return true;
   if(InpPriorSrProfitSLAllowOnL1H1 &&
      InpEnableOvernightStaircaseGuard &&
      IsOvernightStaircaseWindowGST() &&
      !IsStaircasePausedByActiveSpike() &&
      ((g_stairLowCount == 1 && g_stairHighCount <= 1) ||
       (g_stairHighCount == 1 && g_stairLowCount <= 1)))
      return true;
   return false;
  }

void ManagePriorSrProfitStopLoss(int onlyOrderType = -1, bool nearELowEHighOverride = false, string nearEhlCtx = "")
  {
   if(!InpEnablePriorSrProfitSL)
      return;
   if(!nearELowEHighOverride && IsPriorSrProfitSLBlockedByEmaAngle())
      return;
   // LIVE 9012/9013: P1 / P2-SR / P2-BE active only in Sideways Box or L1/H1 staircase (bypassed near E-LOW/E-HIGH in LIVE 1006)
   if(!nearELowEHighOverride && !IsPriorSrProfitSLAllowedContext())
      return;
   if(!IsConnected() || TradeOperationFailedThisTick)
      return;
   if(GetTotalEAOrders() <= 0)
      return;

   RefreshRates();
   double   mult        = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double   minProfitP1 = MathMax(0.01, InpPriorSrProfitSLMinUSD) * mult;
   double   minProfitP2 = (InpPriorSrProfitSLSecondMinUSD > 0.0) ? (InpPriorSrProfitSLSecondMinUSD * mult) : 0.0;
   double   floorProfit = (minProfitP2 > 0.0) ? MathMin(minProfitP1, minProfitP2) : minProfitP1;
   double   minStopDist = GetRequiredStopDistance();
   double   minLiveGap  = MathMax(minStopDist, MathMax(0.0, InpPriorSrProfitSLMinLiveGapRaw));
   double   slGapMin    = GetEffectiveMinSLModifyGap();
   int      lookSec     = MathMax(1, InpPriorSrLookbackHours) * 3600;
   datetime nowT        = TimeCurrent();

   int total = OrdersTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;
      if(onlyOrderType != -1 && oType != onlyOrderType)
         continue;

      int    tkt = OrderTicket();
      string cmt = OrderComment();
      // LIVE 8015 / 1006: ALWAYS exempt Spike orders (incl. SPK_REV_*, FALL/HIKE/RISE, M7_* in E-LOW/E-HIGH mode)
      if(IsPriorSrSpikeExemptOrder(cmt) || (nearELowEHighOverride && StringFind(cmt, "M7_", 0) == 0))
         continue;
      // LIVE 1065/1080: Exempt LHLL_, PSW_, and held STAIR_* orders (ride until staircase stop/reversal)
      if(IsStaircaseOrderHeldUntilStop(cmt))
         continue;
      if(InpPriorSrExemptLadderOrders &&
         (StringFind(cmt, "LHLL_", 0) == 0 || StringFind(cmt, "PSW_", 0) == 0))
         continue;
      // LIVE 9007 / 1006: Exempt STKOPP_* normally, but include near E-LOW/E-HIGH ("all order types except spike")
      if(!nearELowEHighOverride && IsPriorSrStuckOppExemptOrder(cmt))
         continue;
      // LIVE 9026 / 1006: Exempt STAIR_* normally, but include near E-LOW/E-HIGH ("all order types except spike")
      if(!nearELowEHighOverride && IsPriorSrStaircaseExemptOrder(cmt))
         continue;
      // LIVE 7092/8003: All other non-SPIKE orders (incl. Recovery / AIPAT_*) included in profit-side SL locking

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL <= floorProfit)
         continue;

      double openPx = OrderOpenPrice();
      double curSL  = OrderStopLoss();
      double curTP  = OrderTakeProfit();
      bool   isBuy  = (oType == OP_BUY);

      // LIVE 8040 / 1006: Disable P1/P2 in strong same-dir staircase normally; include near E-LOW/E-HIGH
      if(!nearELowEHighOverride && InpPriorSrStrongStairDisableP1P2 && IsStrongSameDirStaircase(isBuy, InpPriorSrStrongStairMinSteps))
         continue;

      // LIVE 8031 Opt #1 + LIVE 8032 / 1006: Pause tight P1/P2 SL locks in OPEN AIR while staircase steps WITH winner;
      // re-engage immediately if relaxing within +/-$150 raw of an unbroken H-line OR near E-LOW/E-HIGH.
      if(!nearELowEHighOverride && InpPriorSrPauseTightSLInStairFlow)
        {
         int wFlow = GetStaircaseFlowDirection(InpPriorSrStaircaseMinSteps);
         if((isBuy && wFlow == 1) || (!isBuy && wFlow == -1))
           {
            string rlTagW = "";
            double rlLvlW = 0.0;
            if(!InpStaircaseUseHLineRelaxZone || !IsStaircaseRelaxingAtHLine(isBuy, rlTagW, rlLvlW))
               continue;
           }
        }

      double bestLvl     = 0.0;
      string bestTag     = "";
      string tierTag     = "";
      double usedThresh  = minProfitP1;
      bool   isP2BE      = false;

      // Priority 1: profit > $0.50 * mult -> lock S/R/V level with live-$50 clearance
      if(g_srLvlCount > 0 && netPL > minProfitP1)
        {
         bestLvl = FindBestPriorSrProfitLevel(isBuy, openPx, minLiveGap, minStopDist, lookSec, nowT, bestTag);
         if(bestLvl > 0.0)
           {
            tierTag    = "P1";
            usedThresh = minProfitP1;
           }
        }

      // Priority 2 fallback: profit > $0.10 * mult (when P1 did not lock) ->
      // try S/R/V with broker minStopDist, else BE+$20 raw ONLY after $50 favorable move (LIVE 1043 V5)
      if(bestLvl <= 0.0 && minProfitP2 > 0.0 && netPL > minProfitP2)
        {
         if(g_srLvlCount > 0)
            bestLvl = FindBestPriorSrProfitLevel(isBuy, openPx, minStopDist, minStopDist, lookSec, nowT, bestTag);
         if(bestLvl > 0.0)
           {
            tierTag    = "P2-SR";
            usedThresh = minProfitP2;
           }
         else
           {
            // LIVE 1065: Skip tight P2-BE choke during strong same-direction trend so runners aren't stopped at +$0.20
            bool trendWithOrder = (InpPriorSrP2BEDisableTrendAngleDeg > 0.0) &&
                                  ((isBuy  && EMADirection ==  1 && GlobalEmaAngle30 >=  InpPriorSrP2BEDisableTrendAngleDeg) ||
                                   (!isBuy && EMADirection == -1 && GlobalEmaAngle30 <= -InpPriorSrP2BEDisableTrendAngleDeg));
            double favMoveRaw = isBuy ? (Bid - openPx) : (openPx - Ask);
            if(!trendWithOrder && favMoveRaw >= minLiveGap)
              {
               double beOff = MathMax(Point * 2.0, InpPriorSrProfitSLBEOffsetRaw);
               bestLvl    = openPx + (isBuy ? beOff : -beOff);
               bestTag    = StringFormat("BE+$%.0f", beOff);
               tierTag    = "P2-BE";
               usedThresh = minProfitP2;
               isP2BE     = true;
              }
           }
        }

      if(bestLvl <= 0.0)
         continue;

      double targetSL = NormalizeDouble(bestLvl, Digits);
      if(isBuy)
        {
         if(isP2BE && curSL >= (openPx + Point))
            continue;
         if(curSL > 0.0 && targetSL < (curSL + slGapMin))
            continue;
         if(targetSL <= (openPx + Point) || targetSL > (Bid - minStopDist))
            continue;
        }
      else
        {
         if(isP2BE && curSL > 0.0 && curSL <= (openPx - Point))
            continue;
         if(curSL > 0.0 && targetSL > (curSL - slGapMin))
            continue;
         if(targetSL >= (openPx - Point) || targetSL < (Ask + minStopDist))
            continue;
        }

      double trkLots = OrderLots();
      string reason = StringFormat("PriorSrProfitSL[%s]: %s @ %s (PL=+$%.2f > $%.2f)%s",
                                   tierTag, bestTag, DoubleToString(targetSL, Digits), netPL, usedThresh,
                                   (nearELowEHighOverride && nearEhlCtx != "" ? (" | " + nearEhlCtx) : ""));
      if(SafeOrderModify(tkt, openPx, targetSL, curTP, 0, (isBuy ? clrLimeGreen : clrTomato), "PriorSrProfitSL", reason))
        {
         g_srProfLockCnt++;
         TrackPriorSrProfitSLTicket(tkt, isBuy, targetSL, trkLots, tierTag);
         PrintFormat(">>> [PRIOR SR PROFIT SL] #%d %s SL %s -> %s | %s",
                     tkt, (isBuy ? "BUY" : "SELL"),
                     DoubleToString(curSL, Digits), DoubleToString(targetSL, Digits), reason);
        }
     }
  }

// LIVE 1006 / 1007: Run ManagePriorSrProfitStopLoss whenever live price is within +/-buffer of:
//  - E-LOW / E-HIGH (LIVE 1006: InpPriorSrProfitSLNearEHLBufferRaw)
//  - Staircase TOP / BOT and Sideways BOX TOP / BOX BOT (LIVE 1007: InpPriorSrProfitSLNearTopBotBufferRaw; box edge capped at 22% width)
// Applies to ALL order types (BUY+SELL, incl. STAIR_*, STKOPP_*, strong staircase) EXCEPT Spike orders.
void ManagePriorSrProfitStopLossNearELowEHigh()
  {
   if(!InpEnablePriorSrProfitSL)
      return;
   bool checkEhl = (InpPriorSrProfitSLNearELowEHigh && InpPriorSrProfitSLNearEHLBufferRaw > 0.0);
   bool checkTB  = (InpPriorSrProfitSLNearTopBot    && InpPriorSrProfitSLNearTopBotBufferRaw > 0.0);
   bool checkHL  = (InpPriorSrProfitSLNearHLine     && InpPriorSrProfitSLNearHLineBufferRaw > 0.0);
   if(!checkEhl && !checkTB && !checkHL)
      return;
   if(!IsConnected() || TradeOperationFailedThisTick || GetTotalEAOrders() <= 0)
      return;

   RefreshRates();
   double midPx   = (Bid + Ask) * 0.5;
   string hitTag  = "";
   double hitLvl  = 0.0;
   double hitDst  = 1e18;
   double hitBuf  = 0.0;

   if(checkEhl)
     {
      double eLow  = (g_single24hELowPrice  > 0.0) ? g_single24hELowPrice  : g_rngRevLowLevel;
      double eHigh = (g_single24hEHighPrice > 0.0) ? g_single24hEHighPrice : g_rngRevHighLevel;
      double buf   = InpPriorSrProfitSLNearEHLBufferRaw;
      if(eLow > 0.0)
        {
         double d = MathAbs(midPx - eLow);
         if(d <= buf && d < hitDst) { hitTag = "E-LOW";  hitLvl = eLow;  hitDst = d; hitBuf = buf; }
        }
      if(eHigh > 0.0)
        {
         double d = MathAbs(midPx - eHigh);
         if(d <= buf && d < hitDst) { hitTag = "E-HIGH"; hitLvl = eHigh; hitDst = d; hitBuf = buf; }
        }
     }

   if(checkTB)
     {
      double tbBuf = InpPriorSrProfitSLNearTopBotBufferRaw;
      // Staircase TOP (g_stairLowTopPrice, active when g_stairLowCount > 0) & BOT (g_stairHighBotPrice, g_stairHighCount > 0)
      if(g_stairLowTopPrice > 0.0 && g_stairLowCount > 0)
        {
         double d = MathAbs(midPx - g_stairLowTopPrice);
         if(d <= tbBuf && d < hitDst) { hitTag = "TOP"; hitLvl = g_stairLowTopPrice; hitDst = d; hitBuf = tbBuf; }
        }
      if(g_stairHighBotPrice > 0.0 && g_stairHighCount > 0)
        {
         double d = MathAbs(midPx - g_stairHighBotPrice);
         if(d <= tbBuf && d < hitDst) { hitTag = "BOT"; hitLvl = g_stairHighBotPrice; hitDst = d; hitBuf = tbBuf; }
        }
      // Sideways Box BOX TOP / BOX BOT (active when g_sdwActive; clamp band to 22% of box width so narrow boxes don't trigger mid-box)
      if(g_sdwActive)
        {
         double boxBuf = (g_sdwWidth > 0.0) ? MathMin(tbBuf, g_sdwWidth * 0.22) : tbBuf;
         if(g_sdwTop > 0.0)
           {
            double d = MathAbs(midPx - g_sdwTop);
            if(d <= boxBuf && d < hitDst) { hitTag = "BOX TOP"; hitLvl = g_sdwTop; hitDst = d; hitBuf = boxBuf; }
           }
         if(g_sdwBot > 0.0)
           {
            double d = MathAbs(midPx - g_sdwBot);
            if(d <= boxBuf && d < hitDst) { hitTag = "BOX BOT"; hitLvl = g_sdwBot; hitDst = d; hitBuf = boxBuf; }
           }
        }
     }

   if(checkHL)
     {
      double hlBuf = InpPriorSrProfitSLNearHLineBufferRaw;
      bool activeGreen = (g_lastEqLowPrice > 0.0 && g_lastEqLowLineStart > 0 && g_endedEqLowStart != g_lastEqLowLineStart);
      bool activeRed   = (g_lastEqHighPrice > 0.0 && g_lastEqHighLineStart > 0 && g_endedEqHighStart != g_lastEqHighLineStart);
      if(activeGreen)
        {
         double d = MathAbs(midPx - g_lastEqLowPrice);
         if(d <= hlBuf && d < hitDst) { hitTag = "EQL-G"; hitLvl = g_lastEqLowPrice; hitDst = d; hitBuf = hlBuf; }
        }
      if(activeRed)
        {
         double d = MathAbs(midPx - g_lastEqHighPrice);
         if(d <= hlBuf && d < hitDst) { hitTag = "EQH-R"; hitLvl = g_lastEqHighPrice; hitDst = d; hitBuf = hlBuf; }
        }
     }

   if(hitTag == "")
      return;

   // LIVE 1033 / 1045: Tighten only the side approaching the boundary so bounce entries breathe
   // (E-LOW / BOT / BOX BOT / EQL-G -> SELL only; E-HIGH / TOP / BOX TOP / EQH-R -> BUY only)
   int targetSide = (hitTag == "E-LOW" || hitTag == "BOT" || hitTag == "BOX BOT" || hitTag == "EQL-G") ? OP_SELL : OP_BUY;
   string ctx = StringFormat("Near %s %.2f (Dist=$%.0f <= $%.0f)", hitTag, hitLvl, hitDst, hitBuf);
   ManagePriorSrProfitStopLoss(targetSide, true, ctx);
  }

//+------------------------------------------------------------------+
//| ProtectProfitOrdersOnOppositeSignal (LIVE 7093 / 7094 / 7096):   |
//| When ANY BUY/SELL signal, pattern, icon, line, or label fires,   |
//| immediately call ManagePriorSrProfitStopLoss() and tighten ALL   |
//| open winning BUY & SELL orders (> $0.50 * mult) strictly on the  |
//| profit side at Bid-$50 / Ask+$50 (no opposite-only filter; never |
//| widens SL, never places SL on loss side).                        |
//+------------------------------------------------------------------+
void ProtectProfitOrdersOnOppositeSignal(int sigDir, string sigLabel, bool skipGlobalFlag = false)
  {
   RecordSidewaysPatternSignal(sigDir, sigLabel);
   if(!InpEnablePriorSrProfitSL || IsPriorSrProfitSLBlockedByEmaAngle())
      return;
   // LIVE 9012/9013: P1-SIG (and inner ManagePriorSrProfitStopLoss) active only in Sideways Box or L1/H1 staircase
   if(!IsPriorSrProfitSLAllowedContext())
      return;
   if(!skipGlobalFlag && !InpPriorSrProfitSLOnAllSignals)
      return;
   if(!IsConnected() || TradeOperationFailedThisTick || GetTotalEAOrders() <= 0)
      return;

   // LIVE 1004: Filter P1/P2/P2-BE/P1-SIG strictly to opposite-direction orders when enabled (BUY sig -> SELL, SELL sig -> BUY)
   int oppOrdType = -1;
   if(InpPriorSrProfitSLOppositeOnly)
     {
      if(sigDir > 0)      oppOrdType = OP_SELL;
      else if(sigDir < 0) oppOrdType = OP_BUY;
      else                return;
     }

   // Step 1: Lock at tightest E-HIGH/H-HIGH/E-LOW/L-LOW/EQH-R/EQL-G/V/V-R level first
   ManagePriorSrProfitStopLoss(oppOrdType);

   // Step 2: Tighten ALL open winners (both BUY and SELL, > $0.50 * mult) to live-$50 profit SL
   RefreshRates();
   double mult        = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double minProfit   = MathMax(0.01, InpPriorSrProfitSLMinUSD) * mult;
   double minStopDist = GetRequiredStopDistance();
   double minLiveGap  = MathMax(minStopDist, MathMax(0.0, InpPriorSrProfitSLMinLiveGapRaw));
   double slGapMin    = GetEffectiveMinSLModifyGap();

   int total = OrdersTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;
      if(oppOrdType != -1 && oType != oppOrdType)
         continue;
      // LIVE 8015: Exempt Spike orders from signal-flip profit SL tightening too
      if(IsPriorSrSpikeExemptOrder(OrderComment()))
         continue;
      // LIVE 9007: Exempt STKOPP_* rescue hedges from P1-SIG tightening too
      if(IsPriorSrStuckOppExemptOrder(OrderComment()))
         continue;
      // LIVE 9026: Exempt STAIR_* orders from P1-SIG tightening too
      if(IsPriorSrStaircaseExemptOrder(OrderComment()))
         continue;

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL <= minProfit)
         continue;

      int    tkt    = OrderTicket();
      double openPx = OrderOpenPrice();
      double curSL  = OrderStopLoss();
      double curTP  = OrderTakeProfit();
      bool   isBuy  = (oType == OP_BUY);

      // LIVE 8040: ALWAYS disable P1-SIG when same-direction staircase is STRONG (N>=3, unarmed/unblocked), even near unbroken H-line
      if(InpPriorSrStrongStairDisableP1P2 && IsStrongSameDirStaircase(isBuy, InpPriorSrStrongStairMinSteps))
         continue;

      // LIVE 8031 Opt #1 + LIVE 8032: Pause P1-SIG lock in OPEN AIR with staircase; re-engage if relaxing at H-line
      if(InpPriorSrPauseTightSLInStairFlow)
        {
         int sFlowSig = GetStaircaseFlowDirection(InpPriorSrStaircaseMinSteps);
         if((isBuy && sFlowSig == 1) || (!isBuy && sFlowSig == -1))
           {
            string rlTagS = "";
            double rlLvlS = 0.0;
            if(!InpStaircaseUseHLineRelaxZone || !IsStaircaseRelaxingAtHLine(isBuy, rlTagS, rlLvlS))
               continue;
           }
        }
      double targetSL = isBuy
                        ? NormalizeDouble(Bid - minLiveGap, Digits)
                        : NormalizeDouble(Ask + minLiveGap, Digits);

      if(isBuy)
        {
         if(targetSL <= (openPx + Point) || targetSL > (Bid - minStopDist))
            continue;
         if(curSL > 0.0 && targetSL < (curSL + slGapMin))
            continue;
        }
      else
        {
         if(targetSL >= (openPx - Point) || targetSL < (Ask + minStopDist))
            continue;
         if(curSL > 0.0 && targetSL > (curSL - slGapMin))
            continue;
        }

      double trkLots = OrderLots();
      string reason = StringFormat("PriorSrProfitSL_Sig: %s -> lock profit SL $%.0f from live (PL=+$%.2f > $%.2f)",
                                   sigLabel, minLiveGap, netPL, minProfit);
      if(SafeOrderModify(tkt, openPx, targetSL, curTP, 0, (isBuy ? clrLimeGreen : clrTomato), "PriorSrProfitSL_Sig", reason))
        {
         g_srProfLockCnt++;
         TrackPriorSrProfitSLTicket(tkt, isBuy, targetSL, trkLots, "P1-SIG");
         PrintFormat(">>> [PRIOR SR PROFIT SL - SIGNAL] #%d %s SL %s -> %s | %s",
                     tkt, (isBuy ? "BUY" : "SELL"),
                     DoubleToString(curSL, Digits), DoubleToString(targetSL, Digits), reason);
        }
     }
  }

void ProtectProfitOrdersOnOppositeSslFlip(int newSslDir)
  {
   if(!InpPriorSrProfitSLOnOppSsl)
      return;
   ProtectProfitOrdersOnOppositeSignal(newSslDir, (newSslDir == -1 ? "SELL SSL" : "BUY SSL"), true);
  }

#endif
//+------------------------------------------------------------------+
