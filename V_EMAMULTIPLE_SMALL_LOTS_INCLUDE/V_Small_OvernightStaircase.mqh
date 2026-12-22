//+------------------------------------------------------------------+
//| V_Small_OvernightStaircase.mqh                                   |
//| Overnight (22:00-14:00 GST) Dynamic Staircase Reversal Guard     |
//|  - LOW 1..N from TOP HIGH going down:                            |
//|      Reclaim LOW(N-1) = Arm | Reclaim LOW(N-2) = Block SELL      |
//|      + Tighten open profitable SELL winners ($100 raw buf)       |
//|      Break below LOW(N) = Unlock SELL immediately                |
//|  - HIGH 1..N from BOTTOM LOW going up (exact mirror):            |
//|      Drop below HIGH(N-1) = Arm | HIGH(N-2) = Block BUY          |
//|      + Tighten open profitable BUY winners ($100 raw buf)        |
//|      Break above HIGH(N) = Unlock BUY immediately                |
//|  - Step gap: $100 raw | N>=2: max 0.01L & 2x min same-order gap |
//|  - Step 5 (Block & SL Lock on N-2): controlled by input (OFF)   |
//|  - Exempts SPIKE_*, SPK_REV_*, M7_*, and SSL 30MIN/60MIN (block) |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_OVERNIGHT_STAIRCASE_MQH__
#define __V_SMALL_OVERNIGHT_STAIRCASE_MQH__

#define STAIR_MAX_LEVELS 20
#define STAIR_OBJ_PREFIX "EA_STAIR_"

// LOW ladder (protects against late SELLs after bottom reversal)
double   g_stairLowTopPrice      = 0.0;
datetime g_stairLowTopTime       = 0;
double   g_stairLowPrices[STAIR_MAX_LEVELS];
datetime g_stairLowTimes[STAIR_MAX_LEVELS];
int      g_stairLowCount         = 0;
bool     g_stairLowArmed         = false;
bool     g_stairLowSellBlocked   = false;
datetime g_stairLowLastPivotTime = 0;

// HIGH ladder (protects against late BUYs after top reversal)
double   g_stairHighBotPrice      = 0.0;
datetime g_stairHighBotTime       = 0;
double   g_stairHighPrices[STAIR_MAX_LEVELS];
datetime g_stairHighTimes[STAIR_MAX_LEVELS];
int      g_stairHighCount         = 0;
bool     g_stairHighArmed         = false;
bool     g_stairHighBuyBlocked    = false;
datetime g_stairHighLastPivotTime = 0;

datetime g_stairLastBarTime       = 0;
bool     g_stairWasInWindow       = false;
int      g_stairBuyBlockHits      = 0;
int      g_stairSellBlockHits     = 0;
string   g_stairLowReason         = "";
string   g_stairHighReason        = "";

bool IsOvernightStaircaseWindowGST()
{
   datetime dubaiNow = TimeCurrent() + (ServerToDubaiOffsetHours * 3600);
   int h = TimeHour(dubaiNow);
   int s = ((InpStaircaseStartHourGST % 24) + 24) % 24;
   int e = ((InpStaircaseEndHourGST   % 24) + 24) % 24;
   if(s == e)
      return true;
   if(s > e)
      return (h >= s || h < e);
   return (h >= s && h < e);
}

void StaircaseDeleteVisuals()
{
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
   {
      string name = ObjectName(i);
      if(StringFind(name, STAIR_OBJ_PREFIX, 0) == 0)
         ObjectDelete(0, name);
   }
}

void ResetOvernightStaircaseState(bool deleteObjs = true)
{
   g_stairLowTopPrice       = 0.0;
   g_stairLowTopTime        = 0;
   g_stairLowCount          = 0;
   g_stairLowArmed          = false;
   g_stairLowSellBlocked    = false;
   g_stairLowLastPivotTime  = 0;
   ArrayInitialize(g_stairLowPrices, 0.0);
   ArrayInitialize(g_stairLowTimes, 0);

   g_stairHighBotPrice      = 0.0;
   g_stairHighBotTime       = 0;
   g_stairHighCount         = 0;
   g_stairHighArmed         = false;
   g_stairHighBuyBlocked    = false;
   g_stairHighLastPivotTime = 0;
   ArrayInitialize(g_stairHighPrices, 0.0);
   ArrayInitialize(g_stairHighTimes, 0);

   g_stairLastBarTime       = 0;
   g_stairWasInWindow       = false;
   g_stairBuyBlockHits      = 0;
   g_stairSellBlockHits     = 0;
   g_stairLowReason         = "";
   g_stairHighReason        = "";

   if(deleteObjs)
      StaircaseDeleteVisuals();
}

void StaircaseResetLowLadder(double topPrice, datetime topTime)
{
   g_stairLowTopPrice      = topPrice;
   g_stairLowTopTime       = topTime;
   g_stairLowCount         = 0;
   g_stairLowArmed         = false;
   g_stairLowSellBlocked   = false;
   g_stairLowLastPivotTime = 0;
   ArrayInitialize(g_stairLowPrices, 0.0);
   ArrayInitialize(g_stairLowTimes, 0);
}

void StaircaseResetHighLadder(double botPrice, datetime botTime)
{
   g_stairHighBotPrice      = botPrice;
   g_stairHighBotTime       = botTime;
   g_stairHighCount         = 0;
   g_stairHighArmed         = false;
   g_stairHighBuyBlocked    = false;
   g_stairHighLastPivotTime = 0;
   ArrayInitialize(g_stairHighPrices, 0.0);
   ArrayInitialize(g_stairHighTimes, 0);
}

void StaircaseAppendLow(double price, datetime t)
{
   if(g_stairLowCount >= STAIR_MAX_LEVELS)
   {
      for(int i = 0; i < STAIR_MAX_LEVELS - 1; i++)
      {
         g_stairLowPrices[i] = g_stairLowPrices[i + 1];
         g_stairLowTimes[i]  = g_stairLowTimes[i + 1];
      }
      g_stairLowCount = STAIR_MAX_LEVELS - 1;
   }
   g_stairLowPrices[g_stairLowCount] = price;
   g_stairLowTimes[g_stairLowCount]  = t;
   g_stairLowCount++;
   g_stairLowLastPivotTime = t;
}

void StaircaseAppendHigh(double price, datetime t)
{
   if(g_stairHighCount >= STAIR_MAX_LEVELS)
   {
      for(int i = 0; i < STAIR_MAX_LEVELS - 1; i++)
      {
         g_stairHighPrices[i] = g_stairHighPrices[i + 1];
         g_stairHighTimes[i]  = g_stairHighTimes[i + 1];
      }
      g_stairHighCount = STAIR_MAX_LEVELS - 1;
   }
   g_stairHighPrices[g_stairHighCount] = price;
   g_stairHighTimes[g_stairHighCount]  = t;
   g_stairHighCount++;
   g_stairHighLastPivotTime = t;
}

int StaircaseTightenOppositeWinners(int targetType, double gapRaw, string tag)
{
   if(gapRaw <= 0.0)
      return 0;

   RefreshRates();
   double minStopDist = GetRequiredStopDistance();
   if(minStopDist < Point * 10.0)
      minStopDist = Point * 10.0;
   double effGap = MathMax(gapRaw, minStopDist);
   double improveEps = Point * 5.0;
   int modifiedCount = 0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderType() != targetType)
         continue;

      string oCmt = OrderComment();
      if(IsSslIntervalPendingComment(oCmt) || IsSpikeFallOrHikeOrderComment(oCmt) ||
         StringFind(oCmt, "SPIKE", 0) >= 0 || StringFind(oCmt, "SPK_REV_", 0) == 0 ||
         StringFind(oCmt, "M7_", 0) == 0)
         continue;

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL <= 0.0)
         continue;

      int    ticket = OrderTicket();
      double openPx = OrderOpenPrice();
      double curSL  = OrderStopLoss();
      double curTP  = OrderTakeProfit();
      double newSL  = 0.0;

      if(targetType == OP_BUY)
      {
         newSL = NormalizeDouble(Bid - effGap, Digits);
         if((Bid - newSL) < minStopDist)
            continue;
         if(curSL > 0.0 && newSL <= curSL + improveEps)
            continue;
      }
      else
      {
         newSL = NormalizeDouble(Ask + effGap, Digits);
         if((newSL - Ask) < minStopDist)
            continue;
         if(curSL > 0.0 && newSL >= curSL - improveEps)
            continue;
      }

      string reason = StringFormat("%s staircase reversal: lock winner SL $%.0f from live price (PL=$%.2f)",
                                   tag, effGap, netPL);
      if(SafeOrderModify(ticket, openPx, newSL, curTP, 0, (targetType == OP_BUY ? clrMagenta : clrAqua),
                         "StaircaseProfitSL", reason))
      {
         modifiedCount++;
         PrintFormat(">>> [STAIRCASE SL LOCK] %s | #%d %s SL -> %s (PL=+$%.2f)",
                     tag, ticket, (targetType == OP_BUY ? "BUY" : "SELL"), DoubleToString(newSL, Digits), netPL);
      }
   }
   return modifiedCount;
}

void StaircaseDrawLabel(string name, datetime t, double px, string txt, color clr, bool below)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, px);
   ObjectMove(0, name, 0, t, px);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, below ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void StaircaseDrawShelfLine(string name, datetime t1, datetime t2, double px, color clr, string tooltip)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, px, t2, px);
   ObjectMove(0, name, 0, t1, px);
   ObjectMove(0, name, 1, t2, px);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tooltip);
}

void StaircaseDrawVisuals()
{
   StaircaseDeleteVisuals();
   if(!InpStaircaseShowVisuals || IsOptimization())
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   double pad = MathMax(Point * 60.0, iATR(Symbol(), Period(), 14, 1) * 0.35);
   datetime nowT = Time[0];

   // Draw LOW 1..N labels + N-2/N-1/N shelves
   if(g_stairLowTopPrice > 0.0 && g_stairLowCount > 0)
   {
      int startShow = MathMax(0, g_stairLowCount - 10);
      for(int i = startShow; i < g_stairLowCount; i++)
      {
         color lc = clrAqua;
         if(i == g_stairLowCount - 1) lc = clrDeepSkyBlue;
         else if(i == g_stairLowCount - 2) lc = clrGold;
         else if(i == g_stairLowCount - 3) lc = (g_stairLowSellBlocked ? clrRed : clrLime);
         StaircaseDrawLabel(StringFormat("%sL_%d", STAIR_OBJ_PREFIX, i + 1),
                            g_stairLowTimes[i], g_stairLowPrices[i] - pad,
                            StringFormat("L%d", i + 1), lc, true);
      }
      if(g_stairLowCount >= InpStaircaseMinLevels)
      {
         int n = g_stairLowCount;
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "LN",  g_stairLowTimes[n - 1], nowT, g_stairLowPrices[n - 1], clrDeepSkyBlue, StringFormat("LOW %d (Unlock SELL below)", n));
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "LN1", g_stairLowTimes[n - 2], nowT, g_stairLowPrices[n - 2], clrGold,        StringFormat("LOW %d (Arm SELL warning)", n - 1));
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "LN2", g_stairLowTimes[n - 3], nowT, g_stairLowPrices[n - 3], (g_stairLowSellBlocked ? clrRed : clrLime), StringFormat("LOW %d (Block SELL above)", n - 2));
      }
   }

   // Draw HIGH 1..N labels + N-2/N-1/N shelves
   if(g_stairHighBotPrice > 0.0 && g_stairHighCount > 0)
   {
      int startShowH = MathMax(0, g_stairHighCount - 10);
      for(int j = startShowH; j < g_stairHighCount; j++)
      {
         color hc = clrMagenta;
         if(j == g_stairHighCount - 1) hc = clrViolet;
         else if(j == g_stairHighCount - 2) hc = clrGold;
         else if(j == g_stairHighCount - 3) hc = (g_stairHighBuyBlocked ? clrRed : clrOrange);
         StaircaseDrawLabel(StringFormat("%sH_%d", STAIR_OBJ_PREFIX, j + 1),
                            g_stairHighTimes[j], g_stairHighPrices[j] + pad,
                            StringFormat("H%d", j + 1), hc, false);
      }
      if(g_stairHighCount >= InpStaircaseMinLevels)
      {
         int m = g_stairHighCount;
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "HN",  g_stairHighTimes[m - 1], nowT, g_stairHighPrices[m - 1], clrViolet, StringFormat("HIGH %d (Unlock BUY above)", m));
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "HN1", g_stairHighTimes[m - 2], nowT, g_stairHighPrices[m - 2], clrGold,   StringFormat("HIGH %d (Arm BUY warning)", m - 1));
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "HN2", g_stairHighTimes[m - 3], nowT, g_stairHighPrices[m - 3], (g_stairHighBuyBlocked ? clrRed : clrOrange), StringFormat("HIGH %d (Block BUY below)", m - 2));
      }
   }
}

void UpdateOvernightStaircaseGuard()
{
   if(!InpEnableOvernightStaircaseGuard)
   {
      if(g_stairWasInWindow || g_stairLowSellBlocked || g_stairHighBuyBlocked)
         ResetOvernightStaircaseState(true);
      return;
   }

   bool inWindow = IsOvernightStaircaseWindowGST();
   if(!inWindow)
   {
      if(g_stairWasInWindow)
      {
         LogEAEvent("INFO", "STAIRCASE_WINDOW_END",
                    StringFormat("Overnight staircase cleared at %02d:00 GST (SELL_BLK=%s BUY_BLK=%s)",
                                 InpStaircaseEndHourGST,
                                 (g_stairLowSellBlocked ? "YES" : "NO"),
                                 (g_stairHighBuyBlocked ? "YES" : "NO")));
         ResetOvernightStaircaseState(true);
      }
      return;
   }

   int swingS = MathMax(1, InpStaircaseSwingStrength);
   int minBars = MathMax(25, swingS * 2 + 5);
   if(Bars < minBars)
      return;

   if(!g_stairWasInWindow)
   {
      int hiIdx = iHighest(Symbol(), Period(), MODE_HIGH, 20, 1);
      int loIdx = iLowest(Symbol(), Period(), MODE_LOW, 20, 1);
      if(hiIdx >= 1)
         StaircaseResetLowLadder(High[hiIdx], Time[hiIdx]);
      if(loIdx >= 1)
         StaircaseResetHighLadder(Low[loIdx], Time[loIdx]);
      g_stairWasInWindow = true;
      LogEAEvent("INFO", "STAIRCASE_WINDOW_START",
                 StringFormat("Overnight staircase started (%02d:00-%02d:00 GST | StepGap=$%.0f | MinN=%d | MaxLot=%.2f@N>=%d | GapMult=%.1fx@N>=%d | BlockSL=%s) | Top=%.2f Bot=%.2f",
                              InpStaircaseStartHourGST, InpStaircaseEndHourGST,
                              InpStaircaseMinStepGapRaw, InpStaircaseMinLevels,
                              InpStaircaseMaxLotFromN2, InpStaircaseLotCapMinLevels,
                              InpStaircaseGapMultFromN2, InpStaircaseLotCapMinLevels,
                              (InpStaircaseEnableN2BlockAndSLLock ? "ON" : "OFF"),
                              g_stairLowTopPrice, g_stairHighBotPrice));
   }

   if(Time[0] == g_stairLastBarTime)
      return;
   g_stairLastBarTime = Time[0];

   double minGap = MathMax(20.0, InpStaircaseMinStepGapRaw);
   int    minN   = MathMax(3, InpStaircaseMinLevels);
   int    pivIdx = 1 + swingS;
   bool   visualDirty = false;

   // ---------- 1. LOW 1..N LADDER (Blocks SELL on reclaim of N-1 & N-2) ----------
   if(g_stairLowTopPrice <= 0.0 || Close[1] > g_stairLowTopPrice)
   {
      if(g_stairLowSellBlocked)
         LogEAEvent("INFO", "STAIRCASE_SELL_UNLOCKED",
                    StringFormat("Full flip above TOP HIGH %.2f (Close[1]=%.2f) -> LOW ladder reset",
                                 g_stairLowTopPrice, Close[1]));
      StaircaseResetLowLadder(High[1], Time[1]);
      g_stairLowReason = "Unblocked - broke past top";
      visualDirty = true;
   }
   else
   {
      if(g_stairLowCount == 0 && High[1] > g_stairLowTopPrice)
      {
         g_stairLowTopPrice = High[1];
         g_stairLowTopTime  = Time[1];
      }

      // Detect newly confirmed swing low at pivIdx
      if(Time[pivIdx] > g_stairLowLastPivotTime && pivIdx + swingS < Bars)
      {
         double pLow = Low[pivIdx];
         bool isSwingLow = true;
         for(int k = 1; k <= swingS; k++)
         {
            if(!(pLow < Low[pivIdx + k] && pLow <= Low[pivIdx - k]))
            {
               isSwingLow = false;
               break;
            }
         }
         if(isSwingLow)
         {
            double refTop = (g_stairLowCount == 0) ? g_stairLowTopPrice : g_stairLowPrices[g_stairLowCount - 1];
            if(pLow <= refTop - minGap)
            {
               StaircaseAppendLow(pLow, Time[pivIdx]);
               visualDirty = true;
            }
         }
      }

      // Auto-unlock immediately if Close[1] breaks back below LOW N (fakeout / trend resumes)
      if(g_stairLowCount >= 1 && Close[1] < g_stairLowPrices[g_stairLowCount - 1])
      {
         if(g_stairLowSellBlocked || g_stairLowArmed)
         {
            LogEAEvent("INFO", "STAIRCASE_SELL_UNLOCKED",
                       StringFormat("Dead-cat break below LOW %d (%.2f | Close[1]=%.2f) -> SELL unlocked",
                                    g_stairLowCount, g_stairLowPrices[g_stairLowCount - 1], Close[1]));
            g_stairLowArmed       = false;
            g_stairLowSellBlocked = false;
            g_stairLowReason      = "Unblocked - drop continued";
            visualDirty = true;
         }
      }

      if(!InpStaircaseEnableN2BlockAndSLLock && g_stairLowSellBlocked)
         g_stairLowSellBlocked = false;

      // Arm on LOW(N-1) and Block SELL / Lock winner SL on LOW(N-2) (if enabled)
      if(g_stairLowCount >= minN && !g_stairLowSellBlocked)
      {
         double lvlN1 = g_stairLowPrices[g_stairLowCount - 2];
         double lvlN2 = g_stairLowPrices[g_stairLowCount - 3];
         if(InpStaircaseEnableN2BlockAndSLLock && Close[1] > lvlN2)
         {
            g_stairLowArmed       = true;
            g_stairLowSellBlocked = true;
            g_stairLowReason      = "Bounced past 2nd step";
            visualDirty           = true;
            string tag = StringFormat("LOW%d->LOW%d", g_stairLowCount, g_stairLowCount - 2);
            int mods = StaircaseTightenOppositeWinners(OP_SELL, InpStaircaseLockProfitSLGapRaw, tag);
            LogEAEvent("WARN", "STAIRCASE_SELL_BLOCKED",
                       StringFormat("%s reclaimed | L%d=%.2f L%d=%.2f L%d=%.2f Close[1]=%.2f | SELL blocked & %d winner SL locked",
                                    tag, g_stairLowCount, g_stairLowPrices[g_stairLowCount - 1],
                                    g_stairLowCount - 1, lvlN1, g_stairLowCount - 2, lvlN2, Close[1], mods));
         }
         else if(!g_stairLowArmed && Close[1] > lvlN1)
         {
            g_stairLowArmed  = true;
            g_stairLowReason = "Bounced past 1st step";
            LogEAEvent("INFO", "STAIRCASE_SELL_ARMED",
                       StringFormat("LOW %d (%.2f) reclaimed | Close[1]=%.2f | Watching LOW %d (%.2f)",
                                    g_stairLowCount - 1, lvlN1, Close[1], g_stairLowCount - 2, lvlN2));
         }
      }
   }

   // ---------- 2. HIGH 1..N LADDER (Mirror: Blocks BUY on drop below N-1 & N-2) ----------
   if(g_stairHighBotPrice <= 0.0 || Close[1] < g_stairHighBotPrice)
   {
      if(g_stairHighBuyBlocked)
         LogEAEvent("INFO", "STAIRCASE_BUY_UNLOCKED",
                    StringFormat("Full flip below BOTTOM LOW %.2f (Close[1]=%.2f) -> HIGH ladder reset",
                                 g_stairHighBotPrice, Close[1]));
      StaircaseResetHighLadder(Low[1], Time[1]);
      g_stairHighReason = "Unblocked - broke past bottom";
      visualDirty = true;
   }
   else
   {
      if(g_stairHighCount == 0 && Low[1] < g_stairHighBotPrice)
      {
         g_stairHighBotPrice = Low[1];
         g_stairHighBotTime  = Time[1];
      }

      if(Time[pivIdx] > g_stairHighLastPivotTime && pivIdx + swingS < Bars)
      {
         double pHigh = High[pivIdx];
         bool isSwingHigh = true;
         for(int k = 1; k <= swingS; k++)
         {
            if(!(pHigh > High[pivIdx + k] && pHigh >= High[pivIdx - k]))
            {
               isSwingHigh = false;
               break;
            }
         }
         if(isSwingHigh)
         {
            double refBot = (g_stairHighCount == 0) ? g_stairHighBotPrice : g_stairHighPrices[g_stairHighCount - 1];
            if(pHigh >= refBot + minGap)
            {
               StaircaseAppendHigh(pHigh, Time[pivIdx]);
               visualDirty = true;
            }
         }
      }

      if(g_stairHighCount >= 1 && Close[1] > g_stairHighPrices[g_stairHighCount - 1])
      {
         if(g_stairHighBuyBlocked || g_stairHighArmed)
         {
            LogEAEvent("INFO", "STAIRCASE_BUY_UNLOCKED",
                       StringFormat("Breakout above HIGH %d (%.2f | Close[1]=%.2f) -> BUY unlocked",
                                    g_stairHighCount, g_stairHighPrices[g_stairHighCount - 1], Close[1]));
            g_stairHighArmed      = false;
            g_stairHighBuyBlocked = false;
            g_stairHighReason     = "Unblocked - rally continued";
            visualDirty = true;
         }
      }

      if(!InpStaircaseEnableN2BlockAndSLLock && g_stairHighBuyBlocked)
         g_stairHighBuyBlocked = false;

      if(g_stairHighCount >= minN && !g_stairHighBuyBlocked)
      {
         double hLvlN1 = g_stairHighPrices[g_stairHighCount - 2];
         double hLvlN2 = g_stairHighPrices[g_stairHighCount - 3];
         if(InpStaircaseEnableN2BlockAndSLLock && Close[1] < hLvlN2)
         {
            g_stairHighArmed      = true;
            g_stairHighBuyBlocked = true;
            g_stairHighReason     = "Dropped past 2nd step";
            visualDirty           = true;
            string hTag = StringFormat("HIGH%d->HIGH%d", g_stairHighCount, g_stairHighCount - 2);
            int hMods = StaircaseTightenOppositeWinners(OP_BUY, InpStaircaseLockProfitSLGapRaw, hTag);
            LogEAEvent("WARN", "STAIRCASE_BUY_BLOCKED",
                       StringFormat("%s dropped | H%d=%.2f H%d=%.2f H%d=%.2f Close[1]=%.2f | BUY blocked & %d winner SL locked",
                                    hTag, g_stairHighCount, g_stairHighPrices[g_stairHighCount - 1],
                                    g_stairHighCount - 1, hLvlN1, g_stairHighCount - 2, hLvlN2, Close[1], hMods));
         }
         else if(!g_stairHighArmed && Close[1] < hLvlN1)
         {
            g_stairHighArmed  = true;
            g_stairHighReason = "Dropped past 1st step";
            LogEAEvent("INFO", "STAIRCASE_BUY_ARMED",
                       StringFormat("HIGH %d (%.2f) dropped | Close[1]=%.2f | Watching HIGH %d (%.2f)",
                                    g_stairHighCount - 1, hLvlN1, Close[1], g_stairHighCount - 2, hLvlN2));
         }
      }
   }

   if(visualDirty)
      StaircaseDrawVisuals();
}

double GetOvernightStaircaseMaxLot(int orderType, string orderComment = "")
{
   if(!InpEnableOvernightStaircaseGuard || !IsOvernightStaircaseWindowGST())
      return 0.0;
   if(InpStaircaseMaxLotFromN2 <= 0.0 || orderType < 0)
      return 0.0;

   int  minLotN = MathMax(1, InpStaircaseLotCapMinLevels);
   bool isSell  = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   bool isBuy   = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);

   if(isSell && g_stairLowCount >= minLotN)
      return InpStaircaseMaxLotFromN2;
   if(isBuy && g_stairHighCount >= minLotN)
      return InpStaircaseMaxLotFromN2;

   return 0.0;
}

double GetOvernightStaircaseGapMultiplier(int orderType)
{
   if(!InpEnableOvernightStaircaseGuard || !IsOvernightStaircaseWindowGST())
      return 1.0;
   if(InpStaircaseGapMultFromN2 <= 1.0 || orderType < 0)
      return 1.0;

   int  minGapN = MathMax(1, InpStaircaseLotCapMinLevels);
   bool isSell  = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   bool isBuy   = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);

   // Counter-trend spacing protection:
   // - Market moving UP   (HIGH ladder N >= 2) -> 2x gap for SELL orders only
   // - Market moving DOWN (LOW ladder  N >= 2) -> 2x gap for BUY orders only
   if(isSell && g_stairHighCount >= minGapN)
      return InpStaircaseGapMultFromN2;
   if(isBuy && g_stairLowCount >= minGapN)
      return InpStaircaseGapMultFromN2;

   return 1.0;
}

bool IsBlockedByOvernightStaircase(int orderType, string comment)
{
   if(!InpEnableOvernightStaircaseGuard || !InpStaircaseEnableN2BlockAndSLLock || !IsOvernightStaircaseWindowGST())
      return false;

   // Exempt SPIKE_*, SPK_REV_*, M7_*, and SSL 30MIN/60MIN interval pendings
   if(IsSslIntervalPendingComment(comment) || IsSpikeFallOrHikeOrderComment(comment) ||
      StringFind(comment, "SPIKE", 0) >= 0 || StringFind(comment, "SPK_REV_", 0) == 0 ||
      StringFind(comment, "M7_", 0) == 0)
      return false;

   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);

   if(isSell && g_stairLowSellBlocked && g_stairLowCount >= 3)
   {
      g_stairSellBlockHits++;
      string reason = StringFormat("Overnight staircase (%02d:00-%02d:00 GST): reclaimed L%d (%.2f) & L%d (%.2f) above L%d (%.2f)",
                                   InpStaircaseStartHourGST, InpStaircaseEndHourGST,
                                   g_stairLowCount - 1, g_stairLowPrices[g_stairLowCount - 2],
                                   g_stairLowCount - 2, g_stairLowPrices[g_stairLowCount - 3],
                                   g_stairLowCount, g_stairLowPrices[g_stairLowCount - 1]);
      RecordLastOrderCreationBlock("SELL BLOCKED | STAIRCASE L(N-2) RECLAIM", reason, orderType, comment);
      return true;
   }
   if(isBuy && g_stairHighBuyBlocked && g_stairHighCount >= 3)
   {
      g_stairBuyBlockHits++;
      string reason = StringFormat("Overnight staircase (%02d:00-%02d:00 GST): dropped below H%d (%.2f) & H%d (%.2f) under H%d (%.2f)",
                                   InpStaircaseStartHourGST, InpStaircaseEndHourGST,
                                   g_stairHighCount - 1, g_stairHighPrices[g_stairHighCount - 2],
                                   g_stairHighCount - 2, g_stairHighPrices[g_stairHighCount - 3],
                                   g_stairHighCount, g_stairHighPrices[g_stairHighCount - 1]);
      RecordLastOrderCreationBlock("BUY BLOCKED | STAIRCASE H(N-2) RECLAIM", reason, orderType, comment);
      return true;
   }
   return false;
}

#endif
