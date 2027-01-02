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
int      g_sdwSslFlips          = 0;
int      g_sdwMidCrosses        = 0;
double   g_sdwInsidePct         = 0.0;
int      g_sdwTradesThisBox     = 0;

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

// LIVE 1059: Zero-lookahead persistent 4-pivot structure direction state (0=NONE, +1=BULL HH+HL, -1=BEAR LL+LH)
bool     g_s4pSeeded            = false;
datetime g_s4pLastBarTime       = 0;
double   g_s4pSeededRev         = 0.0;
int      g_s4pZzDir             = 0;
datetime g_s4pZzInitHiT         = 0;
datetime g_s4pZzInitLoT         = 0;
double   g_s4pZzInitHiP         = 0.0;
double   g_s4pZzInitLoP         = 0.0;
double   g_s4pZzExtP            = 0.0;
int      g_s4pPivCnt            = 0;
int      g_s4pPivType[8];
double   g_s4pPivPx[8];
int      g_s4pDir               = 0;
double   g_s4pInvPx             = 0.0;

void ResetStruct4PState()
  {
   g_s4pSeeded      = false;
   g_s4pLastBarTime = 0;
   g_s4pSeededRev   = 0.0;
   g_s4pZzDir       = 0;
   g_s4pZzInitHiT   = 0;
   g_s4pZzInitLoT   = 0;
   g_s4pZzInitHiP   = 0.0;
   g_s4pZzInitLoP   = 0.0;
   g_s4pZzExtP      = 0.0;
   g_s4pPivCnt      = 0;
   g_s4pDir         = 0;
   g_s4pInvPx       = 0.0;
  }

void Struct4PPushPivot(int pType, double pPx)
  {
   if(g_s4pPivCnt >= 8)
     {
      for(int k = 1; k < 8; k++)
        {
         g_s4pPivType[k - 1] = g_s4pPivType[k];
         g_s4pPivPx[k - 1]   = g_s4pPivPx[k];
        }
      g_s4pPivCnt = 7;
     }
   g_s4pPivType[g_s4pPivCnt] = pType;
   g_s4pPivPx[g_s4pPivCnt]   = pPx;
   g_s4pPivCnt++;
  }

void Struct4PStepBar(datetime bt, double hi, double lo, double cl, double revRaw)
  {
   bool cf = false;
   if(g_s4pZzDir == 0)
     {
      if(g_s4pZzInitHiP <= 0.0 || hi > g_s4pZzInitHiP) { g_s4pZzInitHiP = hi; g_s4pZzInitHiT = bt; }
      if(g_s4pZzInitLoP <= 0.0 || lo < g_s4pZzInitLoP) { g_s4pZzInitLoP = lo; g_s4pZzInitLoT = bt; }
      if((g_s4pZzInitHiP - g_s4pZzInitLoP) >= revRaw)
        {
         if(g_s4pZzInitHiT > g_s4pZzInitLoT)
           {
            Struct4PPushPivot(-1, g_s4pZzInitLoP);
            g_s4pZzDir = 1; g_s4pZzExtP = g_s4pZzInitHiP;
           }
         else
           {
            Struct4PPushPivot(1, g_s4pZzInitHiP);
            g_s4pZzDir = -1; g_s4pZzExtP = g_s4pZzInitLoP;
           }
         cf = true;
        }
     }
   else if(g_s4pZzDir == 1)
     {
      if(hi >= g_s4pZzExtP)
         g_s4pZzExtP = hi;
      else if((g_s4pZzExtP - lo) >= revRaw)
        {
         Struct4PPushPivot(1, g_s4pZzExtP);
         g_s4pZzDir = -1; g_s4pZzExtP = lo; cf = true;
        }
     }
   else
     {
      if(lo <= g_s4pZzExtP)
         g_s4pZzExtP = lo;
      else if((hi - g_s4pZzExtP) >= revRaw)
        {
         Struct4PPushPivot(-1, g_s4pZzExtP);
         g_s4pZzDir = 1; g_s4pZzExtP = hi; cf = true;
        }
     }

   if(cf && g_s4pPivCnt >= 4)
     {
      int idx = g_s4pPivCnt - 1;
      int tA = g_s4pPivType[idx - 3], tB = g_s4pPivType[idx - 2], tC = g_s4pPivType[idx - 1], tD = g_s4pPivType[idx];
      double pA = g_s4pPivPx[idx - 3], pB = g_s4pPivPx[idx - 2], pC = g_s4pPivPx[idx - 1], pD = g_s4pPivPx[idx];
      // BEAR: L1->H1->L2<L1->H2<H1 | BULL: H1->L1->H2>H1->L2>L1
      if(tA == -1 && tB == 1 && tC == -1 && tD == 1 && pC < pA && pD < pB)
        {
         g_s4pDir = -1; g_s4pInvPx = pD;
        }
      else if(tA == 1 && tB == -1 && tC == 1 && tD == -1 && pC > pA && pD > pB)
        {
         g_s4pDir = 1; g_s4pInvPx = pD;
        }
     }

   if(g_s4pDir == -1 && cl > g_s4pInvPx)
      g_s4pDir = 0;
   else if(g_s4pDir == 1 && cl < g_s4pInvPx)
      g_s4pDir = 0;
  }

void UpdateStruct4PState()
  {
   if(!InpStruct4PFilterEnable || Bars < 10)
      return;
   double revRaw = MathMax(20.0, InpStruct4PZigZagRevRaw);
   if(!g_s4pSeeded || MathAbs(revRaw - g_s4pSeededRev) > 0.01)
     {
      ResetStruct4PState();
      int startSh = MathMin(Bars - 1, 700);
      for(int sh = startSh; sh >= 1; sh--)
         Struct4PStepBar(Time[sh], High[sh], Low[sh], Close[sh], revRaw);
      g_s4pSeeded      = true;
      g_s4pSeededRev   = revRaw;
      g_s4pLastBarTime = Time[0];
      return;
     }
   if(Time[0] != g_s4pLastBarTime)
     {
      g_s4pLastBarTime = Time[0];
      Struct4PStepBar(Time[1], High[1], Low[1], Close[1], revRaw);
     }
  }

bool CheckStruct4PDirectionGate(bool isBuy, string orderTag, string &outReason)
  {
   outReason = "";
   if(!InpStruct4PFilterEnable)
      return true;
   UpdateStruct4PState();
   int  wantDir = isBuy ? 1 : -1;
   bool allow   = InpStruct4PMatchOnly ? (g_s4pDir == wantDir) : (g_s4pDir != -wantDir);
   if(allow)
      return true;
   string stTxt = (g_s4pDir > 0) ? "BULL(HH+HL)" : ((g_s4pDir < 0) ? "BEAR(LL+LH)" : "NEUTRAL");
   outReason = StringFormat("4P=%s (Inv=%.2f, ZZ=$%.0f, Mode=%s) blocked %s",
                            stTxt, g_s4pInvPx, MathMax(20.0, InpStruct4PZigZagRevRaw),
                            (InpStruct4PMatchOnly ? "MATCH_ONLY" : "BLOCK_OPP"), orderTag);
   return false;
  }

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
   g_sdwSslFlips          = 0;
   g_sdwMidCrosses        = 0;
   g_sdwInsidePct         = 0.0;
   g_sdwTradesThisBox     = 0;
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
   ResetStruct4PState();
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
   string botLbl = StringFormat("BOX BOT (BUY) %.2f | T:%d B:%d F:%d X:%d",
                                g_sdwBot, g_sdwTopTouches, g_sdwBotTouches, g_sdwSslFlips, g_sdwMidCrosses);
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
   double maxW    = MathMax(minW + 20.0, InpSidewaysMaxWidthRaw);
   double brkBuf  = MathMax(40.0, InpSidewaysSLBreakoutBufferRaw * 0.70);

   // If already active, invalidate cleanly on real breakout or steep trend angle
   if(g_sdwActive)
     {
      if(Close[1] > g_sdwTop + brkBuf || Close[1] < g_sdwBot - brkBuf)
        {
         LogEAEvent("INFO", "SIDEWAYS_BOX_BROKEN",
                    StringFormat("Box broken [%.2f - %.2f, W=$%.0f] Close[1]=%.2f | Buf=$%.0f | Angle=%.2f deg",
                                 g_sdwBot, g_sdwTop, g_sdwWidth, Close[1], brkBuf, absAng));
         g_sdwActive = false;
         g_sdwPendingsClearedThisBox = false;
         g_sdwTradesThisBox = 0;
         SidewaysDeleteVisuals();
         return;
        }
      if(absAng > maxAng * 1.25)
        {
         LogEAEvent("INFO", "SIDEWAYS_BOX_EXIT_TREND",
                    StringFormat("Angle %.2f > %.2f deg -> exiting sideways mode (box was %.2f - %.2f)",
                                 absAng, maxAng * 1.25, g_sdwBot, g_sdwTop));
         g_sdwActive = false;
         g_sdwPendingsClearedThisBox = false;
         g_sdwTradesThisBox = 0;
         SidewaysDeleteVisuals();
         return;
        }
      // LIVE 8007: Freeze active box Top/Bot until breakout or trend exit (never chase downward/upward)
      return;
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

   double mid      = (hi + lo) * 0.5;
   double edgePct  = MathMax(0.10, MathMin(0.40, InpSidewaysEdgeZonePct));
   double edgeBand = MathMax(25.0, width * edgePct);
   double maxBarR  = width * MathMax(0.30, MathMin(0.95, InpSidewaysMaxSingleBarPct));

   // Count distinct separated edge touches, midline crosses, and reject spike candles
   int topTouches = 0, botTouches = 0, midCrosses = 0, insideBodyCnt = 0;
   int lastTopBar = -99, lastBotBar = -99;
   int prevSide   = 0;
   for(int i = lb; i >= 1; i--)
     {
      if((High[i] - Low[i]) > maxBarR)
         return;
      if(Close[i] >= (lo + width * 0.08) && Close[i] <= (hi - width * 0.08))
         insideBodyCnt++;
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
      int curSide = (Close[i] > mid) ? 1 : ((Close[i] < mid) ? -1 : prevSide);
      if(prevSide != 0 && curSide != 0 && curSide != prevSide)
         midCrosses++;
      if(curSide != 0)
         prevSide = curSide;
     }

   double insidePct = (lb > 0) ? (100.0 * insideBodyCnt / lb) : 0.0;
   int    minTouch  = MathMax(2, InpSidewaysMinEdgeTouches);
   int    minCross  = MathMax(2, InpSidewaysMinMidCrosses);
   if(topTouches < minTouch || botTouches < minTouch || midCrosses < minCross || insidePct < 60.0)
      return;

   // LIVE 1041: Split box into 3 thirds (left/mid/right) and require all 3 to overlap >= InpSidewaysMinOverlapPct
   int tSize = MathMax(5, lb / 3);
   int b1End = lb - tSize + 1;
   int b2End = b1End - tSize;
   if(b2End < 2) b2End = 2;
   double h1 = High[lb], l1 = Low[lb];
   for(int i1 = lb; i1 >= b1End; i1--) { if(High[i1] > h1) h1 = High[i1]; if(Low[i1] < l1) l1 = Low[i1]; }
   double h2 = High[b1End - 1], l2 = Low[b1End - 1];
   for(int i2 = b1End - 1; i2 >= b2End; i2--) { if(High[i2] > h2) h2 = High[i2]; if(Low[i2] < l2) l2 = Low[i2]; }
   double h3 = High[b2End - 1], l3 = Low[b2End - 1];
   for(int i3 = b2End - 1; i3 >= 1; i3--) { if(High[i3] > h3) h3 = High[i3]; if(Low[i3] < l3) l3 = Low[i3]; }
   double minOv = width * MathMax(0.35, MathMin(0.90, InpSidewaysMinOverlapPct));
   double ovAll = MathMin(h1, MathMin(h2, h3)) - MathMax(l1, MathMax(l2, l3));
   if(ovAll < minOv)
      return;

   // LIVE 1041: Single-pass O(N) SSL(SSLPeriod) flip count inside lookback — requires braided red/green chop
   int sslFlips = 0;
   int sslStart = MathMin(lb + 10, Bars - SSLPeriod - 2);
   int curHlv   = 0;
   int prevHlv  = 0;
   for(int s = sslStart; s >= 1; s--)
     {
      double smaHi = iMA(Symbol(), Period(), SSLPeriod, 0, MODE_SMA, PRICE_HIGH, s);
      double smaLo = iMA(Symbol(), Period(), SSLPeriod, 0, MODE_SMA, PRICE_LOW,  s);
      if(Close[s] > smaHi)      curHlv = 1;
      else if(Close[s] < smaLo) curHlv = -1;
      if(s <= lb)
        {
         if(prevHlv != 0 && curHlv != 0 && curHlv != prevHlv)
            sslFlips++;
         if(curHlv != 0)
            prevHlv = curHlv;
        }
     }
   if(sslFlips < MathMax(1, InpSidewaysMinSslFlips))
      return;

   bool wasActive  = g_sdwActive;
   g_sdwActive     = true;
   g_sdwTop        = NormalizeDouble(hi, Digits);
   g_sdwBot        = NormalizeDouble(lo, Digits);
   g_sdwWidth      = width;
   g_sdwStartTime  = Time[lb];
   g_sdwTopTouches = topTouches;
   g_sdwBotTouches = botTouches;
   g_sdwSslFlips   = sslFlips;
   g_sdwMidCrosses = midCrosses;
   g_sdwInsidePct  = insidePct;

   if(!wasActive)
     {
      g_sdwPendingsClearedThisBox = false;
      g_sdwTradesThisBox = 0;
      LogEAEvent("INFO", "SIDEWAYS_BOX_DETECTED",
                 StringFormat("Box=%.2f - %.2f (W=$%.0f) | T=%d B=%d SSLFlips=%d MidCross=%d | Ov=%.0f%% | In=%.0f%% | Ang=%.2f deg",
                              g_sdwBot, g_sdwTop, g_sdwWidth, topTouches, botTouches, sslFlips, midCrosses,
                              (100.0 * ovAll / width), insidePct, absAng));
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
   double minStop = GetRequiredStopDistance();
   if(g_sdwActive && g_sdwWidth >= InpSidewaysMinWidthRaw && InpSidewaysTPFillPct > 0.0)
     {
      double tpPct    = MathMax(0.40, MathMin(0.95, InpSidewaysTPFillPct));
      double boxTP    = (orderType == OP_BUY)
                        ? NormalizeDouble(g_sdwBot + g_sdwWidth * tpPct, Digits)
                        : NormalizeDouble(g_sdwTop - g_sdwWidth * tpPct, Digits);
      double edgeDist = (orderType == OP_BUY) ? (boxTP - entryPx) : (entryPx - boxTP);
      if(edgeDist >= minStop)
         return boxTP;
     }
   double tpDist = GetDynamicTakeProfitRawPriceGap(orderType == OP_BUY ? "SDW_BUY" : "SDW_SELL");
   if(tpDist < minStop)
      tpDist = minStop;
   return NormalizeDouble((orderType == OP_BUY) ? (entryPx + tpDist) : (entryPx - tpDist), Digits);
  }

void TryOpenSidewaysEdgeOrders(int buyCnt, int sellCnt)
  {
   if(!g_sdwActive || !EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return;
   if(InpSidewaysMaxTradesPerBox > 0 && g_sdwTradesThisBox >= InpSidewaysMaxTradesPerBox)
      return;
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return;

   RefreshRates();
   // LIVE 1083 (F5): Edge entry band up to 18% of box height (capped by InpSidewaysEntryToleranceRaw=$120)
   double entryTol = MathMax(20.0, MathMin(MathMax(20.0, InpSidewaysEntryToleranceRaw), g_sdwWidth * 0.18));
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
               string s4pRsn = "";
               if(InpStruct4PApplyToSDW && !CheckStruct4PDirectionGate(false, "SDW_SELL", s4pRsn))
                 {
                  static datetime lastSell4pLogBar = 0;
                  if(lastSell4pLogBar != Time[0])
                    {
                     lastSell4pLogBar = Time[0];
                     RecordLastOrderCreationBlock("SELL SIDEWAYS BLOCKED | 4P STRUCTURE", s4pRsn, OP_SELL, "SDW_SELL");
                     LogEAEvent("INFO", "SDW_4P_BLOCKED", s4pRsn);
                     PrintFormat(">>> [SIDEWAYS 4P BLOCK] SDW_SELL | %s", s4pRsn);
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
                     g_sdwTradesThisBox++;
                     g_sdwLastSellEntryBar  = Time[0];
                     g_sdwTrackedSellTkt    = tkt;
                     g_sdwTrackedSellBestPx = entryPx;
                     LogEAEvent("INFO", "SIDEWAYS_SELL_OPENED", StringFormat("#%d %s %.2fL (BoxTr %d/%d) | %s", tkt, cmt, lots, g_sdwTradesThisBox, InpSidewaysMaxTradesPerBox, why));
                    }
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
               string b4pRsn = "";
               if(InpStruct4PApplyToSDW && !CheckStruct4PDirectionGate(true, "SDW_BUY", b4pRsn))
                 {
                  static datetime lastBuy4pLogBar = 0;
                  if(lastBuy4pLogBar != Time[0])
                    {
                     lastBuy4pLogBar = Time[0];
                     RecordLastOrderCreationBlock("BUY SIDEWAYS BLOCKED | 4P STRUCTURE", b4pRsn, OP_BUY, "SDW_BUY");
                     LogEAEvent("INFO", "SDW_4P_BLOCKED", b4pRsn);
                     PrintFormat(">>> [SIDEWAYS 4P BLOCK] SDW_BUY | %s", b4pRsn);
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
                     g_sdwTradesThisBox++;
                     g_sdwLastBuyEntryBar  = Time[0];
                     g_sdwTrackedBuyTkt    = tkt;
                     g_sdwTrackedBuyBestPx = entryPx;
                     LogEAEvent("INFO", "SIDEWAYS_BUY_OPENED", StringFormat("#%d %s %.2fL (BoxTr %d/%d) | %s", tkt, cmt, lots, g_sdwTradesThisBox, InpSidewaysMaxTradesPerBox, why));
                    }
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
      if(InpSidewaysQuickCollectEnable && netPL >= minQuickCollectUSD && (nearOppEdge || pulledFromBest))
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

      // 2) TP is set to InpSidewaysTPFillPct (90%) of box width in CalcSidewaysTargetTP
      double newTP = curTP;

      // 3) Stage 1 BE Lock & Stage 2 Trailing SL (disabled by default in LIVE 1083 F5 so winners reach 90% TP)
      double newSL     = curSL;
      string modCaller = "";
      string modReason = "";

      if(InpSidewaysEnableEarlyBETrail && favMove >= refW * InpSidewaysTrailStartPct)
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
      else if(InpSidewaysEnableEarlyBETrail && favMove >= refW * InpSidewaysLockBETriggerPct)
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

//====================================================================
// LIVE 1047/1048: POST-SPIKE SIDEWAYS WAVE DETECTOR (DETECT/DRAW/LOG ONLY)
// Zero trading/blocking side effects. Backfills & retains rolling 24h
// spike-end + PSW #1..#4+ wave history on chart, arms on SPIKE_END,
// ignores lagging EMA300 angle, and draws hollow numbered boxes.
//====================================================================
#define PSW_OBJ_PREFIX      "EA_PSW_"
#define PSW_MAX_DRAWN_WAVES 12

bool     g_pswBackfilled24h      = false;
bool     g_pswArmed              = false;
datetime g_pswArmedSpikeEndTime  = 0;
datetime g_pswLastSpikeStartTime = 0;
int      g_pswSpikeDir           = 0;
int      g_pswWaveCount          = 0;
bool     g_pswActive             = false;
double   g_pswTop                = 0.0;
double   g_pswBot                = 0.0;
double   g_pswWidth              = 0.0;
datetime g_pswStartTime          = 0;
datetime g_pswLastScanBarTime    = 0;
int      g_pswTopTouches         = 0;
int      g_pswBotTouches         = 0;
int      g_pswSslFlips           = 0;
int      g_pswMidCrosses         = 0;
int      g_pswCooldownLeft       = 0;
datetime g_pswLastSigBuyTime     = 0;
datetime g_pswLastSigSellTime    = 0;
// LIVE 1050: Active signal verification state (1-at-a-time + pause failed side)
bool     g_pswSigActive          = false;
int      g_pswSigSide            = 0;      // +1 = BUY, -1 = SELL
datetime g_pswSigTime            = 0;
double   g_pswSigEntry           = 0.0;
double   g_pswSigTP              = 0.0;
double   g_pswSigSL              = 0.0;
double   g_pswSigAnchorLow       = 0.0;
double   g_pswSigAnchorHigh      = 0.0;
bool     g_pswBuyPaused          = false;
bool     g_pswSellPaused         = false;
int      g_pswWaveWins           = 0;
int      g_pswWaveLosses         = 0;
double   g_pswWaveNetUSD         = 0.0;

void PostSpikeSWDeleteVisuals()
  {
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      if(StringFind(nm, PSW_OBJ_PREFIX, 0) == 0)
         ObjectDelete(0, nm);
     }
  }

void PostSpikeSWPruneOldVisuals(datetime cutoffTime)
  {
   if(cutoffTime <= 0)
      return;
   string pfx = PSW_OBJ_PREFIX + "S";
   int    pLen = StringLen(pfx);
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      if(StringFind(nm, pfx, 0) != 0)
         continue;
      int us = StringFind(nm, "_", pLen);
      if(us <= pLen)
         continue;
      datetime sessT = (datetime)StringToInteger(StringSubstr(nm, pLen, us - pLen));
      if(sessT > 0 && sessT < cutoffTime)
         ObjectDelete(0, nm);
     }
  }

void ResetPostSpikeSWState(bool deleteObjs = true)
  {
   g_pswBackfilled24h      = false;
   g_pswArmed              = false;
   g_pswArmedSpikeEndTime  = 0;
   g_pswLastSpikeStartTime = 0;
   g_pswSpikeDir           = 0;
   g_pswWaveCount          = 0;
   g_pswActive             = false;
   g_pswTop                = 0.0;
   g_pswBot                = 0.0;
   g_pswWidth              = 0.0;
   g_pswStartTime          = 0;
   g_pswLastScanBarTime    = 0;
   g_pswTopTouches         = 0;
   g_pswBotTouches         = 0;
   g_pswSslFlips           = 0;
   g_pswMidCrosses         = 0;
   g_pswCooldownLeft       = 0;
   g_pswLastSigBuyTime     = 0;
   g_pswLastSigSellTime    = 0;
   g_pswSigActive          = false;
   g_pswSigSide            = 0;
   g_pswSigTime            = 0;
   g_pswSigEntry           = 0.0;
   g_pswSigTP              = 0.0;
   g_pswSigSL              = 0.0;
   g_pswSigAnchorLow       = 0.0;
   g_pswSigAnchorHigh      = 0.0;
   g_pswBuyPaused          = false;
   g_pswSellPaused         = false;
   g_pswWaveWins           = 0;
   g_pswWaveLosses         = 0;
   g_pswWaveNetUSD         = 0.0;
   if(deleteObjs)
      PostSpikeSWDeleteVisuals();
  }

color PostSpikeSWColor(int waveNum)
  {
   if(waveNum >= 4)
      return clrLime;
   if(waveNum == 3)
      return clrYellow;
   return clrMediumTurquoise;
  }

void PostSpikeSWDrawSpikeEndMarker(datetime sessionEndT, int dir, double px)
  {
   if(!InpPostSpikeSWShowVisuals || IsOptimization() || sessionEndT <= 0)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   string pfx = StringFormat("%sS%d_END", PSW_OBJ_PREFIX, (int)sessionEndT);
   double pad = MathMax(Point * 100.0, 220.0);
   color  clr = (dir > 0) ? clrAqua : ((dir < 0) ? clrOrange : clrSilver);
   string lbl = StringFormat("PSW START (%s END)", (dir > 0 ? "BULL" : (dir < 0 ? "BEAR" : "SPK")));

   SidewaysDrawVLine(pfx + "_LN", sessionEndT, px - pad, px + pad, clr, STYLE_DOT, 1, lbl);
   SidewaysDrawText(pfx + "_TXT", sessionEndT, px + pad, lbl, clr, false);
  }

void PostSpikeSWDrawWave(datetime sessionEndT, int waveNum, datetime t1, datetime t2, double bot, double top,
                         double width, int durMin, int flips, int midX, string statusTag, bool isActive)
  {
   if(!InpPostSpikeSWShowVisuals || IsOptimization() || sessionEndT <= 0 || waveNum <= 0 || waveNum > PSW_MAX_DRAWN_WAVES)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
     {
      PostSpikeSWDeleteVisuals();
      return;
     }

   string pfx   = StringFormat("%sS%d_W%d_", PSW_OBJ_PREFIX, (int)sessionEndT, waveNum);
   color  clr   = PostSpikeSWColor(waveNum);
   int    style = isActive ? STYLE_DASH : STYLE_DOT;
   string tip   = StringFormat("POST-SPIKE SW #%d (%s) | %.2f - %.2f (W=$%.0f, %dm) | F:%d X:%d | %s",
                               waveNum, TimeToString(sessionEndT, TIME_DATE|TIME_MINUTES),
                               bot, top, width, durMin, flips, midX, statusTag);

   SidewaysDrawHLine(pfx + "TOP",   t1, t2, top, clr, style, 1, tip);
   SidewaysDrawHLine(pfx + "BOT",   t1, t2, bot, clr, style, 1, tip);
   SidewaysDrawVLine(pfx + "LEFT",  t1, bot, top, clr, style, 1, tip);
   SidewaysDrawVLine(pfx + "RIGHT", t2, bot, top, clr, style, 1, tip);

   double pad = MathMax(Point * 30.0, width * 0.05);
   string lbl = StringFormat("PSW #%d [W:$%.0f %dm F:%d X:%d%s]",
                             waveNum, width, durMin, flips, midX,
                             (statusTag != "" ? (" " + statusTag) : ""));
   SidewaysDrawText(pfx + "TXT", t1, top + pad, lbl, clr, false);
  }

// LIVE 1049/1050: Draw/update BUY (▲) / SELL (▼) icon with live verification status (Yellow=OPEN, Lime=WIN, Red=LOSS)
void PostSpikeSWRenderEntryIcon(datetime sessionEndT, int waveNum, datetime bt, bool isBuy,
                                double anchorLow, double anchorHigh, double width,
                                int status, double entryPx, double tpPx, double slPx, double exitPx, double netUSD, bool pausedSide)
  {
   if(!InpPostSpikeSWShowVisuals || !InpPostSpikeSWShowEntryIcons || IsOptimization() || sessionEndT <= 0 || bt <= 0)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   string pfx  = StringFormat("%sS%d_W%d_SIG_%d_%s", PSW_OBJ_PREFIX, (int)sessionEndT, waveNum, (int)bt, (isBuy ? "B" : "S"));
   double gap  = MathMax(Point * 60.0, width * 0.12);
   double pxA  = isBuy ? (anchorLow - gap) : (anchorHigh + gap);
   double pxT  = isBuy ? (anchorLow - gap * 1.9) : (anchorHigh + gap * 1.9);
   int    code = isBuy ? 233 : 234;

   color  clr  = clrYellow;
   string tag  = isBuy ? "B..." : "S...";
   string stTx = "OPEN";
   if(status == 1)
     {
      clr  = clrLime;
      tag  = StringFormat("%s WIN %s$%.2f", (isBuy ? "B" : "S"), (netUSD >= 0 ? "+" : ""), netUSD);
      stTx = "WIN";
     }
   else if(status == -1)
     {
      clr  = clrRed;
      tag  = StringFormat("%s LOSS %s$%.2f", (isBuy ? "B" : "S"), (netUSD >= 0 ? "+" : ""), netUSD);
      stTx = pausedSide ? "LOSS (SIDE PAUSED)" : "LOSS";
     }
   else if(status == 2)
     {
      clr  = clrSilver;
      tag  = StringFormat("%s= $0.00", (isBuy ? "B" : "S"));
      stTx = "FLAT";
     }

   string tip = StringFormat("PSW #%d %s [%s] | Entry=%.2f TP=%.2f SL=%.2f%s | %s [DISPLAY ONLY]",
                             waveNum, (isBuy ? "BUY" : "SELL"), stTx, entryPx, tpPx, slPx,
                             (status != 0 ? StringFormat(" -> Exit=%.2f (%s$%.2f @ 0.01L incl $6.40 sp)", exitPx, (netUSD >= 0 ? "+" : ""), netUSD) : ""),
                             TimeToString(bt, TIME_DATE|TIME_MINUTES));

   string arrNm = pfx + "_ARR";
   if(ObjectFind(0, arrNm) < 0)
      ObjectCreate(0, arrNm, OBJ_ARROW, 0, bt, pxA);
   ObjectMove(0, arrNm, 0, bt, pxA);
   ObjectSetInteger(0, arrNm, OBJPROP_ARROWCODE, code);
   ObjectSetInteger(0, arrNm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, arrNm, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, arrNm, OBJPROP_ANCHOR, isBuy ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, arrNm, OBJPROP_BACK, false);
   ObjectSetInteger(0, arrNm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, arrNm, OBJPROP_HIDDEN, true);
   ObjectSetString(0, arrNm, OBJPROP_TOOLTIP, tip);

   string txtNm = pfx + "_TXT";
   if(ObjectFind(0, txtNm) < 0)
      ObjectCreate(0, txtNm, OBJ_TEXT, 0, bt, pxT);
   ObjectMove(0, txtNm, 0, bt, pxT);
   ObjectSetString(0, txtNm, OBJPROP_TEXT, tag);
   ObjectSetString(0, txtNm, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, txtNm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, txtNm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, txtNm, OBJPROP_ANCHOR, isBuy ? ANCHOR_UPPER : ANCHOR_LOWER);
   ObjectSetInteger(0, txtNm, OBJPROP_BACK, false);
   ObjectSetInteger(0, txtNm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, txtNm, OBJPROP_HIDDEN, true);
   ObjectSetString(0, txtNm, OBJPROP_TOOLTIP, tip);
  }

string FormatPswWaveStatusTag(string baseTag, int wins, int losses, bool buyPaused, bool sellPaused)
  {
   string sc = StringFormat("%dW/%dL", wins, losses);
   string ps = "";
   if(buyPaused && sellPaused) ps = " -B-S";
   else if(buyPaused)          ps = " -B";
   else if(sellPaused)         ps = " -S";
   return (sc + ps + (baseTag != "" ? (" " + baseTag) : ""));
  }

int GetPswSSLDir(int sh)
  {
   int sslP = MathMax(2, SSLPeriod);
   int startSh = MathMin(Bars - sslP - 2, sh + 20);
   if(startSh < sh)
      return 0;
   int hlv = 0;
   for(int k = startSh; k >= sh; k--)
     {
      double smaHi = iMA(Symbol(), Period(), sslP, 0, MODE_SMA, PRICE_HIGH, k);
      double smaLo = iMA(Symbol(), Period(), sslP, 0, MODE_SMA, PRICE_LOW,  k);
      if(Close[k] > smaHi)      hlv = 1;
      else if(Close[k] < smaLo) hlv = -1;
     }
   return hlv;
  }

// Resolve currently OPEN PSW signal on bar sh (SL checked before TP conservatively; $6.40 raw spread @ 0.01L)
// Returns: +1 = WIN, -1 = LOSS, 2 = FLAT/END, 0 = still open
int ResolvePostSpikeSWSignalOnBar(datetime sessionEndT, int waveNum, int sh, double width, bool forceClose,
                                  bool &ioActive, int &ioSide, datetime &ioSigTime,
                                  double &ioEntry, double &ioTP, double &ioSL,
                                  double &ioAnchorLow, double &ioAnchorHigh,
                                  bool &ioBuyPaused, bool &ioSellPaused,
                                  int &ioWins, int &ioLosses, double &ioNetUSD, bool logLive)
  {
   if(!ioActive || sh < 1 || sh >= Bars)
      return 0;

   const double spreadRaw = 6.40;
   int    res    = 0;
   double exitPx = Close[sh];
   if(ioSide == 1)
     {
      if(Low[sh] <= ioSL)       { res = -1; exitPx = ioSL; }
      else if(High[sh] >= ioTP) { res =  1; exitPx = ioTP; }
      else if(forceClose)
        {
         double r = Close[sh] - ioEntry - spreadRaw;
         res = (r > 0.0) ? 1 : ((r < 0.0) ? -1 : 2);
         exitPx = Close[sh];
        }
     }
   else if(ioSide == -1)
     {
      if(High[sh] >= ioSL)      { res = -1; exitPx = ioSL; }
      else if(Low[sh] <= ioTP)  { res =  1; exitPx = ioTP; }
      else if(forceClose)
        {
         double r = ioEntry - Close[sh] - spreadRaw;
         res = (r > 0.0) ? 1 : ((r < 0.0) ? -1 : 2);
         exitPx = Close[sh];
        }
     }

   if(res == 0)
      return 0;

   double rawPL  = (ioSide == 1) ? (exitPx - ioEntry - spreadRaw) : (ioEntry - exitPx - spreadRaw);
   double netUSD = rawPL * 0.01;
   ioNetUSD += netUSD;
   if(netUSD > 0.0)      { ioWins++;   res = 1; }
   else if(netUSD < 0.0) { ioLosses++; res = -1; }
   else                  { res = 2; }

   bool pausedNow = false;
   if(InpPostSpikeSWPauseFailedSide && res == -1 && !forceClose)
     {
      if(ioSide == 1)  { ioBuyPaused  = true; pausedNow = true; }
      if(ioSide == -1) { ioSellPaused = true; pausedNow = true; }
     }

   PostSpikeSWRenderEntryIcon(sessionEndT, waveNum, ioSigTime, (ioSide == 1), ioAnchorLow, ioAnchorHigh, width,
                              res, ioEntry, ioTP, ioSL, exitPx, netUSD, pausedNow);
   if(logLive)
      LogEAEvent("INFO", "POST_SPIKE_SW_SIGNAL_RESULT",
                 StringFormat("PSW #%d %s %s | Entry=%.2f -> Exit=%.2f (%s$%.2f @ 0.01L) | Wave=%dW/%dL%s",
                              waveNum, (ioSide == 1 ? "BUY" : "SELL"),
                              (res == 1 ? "WIN" : (res == -1 ? "LOSS" : "FLAT")),
                              ioEntry, exitPx, (netUSD >= 0 ? "+" : ""), netUSD,
                              ioWins, ioLosses, (pausedNow ? " | SIDE PAUSED" : "")));

   ioActive = false;
   ioSide   = 0;
   return res;
  }

// Evaluate closed bar sh inside a LOCKED PSW box for strictly gated BUY/SELL entry icons (no hindsight, display/log only)
// Returns: +1 = BUY icon opened, -1 = SELL icon opened, 0 = none
int CheckAndDrawPostSpikeSWSignal(datetime sessionEndT, int waveNum, int sh, double bot, double top, double width,
                                  int sslDir, datetime &ioLastBuyT, datetime &ioLastSellT,
                                  bool &ioActive, int &ioSide, datetime &ioSigTime,
                                  double &ioEntry, double &ioTP, double &ioSL,
                                  double &ioAnchorLow, double &ioAnchorHigh,
                                  bool buyPaused, bool sellPaused, bool logLive)
  {
   if(!InpPostSpikeSWShowEntryIcons || sh < 1 || sh >= Bars || width <= 0.0)
      return 0;
   if(InpPostSpikeSWVerifyPrevSignal && ioActive)
      return 0;

   double mid      = (bot + top) * 0.5;
   double zonePct  = MathMax(0.10, MathMin(0.40, InpPostSpikeSWEntryZonePct));
   double edgeBand = MathMax(25.0, width * zonePct);
   double rng      = High[sh] - Low[sh];
   double lowWick  = MathMin(Open[sh], Close[sh]) - Low[sh];
   double upWick   = High[sh] - MathMax(Open[sh], Close[sh]);
   int    cdSec    = MathMax(1, InpPostSpikeSWSigCooldownBars) * MathMax(60, Period() * 60);
   datetime bt     = Time[sh];
   double tpFrac   = MathMax(0.40, MathMin(0.95, InpPostSpikeSWSigTPBoxPct));
   double slBuf    = MathMax(25.0, InpPostSpikeSWSigSLBufferRaw);

   bool buyZone = (Low[sh] <= bot + edgeBand && Close[sh] >= bot && Close[sh] < mid);
   bool buyRej  = (Close[sh] > Open[sh]) || (rng > 0.0 && lowWick >= rng * 0.45 && Close[sh] >= bot + width * 0.08);
   if(buyZone && buyRej && !buyPaused && (!InpPostSpikeSWRequireSSLDir || sslDir == 1) &&
      (ioLastBuyT == 0 || (bt - ioLastBuyT) >= cdSec))
     {
      double tpPx = NormalizeDouble(bot + width * tpFrac, Digits);
      double slPx = NormalizeDouble(bot - slBuf, Digits);
      if(tpPx > Close[sh] + 20.0)
        {
         ioLastBuyT   = bt;
         ioActive     = true;
         ioSide       = 1;
         ioSigTime    = bt;
         ioEntry      = Close[sh];
         ioTP         = tpPx;
         ioSL         = slPx;
         ioAnchorLow  = Low[sh];
         ioAnchorHigh = High[sh];
         PostSpikeSWRenderEntryIcon(sessionEndT, waveNum, bt, true, Low[sh], High[sh], width,
                                    0, ioEntry, ioTP, ioSL, 0.0, 0.0, false);
         if(logLive)
            LogEAEvent("INFO", "POST_SPIKE_SW_SIGNAL",
                       StringFormat("PSW #%d BUY icon @ %.2f | TP=%.2f SL=%.2f | SSL=%+d [%.2f - %.2f, W=$%.0f] (display only)",
                                    waveNum, ioEntry, ioTP, ioSL, sslDir, bot, top, width));
         return 1;
        }
     }

   bool sellZone = (High[sh] >= top - edgeBand && Close[sh] <= top && Close[sh] > mid);
   bool sellRej  = (Close[sh] < Open[sh]) || (rng > 0.0 && upWick >= rng * 0.45 && Close[sh] <= top - width * 0.08);
   if(sellZone && sellRej && !sellPaused && (!InpPostSpikeSWRequireSSLDir || sslDir == -1) &&
      (ioLastSellT == 0 || (bt - ioLastSellT) >= cdSec))
     {
      double tpPx = NormalizeDouble(top - width * tpFrac, Digits);
      double slPx = NormalizeDouble(top + slBuf, Digits);
      if(tpPx < Close[sh] - 20.0)
        {
         ioLastSellT  = bt;
         ioActive     = true;
         ioSide       = -1;
         ioSigTime    = bt;
         ioEntry      = Close[sh];
         ioTP         = tpPx;
         ioSL         = slPx;
         ioAnchorLow  = Low[sh];
         ioAnchorHigh = High[sh];
         PostSpikeSWRenderEntryIcon(sessionEndT, waveNum, bt, false, Low[sh], High[sh], width,
                                    0, ioEntry, ioTP, ioSL, 0.0, 0.0, false);
         if(logLive)
            LogEAEvent("INFO", "POST_SPIKE_SW_SIGNAL",
                       StringFormat("PSW #%d SELL icon @ %.2f | TP=%.2f SL=%.2f | SSL=%+d [%.2f - %.2f, W=$%.0f] (display only)",
                                    waveNum, ioEntry, ioTP, ioSL, sslDir, bot, top, width));
         return -1;
        }
     }

   return 0;
  }

// LIVE 1051: Place PSW_BUY_W<n> / PSW_SELL_W<n> order (0.01 x balancelomultipler)
// Enforces ALL regular trading gates, dynamic same-order gap, GlobalMinSameOrderGap,
// SharedPatternOrderGap ($2000), and all SafeOrderSend protections.
void TryOpenPostSpikeSWOrder(bool isBuy, int waveNum, double bot, double top, double width, double sigTP, double sigSL)
  {
   if(!InpPostSpikeSWTradeEnable || !EnableTrading || g_manualTradingPaused ||
      g_dailyEquityTradingBlocked ||
      g_dailyEquityAdverseLossHitToday || TradingHaltedUntilNextFlip ||
      !IsDayProfitLadderTradingAllowed() || IsDubaiTradingPauseHour())
      return;
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return;

   RefreshRates();
   int    ordType = isBuy ? OP_BUY : OP_SELL;
   double entryPx = isBuy ? Ask : Bid;
   string cmt     = StringFormat("PSW_%s_W%d", (isBuy ? "BUY" : "SELL"), waveNum);
   double pswMult = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double baseLot = (InpPostSpikeSWTradeLotBase > 0.0) ? MathMin(0.01, InpPostSpikeSWTradeLotBase) : 0.01;
   double lots    = NormalizeLots(baseLot * pswMult);
   if(lots <= 0.0)
      return;

   // LIVE 1059: 4-pivot structure direction gate (default Block-Opp ZZ$80)
   string psw4pRsn = "";
   if(InpStruct4PApplyToPSW && !CheckStruct4PDirectionGate(isBuy, cmt, psw4pRsn))
     {
      string pSide = isBuy ? "BUY" : "SELL";
      RecordLastOrderCreationBlock(pSide + " BLOCKED | PSW 4P STRUCTURE", psw4pRsn, ordType, cmt);
      LogEAEvent("INFO", "PSW_4P_BLOCKED", psw4pRsn);
      PrintFormat(">>> [PSW 4P BLOCK] %s | %s", cmt, psw4pRsn);
      return;
     }

   // Explicit regular dynamic minimum order gap check (all types also enforced inside SafeOrderSend)
   double dynGap = GetDynamicOrderGap(ordType);
   if(dynGap > 0.0 && !HasMinimumSameOrderGap(ordType, dynGap, entryPx, cmt))
     {
      string gSide = isBuy ? "BUY" : "SELL";
      string gRsn  = StringFormat("Gap < Req=$%.0f (dynamic regular gap) for '%s' @ %.2f", dynGap, cmt, entryPx);
      RecordLastOrderCreationBlock(gSide + " BLOCKED [" + cmt + "] | MIN GAP", gRsn, ordType, cmt);
      LogEAEvent("WARN", "PSW_ORDER_SKIPPED", gRsn);
      return;
     }

   double minStop = GetRequiredStopDistance();
   double slDist  = MathMax(minStop, GetDynamicStopLossRawPriceGap(cmt));
   double tpDist  = MathMax(minStop, GetDynamicTakeProfitRawPriceGap(cmt));
   double slPx    = isBuy ? NormalizeDouble(entryPx - slDist, Digits) : NormalizeDouble(entryPx + slDist, Digits);
   double tpPx    = isBuy ? NormalizeDouble(entryPx + tpDist, Digits) : NormalizeDouble(entryPx - tpDist, Digits);
   string why     = StringFormat("PSW #%d %s [Box %.2f-%.2f W=$%.0f] SigTP=%.2f SigSL=%.2f | RegSL=%.2f RegTP=%.2f Lot=%.2f (0.01x%.0f)",
                                 waveNum, (isBuy ? "BUY" : "SELL"), bot, top, width, sigTP, sigSL, slPx, tpPx, lots, pswMult);

   int tkt = SafeOrderSend(Symbol(), ordType, lots, entryPx, Slippage, slPx, tpPx, cmt, MagicNumber,
                           (isBuy ? clrLime : clrRed), "PostSpikeSWDetector", why);
   if(tkt > 0)
      LogEAEvent("INFO", "PSW_ORDER_OPENED", StringFormat("#%d %s %.2fL | %s", tkt, cmt, lots, why));
   else
      LogEAEvent("INFO", "PSW_ORDER_SKIPPED", StringFormat("SafeOrderSend blocked %s %.2fL @ %.2f (see ORDER_BLOCKED)", cmt, lots, entryPx));
  }

// LIVE 1052: Dedicated $50-step Profit Ladder for open PSW_BUY_W* / PSW_SELL_W* orders
// Step 1 (+$50 fav)  -> SL = openPrice
// Step 2 (+$100 fav) -> SL = openPrice +/- $50
// Step 3 (+$150 fav) -> SL = openPrice +/- $100
// Step k (+$50*k)    -> SL = openPrice +/- ($50 * (k - 1))
void ManagePostSpikeSWOrders()
  {
   if(!InpPostSpikeSWProfitLadderEnable || InpPostSpikeSWProfitLadderStepRaw <= 0.0)
      return;
   if(!IsConnected() || TradeOperationFailedThisTick || OrdersTotal() <= 0)
      return;

   RefreshRates();
   double stepRaw = InpPostSpikeSWProfitLadderStepRaw;
   double minStop = GetRequiredStopDistance();
   double minJump = MathMax(Point * 5.0, 1.0);

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;
      if(StringFind(OrderComment(), "PSW_", 0) != 0)
         continue;

      bool   isBuy   = (oType == OP_BUY);
      int    tkt     = OrderTicket();
      double openPx  = OrderOpenPrice();
      double curSL   = OrderStopLoss();
      double curTP   = OrderTakeProfit();
      double livePx  = isBuy ? Bid : Ask;
      double favMove = isBuy ? (livePx - openPx) : (openPx - livePx);
      if(favMove < stepRaw)
         continue;

      int    steps   = (int)MathFloor(favMove / stepRaw);
      if(steps < 1)
         continue;
      double lockOff = (steps - 1) * stepRaw;
      double candSL  = isBuy ? NormalizeDouble(openPx + lockOff, Digits)
                             : NormalizeDouble(openPx - lockOff, Digits);

      bool better = isBuy ? ((curSL <= 0.0 || candSL > curSL + minJump) && (livePx - candSL) >= minStop)
                          : ((curSL <= 0.0 || candSL < curSL - minJump) && (candSL - livePx) >= minStop);
      if(!better)
         continue;

      string reason = StringFormat("PSW Ladder Step %d (Fav=+$%.1f >= $%.0f) -> Lock SL %s$%.0f @ %.2f (open=%.2f)",
                                   steps, favMove, steps * stepRaw,
                                   (lockOff > 0.0 ? "+" : ""), lockOff, candSL, openPx);
      if(SafeOrderModify(tkt, openPx, candSL, curTP, 0, (isBuy ? clrLime : clrTomato), "PostSpikeSWProfitLadder", reason))
         LogEAEvent("INFO", "PSW_PROFIT_LADDER_SL",
                    StringFormat("#%d %s SL %.2f -> %.2f | %s", tkt, (isBuy ? "BUY" : "SELL"), curSL, candSL, reason));
     }
  }

// Shared wave candidate check using OHLC[] and precomputed SSL flips (shiftEnd = newest closed bar index, oldest = shiftEnd+lb-1)
bool EvalPostSpikeSWWindow(int shiftEnd, int lb, const int &sslFlipPref[],
                           double &outHi, double &outLo, double &outWidth,
                           int &outTopT, int &outBotT, int &outMidX, int &outFlips, double &outInsidePct)
  {
   int oldest = shiftEnd + lb - 1;
   if(shiftEnd < 1 || oldest >= Bars)
      return false;

   double minW = MathMax(60.0, InpPostSpikeSWMinWidthRaw);
   double maxW = MathMax(minW + 20.0, InpPostSpikeSWMaxWidthRaw);

   double hi = High[shiftEnd], lo = Low[shiftEnd];
   for(int i = shiftEnd; i <= oldest; i++)
     {
      if(High[i] > hi) hi = High[i];
      if(Low[i]  < lo) lo = Low[i];
     }
   double width = hi - lo;
   if(width < minW || width > maxW)
      return false;

   double mid      = (hi + lo) * 0.5;
   double edgeBand = MathMax(25.0, width * 0.25);
   double maxBarR  = width * MathMax(0.30, MathMin(0.95, InpPostSpikeSWMaxSingleBarPct));

   int topTouches = 0, botTouches = 0, midCrosses = 0, insideBodyCnt = 0;
   int lastTopBar = -99999, lastBotBar = -99999;
   int prevSide   = 0;
   for(int k = oldest; k >= shiftEnd; k--)
     {
      if((High[k] - Low[k]) > maxBarR)
         return false;
      if(Close[k] >= (lo + width * 0.08) && Close[k] <= (hi - width * 0.08))
         insideBodyCnt++;
      if(High[k] >= hi - edgeBand && (lastTopBar < 0 || lastTopBar - k >= 2))
        {
         topTouches++;
         lastTopBar = k;
        }
      if(Low[k] <= lo + edgeBand && (lastBotBar < 0 || lastBotBar - k >= 2))
        {
         botTouches++;
         lastBotBar = k;
        }
      int curSide = (Close[k] > mid) ? 1 : ((Close[k] < mid) ? -1 : prevSide);
      if(prevSide != 0 && curSide != 0 && curSide != prevSide)
         midCrosses++;
      if(curSide != 0)
         prevSide = curSide;
     }

   double insidePct = (lb > 0) ? (100.0 * insideBodyCnt / lb) : 0.0;
   int    minTouch  = MathMax(2, InpPostSpikeSWMinEdgeTouches);
   int    minCross  = MathMax(2, InpPostSpikeSWMinMidCrosses);
   if(topTouches < minTouch || botTouches < minTouch || midCrosses < minCross || insidePct < 60.0)
      return false;

   // 3-third horizontal overlap check (oldest->newest: third1, third2, third3)
   int tSize = MathMax(5, lb / 3);
   int b1End = oldest - tSize + 1;
   int b2End = b1End - tSize;
   if(b2End < shiftEnd + 1) b2End = shiftEnd + 1;

   double h1 = High[oldest], l1 = Low[oldest];
   for(int i1 = oldest; i1 >= b1End; i1--) { if(High[i1] > h1) h1 = High[i1]; if(Low[i1] < l1) l1 = Low[i1]; }
   double h2 = High[b1End - 1], l2 = Low[b1End - 1];
   for(int i2 = b1End - 1; i2 >= b2End; i2--) { if(High[i2] > h2) h2 = High[i2]; if(Low[i2] < l2) l2 = Low[i2]; }
   double h3 = High[b2End - 1], l3 = Low[b2End - 1];
   for(int i3 = b2End - 1; i3 >= shiftEnd; i3--) { if(High[i3] > h3) h3 = High[i3]; if(Low[i3] < l3) l3 = Low[i3]; }

   double minOv = width * MathMax(0.25, MathMin(0.90, InpPostSpikeSWMinOverlapPct));
   double ovAll = MathMin(h1, MathMin(h2, h3)) - MathMax(l1, MathMax(l2, l3));
   if(ovAll < minOv)
      return false;

   // O(1) flip count from prefix array indexed chronologically by (Bars - 1 - shift)
   int idxOld = Bars - 1 - oldest;
   int idxNew = Bars - 1 - shiftEnd;
   int flips  = sslFlipPref[idxNew + 1] - sslFlipPref[idxOld];
   if(flips < MathMax(1, InpPostSpikeSWMinSslFlips))
      return false;

   outHi        = hi;
   outLo        = lo;
   outWidth     = width;
   outTopT      = topTouches;
   outBotT      = botTouches;
   outMidX      = midCrosses;
   outFlips     = flips;
   outInsidePct = insidePct;
   return true;
  }

// Fast O(N) 24h backfill: scans closed bars across last InpPostSpikeSWBackfillHours,
// detects EA-style SPIKE_END events, draws all PSW #1..#N waves, and seeds live state.
void BackfillPostSpikeSW24h()
  {
   g_pswBackfilled24h = true;
   if(!InpPostSpikeSWBackfill24h || IsOptimization())
      return;

   int emaPer = MathMax(20, InpEMA200Period);
   int perMin = MathMax(1, Period());
   int hrs    = MathMax(1, MathMin(72, InpPostSpikeSWBackfillHours));
   int winBars = (int)MathCeil((hrs * 60.0) / perMin);
   if(Bars < emaPer + 60)
      return;

   int warmBars = emaPer + 50;
   int totalBars = MathMin(Bars - 2, winBars + warmBars);
   if(totalBars < warmBars + 30)
      return;

   // Chronological arrays: idx=0 is oldest bar (shift = totalBars), idx=totalBars-1 is bar[1]
   int N = totalBars;
   double emaArr[];
   double atrArr[];
   int    flipPref[];
   int    sslArr[];
   ArrayResize(emaArr, N);
   ArrayResize(atrArr, N);
   ArrayResize(flipPref, N + 1);
   ArrayResize(sslArr, N);
   flipPref[0] = 0;

   double kEma   = 2.0 / (emaPer + 1.0);
   double trSum  = 0.0;
   int    sslP   = MathMax(2, SSLPeriod);
   double sumH   = 0.0, sumL = 0.0;
   int    curHlv = 0;

   for(int x = 0; x < N; x++)
     {
      int sh = totalBars - x; // sh: totalBars .. 1
      double c = Close[sh], h = High[sh], l = Low[sh];
      emaArr[x] = (x == 0) ? c : (c * kEma + emaArr[x - 1] * (1.0 - kEma));

      double prevC = (x == 0) ? c : Close[sh + 1];
      double tr = MathMax(h - l, MathMax(MathAbs(h - prevC), MathAbs(l - prevC)));
      if(x < 14)
        {
         trSum += tr;
         atrArr[x] = (x == 13) ? (trSum / 14.0) : tr;
        }
      else
         atrArr[x] = (atrArr[x - 1] * 13.0 + tr) / 14.0;

      sumH += h;
      sumL += l;
      if(x >= sslP)
        {
         sumH -= High[sh + sslP];
         sumL -= Low[sh + sslP];
        }
      int flip = 0;
      if(x >= sslP - 1)
        {
         double smaH = sumH / sslP;
         double smaL = sumL / sslP;
         int prevHlv = curHlv;
         if(c > smaH)      curHlv = 1;
         else if(c < smaL) curHlv = -1;
         if(prevHlv != 0 && curHlv != 0 && curHlv != prevHlv)
            flip = 1;
        }
      flipPref[x + 1] = flipPref[x] + flip;
      sslArr[x]       = curHlv;
     }

   // Detect EA-style spikes across [warmBars .. N-1]
   int      lb5m       = MathMax(1, (int)MathCeil(MathMax(1, InpType3SpikeVelocityLookbackM1) / (double)perMin));
   int      stepSec    = MathMax(60, InpType3SpikeVelocityLookbackM1 * 60);
   double   req5m      = (InpType3Spike5MinDistanceChange > 0.0) ? InpType3Spike5MinDistanceChange : 500.0;
   double   minEmaDist = (InpType3SpikeMinEmaDistUSD > 0.0) ? InpType3SpikeMinEmaDistUSD : 400.0;
   double   shockUSD   = (InpType3Spike1BarShockUSD > 0.0) ? InpType3Spike1BarShockUSD : 300.0;
   double   shockAtrM  = (InpType3Spike1BarAtrMult > 0.0) ? InpType3Spike1BarAtrMult : 3.0;
   double   endGap     = (InpType3Spike5MinEndMinStepGap > 0.0) ? InpType3Spike5MinEndMinStepGap : 50.0;

   int      spStartArr[];
   int      spEndArr[];
   int      spDirArr[];
   int      spCnt      = 0;

   int      st = 0, spDir = 0, spStartX = 0, lastEndX = -999;
   long     prevSlot = -1;
   double   stepStartA = 0.0, stepStartB = 0.0;
   datetime cutoffT = Time[0] - hrs * 3600;

   for(int x = MathMax(lb5m + 15, warmBars); x < N; x++)
     {
      int    sh    = totalBars - x;
      double c     = Close[sh];
      double o     = Open[sh];
      double e     = emaArr[x];
      double distA = (c > e) ? (c - e) : 0.0;
      double distB = (c < e) ? (e - c) : 0.0;

      int    sh5   = totalBars - (x - lb5m);
      double p5    = Close[sh5];
      double e5    = emaArr[x - lb5m];
      double dA5   = (p5 > e5) ? (p5 - e5) : 0.0;
      double dB5   = (p5 < e5) ? (e5 - p5) : 0.0;
      double rDA   = (distA > dA5) ? (distA - dA5) : 0.0;
      double rDB   = (distB > dB5) ? (distB - dB5) : 0.0;

      double req1      = MathMax(shockUSD, shockAtrM * atrArr[x - 1]);
      bool   flashBull = InpEnableType3Spike1BarShock && (distA >= shockUSD && (c - o) >= req1);
      bool   flashBear = InpEnableType3Spike1BarShock && (distB >= shockUSD && (o - c) >= req1);

      long   slot = (long)(((long)Time[sh]) / stepSec);
      bool   boundary = false;
      double gapA = 0.0, gapB = 0.0;
      if(prevSlot == -1)
        {
         prevSlot = slot;
         stepStartA = distA;
         stepStartB = distB;
        }
      else if(slot != prevSlot)
        {
         boundary = true;
         gapA = (distA > 0.0) ? (distA - stepStartA) : -stepStartA;
         gapB = (distB > 0.0) ? (distB - stepStartB) : -stepStartB;
         prevSlot = slot;
         stepStartA = distA;
         stepStartB = distB;
        }

      double liveGapA = (distA > 0.0) ? (distA - stepStartA) : 0.0;
      double liveGapB = (distB > 0.0) ? (distB - stepStartB) : 0.0;
      double bestA    = MathMax(rDA, MathMax(liveGapA, (boundary ? gapA : 0.0)));
      double bestB    = MathMax(rDB, MathMax(liveGapB, (boundary ? gapB : 0.0)));

      bool bullSig = (distA >= minEmaDist && bestA >= req5m) || flashBull;
      bool bearSig = (distB >= minEmaDist && bestB >= req5m) || flashBear;

      if(st == 0)
        {
         if((x - lastEndX) >= 2 && (bullSig || bearSig))
           {
            st       = 1;
            spDir    = bullSig ? 1 : -1;
            spStartX = x;
           }
        }
      else
        {
         bool endNow = false;
         if(spDir == 1 && MathAbs(c - e) < 100.0 && c <= e) endNow = true;
         if(spDir == -1 && MathAbs(c - e) < 100.0 && c >= e) endNow = true;
         if(boundary && (x - spStartX) >= lb5m)
           {
            if(spDir == 1 && gapA < endGap && rDA < req5m) endNow = true;
            if(spDir == -1 && gapB < endGap && rDB < req5m) endNow = true;
           }
         if(endNow)
           {
            if(Time[sh] >= cutoffT)
              {
               ArrayResize(spStartArr, spCnt + 1);
               ArrayResize(spEndArr,   spCnt + 1);
               ArrayResize(spDirArr,   spCnt + 1);
               spStartArr[spCnt] = spStartX;
               spEndArr[spCnt]   = x;
               spDirArr[spCnt]   = spDir;
               spCnt++;
              }
            st       = 0;
            lastEndX = x;
           }
        }
     }

   // Build a Bars-aligned flip prefix wrapper for EvalPostSpikeSWWindow (needs shift relative to Bars)
   int fullFlips[];
   ArrayResize(fullFlips, Bars + 1);
   ArrayInitialize(fullFlips, 0);
   int shiftOff = Bars - 1 - totalBars;
   for(int m = 0; m < N; m++)
     {
      int idxF = shiftOff + m;
      if(idxF >= 0 && idxF < Bars)
         fullFlips[idxF + 1] = flipPref[m + 1];
     }

   int      lb      = MathMax(15, InpPostSpikeSWLookbackBars);
   double   brkBuf  = MathMax(20.0, InpPostSpikeSWBreakBufferRaw);
   int      cdBars  = MathMax(0, InpPostSpikeSWCooldownBars);
   int      maxSec  = MathMax(1, InpPostSpikeSWMaxHours) * 3600;
   int      totWaves  = 0;
   int      totIcons  = 0;
   int      totWins   = 0;
   int      totLosses = 0;
   double   totNetUSD = 0.0;
   string   summary   = "";

   for(int s = 0; s < spCnt; s++)
     {
      int      endX     = spEndArr[s];
      int      endSh    = totalBars - endX;
      datetime sessEndT = Time[endSh];
      int      dir      = spDirArr[s];
      int      nextStartX = (s + 1 < spCnt) ? spStartArr[s + 1] : N;
      if(s == spCnt - 1 && st == 1)
         nextStartX = spStartX; // currently inside a new unended spike

      PostSpikeSWDrawSpikeEndMarker(sessEndT, dir, Close[endSh]);

      int      wCount = 0;
      bool     wAct   = false;
      double   wTop = 0.0, wBot = 0.0, wWidth = 0.0;
      datetime wStartT = 0;
      int      wTopT = 0, wBotT = 0, wMidX = 0, wFlips = 0;
      int      cdLeft = 0;
      bool     endedByEma = false;
      datetime wLastBuyT = 0, wLastSellT = 0;
      bool     wSigAct = false, wBuyPaused = false, wSellPaused = false;
      int      wSigSide = 0, wWins = 0, wLosses = 0;
      datetime wSigTime = 0;
      double   wSigEntry = 0.0, wSigTP = 0.0, wSigSL = 0.0, wSigAL = 0.0, wSigAH = 0.0, wNetUSD = 0.0;

      // LIVE 1055: Check EMA300 flip strictly starting at endX + 1 so pre-lb flips also close session immediately
      for(int x = endX + 1; x < nextStartX && x < N; x++)
        {
         int sh = totalBars - x;
         if(InpPostSpikeSWStopOnEmaFlip &&
            ((dir > 0 && Close[sh] <= emaArr[x]) || (dir < 0 && Close[sh] >= emaArr[x])))
           {
            endedByEma = true;
            if(wAct)
              {
               ResolvePostSpikeSWSignalOnBar(sessEndT, wCount, sh, wWidth, true,
                                             wSigAct, wSigSide, wSigTime, wSigEntry, wSigTP, wSigSL, wSigAL, wSigAH,
                                             wBuyPaused, wSellPaused, wWins, wLosses, wNetUSD, false);
               int dmE = (int)MathMax(0, (Time[sh] - wStartT) / 60);
               PostSpikeSWDrawWave(sessEndT, wCount, wStartT, Time[sh], wBot, wTop,
                                   wWidth, dmE, wFlips, wMidX,
                                   FormatPswWaveStatusTag("EMA_FLIP", wWins, wLosses, wBuyPaused, wSellPaused), false);
               totWins += wWins; totLosses += wLosses; totNetUSD += wNetUSD;
               wAct = false;
              }
            break;
           }
         if(x < endX + lb)
            continue;
         if(Time[sh] > sessEndT + maxSec)
           {
            if(wAct)
              {
               ResolvePostSpikeSWSignalOnBar(sessEndT, wCount, sh + 1, wWidth, true,
                                             wSigAct, wSigSide, wSigTime, wSigEntry, wSigTP, wSigSL, wSigAL, wSigAH,
                                             wBuyPaused, wSellPaused, wWins, wLosses, wNetUSD, false);
               int dm = (int)MathMax(0, (Time[sh + 1] - wStartT) / 60);
               PostSpikeSWDrawWave(sessEndT, wCount, wStartT, Time[sh + 1], wBot, wTop,
                                   wWidth, dm, wFlips, wMidX,
                                   FormatPswWaveStatusTag("EXPIRED", wWins, wLosses, wBuyPaused, wSellPaused), false);
               totWins += wWins; totLosses += wLosses; totNetUSD += wNetUSD;
               wAct = false;
              }
            break;
           }

         if(wAct)
           {
            bool isBrk = (Close[sh] > wTop + brkBuf || Close[sh] < wBot - brkBuf);
            ResolvePostSpikeSWSignalOnBar(sessEndT, wCount, sh, wWidth, isBrk,
                                          wSigAct, wSigSide, wSigTime, wSigEntry, wSigTP, wSigSL, wSigAL, wSigAH,
                                          wBuyPaused, wSellPaused, wWins, wLosses, wNetUSD, false);
            if(isBrk)
              {
               bool   brkUp  = (Close[sh] > wTop);
               bool   isCont = ((dir > 0 && brkUp) || (dir < 0 && !brkUp));
               string tag    = FormatPswWaveStatusTag((isCont ? "CONT" : "REV"), wWins, wLosses, wBuyPaused, wSellPaused);
               int    dm     = (int)MathMax(0, (Time[sh] - wStartT) / 60);
               PostSpikeSWDrawWave(sessEndT, wCount, wStartT, Time[sh], wBot, wTop,
                                   wWidth, dm, wFlips, wMidX, tag, false);
               totWins += wWins; totLosses += wLosses; totNetUSD += wNetUSD;
               wAct   = false;
               cdLeft = cdBars;
              }
            else
              {
               if(CheckAndDrawPostSpikeSWSignal(sessEndT, wCount, sh, wBot, wTop, wWidth, sslArr[x],
                                                wLastBuyT, wLastSellT,
                                                wSigAct, wSigSide, wSigTime, wSigEntry, wSigTP, wSigSL, wSigAL, wSigAH,
                                                wBuyPaused, wSellPaused, false) != 0)
                  totIcons++;
              }
            continue;
           }

         if(cdLeft > 0)
           {
            cdLeft--;
            continue;
           }

         double hi = 0.0, lo = 0.0, width = 0.0, inPct = 0.0;
         int    tT = 0, bT = 0, mX = 0, fl = 0;
         if(EvalPostSpikeSWWindow(sh, lb, fullFlips, hi, lo, width, tT, bT, mX, fl, inPct))
           {
            wCount++;
            totWaves++;
            wAct        = true;
            wTop        = NormalizeDouble(hi, Digits);
            wBot        = NormalizeDouble(lo, Digits);
            wWidth      = NormalizeDouble(width, Digits);
            wStartT     = Time[sh + lb - 1];
            wTopT       = tT;
            wBotT       = bT;
            wMidX       = mX;
            wFlips      = fl;
            wLastBuyT   = 0;
            wLastSellT  = 0;
            wSigAct     = false;
            wSigSide    = 0;
            wBuyPaused  = false;
            wSellPaused = false;
            wWins       = 0;
            wLosses     = 0;
            wNetUSD     = 0.0;
           }
        }

      // Finalize still-active wave at end of session window
      if(wAct)
        {
         int lastSh = MathMax(1, totalBars - MathMin(nextStartX - 1, N - 1));
         bool isCurrentLive = (!endedByEma && s == spCnt - 1 && st == 0 && (Time[0] - sessEndT) <= maxSec);
         if(!isCurrentLive)
            ResolvePostSpikeSWSignalOnBar(sessEndT, wCount, lastSh, wWidth, true,
                                          wSigAct, wSigSide, wSigTime, wSigEntry, wSigTP, wSigSL, wSigAL, wSigAH,
                                          wBuyPaused, wSellPaused, wWins, wLosses, wNetUSD, false);
         totWins += wWins; totLosses += wLosses; totNetUSD += wNetUSD;
         int  dm = (int)MathMax(0, (Time[lastSh] - wStartT) / 60);
         PostSpikeSWDrawWave(sessEndT, wCount, wStartT,
                             (isCurrentLive ? (Time[0] + Period() * 60 * 3) : Time[lastSh]),
                             wBot, wTop, wWidth, dm, wFlips, wMidX,
                             FormatPswWaveStatusTag((isCurrentLive ? "ACTIVE" : "END"), wWins, wLosses, wBuyPaused, wSellPaused),
                             isCurrentLive);

         if(isCurrentLive)
           {
            g_pswArmed             = true;
            g_pswArmedSpikeEndTime = sessEndT;
            g_pswSpikeDir          = dir;
            g_pswWaveCount         = wCount;
            g_pswActive            = true;
            g_pswTop               = wTop;
            g_pswBot               = wBot;
            g_pswWidth             = wWidth;
            g_pswStartTime         = wStartT;
            g_pswTopTouches        = wTopT;
            g_pswBotTouches        = wBotT;
            g_pswSslFlips          = wFlips;
            g_pswMidCrosses        = wMidX;
            g_pswCooldownLeft      = 0;
            g_pswLastSigBuyTime    = wLastBuyT;
            g_pswLastSigSellTime   = wLastSellT;
            g_pswSigActive         = wSigAct;
            g_pswSigSide           = wSigSide;
            g_pswSigTime           = wSigTime;
            g_pswSigEntry          = wSigEntry;
            g_pswSigTP             = wSigTP;
            g_pswSigSL             = wSigSL;
            g_pswSigAnchorLow      = wSigAL;
            g_pswSigAnchorHigh     = wSigAH;
            g_pswBuyPaused         = wBuyPaused;
            g_pswSellPaused        = wSellPaused;
            g_pswWaveWins          = wWins;
            g_pswWaveLosses        = wLosses;
            g_pswWaveNetUSD        = wNetUSD;
           }
        }
      else if(!endedByEma && s == spCnt - 1 && st == 0 && (Time[0] - sessEndT) <= maxSec)
        {
         g_pswArmed             = true;
         g_pswArmedSpikeEndTime = sessEndT;
         g_pswSpikeDir          = dir;
         g_pswWaveCount         = wCount;
         g_pswActive            = false;
         g_pswCooldownLeft      = cdLeft;
        }

      if(summary != "") summary += " | ";
      summary += StringFormat("%s %s:%dw%s",
                              TimeToString(sessEndT, TIME_MINUTES),
                              (dir > 0 ? "BULL" : "BEAR"), wCount,
                              (endedByEma ? "(EMA)" : ""));
     }

   double wr = (totWins + totLosses > 0) ? (100.0 * totWins / (totWins + totLosses)) : 0.0;
   LogEAEvent("INFO", "POST_SPIKE_SW_BACKFILL_24H",
              StringFormat("Backfilled %dh: %d spike(s), %d PSW wave(s), %d icon(s) | Verified %dW/%dL (WR=%.1f%% Net=%s$%.2f @ 0.01L) | %s",
                           hrs, spCnt, totWaves, totIcons, totWins, totLosses, wr,
                           (totNetUSD >= 0 ? "+" : ""), totNetUSD, (summary != "" ? summary : "none")));
  }

void UpdatePostSpikeSidewaysDetector()
  {
   if(!InpEnablePostSpikeSWDetector)
     {
      if(g_pswArmed || g_pswActive || g_pswBackfilled24h)
         ResetPostSpikeSWState(true);
      return;
     }

   // Run strictly once per new bar (zero per-tick overhead)
   if(Time[0] == g_pswLastScanBarTime)
      return;
   g_pswLastScanBarTime = Time[0];

   // One-shot 24h backfill on startup/reload (never runs in Optimization)
   if(!g_pswBackfilled24h && !IsOptimization() && Bars >= MathMax(20, InpEMA200Period) + 60)
      BackfillPostSpikeSW24h();

   // Rolling 24h visual retention cleanup
   int keepHrs = MathMax(1, MathMin(72, InpPostSpikeSWBackfillHours));
   PostSpikeSWPruneOldVisuals(Time[0] - keepHrs * 3600);

   // 1. Finish active session cleanly when a brand-new SPIKE_START occurs (keep <=24h history drawn!)
   if(s_spikeLifecycleState == 1 && s_lastSpikeSignalTime > 0 && s_lastSpikeSignalTime != g_pswLastSpikeStartTime)
     {
      if(g_pswActive)
        {
         ResolvePostSpikeSWSignalOnBar(g_pswArmedSpikeEndTime, g_pswWaveCount, 1, g_pswWidth, true,
                                       g_pswSigActive, g_pswSigSide, g_pswSigTime, g_pswSigEntry, g_pswSigTP, g_pswSigSL,
                                       g_pswSigAnchorLow, g_pswSigAnchorHigh, g_pswBuyPaused, g_pswSellPaused,
                                       g_pswWaveWins, g_pswWaveLosses, g_pswWaveNetUSD, true);
         int endDm = (int)MathMax(0, (Time[1] - g_pswStartTime) / 60);
         PostSpikeSWDrawWave(g_pswArmedSpikeEndTime, g_pswWaveCount, g_pswStartTime, Time[1],
                             g_pswBot, g_pswTop, g_pswWidth, endDm, g_pswSslFlips, g_pswMidCrosses,
                             FormatPswWaveStatusTag("NEW_SPK", g_pswWaveWins, g_pswWaveLosses, g_pswBuyPaused, g_pswSellPaused), false);
        }
      if(g_pswArmed || g_pswActive || g_pswWaveCount > 0)
         LogEAEvent("INFO", "POST_SPIKE_SW_RESET",
                    StringFormat("New SPIKE_START (dir=%+d) -> ended PSW session (%d wave(s), history kept %dh)",
                                 s_lastSpikeSignalDir, g_pswWaveCount, keepHrs));
      g_pswLastSpikeStartTime = s_lastSpikeSignalTime;
      g_pswArmed              = false;
      g_pswActive             = false;
      g_pswWaveCount          = 0;
      g_pswCooldownLeft       = 0;
      return;
     }

   // 2. Arm on every new SPIKE_END (guard against re-arming identical session already seeded by backfill)
   if(s_spikeLifecycleState >= 2 && s_lastSpikeEndTime > 0 && s_lastSpikeEndTime != g_pswArmedSpikeEndTime)
     {
      g_pswArmed             = true;
      g_pswArmedSpikeEndTime = s_lastSpikeEndTime;
      g_pswSpikeDir          = s_lastSpikeSignalDir;
      g_pswWaveCount         = 0;
      g_pswActive            = false;
      g_pswCooldownLeft      = 0;
      PostSpikeSWDrawSpikeEndMarker(g_pswArmedSpikeEndTime, g_pswSpikeDir, Close[1]);
      LogEAEvent("INFO", "POST_SPIKE_SW_ARMED",
                 StringFormat("Armed after SPIKE_END %s (dir=%s) | Max=%dh | Range=$%.0f-$%.0f lb=%d (detect/draw/log only)",
                              TimeToString(g_pswArmedSpikeEndTime, TIME_DATE|TIME_MINUTES),
                              (g_pswSpikeDir > 0 ? "BULL" : (g_pswSpikeDir < 0 ? "BEAR" : "UNK")),
                              MathMax(1, InpPostSpikeSWMaxHours),
                              InpPostSpikeSWMinWidthRaw, InpPostSpikeSWMaxWidthRaw,
                              MathMax(15, InpPostSpikeSWLookbackBars)));
     }

   if(!g_pswArmed)
      return;

   // 3A. LIVE 1055: Stop PSW cleanly when price crosses/flips EMA300 (same EMA area only, no flip)
   if(InpPostSpikeSWStopOnEmaFlip && g_pswSpikeDir != 0)
     {
      double ema1Psw = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 1);
      bool emaFlipped = (ema1Psw > 0.0) &&
                        ((g_pswSpikeDir > 0 && Close[1] <= ema1Psw) ||
                         (g_pswSpikeDir < 0 && Close[1] >= ema1Psw));
      if(emaFlipped)
        {
         if(g_pswActive)
           {
            ResolvePostSpikeSWSignalOnBar(g_pswArmedSpikeEndTime, g_pswWaveCount, 1, g_pswWidth, true,
                                          g_pswSigActive, g_pswSigSide, g_pswSigTime, g_pswSigEntry, g_pswSigTP, g_pswSigSL,
                                          g_pswSigAnchorLow, g_pswSigAnchorHigh, g_pswBuyPaused, g_pswSellPaused,
                                          g_pswWaveWins, g_pswWaveLosses, g_pswWaveNetUSD, true);
            int durMinE = (int)MathMax(0, (Time[1] - g_pswStartTime) / 60);
            PostSpikeSWDrawWave(g_pswArmedSpikeEndTime, g_pswWaveCount, g_pswStartTime, Time[1],
                                g_pswBot, g_pswTop, g_pswWidth, durMinE, g_pswSslFlips, g_pswMidCrosses,
                                FormatPswWaveStatusTag("EMA_FLIP", g_pswWaveWins, g_pswWaveLosses, g_pswBuyPaused, g_pswSellPaused), false);
           }
         LogEAEvent("INFO", "POST_SPIKE_SW_EMA_FLIP_END",
                    StringFormat("Closed %s session on EMA300 flip (Close[1]=%.2f vs EMA=%.2f) -> total PSW waves=%d",
                                 (g_pswSpikeDir > 0 ? "BULL" : "BEAR"), Close[1], ema1Psw, g_pswWaveCount));
         g_pswArmed  = false;
         g_pswActive = false;
         return;
        }
     }

   // 3. Stop tracking after InpPostSpikeSWMaxHours past SPIKE_END
   int maxSec = MathMax(1, InpPostSpikeSWMaxHours) * 3600;
   if(TimeCurrent() > g_pswArmedSpikeEndTime && (TimeCurrent() - g_pswArmedSpikeEndTime) > maxSec)
     {
      if(g_pswActive)
        {
         ResolvePostSpikeSWSignalOnBar(g_pswArmedSpikeEndTime, g_pswWaveCount, 1, g_pswWidth, true,
                                       g_pswSigActive, g_pswSigSide, g_pswSigTime, g_pswSigEntry, g_pswSigTP, g_pswSigSL,
                                       g_pswSigAnchorLow, g_pswSigAnchorHigh, g_pswBuyPaused, g_pswSellPaused,
                                       g_pswWaveWins, g_pswWaveLosses, g_pswWaveNetUSD, true);
         int durMin = (int)MathMax(0, (Time[1] - g_pswStartTime) / 60);
         PostSpikeSWDrawWave(g_pswArmedSpikeEndTime, g_pswWaveCount, g_pswStartTime, Time[1],
                             g_pswBot, g_pswTop, g_pswWidth, durMin, g_pswSslFlips, g_pswMidCrosses,
                             FormatPswWaveStatusTag("EXPIRED", g_pswWaveWins, g_pswWaveLosses, g_pswBuyPaused, g_pswSellPaused), false);
        }
      LogEAEvent("INFO", "POST_SPIKE_SW_WINDOW_END",
                 StringFormat("Reached %dh limit after SPIKE_END -> total PSW waves=%d",
                              MathMax(1, InpPostSpikeSWMaxHours), g_pswWaveCount));
      g_pswArmed  = false;
      g_pswActive = false;
      return;
     }

   // 4. If a wave is active, resolve any open signal FIRST, then extend/break or check next gated icon
   if(g_pswActive)
     {
      double brkBuf = MathMax(20.0, InpPostSpikeSWBreakBufferRaw);
      int    durMin = (int)MathMax(0, (Time[1] - g_pswStartTime) / 60);
      bool   isBrk  = (Close[1] > g_pswTop + brkBuf || Close[1] < g_pswBot - brkBuf);
      ResolvePostSpikeSWSignalOnBar(g_pswArmedSpikeEndTime, g_pswWaveCount, 1, g_pswWidth, isBrk,
                                    g_pswSigActive, g_pswSigSide, g_pswSigTime, g_pswSigEntry, g_pswSigTP, g_pswSigSL,
                                    g_pswSigAnchorLow, g_pswSigAnchorHigh, g_pswBuyPaused, g_pswSellPaused,
                                    g_pswWaveWins, g_pswWaveLosses, g_pswWaveNetUSD, true);
      if(isBrk)
        {
         bool   brkUp  = (Close[1] > g_pswTop);
         bool   isCont = ((g_pswSpikeDir > 0 && brkUp) || (g_pswSpikeDir < 0 && !brkUp));
         string tag    = FormatPswWaveStatusTag((g_pswSpikeDir == 0) ? (brkUp ? "UP" : "DN") : (isCont ? "CONT" : "REV"),
                                                g_pswWaveWins, g_pswWaveLosses, g_pswBuyPaused, g_pswSellPaused);
         PostSpikeSWDrawWave(g_pswArmedSpikeEndTime, g_pswWaveCount, g_pswStartTime, Time[1],
                             g_pswBot, g_pswTop, g_pswWidth, durMin, g_pswSslFlips, g_pswMidCrosses, tag, false);
         LogEAEvent("INFO", "POST_SPIKE_SW_BROKEN",
                    StringFormat("PSW #%d broken %s (%s) [%.2f - %.2f, W=$%.0f, %dm] Close[1]=%.2f | Buf=$%.0f",
                                 g_pswWaveCount, (brkUp ? "UP" : "DOWN"), tag,
                                 g_pswBot, g_pswTop, g_pswWidth, durMin, Close[1], brkBuf));
         g_pswActive       = false;
         g_pswCooldownLeft = MathMax(0, InpPostSpikeSWCooldownBars);
         return;
        }
      int liveSsl = InpPostSpikeSWRequireSSLDir ? GetPswSSLDir(1) : 0;
      int newSig  = CheckAndDrawPostSpikeSWSignal(g_pswArmedSpikeEndTime, g_pswWaveCount, 1, g_pswBot, g_pswTop, g_pswWidth, liveSsl,
                                                  g_pswLastSigBuyTime, g_pswLastSigSellTime,
                                                  g_pswSigActive, g_pswSigSide, g_pswSigTime, g_pswSigEntry, g_pswSigTP, g_pswSigSL,
                                                  g_pswSigAnchorLow, g_pswSigAnchorHigh, g_pswBuyPaused, g_pswSellPaused, true);
      if(newSig != 0)
         TryOpenPostSpikeSWOrder((newSig == 1), g_pswWaveCount, g_pswBot, g_pswTop, g_pswWidth, g_pswSigTP, g_pswSigSL);
      PostSpikeSWDrawWave(g_pswArmedSpikeEndTime, g_pswWaveCount, g_pswStartTime, Time[0] + Period() * 60 * 3,
                          g_pswBot, g_pswTop, g_pswWidth, durMin, g_pswSslFlips, g_pswMidCrosses,
                          FormatPswWaveStatusTag("ACTIVE", g_pswWaveWins, g_pswWaveLosses, g_pswBuyPaused, g_pswSellPaused), true);
      return;
     }

   // 5. Cooldown between distinct waves
   if(g_pswCooldownLeft > 0)
     {
      g_pswCooldownLeft--;
      return;
     }

   // 6. Scan rolling post-spike lookback window (strictly post-SPIKE_END bars, NO EMA300 angle gate)
   int lb = MathMax(15, InpPostSpikeSWLookbackBars);
   if(Bars < lb + 5 || Time[lb] < g_pswArmedSpikeEndTime)
      return;

   double minW = MathMax(60.0, InpPostSpikeSWMinWidthRaw);
   double maxW = MathMax(minW + 20.0, InpPostSpikeSWMaxWidthRaw);

   int hiIdx = iHighest(Symbol(), Period(), MODE_HIGH, lb, 1);
   int loIdx = iLowest(Symbol(), Period(), MODE_LOW, lb, 1);
   if(hiIdx < 1 || loIdx < 1)
      return;

   double hi    = High[hiIdx];
   double lo    = Low[loIdx];
   double width = hi - lo;
   if(width < minW || width > maxW)
      return;

   double mid      = (hi + lo) * 0.5;
   double edgeBand = MathMax(25.0, width * 0.25);
   double maxBarR  = width * MathMax(0.30, MathMin(0.95, InpPostSpikeSWMaxSingleBarPct));

   int topTouches = 0, botTouches = 0, midCrosses = 0, insideBodyCnt = 0;
   int lastTopBar = -99, lastBotBar = -99;
   int prevSide   = 0;
   for(int i = lb; i >= 1; i--)
     {
      if((High[i] - Low[i]) > maxBarR)
         return;
      if(Close[i] >= (lo + width * 0.08) && Close[i] <= (hi - width * 0.08))
         insideBodyCnt++;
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
      int curSide = (Close[i] > mid) ? 1 : ((Close[i] < mid) ? -1 : prevSide);
      if(prevSide != 0 && curSide != 0 && curSide != prevSide)
         midCrosses++;
      if(curSide != 0)
         prevSide = curSide;
     }

   double insidePct = (lb > 0) ? (100.0 * insideBodyCnt / lb) : 0.0;
   int    minTouch  = MathMax(2, InpPostSpikeSWMinEdgeTouches);
   int    minCross  = MathMax(2, InpPostSpikeSWMinMidCrosses);
   if(topTouches < minTouch || botTouches < minTouch || midCrosses < minCross || insidePct < 60.0)
      return;

   // 3-third horizontal overlap check
   int tSize = MathMax(5, lb / 3);
   int b1End = lb - tSize + 1;
   int b2End = b1End - tSize;
   if(b2End < 2) b2End = 2;
   double h1 = High[lb], l1 = Low[lb];
   for(int i1 = lb; i1 >= b1End; i1--) { if(High[i1] > h1) h1 = High[i1]; if(Low[i1] < l1) l1 = Low[i1]; }
   double h2 = High[b1End - 1], l2 = Low[b1End - 1];
   for(int i2 = b1End - 1; i2 >= b2End; i2--) { if(High[i2] > h2) h2 = High[i2]; if(Low[i2] < l2) l2 = Low[i2]; }
   double h3 = High[b2End - 1], l3 = Low[b2End - 1];
   for(int i3 = b2End - 1; i3 >= 1; i3--) { if(High[i3] > h3) h3 = High[i3]; if(Low[i3] < l3) l3 = Low[i3]; }
   double minOv = width * MathMax(0.25, MathMin(0.90, InpPostSpikeSWMinOverlapPct));
   double ovAll = MathMin(h1, MathMin(h2, h3)) - MathMax(l1, MathMax(l2, l3));
   if(ovAll < minOv)
      return;

   // Single-pass SSL(SSLPeriod) flip count inside lookback
   int sslFlips = 0;
   int sslStart = MathMin(lb + 10, Bars - SSLPeriod - 2);
   int curHlv   = 0;
   int prevHlv  = 0;
   for(int s = sslStart; s >= 1; s--)
     {
      double smaHi = iMA(Symbol(), Period(), SSLPeriod, 0, MODE_SMA, PRICE_HIGH, s);
      double smaLo = iMA(Symbol(), Period(), SSLPeriod, 0, MODE_SMA, PRICE_LOW,  s);
      if(Close[s] > smaHi)      curHlv = 1;
      else if(Close[s] < smaLo) curHlv = -1;
      if(s <= lb)
        {
         if(prevHlv != 0 && curHlv != 0 && curHlv != prevHlv)
            sslFlips++;
         if(curHlv != 0)
            prevHlv = curHlv;
        }
     }
   if(sslFlips < MathMax(1, InpPostSpikeSWMinSslFlips))
      return;

   g_pswWaveCount++;
   g_pswActive     = true;
   g_pswTop        = NormalizeDouble(hi, Digits);
   g_pswBot        = NormalizeDouble(lo, Digits);
   g_pswWidth      = NormalizeDouble(width, Digits);
   g_pswStartTime  = Time[lb];
   g_pswTopTouches = topTouches;
   g_pswBotTouches = botTouches;
   g_pswSslFlips        = sslFlips;
   g_pswMidCrosses      = midCrosses;
   g_pswLastSigBuyTime  = 0;
   g_pswLastSigSellTime = 0;
   g_pswSigActive       = false;
   g_pswSigSide         = 0;
   g_pswBuyPaused       = false;
   g_pswSellPaused      = false;
   g_pswWaveWins        = 0;
   g_pswWaveLosses      = 0;
   g_pswWaveNetUSD      = 0.0;

   int durMin = (int)MathMax(0, (Time[1] - g_pswStartTime) / 60);
   int sinceEndMin = (int)MathMax(0, (Time[0] - g_pswArmedSpikeEndTime) / 60);
   PostSpikeSWDrawWave(g_pswArmedSpikeEndTime, g_pswWaveCount, g_pswStartTime, Time[0] + Period() * 60 * 3,
                       g_pswBot, g_pswTop, g_pswWidth, durMin, g_pswSslFlips, g_pswMidCrosses, "ACTIVE", true);

   LogEAEvent("INFO", "POST_SPIKE_SW_DETECTED",
              StringFormat("PSW #%d [%.2f - %.2f, W=$%.0f] | +%dm post-SPIKE_END (%s) | T=%d B=%d F=%d X=%d In=%.0f%% (log/draw only)",
                           g_pswWaveCount, g_pswBot, g_pswTop, g_pswWidth, sinceEndMin,
                           (g_pswSpikeDir > 0 ? "BULL" : (g_pswSpikeDir < 0 ? "BEAR" : "UNK")),
                           g_pswTopTouches, g_pswBotTouches, g_pswSslFlips, g_pswMidCrosses, insidePct));
  }

void UpdateSidewaysBoxEngine()
  {
   // LIVE 1059: Keep zero-lookahead 4-pivot structure direction updated for SDW/PSW gates
   UpdateStruct4PState();

   // LIVE 1052: Dedicated $50-step profit ladder for open PSW_ orders (runs every tick)
   ManagePostSpikeSWOrders();

   // LIVE 1047: Independent post-spike sideways wave detector + LIVE 1051 orders
   UpdatePostSpikeSidewaysDetector();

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
