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

double   g_srLvlPrice[MAX_PRIOR_SR_LEVELS];
datetime g_srLvlTime[MAX_PRIOR_SR_LEVELS];
bool     g_srLvlIsSupport[MAX_PRIOR_SR_LEVELS];
string   g_srLvlTag[MAX_PRIOR_SR_LEVELS];
bool     g_srLvlBroken[MAX_PRIOR_SR_LEVELS];
bool     g_srLvlAllowBlock[MAX_PRIOR_SR_LEVELS];
int      g_srLvlCount    = 0;
datetime g_srLastLogTime = 0;
int      g_srProfLockCnt = 0;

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

void ManagePriorSrProfitStopLoss()
  {
   if(!InpEnablePriorSrProfitSL)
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

      int    tkt = OrderTicket();
      string cmt = OrderComment();
      // LIVE 7092/8003: All non-SPIKE orders (incl. Recovery / STKOPP_* / AIPAT_*) included in profit-side SL locking

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL <= floorProfit)
         continue;

      double openPx = OrderOpenPrice();
      double curSL  = OrderStopLoss();
      double curTP  = OrderTakeProfit();
      bool   isBuy  = (oType == OP_BUY);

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

      // Priority 2 fallback: profit > $0.20 * mult (when P1 did not lock) ->
      // try S/R/V with broker minStopDist (no $50 gap), else OpenPrice breakeven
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
            bestLvl    = openPx + (isBuy ? Point * 2.0 : -Point * 2.0);
            bestTag    = "BREAKEVEN";
            tierTag    = "P2-BE";
            usedThresh = minProfitP2;
            isP2BE     = true;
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

      string reason = StringFormat("PriorSrProfitSL[%s]: %s @ %s (PL=+$%.2f > $%.2f)",
                                   tierTag, bestTag, DoubleToString(targetSL, Digits), netPL, usedThresh);
      if(SafeOrderModify(tkt, openPx, targetSL, curTP, 0, (isBuy ? clrLimeGreen : clrTomato), "PriorSrProfitSL", reason))
        {
         g_srProfLockCnt++;
         PrintFormat(">>> [PRIOR SR PROFIT SL] #%d %s SL %s -> %s | %s",
                     tkt, (isBuy ? "BUY" : "SELL"),
                     DoubleToString(curSL, Digits), DoubleToString(targetSL, Digits), reason);
        }
     }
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
   if(!InpEnablePriorSrProfitSL)
      return;
   if(!skipGlobalFlag && !InpPriorSrProfitSLOnAllSignals)
      return;
   if(!IsConnected() || TradeOperationFailedThisTick || GetTotalEAOrders() <= 0)
      return;

   // Step 1: Lock at tightest E-HIGH/H-HIGH/E-LOW/L-LOW/EQH-R/EQL-G/V/V-R level first
   ManagePriorSrProfitStopLoss();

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

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL <= minProfit)
         continue;

      int    tkt    = OrderTicket();
      double openPx = OrderOpenPrice();
      double curSL  = OrderStopLoss();
      double curTP  = OrderTakeProfit();
      bool   isBuy  = (oType == OP_BUY);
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

      string reason = StringFormat("PriorSrProfitSL_Sig: %s -> lock profit SL $%.0f from live (PL=+$%.2f > $%.2f)",
                                   sigLabel, minLiveGap, netPL, minProfit);
      if(SafeOrderModify(tkt, openPx, targetSL, curTP, 0, (isBuy ? clrLimeGreen : clrTomato), "PriorSrProfitSL_Sig", reason))
        {
         g_srProfLockCnt++;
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
