//+------------------------------------------------------------------+
//| V_Small_SidewaysBox.mqh                                          |
//| Dedicated Sideways Range Box Detector, Visualizer, Edge Trader   |
//| & Special Profit Monitor (Strict 0.01L, Max 1 BUY / 1 SELL)      |
//|                                                                  |
//| Features:                                                        |
//| 1. Detects tight flat-EMA sideways boxes (default $180-$650 raw) |
//|    with >= 2 touches near top AND >= 2 touches near bottom       |
//| 2. Draws shaded box + Top (SELL/Red) + Bottom (BUY/Lime) + Mid   |
//| 3. Enters SDW_SELL near top edge on bearish rejection (max 1)    |
//|    Enters SDW_BUY near bottom edge on bullish rejection (max 1)  |
//|    Strictly unscaled max 0.01 LOT per order                      |
//| 4. Special Monitor adjusts TP dynamically to live opposite edge, |
//|    locks BE+$30 @ 45%, trails $80 @ 60%, and quick-collects      |
//|    profit on stall/reversal >= $1.20                             |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_SIDEWAYS_BOX_MQH__
#define __V_SMALL_SIDEWAYS_BOX_MQH__

#define SDW_OBJ_PREFIX "EA_SDW_"

bool     g_sdwActive            = false;
double   g_sdwTop               = 0.0;
double   g_sdwBot               = 0.0;
double   g_sdwWidth             = 0.0;
datetime g_sdwStartTime         = 0;
datetime g_sdwLastScanBarTime   = 0;
int      g_sdwTopTouches        = 0;
int      g_sdwBotTouches        = 0;
double   g_sdwInsidePct         = 0.0;

datetime g_sdwLastBuyEntryBar   = 0;
datetime g_sdwLastSellEntryBar  = 0;
datetime g_sdwLastBuyCloseTime  = 0;
datetime g_sdwLastSellCloseTime = 0;

// Best favorable excursion price tracked per active SDW ticket
int      g_sdwTrackedBuyTkt     = -1;
double   g_sdwTrackedBuyBestPx  = 0.0;
int      g_sdwTrackedSellTkt    = -1;
double   g_sdwTrackedSellBestPx = 0.0;

// Telemetry
int      g_sdwClosedWins        = 0;
int      g_sdwClosedLosses      = 0;
double   g_sdwClosedNetPL       = 0.0;

void SidewaysDeleteVisuals()
  {
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      if(StringFind(nm, SDW_OBJ_PREFIX, 0) == 0)
         ObjectDelete(0, nm);
     }
  }

void ResetSidewaysBoxState(bool deleteObjs = true)
  {
   g_sdwActive            = false;
   g_sdwTop               = 0.0;
   g_sdwBot               = 0.0;
   g_sdwWidth             = 0.0;
   g_sdwStartTime         = 0;
   g_sdwLastScanBarTime   = 0;
   g_sdwTopTouches        = 0;
   g_sdwBotTouches        = 0;
   g_sdwInsidePct         = 0.0;
   g_sdwLastBuyEntryBar   = 0;
   g_sdwLastSellEntryBar  = 0;
   g_sdwLastBuyCloseTime  = 0;
   g_sdwLastSellCloseTime = 0;
   g_sdwTrackedBuyTkt     = -1;
   g_sdwTrackedBuyBestPx  = 0.0;
   g_sdwTrackedSellTkt    = -1;
   g_sdwTrackedSellBestPx = 0.0;
   if(deleteObjs)
      SidewaysDeleteVisuals();
  }

bool IsSidewaysOrderComment(string cmt)
  {
   return (StringFind(cmt, "SDW_", 0) == 0);
  }

void CountSidewaysOrders(int &buyCnt, int &sellCnt, int &buyTkt, int &sellTkt)
  {
   buyCnt  = 0;
   sellCnt = 0;
   buyTkt  = -1;
   sellTkt = -1;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(!IsSidewaysOrderComment(OrderComment()))
         continue;
      int t = OrderType();
      if(t == OP_BUY || t == OP_BUYSTOP || t == OP_BUYLIMIT)
        {
         buyCnt++;
         if(t == OP_BUY && buyTkt < 0)
            buyTkt = OrderTicket();
        }
         else
            if(t == OP_SELL || t == OP_SELLSTOP || t == OP_SELLLIMIT)
              {
               sellCnt++;
               if(t == OP_SELL && sellTkt < 0)
                  sellTkt = OrderTicket();
              }
        }
  }

bool HasMinimumSidewaysOrderGap(int orderType, double proposedPx, double &outMinDist, int &outNearestTkt, double &outNearestPx)
  {
   double reqGap = MathMax(0.0, InpSidewaysMinOrderGapRaw);
   outMinDist    = 0.0;
   outNearestTkt = -1;
   outNearestPx  = 0.0;
   if(reqGap <= 0.0)
      return true;

   bool wantBuy  = (orderType == OP_BUY || orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT);
   bool hasOther = false;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(!IsSidewaysOrderComment(OrderComment()))
         continue;
      int t = OrderType();
      bool isBuy  = (t == OP_BUY  || t == OP_BUYSTOP  || t == OP_BUYLIMIT);
      bool isSell = (t == OP_SELL || t == OP_SELLSTOP || t == OP_SELLLIMIT);
      if((wantBuy && !isBuy) || (!wantBuy && !isSell))
         continue;
      double d = MathAbs(proposedPx - OrderOpenPrice());
      if(!hasOther || d < outMinDist)
        {
         hasOther      = true;
         outMinDist    = d;
         outNearestTkt = OrderTicket();
         outNearestPx  = OrderOpenPrice();
        }
     }
   return (!hasOther || outMinDist >= reqGap);
  }

void SidewaysDrawHLine(string name, datetime t1, datetime t2, double px, color clr, int style, int width, string tip)
  {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, px, t2, px);
   ObjectMove(0, name, 0, t1, px);
   ObjectMove(0, name, 1, t2, px);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tip);
  }

void SidewaysDrawVLine(string name, datetime t, double y1, double y2, color clr, int style, int width, string tip)
  {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t, y1, t, y2);
   ObjectMove(0, name, 0, t, y1);
   ObjectMove(0, name, 1, t, y2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tip);
  }

void SidewaysDrawText(string name, datetime t, double px, string txt, color clr, bool below)
  {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, px);
   ObjectMove(0, name, 0, t, px);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, below ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void SidewaysDrawVisuals(int buyCnt, int sellCnt)
  {
   if(!InpSidewaysShowVisuals || IsOptimization() || !g_sdwActive)
     {
      SidewaysDeleteVisuals();
      return;
     }
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
     {
      SidewaysDeleteVisuals();
      return;
     }

   datetime t1  = (g_sdwStartTime > 0) ? g_sdwStartTime : Time[MathMin(Bars - 1, MathMax(10, InpSidewaysLookbackBars))];
   datetime t2  = Time[0] + Period() * 60 * 6;
   double   mid = (g_sdwTop + g_sdwBot) * 0.5;
   double   pad = MathMax(Point * 30.0, g_sdwWidth * 0.04);

   // Translucent shaded box zone (distinct deep slate-blue tint)
   string rectName = SDW_OBJ_PREFIX + "ZONE";
   if(ObjectFind(0, rectName) < 0)
      ObjectCreate(0, rectName, OBJ_RECTANGLE, 0, t1, g_sdwTop, t2, g_sdwBot);
   ObjectMove(0, rectName, 0, t1, g_sdwTop);
   ObjectMove(0, rectName, 1, t2, g_sdwBot);
   ObjectSetInteger(0, rectName, OBJPROP_COLOR, C'20,52,72');
   ObjectSetInteger(0, rectName, OBJPROP_BACK, true);
   ObjectSetInteger(0, rectName, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, rectName, OBJPROP_HIDDEN, true);
   ObjectSetString(0, rectName, OBJPROP_TOOLTIP,
                   StringFormat("SIDEWAYS BOX | Top=%.2f Bot=%.2f Width=$%.0f | Touches T=%d B=%d | Inside=%.0f%%",
                                g_sdwTop, g_sdwBot, g_sdwWidth, g_sdwTopTouches, g_sdwBotTouches, g_sdwInsidePct));

   // Dashed box border (width=1 renders crisp dashes in MT4) — Gold TOP / DeepSkyBlue BOT (never Red/Lime EQH-R/EQL-G)
   string boxTip = StringFormat("SIDEWAYS BOX [%.2f - %.2f | W=$%.0f]", g_sdwBot, g_sdwTop, g_sdwWidth);
   SidewaysDrawHLine(SDW_OBJ_PREFIX + "TOP",   t1, t2, g_sdwTop, clrGold,        STYLE_DASH, 1,
                     StringFormat("BOX TOP (SELL Zone) @ %.2f", g_sdwTop));
   SidewaysDrawHLine(SDW_OBJ_PREFIX + "BOT",   t1, t2, g_sdwBot, clrDeepSkyBlue, STYLE_DASH, 1,
                     StringFormat("BOX BOT (BUY Zone) @ %.2f", g_sdwBot));
   SidewaysDrawHLine(SDW_OBJ_PREFIX + "MID",   t1, t2, mid,      clrSilver,      STYLE_DOT,  1,
                     StringFormat("BOX MIDLINE @ %.2f", mid));
   SidewaysDrawVLine(SDW_OBJ_PREFIX + "LEFT",  t1, g_sdwBot, g_sdwTop, clrSteelBlue, STYLE_DOT, 1, boxTip);
   SidewaysDrawVLine(SDW_OBJ_PREFIX + "RIGHT", t2, g_sdwBot, g_sdwTop, clrSteelBlue, STYLE_DOT, 1, boxTip);

   // Anchor labels at the left start of the box so they stay visible instead of clipping off the right edge
   string topLbl = StringFormat("BOX TOP (SELL) %.2f | W:$%.0f | B:%d/%d S:%d/%d | 0.01L",
                                g_sdwTop, g_sdwWidth, buyCnt, InpSidewaysMaxBuyOrders, sellCnt, InpSidewaysMaxSellOrders);
   string botLbl = StringFormat("BOX BOT (BUY) %.2f | T:%d B:%d",
                                g_sdwBot, g_sdwTopTouches, g_sdwBotTouches);
   SidewaysDrawText(SDW_OBJ_PREFIX + "TOP_TXT", t1, g_sdwTop + pad, topLbl, clrGold,        false);
   SidewaysDrawText(SDW_OBJ_PREFIX + "BOT_TXT", t1, g_sdwBot - pad, botLbl, clrDeepSkyBlue, true);
  }

void DetectSidewaysBoxOnNewBar()
  {
   int lb = MathMax(20, InpSidewaysLookbackBars);
   if(Bars < lb + 5)
      return;

   double absAng  = MathAbs((GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30));
   double maxAng  = MathMax(0.5, InpSidewaysMaxEmaAngleDeg);
   double minW    = MathMax(80.0, InpSidewaysMinWidthRaw);
   double maxW    = MathMax(minW + 50.0, InpSidewaysMaxWidthRaw);
   double brkBuf  = MathMax(60.0, InpSidewaysSLBreakoutBufferRaw * 0.70);

   // If already active, invalidate cleanly on real breakout or steep trend angle
   if(g_sdwActive)
     {
      if(Close[1] > g_sdwTop + brkBuf || Close[1] < g_sdwBot - brkBuf)
        {
         LogEAEvent("INFO", "SIDEWAYS_BOX_BROKEN",
                    StringFormat("Box broken [%.2f - %.2f, W=$%.0f] Close[1]=%.2f | Angle=%.2f deg",
                                 g_sdwBot, g_sdwTop, g_sdwWidth, Close[1], absAng));
         g_sdwActive = false;
         SidewaysDeleteVisuals();
         return;
        }
      if(absAng > maxAng * 1.5)
        {
         LogEAEvent("INFO", "SIDEWAYS_BOX_EXIT_TREND",
                    StringFormat("Angle %.2f > %.2f deg -> exiting sideways mode (box was %.2f - %.2f)",
                                 absAng, maxAng * 1.5, g_sdwBot, g_sdwTop));
         g_sdwActive = false;
         SidewaysDeleteVisuals();
         return;
        }
     }

   if(absAng > maxAng)
      return;

   int hiIdx = iHighest(Symbol(), Period(), MODE_HIGH, lb, 1);
   int loIdx = iLowest(Symbol(), Period(), MODE_LOW, lb, 1);
   if(hiIdx < 1 || loIdx < 1)
      return;

   double hi    = High[hiIdx];
   double lo    = Low[loIdx];
   double width = hi - lo;
   if(width < minW || width > maxW)
      return;

   double edgePct  = MathMax(0.10, MathMin(0.40, InpSidewaysEdgeZonePct));
   double edgeBand = MathMax(35.0, width * edgePct);

   // Count distinct separated touches (at least 2 bars apart so 1 spike isn't counted twice)
   int topTouches = 0, botTouches = 0, insideCnt = 0;
   int lastTopBar = -99, lastBotBar = -99;
   for(int i = lb; i >= 1; i--)
     {
      if(Close[i] >= lo && Close[i] <= hi)
         insideCnt++;
      if(High[i] >= hi - edgeBand && (lastTopBar < 0 || lastTopBar - i >= 2))
        {
         topTouches++;
         lastTopBar = i;
        }
      if(Low[i] <= lo + edgeBand && (lastBotBar < 0 || lastBotBar - i >= 2))
        {
         botTouches++;
         lastBotBar = i;
        }
     }

   double insidePct = (lb > 0) ? (100.0 * insideCnt / lb) : 0.0;
   int    minTouch  = MathMax(2, InpSidewaysMinEdgeTouches);
   if(topTouches < minTouch || botTouches < minTouch || insidePct < 65.0)
      return;

   bool wasActive  = g_sdwActive;
   g_sdwActive     = true;
   g_sdwTop        = NormalizeDouble(hi, Digits);
   g_sdwBot        = NormalizeDouble(lo, Digits);
   g_sdwWidth      = width;
   g_sdwStartTime  = Time[lb];
   g_sdwTopTouches = topTouches;
   g_sdwBotTouches = botTouches;
   g_sdwInsidePct  = insidePct;

   if(!wasActive)
      LogEAEvent("INFO", "SIDEWAYS_BOX_DETECTED",
                 StringFormat("Box=%.2f - %.2f (W=$%.0f) | Touches T=%d B=%d | Inside=%.0f%% | Angle=%.2f deg | Max 0.01L (1B/1S)",
                              g_sdwBot, g_sdwTop, g_sdwWidth, topTouches, botTouches, insidePct, absAng));
  }

double CalcSidewaysTargetTP(int orderType, double entryPx)
  {
   double tpDist  = GetDynamicTakeProfitRawPriceGap(orderType == OP_BUY ? "SDW_BUY" : "SDW_SELL");
   double minStop = GetRequiredStopDistance();
   if(tpDist < minStop)
      tpDist = minStop;
   return NormalizeDouble((orderType == OP_BUY) ? (entryPx + tpDist) : (entryPx - tpDist), Digits);
  }

void TryOpenSidewaysEdgeOrders(int buyCnt, int sellCnt)
  {
   if(!g_sdwActive || !EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return;
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return;

   RefreshRates();
   double edgePct  = MathMax(0.10, MathMin(0.40, InpSidewaysEdgeZonePct));
   double edgeBand = MathMax(35.0, g_sdwWidth * edgePct);
   double rejBuf   = MathMax(15.0, g_sdwWidth * 0.10);
   double slBuf    = MathMax(100.0, InpSidewaysSLBreakoutBufferRaw);
   double minStop  = GetRequiredStopDistance();
   double lots     = NormalizeLots((InpSidewaysLotSize > 0.0) ? MathMin(0.01, InpSidewaysLotSize) : 0.01);
   if(lots <= 0.0)
      return;

   datetime nowT   = TimeCurrent();
   int      cdSec  = MathMax(0, InpSidewaysCooldownMin) * 60;

   // SELL on TOP edge (bearish rejection confirmation, strictly max 1 SDW_SELL)
   if(sellCnt < InpSidewaysMaxSellOrders &&
      g_sdwLastSellEntryBar != Time[0] &&
      (g_sdwLastSellCloseTime == 0 || (nowT - g_sdwLastSellCloseTime) >= cdSec))
     {
      bool inTopZone = (Bid >= g_sdwTop - edgeBand && Bid <= g_sdwTop + slBuf * 0.35);
      bool bearRej   = ((Close[1] < Open[1] && High[1] >= g_sdwTop - edgeBand) ||
                        (High[1] >= g_sdwTop - edgeBand && Close[1] <= High[1] - rejBuf));
      if(inTopZone && bearRej)
        {
         double entryPx = Bid;
         double sGapDist = 0.0, sNearPx = 0.0;
         int    sNearTkt = -1;
         if(!HasMinimumSidewaysOrderGap(OP_SELL, entryPx, sGapDist, sNearTkt, sNearPx))
           {
            string gReason = StringFormat("Gap=$%.2f < Req=$%.0f vs SDW_SELL #%d @ %.2f (Proposed=%.2f)",
                                          sGapDist, InpSidewaysMinOrderGapRaw, sNearTkt, sNearPx, entryPx);
            RecordLastOrderCreationBlock("SELL SIDEWAYS BLOCKED | MIN $100 GAP", gReason, OP_SELL, "SDW_SELL");
            PrintFormat(">>> [SIDEWAYS GAP BLOCK] SDW_SELL | %s", gReason);
           }
         else
           {
            double slDist  = MathMax(minStop, GetDynamicStopLossRawPriceGap("SDW_SELL"));
            double slPx    = NormalizeDouble(entryPx + slDist, Digits);
            double tpPx    = CalcSidewaysTargetTP(OP_SELL, entryPx);
            if(tpPx > 0.0 && (entryPx - tpPx) < MathMax(minStop, 80.0))
               tpPx = NormalizeDouble(entryPx - MathMax(minStop, 100.0), Digits);
            string cmt = "SDW_SELL";
            string why = StringFormat("Sideways TOP SELL [%.2f-%.2f W=$%.0f] TP=%.2f SL=%.2f", g_sdwBot, g_sdwTop, g_sdwWidth, tpPx, slPx);
            int tkt = SafeOrderSend(Symbol(), OP_SELL, lots, entryPx, Slippage, slPx, tpPx, cmt, MagicNumber, clrTomato,
                                    "SidewaysBoxEngine", why);
            if(tkt > 0)
              {
               g_sdwLastSellEntryBar  = Time[0];
               g_sdwTrackedSellTkt    = tkt;
               g_sdwTrackedSellBestPx = entryPx;
               LogEAEvent("INFO", "SIDEWAYS_SELL_OPENED", StringFormat("#%d %s %.2fL | %s", tkt, cmt, lots, why));
              }
           }
        }
     }

   // BUY on BOTTOM edge (bullish rejection confirmation)
   if(buyCnt < InpSidewaysMaxBuyOrders &&
      g_sdwLastBuyEntryBar != Time[0] &&
      (g_sdwLastBuyCloseTime == 0 || (nowT - g_sdwLastBuyCloseTime) >= cdSec))
     {
      bool inBotZone = (Ask <= g_sdwBot + edgeBand && Ask >= g_sdwBot - slBuf * 0.35);
      bool bullRej   = ((Close[1] > Open[1] && Low[1] <= g_sdwBot + edgeBand) ||
                        (Low[1] <= g_sdwBot + edgeBand && Close[1] >= Low[1] + rejBuf));
      if(inBotZone && bullRej)
        {
         double entryPx = Ask;
         double bGapDist = 0.0, bNearPx = 0.0;
         int    bNearTkt = -1;
         if(!HasMinimumSidewaysOrderGap(OP_BUY, entryPx, bGapDist, bNearTkt, bNearPx))
           {
            string gReason = StringFormat("Gap=$%.2f < Req=$%.0f vs SDW_BUY #%d @ %.2f (Proposed=%.2f)",
                                          bGapDist, InpSidewaysMinOrderGapRaw, bNearTkt, bNearPx, entryPx);
            RecordLastOrderCreationBlock("BUY SIDEWAYS BLOCKED | MIN $100 GAP", gReason, OP_BUY, "SDW_BUY");
            PrintFormat(">>> [SIDEWAYS GAP BLOCK] SDW_BUY | %s", gReason);
           }
         else
           {
            double slDist  = MathMax(minStop, GetDynamicStopLossRawPriceGap("SDW_BUY"));
            double slPx    = NormalizeDouble(entryPx - slDist, Digits);
            double tpPx    = CalcSidewaysTargetTP(OP_BUY, entryPx);
            if(tpPx > 0.0 && (tpPx - entryPx) < MathMax(minStop, 80.0))
               tpPx = NormalizeDouble(entryPx + MathMax(minStop, 100.0), Digits);
            string cmt = "SDW_BUY";
            string why = StringFormat("Sideways BOT BUY [%.2f-%.2f W=$%.0f] TP=%.2f SL=%.2f", g_sdwBot, g_sdwTop, g_sdwWidth, tpPx, slPx);
            int tkt = SafeOrderSend(Symbol(), OP_BUY, lots, entryPx, Slippage, slPx, tpPx, cmt, MagicNumber, clrLime,
                                    "SidewaysBoxEngine", why);
            if(tkt > 0)
              {
               g_sdwLastBuyEntryBar  = Time[0];
               g_sdwTrackedBuyTkt    = tkt;
               g_sdwTrackedBuyBestPx = entryPx;
               LogEAEvent("INFO", "SIDEWAYS_BUY_OPENED", StringFormat("#%d %s %.2fL | %s", tkt, cmt, lots, why));
              }
           }
        }
     }
  }

void RecordSidewaysClosedOrderIfNeeded(int prevTkt, bool isBuy)
  {
   if(prevTkt <= 0)
      return;
   if(OrderSelect(prevTkt, SELECT_BY_TICKET, MODE_HISTORY) && OrderCloseTime() > 0)
     {
      double pl = OrderProfit() + OrderSwap() + OrderCommission();
      g_sdwClosedNetPL += pl;
      if(pl >= 0.0) g_sdwClosedWins++;
      else g_sdwClosedLosses++;
      if(isBuy) g_sdwLastBuyCloseTime = OrderCloseTime();
      else      g_sdwLastSellCloseTime = OrderCloseTime();
      LogEAEvent("INFO", "SIDEWAYS_ORDER_CLOSED",
                 StringFormat("#%d %s Net=$%.2f | Total W:%d L:%d Net:$%.2f",
                              prevTkt, (isBuy ? "SDW_BUY" : "SDW_SELL"), pl,
                              g_sdwClosedWins, g_sdwClosedLosses, g_sdwClosedNetPL));
     }
  }

void ManageSidewaysBoxOrders()
  {
   int buyCnt = 0, sellCnt = 0, buyTkt = -1, sellTkt = -1;
   CountSidewaysOrders(buyCnt, sellCnt, buyTkt, sellTkt);

   // Detect closes so cooldown starts accurately
   if(g_sdwTrackedBuyTkt > 0 && g_sdwTrackedBuyTkt != buyTkt)
     {
      RecordSidewaysClosedOrderIfNeeded(g_sdwTrackedBuyTkt, true);
      g_sdwTrackedBuyTkt    = -1;
      g_sdwTrackedBuyBestPx = 0.0;
     }
   if(g_sdwTrackedSellTkt > 0 && g_sdwTrackedSellTkt != sellTkt)
     {
      RecordSidewaysClosedOrderIfNeeded(g_sdwTrackedSellTkt, false);
      g_sdwTrackedSellTkt    = -1;
      g_sdwTrackedSellBestPx = 0.0;
     }

   if(buyCnt == 0 && sellCnt == 0)
      return;

   RefreshRates();
   double minStop = MathMax(Point * 10.0, GetRequiredStopDistance());
   double eps     = Point * 5.0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(!IsSidewaysOrderComment(OrderComment()))
         continue;

      int    tType   = OrderType();
      if(tType != OP_BUY && tType != OP_SELL)
         continue;

      bool   isBuy   = (tType == OP_BUY);
      int    tkt     = OrderTicket();
      double openPx  = OrderOpenPrice();
      double curSL   = OrderStopLoss();
      double curTP   = OrderTakeProfit();
      double livePx  = isBuy ? Bid : Ask;
      double favMove = isBuy ? (livePx - openPx) : (openPx - livePx);
      double netPL   = OrderProfit() + OrderSwap() + OrderCommission();
      double refW    = (g_sdwActive && g_sdwWidth >= InpSidewaysMinWidthRaw) ? g_sdwWidth : 300.0;

      // Track best favorable price for stall/reversal collect
      double bestPx = openPx;
      if(isBuy)
        {
         if(g_sdwTrackedBuyTkt != tkt || g_sdwTrackedBuyBestPx <= 0.0)
           {
            g_sdwTrackedBuyTkt    = tkt;
            g_sdwTrackedBuyBestPx = MathMax(openPx, livePx);
           }
         else if(livePx > g_sdwTrackedBuyBestPx)
            g_sdwTrackedBuyBestPx = livePx;
         bestPx = g_sdwTrackedBuyBestPx;
        }
      else
        {
         if(g_sdwTrackedSellTkt != tkt || g_sdwTrackedSellBestPx <= 0.0)
           {
            g_sdwTrackedSellTkt    = tkt;
            g_sdwTrackedSellBestPx = MathMin(openPx, livePx);
           }
         else if(livePx < g_sdwTrackedSellBestPx)
            g_sdwTrackedSellBestPx = livePx;
         bestPx = g_sdwTrackedSellBestPx;
        }

      double bestFav  = isBuy ? (bestPx - openPx) : (openPx - bestPx);
      double pullback = isBuy ? (bestPx - livePx) : (livePx - bestPx);

      // 1) Special Sideways Profit Collect: bank >= $1.20 on reversal/edge stall
      bool nearOppEdge = g_sdwActive && (isBuy ? (livePx >= g_sdwTop - refW * 0.22 && Close[1] < Open[1])
                                               : (livePx <= g_sdwBot + refW * 0.22 && Close[1] > Open[1]));
      bool pulledFromBest = (bestFav >= MathMax(110.0, refW * 0.48) && pullback >= 60.0);
      if(netPL >= InpSidewaysQuickCollectMinUSD && (nearOppEdge || pulledFromBest))
        {
         string cReason = StringFormat("SidewaysProfitCollect: PL=+$%.2f (Fav=$%.0f Best=$%.0f Pull=$%.0f%s)",
                                       netPL, favMove, bestFav, pullback, (nearOppEdge ? " NearOppEdge" : " Reversal"));
         RecordOrderCloseReasonWithCaller(tkt, "SidewaysProfitCollect", cReason);
         if(CloseMarketOrderDirect(tkt))
           {
            LogEAEvent("INFO", "SIDEWAYS_PROFIT_COLLECTED",
                       StringFormat("#%d %s | %s", tkt, OrderComment(), cReason));
            continue;
           }
        }

      // 2) Keep default TakeProfitRawPriceGap (like SSL orders) — do not override TP to box edge
      double newTP = curTP;

      // 3) Stage 1 BE Lock (@ 45% of box width) & Stage 2 Trailing SL (@ 60% of box width)
      double newSL     = curSL;
      string modCaller = "";
      string modReason = "";

      if(favMove >= refW * InpSidewaysTrailStartPct)
        {
         double tGap = MathMax(minStop, InpSidewaysTrailGapRaw);
         double candSL = isBuy ? NormalizeDouble(Bid - tGap, Digits) : NormalizeDouble(Ask + tGap, Digits);
         bool better = isBuy ? ((candSL > openPx) && (curSL <= 0.0 || candSL > curSL + eps) && (Bid - candSL) >= minStop)
                             : ((candSL < openPx) && (curSL <= 0.0 || candSL < curSL - eps) && (candSL - Ask) >= minStop);
         if(better)
           {
            newSL     = candSL;
            modCaller = "SidewaysTrailSL";
            modReason = StringFormat("Sideways trail SL $%.0f behind live price (Fav=$%.0f PL=+$%.2f)", tGap, favMove, netPL);
           }
        }
      else if(favMove >= refW * InpSidewaysLockBETriggerPct)
        {
         double beOff  = MathMax(15.0, InpSidewaysBELockOffsetRaw);
         double candSL = isBuy ? NormalizeDouble(openPx + beOff, Digits) : NormalizeDouble(openPx - beOff, Digits);
         bool better = isBuy ? ((curSL <= 0.0 || candSL > curSL + eps) && (Bid - candSL) >= minStop)
                             : ((curSL <= 0.0 || candSL < curSL - eps) && (candSL - Ask) >= minStop);
         if(better)
           {
            newSL     = candSL;
            modCaller = "SidewaysBELock";
            modReason = StringFormat("Sideways BE lock +$%.0f raw (Fav=$%.0f PL=+$%.2f)", beOff, favMove, netPL);
           }
        }

      bool tpChanged = (newTP > 0.0 && MathAbs(newTP - curTP) >= eps);
      bool slChanged = (newSL > 0.0 && (curSL <= 0.0 || MathAbs(newSL - curSL) >= eps));
      if(tpChanged || slChanged)
        {
         if(modCaller == "")
           {
            modCaller = "SidewaysTPAdjust";
            modReason = StringFormat("Adjust TP %.2f -> %.2f to fit sideways box [%.2f-%.2f]", curTP, newTP, g_sdwBot, g_sdwTop);
           }
         SafeOrderModify(tkt, openPx, newSL, newTP, 0, (isBuy ? clrLime : clrTomato), modCaller, modReason);
        }
     }
  }

void UpdateSidewaysBoxEngine()
  {
   if(!InpEnableSidewaysBoxEngine)
     {
      if(g_sdwActive)
         ResetSidewaysBoxState(true);
      return;
     }

   // Special profit monitor runs every tick when an SDW_ order is open
   ManageSidewaysBoxOrders();

   // Box detection, drawing, and edge entry checks run once per new bar
   if(Time[0] == g_sdwLastScanBarTime)
      return;
   g_sdwLastScanBarTime = Time[0];

   DetectSidewaysBoxOnNewBar();

   int buyCnt = 0, sellCnt = 0, buyTkt = -1, sellTkt = -1;
   CountSidewaysOrders(buyCnt, sellCnt, buyTkt, sellTkt);
   SidewaysDrawVisuals(buyCnt, sellCnt);
   TryOpenSidewaysEdgeOrders(buyCnt, sellCnt);
  }

#endif
