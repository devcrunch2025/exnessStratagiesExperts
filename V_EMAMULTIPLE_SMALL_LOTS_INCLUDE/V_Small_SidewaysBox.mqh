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
bool     g_sdwPendingsClearedThisBox = false;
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

// Recent pattern/reversal signal memory for SDW_ confirmation (LIVE 8010)
datetime g_sdwLastBullPatTime   = 0;
string   g_sdwLastBullPatName   = "";
datetime g_sdwLastBearPatTime   = 0;
string   g_sdwLastBearPatName   = "";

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
   g_sdwPendingsClearedThisBox = false;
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
   g_sdwLastBullPatTime   = 0;
   g_sdwLastBullPatName   = "";
   g_sdwLastBearPatTime   = 0;
   g_sdwLastBearPatName   = "";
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

bool IsSidewaysTrackedPatternComment(string cmt)
  {
   return (StringFind(cmt, "PAT_", 0) == 0 ||
           StringFind(cmt, "RSB_", 0) == 0 ||
           StringFind(cmt, "SFP_", 0) == 0 ||
           StringFind(cmt, "TRAP_", 0) == 0 ||
           StringFind(cmt, "V_BUY_", 0) == 0 ||
           StringFind(cmt, "V_SELL_", 0) == 0 ||
           StringFind(cmt, "RNGREV_", 0) == 0 ||
           StringFind(cmt, "T3_TREND_EXHAUSTION_", 0) == 0 ||
           StringFind(cmt, "T3_REVERSAL_", 0) == 0 ||
           StringFind(cmt, "AIPAT_", 0) == 0);
  }

void RecordSidewaysPatternSignal(int sigDir, string sigLabel)
  {
   if(sigDir != 1 && sigDir != -1)
      return;
   bool isPat = (StringFind(sigLabel, "PAT ", 0) == 0 ||
                 StringFind(sigLabel, "RSB ", 0) == 0 ||
                 StringFind(sigLabel, "SFP ", 0) == 0 ||
                 StringFind(sigLabel, "TRAP ", 0) == 0 ||
                 sigLabel == "V BUY" || sigLabel == "V-R SELL" ||
                 StringFind(sigLabel, "EXHAUSTION ", 0) == 0 ||
                 StringFind(sigLabel, "E-LOW", 0) == 0 ||
                 StringFind(sigLabel, "L-LOW", 0) == 0 ||
                 StringFind(sigLabel, "E-HIGH", 0) == 0 ||
                 StringFind(sigLabel, "H-HIGH", 0) == 0 ||
                 StringFind(sigLabel, "EQH-R", 0) == 0 ||
                 StringFind(sigLabel, "EQL-G", 0) == 0 ||
                 StringFind(sigLabel, "SPIKE_REV", 0) == 0 ||
                 StringFind(sigLabel, "AIPAT_", 0) == 0);
   if(!isPat)
      return;
   datetime nowT = TimeCurrent();
   if(sigDir == 1)
     {
      g_sdwLastBullPatTime = nowT;
      g_sdwLastBullPatName = sigLabel;
     }
   else
     {
      g_sdwLastBearPatTime = nowT;
      g_sdwLastBearPatName = sigLabel;
     }
  }

bool CheckSidewaysPatternConfirmation(bool wantBuy, string &outConfirmSrc, string &outBlockReason)
  {
   outConfirmSrc  = "";
   outBlockReason = "";
   if(!InpSidewaysRequirePatternConfirm)
     {
      outConfirmSrc = "DISABLED";
      return true;
     }

   bool   hasMatchOpen = false;
   string matchSrc     = "";
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int t = OrderType();
      if(t != OP_BUY && t != OP_SELL)
         continue;
      string cmt = OrderComment();
      if(!IsSidewaysTrackedPatternComment(cmt))
         continue;
      bool ordIsBuy = (t == OP_BUY);
      if(ordIsBuy != wantBuy)
        {
         outBlockReason = StringFormat("Opposite pattern order open: #%d %s (%s)",
                                       OrderTicket(), cmt, (ordIsBuy ? "BUY" : "SELL"));
         return false;
        }
      if(!hasMatchOpen)
        {
         hasMatchOpen = true;
         matchSrc     = StringFormat("#%d %s", OrderTicket(), cmt);
        }
     }

   if(hasMatchOpen)
     {
      outConfirmSrc = matchSrc;
      return true;
     }

   datetime nowT   = TimeCurrent();
   int      maxSec = MathMax(1, InpSidewaysPatternConfirmMaxMin) * 60;
   if(wantBuy && g_sdwLastBullPatTime > 0 && nowT >= g_sdwLastBullPatTime && (nowT - g_sdwLastBullPatTime) <= maxSec)
     {
      outConfirmSrc = StringFormat("%s (%dm ago)", g_sdwLastBullPatName, (int)((nowT - g_sdwLastBullPatTime) / 60));
      return true;
     }
   if(!wantBuy && g_sdwLastBearPatTime > 0 && nowT >= g_sdwLastBearPatTime && (nowT - g_sdwLastBearPatTime) <= maxSec)
     {
      outConfirmSrc = StringFormat("%s (%dm ago)", g_sdwLastBearPatName, (int)((nowT - g_sdwLastBearPatTime) / 60));
      return true;
     }

   outBlockReason = StringFormat("No matching %s pattern order or signal within %dm",
                                 (wantBuy ? "BULL" : "BEAR"), InpSidewaysPatternConfirmMaxMin);
   return false;
  }

//+------------------------------------------------------------------+
//| IsBlockedBySidewaysOppEdge (LIVE 8008):                          |
//| While Sideways Box is active, block non-SPIKE BUY orders inside  |
//| the top edge zone (highest) and SELL orders inside the bottom    |
//| edge zone (lowest). Uses InpSidewaysEdgeZonePct (25% of width).  |
//+------------------------------------------------------------------+
bool IsBlockedBySidewaysOppEdge(int orderType, double proposedPx, string comment)
  {
   if(!InpEnableSidewaysBoxEngine || !InpSidewaysBlockOppOrdersAtEdge || !g_sdwActive || g_sdwWidth <= 0.0)
      return false;

   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);
   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   if(!isBuy && !isSell)
      return false;

   double edgePct  = MathMax(0.10, MathMin(0.40, InpSidewaysEdgeZonePct));
   double edgeBand = MathMax(35.0, g_sdwWidth * edgePct);
   double px       = (proposedPx > 0.0) ? proposedPx : (isBuy ? Ask : Bid);
   static datetime lastLogTime = 0;
   datetime nowT = TimeCurrent();

   if(isBuy && px >= (g_sdwTop - edgeBand))
     {
      string banner = "BUY BLOCKED | SIDEWAYS HIGHEST";
      string reason = StringFormat("'%s' @ %.2f in TOP zone >= %.2f (Box %.2f-%.2f, W=$%.0f, Edge=$%.0f)",
                                   comment, px, (g_sdwTop - edgeBand), g_sdwBot, g_sdwTop, g_sdwWidth, edgeBand);
      RecordLastOrderCreationBlock(banner, reason, orderType, comment);
      if(lastLogTime == 0 || (nowT - lastLogTime) >= 30 || nowT < lastLogTime)
        {
         lastLogTime = nowT;
         PrintFormat(">>> [SIDEWAYS EDGE BLOCK] %s | %s", banner, reason);
        }
      return true;
     }

   if(isSell && px <= (g_sdwBot + edgeBand))
     {
      string banner = "SELL BLOCKED | SIDEWAYS LOWEST";
      string reason = StringFormat("'%s' @ %.2f in BOT zone <= %.2f (Box %.2f-%.2f, W=$%.0f, Edge=$%.0f)",
                                   comment, px, (g_sdwBot + edgeBand), g_sdwBot, g_sdwTop, g_sdwWidth, edgeBand);
      RecordLastOrderCreationBlock(banner, reason, orderType, comment);
      if(lastLogTime == 0 || (nowT - lastLogTime) >= 30 || nowT < lastLogTime)
        {
         lastLogTime = nowT;
         PrintFormat(">>> [SIDEWAYS EDGE BLOCK] %s | %s", banner, reason);
        }
      return true;
     }

   return false;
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
         g_sdwPendingsClearedThisBox = false;
         SidewaysDeleteVisuals();
         return;
        }
      if(absAng > maxAng * 1.5)
        {
         LogEAEvent("INFO", "SIDEWAYS_BOX_EXIT_TREND",
                    StringFormat("Angle %.2f > %.2f deg -> exiting sideways mode (box was %.2f - %.2f)",
                                 absAng, maxAng * 1.5, g_sdwBot, g_sdwTop));
         g_sdwActive = false;
         g_sdwPendingsClearedThisBox = false;
         SidewaysDeleteVisuals();
         return;
        }
      // LIVE 8007: Freeze active box Top/Bot until breakout or trend exit (never chase downward/upward)
      return;
     }

   if(absAng > maxAng)
      return;

   // LIVE 1023: Do not start a new Sideways Box until the active 2-line staircase channel breaks its yellow outer line
   if(InpSidewaysWaitStairBreak && IsStaircaseDualChannelActive())
     {
      static datetime s_lastSdwWaitStairLog = 0;
      if(s_lastSdwWaitStairLog == 0 || (TimeCurrent() - s_lastSdwWaitStairLog) >= 300 || TimeCurrent() < s_lastSdwWaitStairLog)
        {
         s_lastSdwWaitStairLog = TimeCurrent();
         LogEAEvent("INFO", "SIDEWAYS_WAIT_STAIR_BREAK",
                    StringFormat("Waiting for stair break (L=%d Brk>%.0f | H=%d Brk<%.0f | Close[1]=%.2f)",
                                 g_stairLowCount, g_stairLowBreakLvl, g_stairHighCount, g_stairHighBreakLvl, Close[1]));
        }
      return;
     }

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

   // LIVE 8007: Reject one-way diagonal drops/rallies — require left & right halves to overlap >= 45% of box width
   int halfLb = MathMax(5, lb / 2);
   double leftHi = High[lb], leftLo = Low[lb], rightHi = High[halfLb], rightLo = Low[halfLb];
   for(int h = lb; h > halfLb; h--)
     {
      if(High[h] > leftHi) leftHi = High[h];
      if(Low[h]  < leftLo) leftLo = Low[h];
     }
   for(int r = halfLb; r >= 1; r--)
     {
      if(High[r] > rightHi) rightHi = High[r];
      if(Low[r]  < rightLo) rightLo = Low[r];
     }
   double overlap = MathMin(leftHi, rightHi) - MathMax(leftLo, rightLo);
   if(overlap < width * 0.45)
      return;

   // LIVE 1027: Require confirmed stair break (within window) OR horizontal W-shape (no unbroken stair)
   bool stairBreakOk = (g_stairLastBreakTime > 0 && Time[1] >= g_stairLastBreakTime &&
                        (Time[1] - g_stairLastBreakTime) <= MathMax(1, InpSidewaysAfterBreakMaxMin) * 60);
   bool horizWOk     = false;
   if(InpSidewaysRequireBreakOrW && !stairBreakOk)
     {
      // Scan for two separated bottom lows (b1 > b2, >= 5 bars apart) inside bottom edge band,
      // matching horizontally within edgeBand, with a middle bounce >= 45% of box width and right leg >= 30%.
      for(int b1 = lb - 1; b1 >= 7 && !horizWOk; b1--)
        {
         if(Low[b1] > lo + edgeBand) continue;
         if(!(Low[b1] <= Low[b1 + 1] && Low[b1] <= Low[b1 - 1])) continue;
         for(int b2 = b1 - 5; b2 >= 2 && !horizWOk; b2--)
           {
            if(Low[b2] > lo + edgeBand) continue;
            if(MathAbs(Low[b1] - Low[b2]) > edgeBand) continue;
            if(!(Low[b2] <= Low[b2 + 1] && Low[b2] <= Low[b2 - 1])) continue;
            double midHi = Low[b1];
            for(int m = b1 - 1; m > b2; m--)
               if(High[m] > midHi) midHi = High[m];
            if(midHi < lo + width * 0.45) continue;
            double wRightHi = Low[b2];
            for(int rt = b2 - 1; rt >= 1; rt--)
               if(High[rt] > wRightHi) wRightHi = High[rt];
            if(wRightHi >= lo + width * 0.30)
               horizWOk = true;
           }
        }
      if(!horizWOk)
        {
         static datetime s_lastSdwWaitWLog = 0;
         if(s_lastSdwWaitWLog == 0 || (TimeCurrent() - s_lastSdwWaitWLog) >= 300 || TimeCurrent() < s_lastSdwWaitWLog)
           {
            s_lastSdwWaitWLog = TimeCurrent();
            int agoMin = (g_stairLastBreakTime > 0 && Time[1] >= g_stairLastBreakTime)
                         ? (int)((Time[1] - g_stairLastBreakTime) / 60) : -1;
            LogEAEvent("INFO", "SIDEWAYS_WAIT_BRK_OR_W",
                       StringFormat("Waiting for stair break or horizontal W-shape [%.2f - %.2f] | LastBrk=%dm ago (max %dm) | L=%d H=%d",
                                    lo, hi, agoMin, InpSidewaysAfterBreakMaxMin, g_stairLowCount, g_stairHighCount));
           }
         return;
        }
     }
   string boxTrig = InpSidewaysRequireBreakOrW
                    ? (stairBreakOk && horizWOk ? "STAIR_BREAK+HORIZ_W" : (stairBreakOk ? "STAIR_BREAK" : "HORIZ_W"))
                    : "ANY";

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
     {
      g_sdwPendingsClearedThisBox = false;
      LogEAEvent("INFO", "SIDEWAYS_BOX_DETECTED",
                 StringFormat("Box=%.2f - %.2f (W=$%.0f) | Trig=%s | Touches T=%d B=%d | Inside=%.0f%% | Angle=%.2f deg | Max 0.01L (1B/1S)",
                              g_sdwBot, g_sdwTop, g_sdwWidth, boxTrig, topTouches, botTouches, insidePct, absAng));
     }
  }

// LIVE 9010: Delete all EA pending orders once when a new sideways box starts (retries until 0 remain);
// flag resets automatically when the sideways box ends (breakout, trend exit, or ResetSidewaysBoxState).
void DeleteAllPendingOrdersOnSidewaysStart()
  {
   if(!InpSidewaysDeleteAllPendingsOnStart || !g_sdwActive || g_sdwPendingsClearedThisBox)
      return;
   if(TradeOperationFailedThisTick || !IsConnected())
      return;

   int deleted   = 0;
   int remaining = 0;
   string reason = StringFormat("Sideways box started [%.2f - %.2f]", g_sdwBot, g_sdwTop);

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int oType = OrderType();
      if(oType != OP_BUYSTOP && oType != OP_BUYLIMIT && oType != OP_SELLSTOP && oType != OP_SELLLIMIT)
         continue;

      int tkt = OrderTicket();
      if(SafeOrderDelete(tkt, clrYellow, "SidewaysBoxPendingCleanup", reason))
         deleted++;
      else
         remaining++;
     }

   if(deleted > 0)
      InvalidateTotalEAOrdersCache();

   if(remaining == 0)
      g_sdwPendingsClearedThisBox = true;

   if(deleted > 0 || remaining > 0)
     {
      string msg = StringFormat("Box=%.2f - %.2f | Deleted=%d | Remaining=%d | Cleared=%s",
                                g_sdwBot, g_sdwTop, deleted, remaining, (g_sdwPendingsClearedThisBox ? "YES" : "RETRY"));
      Print(">>> [SIDEWAYS PENDINGS CLEARED] ", msg);
      LogEAEvent("INFO", "SIDEWAYS_PENDINGS_CLEARED", msg);
     }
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
   // LIVE 8007: Strict entry right at BOX TOP (SELL highest) / BOX BOT (BUY lowest) — never mid-box
   double entryTol = MathMax(15.0, MathMin(MathMax(15.0, InpSidewaysEntryToleranceRaw), g_sdwWidth * 0.08));
   double tickRej  = MathMax(5.0, entryTol * 0.25);
   double minStop  = GetRequiredStopDistance();
   double sdwMult  = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double lots     = NormalizeLots(((InpSidewaysLotSize > 0.0) ? MathMin(0.01, InpSidewaysLotSize) : 0.01) * sdwMult);
   if(lots <= 0.0)
      return;

   datetime nowT   = TimeCurrent();
   int      cdSec  = MathMax(0, InpSidewaysCooldownMin) * 60;

   // SELL strictly at HIGHEST of sideways box (g_sdwTop +/- entryTol)
   if(sellCnt < InpSidewaysMaxSellOrders &&
      g_sdwLastSellEntryBar != Time[0] &&
      (g_sdwLastSellCloseTime == 0 || (nowT - g_sdwLastSellCloseTime) >= cdSec))
     {
      bool atBoxHigh = (Bid >= g_sdwTop - entryTol && Bid <= g_sdwTop + entryTol);
      bool bearRej   = ((Close[1] < Open[1] && High[1] >= g_sdwTop - entryTol) ||
                        (High[0] >= g_sdwTop - entryTol && Bid <= High[0] - tickRej));
      if(atBoxHigh && bearRej)
        {
         string sPatConf = "", sPatBlk = "";
         if(!CheckSidewaysPatternConfirmation(false, sPatConf, sPatBlk))
           {
            static datetime lastSellPatLogBar = 0;
            if(lastSellPatLogBar != Time[0])
              {
               lastSellPatLogBar = Time[0];
               RecordLastOrderCreationBlock("SELL SIDEWAYS BLOCKED | PATTERN CONFIRM", sPatBlk, OP_SELL, "SDW_SELL");
               PrintFormat(">>> [SIDEWAYS PAT CONFIRM BLOCK] SDW_SELL | %s", sPatBlk);
              }
           }
         else
           {
            double entryPx = Bid;
            double sGapDist = 0.0, sNearPx = 0.0;
            int    sNearTkt = -1;
            if(!HasMinimumSidewaysOrderGap(OP_SELL, entryPx, sGapDist, sNearTkt, sNearPx))
              {
               static datetime lastSellGapLogBar = 0;
               if(lastSellGapLogBar != Time[0])
                 {
                  lastSellGapLogBar = Time[0];
                  string gReason = StringFormat("Gap=$%.2f < Req=$%.0f vs SDW_SELL #%d @ %.2f (Proposed=%.2f)",
                                                sGapDist, InpSidewaysMinOrderGapRaw, sNearTkt, sNearPx, entryPx);
                  RecordLastOrderCreationBlock("SELL SIDEWAYS BLOCKED | MIN $100 GAP", gReason, OP_SELL, "SDW_SELL");
                  PrintFormat(">>> [SIDEWAYS GAP BLOCK] SDW_SELL | %s", gReason);
                 }
              }
            else
              {
               double slDist  = MathMax(minStop, GetDynamicStopLossRawPriceGap("SDW_SELL"));
               double slPx    = NormalizeDouble(entryPx + slDist, Digits);
               double tpPx    = CalcSidewaysTargetTP(OP_SELL, entryPx);
               if(tpPx > 0.0 && (entryPx - tpPx) < MathMax(minStop, 80.0))
                  tpPx = NormalizeDouble(entryPx - MathMax(minStop, 100.0), Digits);
               string cmt = "SDW_SELL";
               string why = StringFormat("Sideways HIGHEST SELL [%.2f-%.2f W=$%.0f TopDist=$%.1f<=$%.0f PatConf=%s] TP=%.2f SL=%.2f",
                                         g_sdwBot, g_sdwTop, g_sdwWidth, MathAbs(g_sdwTop - entryPx), entryTol, sPatConf, tpPx, slPx);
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
     }

   // BUY strictly at LOWEST of sideways box (g_sdwBot +/- entryTol)
   if(buyCnt < InpSidewaysMaxBuyOrders &&
      g_sdwLastBuyEntryBar != Time[0] &&
      (g_sdwLastBuyCloseTime == 0 || (nowT - g_sdwLastBuyCloseTime) >= cdSec))
     {
      bool atBoxLow = (Ask <= g_sdwBot + entryTol && Ask >= g_sdwBot - entryTol);
      bool bullRej  = ((Close[1] > Open[1] && Low[1] <= g_sdwBot + entryTol) ||
                       (Low[0] <= g_sdwBot + entryTol && Bid >= Low[0] + tickRej));
      if(atBoxLow && bullRej)
        {
         string bPatConf = "", bPatBlk = "";
         if(!CheckSidewaysPatternConfirmation(true, bPatConf, bPatBlk))
           {
            static datetime lastBuyPatLogBar = 0;
            if(lastBuyPatLogBar != Time[0])
              {
               lastBuyPatLogBar = Time[0];
               RecordLastOrderCreationBlock("BUY SIDEWAYS BLOCKED | PATTERN CONFIRM", bPatBlk, OP_BUY, "SDW_BUY");
               PrintFormat(">>> [SIDEWAYS PAT CONFIRM BLOCK] SDW_BUY | %s", bPatBlk);
              }
           }
         else
           {
            double entryPx = Ask;
            double bGapDist = 0.0, bNearPx = 0.0;
            int    bNearTkt = -1;
            if(!HasMinimumSidewaysOrderGap(OP_BUY, entryPx, bGapDist, bNearTkt, bNearPx))
              {
               static datetime lastBuyGapLogBar = 0;
               if(lastBuyGapLogBar != Time[0])
                 {
                  lastBuyGapLogBar = Time[0];
                  string gReason = StringFormat("Gap=$%.2f < Req=$%.0f vs SDW_BUY #%d @ %.2f (Proposed=%.2f)",
                                                bGapDist, InpSidewaysMinOrderGapRaw, bNearTkt, bNearPx, entryPx);
                  RecordLastOrderCreationBlock("BUY SIDEWAYS BLOCKED | MIN $100 GAP", gReason, OP_BUY, "SDW_BUY");
                  PrintFormat(">>> [SIDEWAYS GAP BLOCK] SDW_BUY | %s", gReason);
                 }
              }
            else
              {
               double slDist  = MathMax(minStop, GetDynamicStopLossRawPriceGap("SDW_BUY"));
               double slPx    = NormalizeDouble(entryPx - slDist, Digits);
               double tpPx    = CalcSidewaysTargetTP(OP_BUY, entryPx);
               if(tpPx > 0.0 && (tpPx - entryPx) < MathMax(minStop, 80.0))
                  tpPx = NormalizeDouble(entryPx + MathMax(minStop, 100.0), Digits);
               string cmt = "SDW_BUY";
               string why = StringFormat("Sideways LOWEST BUY [%.2f-%.2f W=$%.0f BotDist=$%.1f<=$%.0f PatConf=%s] TP=%.2f SL=%.2f",
                                         g_sdwBot, g_sdwTop, g_sdwWidth, MathAbs(entryPx - g_sdwBot), entryTol, bPatConf, tpPx, slPx);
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

      // 1) Special Sideways Profit Collect: bank >= $1.20 * mult on reversal/edge stall (LIVE 1020)
      double sdwColMult = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
      double minQuickCollectUSD = InpSidewaysQuickCollectMinUSD * sdwColMult;
      bool nearOppEdge = g_sdwActive && (isBuy ? (livePx >= g_sdwTop - refW * 0.22 && Close[1] < Open[1])
                                               : (livePx <= g_sdwBot + refW * 0.22 && Close[1] > Open[1]));
      bool pulledFromBest = (bestFav >= MathMax(110.0, refW * 0.48) && pullback >= 60.0);
      if(netPL >= minQuickCollectUSD && (nearOppEdge || pulledFromBest))
        {
         string cReason = StringFormat("SidewaysProfitCollect: PL=+$%.2f >= $%.2f (%.0fX | Fav=$%.0f Best=$%.0f Pull=$%.0f%s)",
                                       netPL, minQuickCollectUSD, sdwColMult, favMove, bestFav, pullback, (nearOppEdge ? " NearOppEdge" : " Reversal"));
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

   // Box detection and drawing run once per new bar
   bool isNewBar = (Time[0] != g_sdwLastScanBarTime);
   if(isNewBar)
     {
      g_sdwLastScanBarTime = Time[0];
      DetectSidewaysBoxOnNewBar();
     }

   int buyCnt = 0, sellCnt = 0, buyTkt = -1, sellTkt = -1;
   CountSidewaysOrders(buyCnt, sellCnt, buyTkt, sellTkt);
   if(isNewBar)
      SidewaysDrawVisuals(buyCnt, sellCnt);

   // LIVE 9010: Delete all pending orders at sideways box start (one-shot per box; resets at sideways end)
   if(g_sdwActive && InpSidewaysDeleteAllPendingsOnStart && !g_sdwPendingsClearedThisBox)
      DeleteAllPendingOrdersOnSidewaysStart();

   // LIVE 8007: Check exact box high/low entries every tick while box is active
   if(g_sdwActive)
      TryOpenSidewaysEdgeOrders(buyCnt, sellCnt);
  }

#endif
