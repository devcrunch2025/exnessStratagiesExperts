//+------------------------------------------------------------------+
//| V_Small_DoubleLHLL.mqh                                           |
//| LIVE 1053: Double Lower-High/Lower-Low + EMA300 Rejection        |
//|            (& Bullish Double HL+HH Mirror)                       |
//| STRICTLY DISPLAY / DRAW / LOG ONLY — ZERO REAL ORDERS PLACED!    |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_DOUBLE_LHLL_MQH__
#define __V_SMALL_DOUBLE_LHLL_MQH__

#define LHLL_OBJ_PREFIX  "EA_LHLL_"
#define LHLL_OBJ_PREFIX4 "EA_LHLL4_"
#define LHLL_OBJ_PREFIX3 "EA_LHLL3_"
#define LHLL_MAX_PIVOTS  12
#define LHLL_MAX_OPEN    12

// Rolling ZigZag state (seeded on 24h backfill, stepped O(1) per new bar)
bool     g_lhllBackfilled24h         = false;
datetime g_lhllLastScanBarTime       = 0;
datetime g_lhllLastEmitPivTime       = 0;
datetime g_lhll4LastEmitPivTime      = 0;
datetime g_lhll3LastEmitPivTime      = 0;
datetime g_lhll3LastOrderEmaFlipTime = 0;
int      g_lhllZzDir            = 0;
datetime g_lhllZzExtTime        = 0;
double   g_lhllZzExtPx          = 0.0;
datetime g_lhllZzInitHiTime     = 0;
double   g_lhllZzInitHiPx       = 0.0;
datetime g_lhllZzInitLoTime     = 0;
double   g_lhllZzInitLoPx       = 0.0;

int      g_lhllPivCount         = 0;
int      g_lhllPivType[LHLL_MAX_PIVOTS];
datetime g_lhllPivTime[LHLL_MAX_PIVOTS];
double   g_lhllPivPx[LHLL_MAX_PIVOTS];

// Open signals pending outcome verification (display only)
bool     g_lhllOpenAct[LHLL_MAX_OPEN];
int      g_lhllOpenSide[LHLL_MAX_OPEN];
datetime g_lhllOpenConfTime[LHLL_MAX_OPEN];
double   g_lhllOpenEntry[LHLL_MAX_OPEN];
double   g_lhllOpenTP[LHLL_MAX_OPEN];
double   g_lhllOpenSL[LHLL_MAX_OPEN];
double   g_lhllOpenAnchorLow[LHLL_MAX_OPEN];
double   g_lhllOpenAnchorHigh[LHLL_MAX_OPEN];
double   g_lhllOpenNeck[LHLL_MAX_OPEN];
double   g_lhllOpenDrop[LHLL_MAX_OPEN];
double   g_lhllOpenBncPct[LHLL_MAX_OPEN];
bool     g_lhllOpenIs4P[LHLL_MAX_OPEN];

void LHLLDeleteVisuals()
  {
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      if(StringFind(nm, LHLL_OBJ_PREFIX, 0) == 0 || StringFind(nm, LHLL_OBJ_PREFIX4, 0) == 0 || StringFind(nm, LHLL_OBJ_PREFIX3, 0) == 0)
         ObjectDelete(0, nm);
     }
  }

void LHLLPruneOldVisuals(datetime cutoffTime)
  {
   if(cutoffTime <= 0)
      return;
   string pfx  = LHLL_OBJ_PREFIX + "S";
   string pfx4 = LHLL_OBJ_PREFIX4 + "S";
   string pfx3 = LHLL_OBJ_PREFIX3 + "S";
   int    pLen = StringLen(pfx);
   int    p4Ln = StringLen(pfx4);
   int    p3Ln = StringLen(pfx3);
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      int startIdx = -1;
      if(StringFind(nm, pfx, 0) == 0)       startIdx = pLen;
      else if(StringFind(nm, pfx4, 0) == 0) startIdx = p4Ln;
      else if(StringFind(nm, pfx3, 0) == 0) startIdx = p3Ln;
      else continue;
      int us = StringFind(nm, "_", startIdx);
      if(us <= startIdx)
         continue;
      datetime sigT = (datetime)StringToInteger(StringSubstr(nm, startIdx, us - startIdx));
      if(sigT > 0 && sigT < cutoffTime)
         ObjectDelete(0, nm);
     }
  }

void ResetDoubleLHLLState(bool deleteObjs = true)
  {
   g_lhllBackfilled24h   = false;
   g_lhllLastScanBarTime = 0;
   g_lhllLastEmitPivTime       = 0;
   g_lhll4LastEmitPivTime      = 0;
   g_lhll3LastEmitPivTime      = 0;
   g_lhll3LastOrderEmaFlipTime = 0;
   g_lhllZzDir           = 0;
   g_lhllZzExtTime       = 0;
   g_lhllZzExtPx         = 0.0;
   g_lhllZzInitHiTime    = 0;
   g_lhllZzInitHiPx      = 0.0;
   g_lhllZzInitLoTime    = 0;
   g_lhllZzInitLoPx      = 0.0;
   g_lhllPivCount        = 0;
   for(int i = 0; i < LHLL_MAX_OPEN; i++)
      g_lhllOpenAct[i] = false;
   if(deleteObjs)
      LHLLDeleteVisuals();
  }

void LHLLPushPivot(int pType, datetime pTime, double pPx)
  {
   if(g_lhllPivCount >= LHLL_MAX_PIVOTS)
     {
      for(int k = 1; k < LHLL_MAX_PIVOTS; k++)
        {
         g_lhllPivType[k - 1] = g_lhllPivType[k];
         g_lhllPivTime[k - 1] = g_lhllPivTime[k];
         g_lhllPivPx[k - 1]   = g_lhllPivPx[k];
        }
      g_lhllPivCount = LHLL_MAX_PIVOTS - 1;
     }
   g_lhllPivType[g_lhllPivCount] = pType;
   g_lhllPivTime[g_lhllPivCount] = pTime;
   g_lhllPivPx[g_lhllPivCount]   = pPx;
   g_lhllPivCount++;
  }

void LHLLDrawLine(string nm, datetime t1, double p1, datetime t2, double p2, color clr, int style, int width, string tip)
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectMove(0, nm, 0, t1, p1);
   ObjectMove(0, nm, 1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, style);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, tip);
  }

void LHLLDrawText(string nm, datetime t, double px, string txt, color clr, int anchor, int fontSize, string tip)
  {
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_TEXT, 0, t, px);
   ObjectMove(0, nm, 0, t, px);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, nm, OBJPROP_BACK, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, tip);
  }

void LHLLRenderEntryMarker(datetime confTime, bool isSell, double anchorLow, double anchorHigh,
                           int status, double entryPx, double tpPx, double slPx, double exitPx,
                           double netUSD, double neckPx, double dropRaw, double bncPct)
  {
   if(!InpLHLLShowVisuals || IsOptimization() || confTime <= 0)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   string pfx  = StringFormat("%sS%d_", LHLL_OBJ_PREFIX, (int)confTime);
   double gap  = MathMax(Point * 80.0, MathMax(45.0, dropRaw * 0.16));
   double pxA  = isSell ? (anchorHigh + gap) : (anchorLow - gap);
   double pxT  = isSell ? (anchorHigh + gap * 2.6) : (anchorLow - gap * 2.6);
   int    code = isSell ? 234 : 233;

   color  clr  = isSell ? clrOrangeRed : clrAqua;
   string tag  = isSell ? "LH2 SELL" : "HL2 BUY";
   string stTx = "OPEN";
   if(status == 1)
     {
      clr  = clrLime;
      tag  = StringFormat("%s WIN %s$%.2f", (isSell ? "SELL" : "BUY"), (netUSD >= 0 ? "+" : ""), netUSD);
      stTx = "WIN";
     }
   else if(status == -1)
     {
      clr  = clrRed;
      tag  = StringFormat("%s LOSS %s$%.2f", (isSell ? "SELL" : "BUY"), (netUSD >= 0 ? "+" : ""), netUSD);
      stTx = "LOSS";
     }
   else if(status == 2)
     {
      clr  = clrSilver;
      tag  = StringFormat("%s= $0.00", (isSell ? "SELL" : "BUY"));
      stTx = "FLAT";
     }

   string tip = StringFormat("%s [%s] | Entry=%.2f TP=%.2f SL=%.2f Neck=%.2f Drop=$%.0f Bnc=%.0f%%%s | %s [DISPLAY ONLY - NO ORDERS]",
                             (isSell ? "DOUBLE LH+LL SELL" : "DOUBLE HL+HH BUY"),
                             stTx, entryPx, tpPx, slPx, neckPx, dropRaw, bncPct * 100.0,
                             (status != 0 ? StringFormat(" -> Exit=%.2f (%s$%.2f @ 0.01L incl $6.40 sp)", exitPx, (netUSD >= 0 ? "+" : ""), netUSD) : ""),
                             TimeToString(confTime, TIME_DATE|TIME_MINUTES));

   string arrNm = pfx + "ARR";
   if(ObjectFind(0, arrNm) < 0)
      ObjectCreate(0, arrNm, OBJ_ARROW, 0, confTime, pxA);
   ObjectMove(0, arrNm, 0, confTime, pxA);
   ObjectSetInteger(0, arrNm, OBJPROP_ARROWCODE, code);
   ObjectSetInteger(0, arrNm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, arrNm, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, arrNm, OBJPROP_ANCHOR, isSell ? ANCHOR_BOTTOM : ANCHOR_TOP);
   ObjectSetInteger(0, arrNm, OBJPROP_BACK, false);
   ObjectSetInteger(0, arrNm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, arrNm, OBJPROP_HIDDEN, true);
   ObjectSetString(0, arrNm, OBJPROP_TOOLTIP, tip);

   LHLLDrawText(pfx + "LBL", confTime, pxT, tag, clr, isSell ? ANCHOR_LOWER : ANCHOR_UPPER, 8, tip);
  }

void LHLLDrawPattern(datetime confTime, bool isSell,
                     datetime t0, double p0, datetime t1, double p1,
                     datetime t2, double p2, datetime t3, double p3,
                     datetime t4, double p4,
                     double entryPx, double tpPx, double slPx,
                     double anchorLow, double anchorHigh, double dropRaw, double bncPct)
  {
   if(!InpLHLLShowVisuals || IsOptimization() || confTime <= 0)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
     {
      LHLLDeleteVisuals();
      return;
     }

   string pfx    = StringFormat("%sS%d_", LHLL_OBJ_PREFIX, (int)confTime);
   color  lnClr  = isSell ? clrOrangeRed : clrSpringGreen;
   string tip    = StringFormat("%s | %s %.0f->%.0f->%.0f->%.0f->%.0f | Drop=$%.0f Bnc=%.0f%% [DISPLAY ONLY - NO ORDERS]",
                                (isSell ? "DOUBLE LH+LL (SELL)" : "DOUBLE HL+HH (BUY)"),
                                (isSell ? "H0" : "L0"), p0, p1, p2, p3, p4, dropRaw, bncPct * 100.0);

   // 4 connected zigzag segments: H0->L0->H1->L1->H2 (or mirror L0->H0->L1->H1->L2)
   LHLLDrawLine(pfx + "SEG0", t0, p0, t1, p1, lnClr, STYLE_SOLID, 2, tip);
   LHLLDrawLine(pfx + "SEG1", t1, p1, t2, p2, lnClr, STYLE_SOLID, 2, tip);
   LHLLDrawLine(pfx + "SEG2", t2, p2, t3, p3, lnClr, STYLE_SOLID, 2, tip);
   LHLLDrawLine(pfx + "SEG3", t3, p3, t4, p4, lnClr, STYLE_SOLID, 2, tip);

   // Dotted gold neckline at L1 (SELL target ref) / H1 (BUY target ref)
   datetime neckEnd = confTime + MathMax(60, Period() * 60) * 15;
   LHLLDrawLine(pfx + "NECK", t3, p3, neckEnd, p3, clrGold, STYLE_DOT, 1,
                StringFormat("%s Neckline @ %.2f [DISPLAY ONLY]", (isSell ? "LH2 L1" : "HL2 H1"), p3));

   // Small pivot labels
   double pad = MathMax(Point * 40.0, 22.0);
   LHLLDrawText(pfx + "P0", t0, p0 + (isSell ? pad : -pad), (isSell ? "H0" : "L0"), lnClr, isSell ? ANCHOR_LOWER : ANCHOR_UPPER, 7, tip);
   LHLLDrawText(pfx + "P1", t1, p1 + (isSell ? -pad : pad), (isSell ? "L0" : "H0"), lnClr, isSell ? ANCHOR_UPPER : ANCHOR_LOWER, 7, tip);
   LHLLDrawText(pfx + "P2", t2, p2 + (isSell ? pad : -pad), (isSell ? "H1" : "L1"), lnClr, isSell ? ANCHOR_LOWER : ANCHOR_UPPER, 7, tip);
   LHLLDrawText(pfx + "P3", t3, p3 + (isSell ? -pad : pad), (isSell ? "L1" : "H1"), clrGold, isSell ? ANCHOR_UPPER : ANCHOR_LOWER, 7, tip);
   LHLLDrawText(pfx + "P4", t4, p4 + (isSell ? pad : -pad), (isSell ? "H2" : "L2"), lnClr, isSell ? ANCHOR_LOWER : ANCHOR_UPPER, 7, tip);

   // Initial OPEN marker (yellow / side color; updated to Lime WIN / Red LOSS once verified)
   LHLLRenderEntryMarker(confTime, isSell, anchorLow, anchorHigh, 0, entryPx, tpPx, slPx, 0.0, 0.0, p3, dropRaw, bncPct);
  }

// Step ZigZag by one closed bar; returns true if a NEW pivot was just confirmed
bool LHLLStepZigZagBar(datetime bt, double hi, double lo, double cl, double revRaw)
  {
   if(g_lhllZzDir == 0)
     {
      if(g_lhllZzInitHiPx <= 0.0 || hi > g_lhllZzInitHiPx) { g_lhllZzInitHiPx = hi; g_lhllZzInitHiTime = bt; }
      if(g_lhllZzInitLoPx <= 0.0 || lo < g_lhllZzInitLoPx) { g_lhllZzInitLoPx = lo; g_lhllZzInitLoTime = bt; }
      if((g_lhllZzInitHiPx - g_lhllZzInitLoPx) >= revRaw)
        {
         if(g_lhllZzInitHiTime > g_lhllZzInitLoTime)
           {
            LHLLPushPivot(-1, g_lhllZzInitLoTime, g_lhllZzInitLoPx);
            g_lhllZzDir = 1; g_lhllZzExtTime = g_lhllZzInitHiTime; g_lhllZzExtPx = g_lhllZzInitHiPx;
           }
         else
           {
            LHLLPushPivot(1, g_lhllZzInitHiTime, g_lhllZzInitHiPx);
            g_lhllZzDir = -1; g_lhllZzExtTime = g_lhllZzInitLoTime; g_lhllZzExtPx = g_lhllZzInitLoPx;
           }
         return true;
        }
      return false;
     }
   if(g_lhllZzDir == 1)
     {
      if(hi >= g_lhllZzExtPx) { g_lhllZzExtPx = hi; g_lhllZzExtTime = bt; return false; }
      if((g_lhllZzExtPx - lo) >= revRaw)
        {
         LHLLPushPivot(1, g_lhllZzExtTime, g_lhllZzExtPx);
         g_lhllZzDir = -1; g_lhllZzExtTime = bt; g_lhllZzExtPx = lo;
         return true;
        }
      return false;
     }
   if(lo <= g_lhllZzExtPx) { g_lhllZzExtPx = lo; g_lhllZzExtTime = bt; return false; }
   if((hi - g_lhllZzExtPx) >= revRaw)
     {
      LHLLPushPivot(-1, g_lhllZzExtTime, g_lhllZzExtPx);
      g_lhllZzDir = 1; g_lhllZzExtTime = bt; g_lhllZzExtPx = hi;
      return true;
     }
   return false;
  }

// Diagnostic counters for 24h backfill (shows exact filter breakdown in LHLL_BACKFILL_24H log)
int      g_lhllDiagPivots = 0;
int      g_lhllDiagShape  = 0;
int      g_lhllDiagRejDrop = 0;
int      g_lhllDiagRejBnc  = 0;
int      g_lhllDiagRejEma  = 0;
int      g_lhllDiagRejNeck = 0;

// Check last 5 pivots for Double LH+LL (+EMA300 rej) SELL or Double HL+HH (+EMA300 rej) BUY
// Returns: -1 = SELL detected, +1 = BUY detected, 0 = none
int LHLLCheckPatternAtConfirm(double emaAtP4, double emaAtConf, double confClose,
                              double &outDrop, double &outBncPct)
  {
   outDrop = 0.0;
   outBncPct = 0.0;
   if(g_lhllPivCount < 5)
      return 0;

   int i4 = g_lhllPivCount - 1; // newest confirmed pivot (H2 or L2)
   int i3 = i4 - 1;             // L1 or H1
   int i2 = i4 - 2;             // H1 or L1
   int i1 = i4 - 3;             // L0 or H0
   int i0 = i4 - 4;             // H0 or L0

   if(g_lhllPivTime[i4] == g_lhllLastEmitPivTime)
      return 0;

   double minDrop = MathMax(50.0, InpLHLLMinDropRaw);
   double maxDrop = MathMax(minDrop + 50.0, InpLHLLMaxDropRaw);
   double minBnc  = MathMax(0.15, MathMin(0.85, InpLHLLMinBouncePct));
   double maxBnc  = MathMax(minBnc + 0.05, MathMin(0.95, InpLHLLMaxBouncePct));
   double emaBand = MathMax(10.0, InpLHLLEmaTouchBandRaw);

   // Bearish: H0(1) -> L0(-1) -> H1(1) -> L1(-1) -> H2(1)
   if(g_lhllPivType[i0] == 1 && g_lhllPivType[i1] == -1 && g_lhllPivType[i2] == 1 &&
      g_lhllPivType[i3] == -1 && g_lhllPivType[i4] == 1)
     {
      double H0 = g_lhllPivPx[i0], L0 = g_lhllPivPx[i1], H1 = g_lhllPivPx[i2];
      double L1 = g_lhllPivPx[i3], H2 = g_lhllPivPx[i4];
      if(H0 > H1 && H1 > H2 && L1 < L0)
        {
         g_lhllDiagShape++;
         double drop = H1 - L1;
         double bnc  = H2 - L1;
         if(drop < minDrop || drop > maxDrop || bnc <= 0.0) { g_lhllDiagRejDrop++; return 0; }
         double bncPct = bnc / drop;
         if(bncPct < minBnc || bncPct > maxBnc) { g_lhllDiagRejBnc++; return 0; }
         bool emaOk = !InpLHLLRequireEMA300Rej || (emaAtP4 > 0.0 && emaAtConf > 0.0 && H2 >= emaAtP4 - emaBand && confClose <= emaAtConf);
         if(!emaOk) { g_lhllDiagRejEma++; return 0; }
         if(!InpLHLLAllowNeckBreakConfirm && confClose <= L1) { g_lhllDiagRejNeck++; return 0; }
         g_lhllLastEmitPivTime = g_lhllPivTime[i4];
         outDrop = drop; outBncPct = bncPct;
         return -1;
        }
     }

   // Bullish mirror: L0(-1) -> H0(1) -> L1(-1) -> H1(1) -> L2(-1)
   if(g_lhllPivType[i0] == -1 && g_lhllPivType[i1] == 1 && g_lhllPivType[i2] == -1 &&
      g_lhllPivType[i3] == 1 && g_lhllPivType[i4] == -1)
     {
      double L0 = g_lhllPivPx[i0], H0 = g_lhllPivPx[i1], L1 = g_lhllPivPx[i2];
      double H1 = g_lhllPivPx[i3], L2 = g_lhllPivPx[i4];
      if(L0 < L1 && L1 < L2 && H1 > H0)
        {
         g_lhllDiagShape++;
         double rise = H1 - L1;
         double pb   = H1 - L2;
         if(rise < minDrop || rise > maxDrop || pb <= 0.0) { g_lhllDiagRejDrop++; return 0; }
         double pbPct = pb / rise;
         if(pbPct < minBnc || pbPct > maxBnc) { g_lhllDiagRejBnc++; return 0; }
         bool emaOk = !InpLHLLRequireEMA300Rej || (emaAtP4 > 0.0 && emaAtConf > 0.0 && L2 <= emaAtP4 + emaBand && confClose >= emaAtConf);
         if(!emaOk) { g_lhllDiagRejEma++; return 0; }
         if(!InpLHLLAllowNeckBreakConfirm && confClose >= H1) { g_lhllDiagRejNeck++; return 0; }
         g_lhllLastEmitPivTime = g_lhllPivTime[i4];
         outDrop = rise; outBncPct = pbPct;
         return 1;
        }
     }

   return 0;
  }

// LIVE 1058: Draw extra 4-pivot L1->H1->L2->H2 (+EMA300) pattern — DISTINCT dotted Magenta/Cyan, DISPLAY ONLY!
void LHLL4RenderEntryMarker(datetime confTime, bool isSell, double anchorLow, double anchorHigh,
                            int status, double entryPx, double tpPx, double slPx, double exitPx,
                            double netUSD, double neckPx, double dropRaw, double bncPct)
  {
   if(!InpLHLLShowVisuals || !InpLHLL4ShowDisplayOnly || IsOptimization() || confTime <= 0)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   string pfx  = StringFormat("%sS%d_", LHLL_OBJ_PREFIX4, (int)confTime);
   double gap  = MathMax(Point * 70.0, MathMax(40.0, dropRaw * 0.14));
   double pxA  = isSell ? (anchorHigh + gap) : (anchorLow - gap);
   double pxT  = isSell ? (anchorHigh + gap * 2.2) : (anchorLow - gap * 2.2);
   int    code = isSell ? 242 : 241; // Hollow/thin arrows (distinct from solid 5-pivot 234/233)

   color  clr  = isSell ? clrMagenta : clrCyan;
   string tag  = isSell ? "4P-S" : "4P-B";
   string stTx = "OPEN";
   if(status == 1)
     {
      clr  = clrLime;
      tag  = StringFormat("4P-%s W %s$%.2f", (isSell ? "S" : "B"), (netUSD >= 0 ? "+" : ""), netUSD);
      stTx = "WIN";
     }
   else if(status == -1)
     {
      clr  = clrTomato;
      tag  = StringFormat("4P-%s L %s$%.2f", (isSell ? "S" : "B"), (netUSD >= 0 ? "+" : ""), netUSD);
      stTx = "LOSS";
     }
   else if(status == 2)
     {
      clr  = clrSilver;
      tag  = StringFormat("4P-%s= $0", (isSell ? "S" : "B"));
      stTx = "FLAT";
     }

   string tip = StringFormat("4-PIVOT %s [%s] | Entry=%.2f TP=%.2f SL=%.2f Drop=$%.0f Bnc=%.0f%%%s | %s [DISPLAY ONLY - NO REAL ORDERS]",
                             (isSell ? "L1->H1->L2->H2 SELL" : "H1->L1->H2->L2 BUY"),
                             stTx, entryPx, tpPx, slPx, dropRaw, bncPct * 100.0,
                             (status != 0 ? StringFormat(" -> Exit=%.2f (%s$%.2f @ 0.01L)", exitPx, (netUSD >= 0 ? "+" : ""), netUSD) : ""),
                             TimeToString(confTime, TIME_DATE|TIME_MINUTES));

   string arrNm = pfx + "ARR";
   if(ObjectFind(0, arrNm) < 0)
      ObjectCreate(0, arrNm, OBJ_ARROW, 0, confTime, pxA);
   ObjectMove(0, arrNm, 0, confTime, pxA);
   ObjectSetInteger(0, arrNm, OBJPROP_ARROWCODE, code);
   ObjectSetInteger(0, arrNm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, arrNm, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, arrNm, OBJPROP_ANCHOR, isSell ? ANCHOR_BOTTOM : ANCHOR_TOP);
   ObjectSetInteger(0, arrNm, OBJPROP_BACK, false);
   ObjectSetInteger(0, arrNm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, arrNm, OBJPROP_HIDDEN, true);
   ObjectSetString(0, arrNm, OBJPROP_TOOLTIP, tip);

   LHLLDrawText(pfx + "LBL", confTime, pxT, tag, clr, isSell ? ANCHOR_LOWER : ANCHOR_UPPER, 7, tip);
  }

void LHLL4DrawPattern(datetime confTime, bool isSell,
                      datetime t1, double p1, datetime t2, double p2,
                      datetime t3, double p3, datetime t4, double p4,
                      double entryPx, double tpPx, double slPx,
                      double anchorLow, double anchorHigh, double dropRaw, double bncPct)
  {
   if(!InpLHLLShowVisuals || !InpLHLL4ShowDisplayOnly || IsOptimization() || confTime <= 0)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   string pfx   = StringFormat("%sS%d_", LHLL_OBJ_PREFIX4, (int)confTime);
   color  lnClr = isSell ? clrMagenta : clrCyan;
   string tip   = StringFormat("4-PIVOT %s | %.0f->%.0f->%.0f->%.0f | Drop=$%.0f Bnc=%.0f%% [DISPLAY ONLY - NO REAL ORDERS]",
                               (isSell ? "SELL (L1->H1->L2->H2)" : "BUY (H1->L1->H2->L2)"),
                               p1, p2, p3, p4, dropRaw, bncPct * 100.0);

   LHLLDrawLine(pfx + "S1", t1, p1, t2, p2, lnClr, STYLE_DOT, 1, tip);
   LHLLDrawLine(pfx + "S2", t2, p2, t3, p3, lnClr, STYLE_DOT, 1, tip);
   LHLLDrawLine(pfx + "S3", t3, p3, t4, p4, lnClr, STYLE_DOT, 1, tip);

   LHLL4RenderEntryMarker(confTime, isSell, anchorLow, anchorHigh, 0, entryPx, tpPx, slPx, 0.0, 0.0, p3, dropRaw, bncPct);
  }

// Check last 4 pivots for L1->H1->L2(<L1)->H2(<H1) SELL or mirror H1->L1->H2(>H1)->L2(>L1) BUY (+Drop/Bnc/EMA300)
// Skips duplicates that already fired 5-pivot LIVE 1057 on the same pivot time.
int LHLL4CheckPatternAtConfirm(double emaAtP4, double emaAtConf, double confClose,
                               double &outDrop, double &outBncPct)
  {
   outDrop = 0.0;
   outBncPct = 0.0;
   if(!InpLHLL4ShowDisplayOnly || g_lhllPivCount < 4)
      return 0;

   int i4 = g_lhllPivCount - 1;
   int i3 = i4 - 1;
   int i2 = i4 - 2;
   int i1 = i4 - 3;

   if(g_lhllPivTime[i4] == g_lhllLastEmitPivTime || g_lhllPivTime[i4] == g_lhll4LastEmitPivTime)
      return 0;

   double minDrop = MathMax(50.0, InpLHLLMinDropRaw);
   double maxDrop = MathMax(minDrop + 50.0, InpLHLLMaxDropRaw);
   double minBnc  = MathMax(0.15, MathMin(0.85, InpLHLLMinBouncePct));
   double maxBnc  = MathMax(minBnc + 0.05, MathMin(0.95, InpLHLLMaxBouncePct));
   double emaBand = MathMax(10.0, InpLHLLEmaTouchBandRaw);

   // Bearish 4-pivot: L1(-1) -> H1(1) -> L2(-1 < L1) -> H2(1 < H1)
   if(g_lhllPivType[i1] == -1 && g_lhllPivType[i2] == 1 &&
      g_lhllPivType[i3] == -1 && g_lhllPivType[i4] == 1)
     {
      double L1 = g_lhllPivPx[i1], H1 = g_lhllPivPx[i2], L2 = g_lhllPivPx[i3], H2 = g_lhllPivPx[i4];
      double drop = H1 - L2;
      double bnc  = H2 - L2;
      if(L2 < L1 && H2 < H1 && drop >= minDrop && drop <= maxDrop && bnc > 0.0)
        {
         double bncPct = bnc / drop;
         bool emaOk = !InpLHLLRequireEMA300Rej || (emaAtP4 > 0.0 && emaAtConf > 0.0 && H2 >= emaAtP4 - emaBand && confClose <= emaAtConf);
         if(bncPct >= minBnc && bncPct <= maxBnc && emaOk && (InpLHLLAllowNeckBreakConfirm || confClose > L2))
           {
            g_lhll4LastEmitPivTime = g_lhllPivTime[i4];
            outDrop = drop; outBncPct = bncPct;
            return -1;
           }
        }
     }

   // Bullish 4-pivot mirror: H1(1) -> L1(-1) -> H2(1 > H1) -> L2(-1 > L1)
   if(g_lhllPivType[i1] == 1 && g_lhllPivType[i2] == -1 &&
      g_lhllPivType[i3] == 1 && g_lhllPivType[i4] == -1)
     {
      double H1 = g_lhllPivPx[i1], L1 = g_lhllPivPx[i2], H2 = g_lhllPivPx[i3], L2 = g_lhllPivPx[i4];
      double rise = H2 - L1;
      double pb   = H2 - L2;
      if(H2 > H1 && L2 > L1 && rise >= minDrop && rise <= maxDrop && pb > 0.0)
        {
         double pbPct = pb / rise;
         bool emaOk = !InpLHLLRequireEMA300Rej || (emaAtP4 > 0.0 && emaAtConf > 0.0 && L2 <= emaAtP4 + emaBand && confClose >= emaAtConf);
         if(pbPct >= minBnc && pbPct <= maxBnc && emaOk && (InpLHLLAllowNeckBreakConfirm || confClose < H2))
           {
            g_lhll4LastEmitPivTime = g_lhllPivTime[i4];
            outDrop = rise; outBncPct = pbPct;
            return 1;
           }
        }
     }

   return 0;
  }

void LHLLRegisterOpen(int side, datetime confTime, double entryPx, double tpPx, double slPx,
                      double aLow, double aHigh, double neckPx, double dropRaw, double bncPct, bool is4P = false)
  {
   int slot = -1;
   for(int i = 0; i < LHLL_MAX_OPEN; i++)
      if(!g_lhllOpenAct[i]) { slot = i; break; }
   if(slot < 0) slot = 0;

   g_lhllOpenAct[slot]        = true;
   g_lhllOpenSide[slot]       = side;
   g_lhllOpenConfTime[slot]   = confTime;
   g_lhllOpenEntry[slot]      = entryPx;
   g_lhllOpenTP[slot]         = tpPx;
   g_lhllOpenSL[slot]         = slPx;
   g_lhllOpenAnchorLow[slot]  = aLow;
   g_lhllOpenAnchorHigh[slot] = aHigh;
   g_lhllOpenNeck[slot]       = neckPx;
   g_lhllOpenDrop[slot]       = dropRaw;
   g_lhllOpenBncPct[slot]     = bncPct;
   g_lhllOpenIs4P[slot]       = is4P;
  }

void LHLLVerifyOpenSlots(datetime barTime, double barHi, double barLo, double barCl,
                         int &ioWins, int &ioLosses, double &ioNetUSD, bool logLive)
  {
   if(!InpLHLLVerifyOutcomes)
      return;
   const double spreadRaw = 6.40;
   const int    maxSec    = 360 * 60; // 6h timeout

   for(int i = 0; i < LHLL_MAX_OPEN; i++)
     {
      if(!g_lhllOpenAct[i])
         continue;
      int    side   = g_lhllOpenSide[i];
      int    res    = 0;
      double exitPx = barCl;
      bool   timedOut = (barTime - g_lhllOpenConfTime[i]) >= maxSec;

      if(side == -1)
        {
         if(barHi >= g_lhllOpenSL[i])      { res = -1; exitPx = g_lhllOpenSL[i]; }
         else if(barLo <= g_lhllOpenTP[i]) { res =  1; exitPx = g_lhllOpenTP[i]; }
         else if(timedOut)                 { exitPx = barCl; res = ((g_lhllOpenEntry[i] - barCl - spreadRaw) >= 0.0) ? 1 : -1; }
        }
      else
        {
         if(barLo <= g_lhllOpenSL[i])      { res = -1; exitPx = g_lhllOpenSL[i]; }
         else if(barHi >= g_lhllOpenTP[i]) { res =  1; exitPx = g_lhllOpenTP[i]; }
         else if(timedOut)                 { exitPx = barCl; res = ((barCl - g_lhllOpenEntry[i] - spreadRaw) >= 0.0) ? 1 : -1; }
        }

      if(res == 0)
         continue;

      double rawPL  = (side == -1) ? (g_lhllOpenEntry[i] - exitPx - spreadRaw) : (exitPx - g_lhllOpenEntry[i] - spreadRaw);
      double netUSD = rawPL * 0.01;
      ioNetUSD += netUSD;
      if(netUSD > 0.0)      { ioWins++;   res = 1; }
      else if(netUSD < 0.0) { ioLosses++; res = -1; }
      else                  { res = 2; }

      if(g_lhllOpenIs4P[i])
         LHLL4RenderEntryMarker(g_lhllOpenConfTime[i], (side == -1), g_lhllOpenAnchorLow[i], g_lhllOpenAnchorHigh[i],
                                res, g_lhllOpenEntry[i], g_lhllOpenTP[i], g_lhllOpenSL[i], exitPx, netUSD,
                                g_lhllOpenNeck[i], g_lhllOpenDrop[i], g_lhllOpenBncPct[i]);
      else
         LHLLRenderEntryMarker(g_lhllOpenConfTime[i], (side == -1), g_lhllOpenAnchorLow[i], g_lhllOpenAnchorHigh[i],
                               res, g_lhllOpenEntry[i], g_lhllOpenTP[i], g_lhllOpenSL[i], exitPx, netUSD,
                               g_lhllOpenNeck[i], g_lhllOpenDrop[i], g_lhllOpenBncPct[i]);
      if(logLive)
         LogEAEvent("INFO", (g_lhllOpenIs4P[i] ? "LHLL4_SIGNAL_RESULT" : "LHLL_SIGNAL_RESULT"),
                    StringFormat("%s %s | Entry=%.2f -> Exit=%.2f (%s$%.2f @ 0.01L) [DISPLAY ONLY]",
                                 (g_lhllOpenIs4P[i] ? (side == -1 ? "4P-SELL" : "4P-BUY") : (side == -1 ? "LH2-SELL" : "HL2-BUY")),
                                 (res == 1 ? "WIN" : (res == -1 ? "LOSS" : "FLAT")),
                                 g_lhllOpenEntry[i], exitPx, (netUSD >= 0 ? "+" : ""), netUSD));
      g_lhllOpenAct[i] = false;
     }
  }

void BackfillDoubleLHLL24h()
  {
   g_lhllBackfilled24h = true;
   if(IsOptimization())
      return;

   int emaPer  = MathMax(20, InpEMA200Period);
   int perMin  = MathMax(1, Period());
   int hrs     = MathMax(1, MathMin(72, InpLHLLBackfillHours));
   int winBars = (int)MathCeil((hrs * 60.0) / perMin);
   if(Bars < emaPer + 60)
      return;

   int totalBars = MathMin(Bars - 2, winBars + emaPer + 60);
   if(totalBars < emaPer + 30)
      return;

   int N = totalBars;
   double emaArr[];
   ArrayResize(emaArr, N);
   double kEma = 2.0 / (emaPer + 1.0);

   for(int x = 0; x < N; x++)
     {
      int sh = totalBars - x;
      emaArr[x] = (x == 0) ? Close[sh] : (Close[sh] * kEma + emaArr[x - 1] * (1.0 - kEma));
     }

   double   revRaw   = MathMax(30.0, InpLHLLZigZagRevRaw);
   double   sltp     = MathMax(50.0, InpLHLLVerifySLTP_Raw);
   datetime cutoffT  = Time[0] - hrs * 3600;
   int      totSig   = 0, totBuy = 0, totSell = 0, totW = 0, totL = 0;
   int      tot4P    = 0, tot4B  = 0, tot4S   = 0;
   double   totNet   = 0.0;
   g_lhllDiagPivots = 0; g_lhllDiagShape = 0; g_lhllDiagRejDrop = 0;
   g_lhllDiagRejBnc = 0; g_lhllDiagRejEma = 0; g_lhllDiagRejNeck = 0;

   for(int x = emaPer + 10; x < N; x++)
     {
      int sh = totalBars - x;
      LHLLVerifyOpenSlots(Time[sh], High[sh], Low[sh], Close[sh], totW, totL, totNet, false);

      if(!LHLLStepZigZagBar(Time[sh], High[sh], Low[sh], Close[sh], revRaw))
         continue;
      if(Time[sh] < cutoffT)
         continue;
      g_lhllDiagPivots++;
      if(g_lhllPivCount < 5)
         continue;

      int p4Sh = iBarShift(Symbol(), Period(), g_lhllPivTime[g_lhllPivCount - 1], false);
      int p4X  = (p4Sh >= 1) ? (totalBars - p4Sh) : x;
      double emaP4 = (p4X >= 0 && p4X < N) ? emaArr[p4X] : emaArr[x];

      double dropRaw = 0.0, bncPct = 0.0;
      int sig = LHLLCheckPatternAtConfirm(emaP4, emaArr[x], Close[sh], dropRaw, bncPct);
      if(sig == 0)
        {
         double d4 = 0.0, b4 = 0.0;
         int sig4 = LHLL4CheckPatternAtConfirm(emaP4, emaArr[x], Close[sh], d4, b4);
         if(sig4 != 0)
           {
            bool   isS4 = (sig4 == -1);
            double ent4 = Close[sh];
            double tp4  = isS4 ? NormalizeDouble(ent4 - sltp, Digits) : NormalizeDouble(ent4 + sltp, Digits);
            double sl4  = isS4 ? NormalizeDouble(ent4 + sltp, Digits) : NormalizeDouble(ent4 - sltp, Digits);
            int    k4   = g_lhllPivCount - 1;
            LHLL4DrawPattern(Time[sh], isS4,
                             g_lhllPivTime[k4 - 3], g_lhllPivPx[k4 - 3],
                             g_lhllPivTime[k4 - 2], g_lhllPivPx[k4 - 2],
                             g_lhllPivTime[k4 - 1], g_lhllPivPx[k4 - 1],
                             g_lhllPivTime[k4],     g_lhllPivPx[k4],
                             ent4, tp4, sl4, Low[sh], High[sh], d4, b4);
            LHLLRegisterOpen(sig4, Time[sh], ent4, tp4, sl4, Low[sh], High[sh], g_lhllPivPx[k4 - 1], d4, b4, true);
            tot4P++;
            if(isS4) tot4S++; else tot4B++;
           }
         continue;
        }

      bool   isSell = (sig == -1);
      double ent    = Close[sh];
      double tpPx   = isSell ? NormalizeDouble(ent - sltp, Digits) : NormalizeDouble(ent + sltp, Digits);
      double slPx   = isSell ? NormalizeDouble(ent + sltp, Digits) : NormalizeDouble(ent - sltp, Digits);
      int    i4     = g_lhllPivCount - 1;

      LHLLDrawPattern(Time[sh], isSell,
                      g_lhllPivTime[i4 - 4], g_lhllPivPx[i4 - 4],
                      g_lhllPivTime[i4 - 3], g_lhllPivPx[i4 - 3],
                      g_lhllPivTime[i4 - 2], g_lhllPivPx[i4 - 2],
                      g_lhllPivTime[i4 - 1], g_lhllPivPx[i4 - 1],
                      g_lhllPivTime[i4],     g_lhllPivPx[i4],
                      ent, tpPx, slPx, Low[sh], High[sh], dropRaw, bncPct);
      LHLLRegisterOpen(sig, Time[sh], ent, tpPx, slPx, Low[sh], High[sh], g_lhllPivPx[i4 - 1], dropRaw, bncPct);

      totSig++;
      if(isSell) totSell++; else totBuy++;
     }

   double wr = (totW + totL > 0) ? (100.0 * totW / (totW + totL)) : 0.0;
   LogEAEvent("INFO", "LHLL_BACKFILL_24H",
              StringFormat("Backfilled %dh: 5P=%d [BUY=%d SELL=%d] | 4P-Extra=%d [B=%d S=%d] | Verified %dW/%dL (WR=%.1f%% Net=%s$%.2f @ 0.01L) | Diag: Piv=%d Shape=%d RejDrop=%d RejBnc=%d RejEma=%d RejNeck=%d",
                           hrs, totSig, totBuy, totSell, tot4P, tot4B, tot4S, totW, totL, wr, (totNet >= 0 ? "+" : ""), totNet,
                           g_lhllDiagPivots, g_lhllDiagShape, g_lhllDiagRejDrop, g_lhllDiagRejBnc, g_lhllDiagRejEma, g_lhllDiagRejNeck));
  }

// LIVE 1062: Explicit early-gate reason reporter so no LHLL/LHLL3 signal is ever silently skipped
string GetLHLLTradeGateBlockReason(bool enableFlag)
  {
   if(!enableFlag)                       return "TradeEnable=false";
   if(!EnableTrading)                    return "EnableTrading=false";
   if(g_manualTradingPaused)             return "ManualTradingPaused";
   if(g_dailyEquityTradingBlocked)       return "DailyEquityTradingBlocked";
   if(g_dailyEquityTargetHitToday)       return "DailyEquityTargetHitToday";
   if(g_dailyEquityAdverseLossHitToday)  return "DailyEquityAdverseLossHitToday";
   if(TradingHaltedUntilNextFlip)        return "TradingHaltedUntilNextFlip";
   if(!IsDayProfitLadderTradingAllowed())return "DayProfitLadderBlocked";
   if(IsDubaiTradingPauseHour())         return "DubaiTradingPauseHour";
   int openTot = GetTotalEAOrders();
   if(openTot >= MaxOpenOrders)          return StringFormat("MaxOpenOrders(%d/%d)", openTot, MaxOpenOrders);
   return "";
  }

// LIVE 1057: Place live LHLL_BUY / LHLL_SELL order (0.01 x balancelomultipler, SL=$150, TP=0 runner, all regular gaps)
void TryOpenDoubleLHLLOrder(bool isSell, double dropRaw, double bncPct, double neckPx)
  {
   bool   isBuy   = !isSell;
   int    ordType = isBuy ? OP_BUY : OP_SELL;
   string cmt     = isBuy ? "LHLL_BUY" : "LHLL_SELL";
   string gateBlk = GetLHLLTradeGateBlockReason(InpLHLLTradeEnable);
   if(gateBlk != "")
     {
      LogEAEvent("INFO", "LHLL_ORDER_SKIPPED", StringFormat("%s skipped by gate: %s", cmt, gateBlk));
      return;
     }

   RefreshRates();
   double entryPx = isBuy ? Ask : Bid;
   double mult    = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double baseLot = (InpLHLLTradeLotBase > 0.0) ? MathMin(0.01, InpLHLLTradeLotBase) : 0.01;
   double lots    = NormalizeLots(baseLot * mult);
   if(lots <= 0.0)
     {
      LogEAEvent("WARN", "LHLL_ORDER_SKIPPED", StringFormat("%s skipped: normalized lot <= 0 (base=%.2f mult=%.0f)", cmt, baseLot, mult));
      return;
     }

   // Explicit regular dynamic minimum order gap check (all types also enforced inside SafeOrderSend)
   double dynGap = GetDynamicOrderGap(ordType);
   if(dynGap > 0.0 && !HasMinimumSameOrderGap(ordType, dynGap, entryPx, cmt))
     {
      string gSide = isBuy ? "BUY" : "SELL";
      string gRsn  = StringFormat("Gap < Req=$%.0f (dynamic regular gap) for '%s' @ %.2f", dynGap, cmt, entryPx);
      RecordLastOrderCreationBlock(gSide + " BLOCKED [" + cmt + "] | MIN GAP", gRsn, ordType, cmt);
      LogEAEvent("WARN", "LHLL_ORDER_SKIPPED", gRsn);
      return;
     }

   double minStop = GetRequiredStopDistance();
   double slDist  = (InpLHLLTradeSLRaw > 0.0) ? MathMax(minStop, InpLHLLTradeSLRaw) : MathMax(minStop, GetDynamicStopLossRawPriceGap(cmt));
   double slPx    = isBuy ? NormalizeDouble(entryPx - slDist, Digits) : NormalizeDouble(entryPx + slDist, Digits);
   double tpPx    = 0.0;
   if(InpLHLLTradeTPRaw > 0.0)
     {
      double tpDist = MathMax(minStop, InpLHLLTradeTPRaw);
      tpPx = isBuy ? NormalizeDouble(entryPx + tpDist, Digits) : NormalizeDouble(entryPx - tpDist, Digits);
     }

   string why = StringFormat("%s [Drop=$%.0f Bnc=%.0f%% Neck=%.2f] SL=%.2f TP=%.2f Lot=%.2f (0.01x%.0f)",
                             (isSell ? "Double LH+LL SELL" : "Double HL+HH BUY"),
                             dropRaw, bncPct * 100.0, neckPx, slPx, tpPx, lots, mult);

   int tkt = SafeOrderSend(Symbol(), ordType, lots, entryPx, Slippage, slPx, tpPx, cmt, MagicNumber,
                           (isBuy ? clrLime : clrOrangeRed), "DoubleLHLLDetector", why);
   if(tkt > 0)
      LogEAEvent("INFO", "LHLL_ORDER_OPENED", StringFormat("#%d %s %.2fL | %s", tkt, cmt, lots, why));
   else
      LogEAEvent("INFO", "LHLL_ORDER_SKIPPED", StringFormat("SafeOrderSend blocked %s %.2fL @ %.2f (see ORDER_BLOCKED)", cmt, lots, entryPx));
  }

// LIVE 1057: Dedicated $50-step Profit Ladder for open LHLL_BUY / LHLL_SELL orders (runs every tick)
// Step 1 (+$50 fav)  -> SL = openPrice
// Step 2 (+$100 fav) -> SL = openPrice +/- $50
// Step k (+$50*k)    -> SL = openPrice +/- ($50 * (k - 1))
void ManageDoubleLHLLOrders()
  {
   if(!InpLHLLProfitLadderEnable || InpLHLLProfitLadderStepRaw <= 0.0)
      return;
   if(!IsConnected() || TradeOperationFailedThisTick || OrdersTotal() <= 0)
      return;

   RefreshRates();
   double stepRaw = InpLHLLProfitLadderStepRaw;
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
      if(StringFind(OrderComment(), "LHLL_", 0) != 0)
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

      int steps = (int)MathFloor(favMove / stepRaw);
      if(steps < 1)
         continue;
      double lockOff = (steps - 1) * stepRaw;
      double candSL  = isBuy ? NormalizeDouble(openPx + lockOff, Digits)
                             : NormalizeDouble(openPx - lockOff, Digits);

      bool better = isBuy ? ((curSL <= 0.0 || candSL > curSL + minJump) && (livePx - candSL) >= minStop)
                          : ((curSL <= 0.0 || candSL < curSL - minJump) && (candSL - livePx) >= minStop);
      if(!better)
         continue;

      string reason = StringFormat("LHLL Ladder Step %d (Fav=+$%.1f >= $%.0f) -> Lock SL %s$%.0f @ %.2f (open=%.2f)",
                                   steps, favMove, steps * stepRaw,
                                   (lockOff > 0.0 ? "+" : ""), lockOff, candSL, openPx);
      if(SafeOrderModify(tkt, openPx, candSL, curTP, 0, (isBuy ? clrLime : clrOrangeRed), "LHLLProfitLadder", reason))
         LogEAEvent("INFO", "LHLL_PROFIT_LADDER_SL",
                    StringFormat("#%d %s SL %.2f -> %.2f | %s", tkt, (isBuy ? "BUY" : "SELL"), curSL, candSL, reason));
     }
  }

// LIVE 1060: 3-pivot H1<H0 (SELL) / L1>L0 (BUY) check + restart-proof 1-order-per-EMA-flip trade execution
bool HasLHLL3OrderInCurrentEmaFlip(datetime curFlipT)
  {
   if(curFlipT <= 0)
      return false;
   if(g_lhll3LastOrderEmaFlipTime == curFlipT)
      return true;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      string oc = OrderComment();
      if((StringFind(oc, "LHLL_H1_", 0) == 0 || StringFind(oc, "LHLL_L1_", 0) == 0) && OrderOpenTime() >= curFlipT)
        {
         g_lhll3LastOrderEmaFlipTime = curFlipT;
         return true;
        }
     }

   int hTot = OrdersHistoryTotal();
   for(int j = hTot - 1; j >= 0 && j >= hTot - 150; j--)
     {
      if(!OrderSelect(j, SELECT_BY_POS, MODE_HISTORY))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderOpenTime() < curFlipT)
         continue;
      string hc = OrderComment();
      if(StringFind(hc, "LHLL_H1_", 0) == 0 || StringFind(hc, "LHLL_L1_", 0) == 0)
        {
         g_lhll3LastOrderEmaFlipTime = curFlipT;
         return true;
        }
     }

   return false;
  }

int LHLL3CheckPatternAtConfirm(double &outP0, double &outP1, double &outP2)
  {
   outP0 = 0.0; outP1 = 0.0; outP2 = 0.0;
   if(g_lhllPivCount < 3)
      return 0;
   int i2 = g_lhllPivCount - 1;
   int i1 = i2 - 1;
   int i0 = i2 - 2;
   if(g_lhllPivTime[i2] == g_lhll3LastEmitPivTime)
      return 0;

   double minDiff = MathMax(0.0, InpLHLL3MinStepDiffRaw);

   // SELL: H0(1) -> L0(-1) -> H1(1) where (H0 - H1) >= minDiff (fires for H1<H0, H2<H1, H3<H2...)
   if(g_lhllPivType[i0] == 1 && g_lhllPivType[i1] == -1 && g_lhllPivType[i2] == 1 && (g_lhllPivPx[i0] - g_lhllPivPx[i2]) >= minDiff)
     {
      g_lhll3LastEmitPivTime = g_lhllPivTime[i2];
      outP0 = g_lhllPivPx[i0]; outP1 = g_lhllPivPx[i1]; outP2 = g_lhllPivPx[i2];
      return -1;
     }

   // BUY: L0(-1) -> H0(1) -> L1(-1) where (L1 - L0) >= minDiff (fires for L1>L0, L2>L1, L3>L2...)
   if(g_lhllPivType[i0] == -1 && g_lhllPivType[i1] == 1 && g_lhllPivType[i2] == -1 && (g_lhllPivPx[i2] - g_lhllPivPx[i0]) >= minDiff)
     {
      g_lhll3LastEmitPivTime = g_lhllPivTime[i2];
      outP0 = g_lhllPivPx[i0]; outP1 = g_lhllPivPx[i1]; outP2 = g_lhllPivPx[i2];
      return 1;
     }
   return 0;
  }

void TryOpenLHLL3Order(bool isSell, double p0, double p1, double p2, double emaConf, datetime confTime)
  {
   bool   isBuy   = !isSell;
   int    ordType = isBuy ? OP_BUY : OP_SELL;
   string cmt     = isBuy ? "LHLL_L1_BUY" : "LHLL_H1_SELL";
   string tag     = isBuy ? "L1>L0 BUY" : "H1<H0 SELL";
   string gateBlk = GetLHLLTradeGateBlockReason(InpLHLL3TradeEnable);
   if(gateBlk != "")
     {
      LogEAEvent("INFO", "LHLL3_ORDER_SKIPPED", StringFormat("%s skipped by gate: %s", tag, gateBlk));
      return;
     }

   // EMA300 side alignment (backtest: improves PF, Net & DD vs unfiltered)
   if(InpLHLL3RequireEmaSide && emaConf > 0.0)
     {
      bool emaOk = isBuy ? (Close[1] >= emaConf) : (Close[1] <= emaConf);
      if(!emaOk)
        {
         LogEAEvent("INFO", "LHLL3_ORDER_SKIPPED",
                    StringFormat("%s skipped: Close[1]=%.2f wrong side of EMA=%.2f", tag, Close[1], emaConf));
         return;
        }
     }

   datetime curFlipT = GetActualEmaFlipTime(0);
   if(curFlipT <= 0)
      curFlipT = EmaFlipTime;
   if(InpLHLL3OneOrderPerEmaFlip)
     {
      if(curFlipT <= 0)
        {
         LogEAEvent("WARN", "LHLL3_ORDER_SKIPPED", StringFormat("%s skipped: EMA flip time unavailable", tag));
         return;
        }
      if(HasLHLL3OrderInCurrentEmaFlip(curFlipT))
        {
         string fRsn = StringFormat("%s skipped: already opened 1 order in EMA flip %s", tag, TimeToString(curFlipT, TIME_DATE|TIME_MINUTES));
         RecordLastOrderCreationBlock((isBuy ? "BUY" : "SELL") + " BLOCKED | 1 PER EMA FLIP", fRsn, ordType, cmt);
         LogEAEvent("INFO", "LHLL3_ORDER_SKIPPED", fRsn);
         return;
        }
     }

   RefreshRates();
   double entryPx = isBuy ? Ask : Bid;
   double mult    = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double baseLot = (InpLHLL3TradeLotBase > 0.0) ? MathMin(0.01, InpLHLL3TradeLotBase) : 0.01;
   double lots    = NormalizeLots(baseLot * mult);
   if(lots <= 0.0)
      return;

   // Explicit regular same-order-type dynamic minimum order gap check
   double dynGap = GetDynamicOrderGap(ordType);
   if(dynGap > 0.0 && !HasMinimumSameOrderGap(ordType, dynGap, entryPx, cmt))
     {
      string gRsn = StringFormat("Gap < Req=$%.0f (regular same-type gap) for '%s' @ %.2f", dynGap, cmt, entryPx);
      RecordLastOrderCreationBlock((isBuy ? "BUY" : "SELL") + " BLOCKED [" + cmt + "] | MIN GAP", gRsn, ordType, cmt);
      LogEAEvent("WARN", "LHLL3_ORDER_SKIPPED", gRsn);
      return;
     }

   double minStop = GetRequiredStopDistance();
   double slDist  = (InpLHLL3TradeSLRaw > 0.0) ? MathMax(minStop, InpLHLL3TradeSLRaw) : MathMax(minStop, GetDynamicStopLossRawPriceGap(cmt));
   double slPx    = isBuy ? NormalizeDouble(entryPx - slDist, Digits) : NormalizeDouble(entryPx + slDist, Digits);
   double tpPx    = 0.0;
   if(InpLHLL3TradeTPRaw > 0.0)
     {
      double tpDist = MathMax(minStop, InpLHLL3TradeTPRaw);
      tpPx = isBuy ? NormalizeDouble(entryPx + tpDist, Digits) : NormalizeDouble(entryPx - tpDist, Digits);
     }

   double stepDiff = MathAbs(p0 - p2);
   string why = StringFormat("%s [%.2f->%.2f->%.2f Diff=$%.0f>=$%.0f | Flip=%s] SL=%.2f TP=%.2f Lot=%.2f (0.01x%.0f)",
                             tag, p0, p1, p2, stepDiff, MathMax(0.0, InpLHLL3MinStepDiffRaw),
                             TimeToString(curFlipT, TIME_DATE|TIME_MINUTES), slPx, tpPx, lots, mult);

   int tkt = SafeOrderSend(Symbol(), ordType, lots, entryPx, Slippage, slPx, tpPx, cmt, MagicNumber,
                           (isBuy ? clrLime : clrOrangeRed), "DoubleLHLL3Pivot", why);
   if(tkt > 0)
     {
      if(curFlipT > 0)
         g_lhll3LastOrderEmaFlipTime = curFlipT;
      if(InpLHLLShowVisuals && !IsOptimization() && confTime > 0)
        {
         string pfx3 = StringFormat("%sS%d_", LHLL_OBJ_PREFIX3, (int)confTime);
         double gap3 = MathMax(Point * 60.0, 35.0);
         double pxA  = isSell ? (High[1] + gap3) : (Low[1] - gap3);
         double pxT  = isSell ? (High[1] + gap3 * 2.1) : (Low[1] - gap3 * 2.1);
         color  c3   = isSell ? clrGold : clrAqua;
         string aNm  = pfx3 + "ARR";
         if(ObjectFind(0, aNm) < 0)
            ObjectCreate(0, aNm, OBJ_ARROW, 0, confTime, pxA);
         ObjectMove(0, aNm, 0, confTime, pxA);
         ObjectSetInteger(0, aNm, OBJPROP_ARROWCODE, isSell ? 234 : 233);
         ObjectSetInteger(0, aNm, OBJPROP_COLOR, c3);
         ObjectSetInteger(0, aNm, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, aNm, OBJPROP_ANCHOR, isSell ? ANCHOR_BOTTOM : ANCHOR_TOP);
         ObjectSetInteger(0, aNm, OBJPROP_BACK, false);
         ObjectSetInteger(0, aNm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, aNm, OBJPROP_HIDDEN, true);
         ObjectSetString(0, aNm, OBJPROP_TOOLTIP, StringFormat("#%d %s | %s", tkt, cmt, why));
         LHLLDrawText(pfx3 + "LBL", confTime, pxT, (isSell ? "H1<H0 S" : "L1>L0 B"), c3, isSell ? ANCHOR_LOWER : ANCHOR_UPPER, 7, why);
        }
      LogEAEvent("INFO", "LHLL3_ORDER_OPENED", StringFormat("#%d %s %.2fL | %s", tkt, cmt, lots, why));
     }
   else
      LogEAEvent("INFO", "LHLL3_ORDER_SKIPPED", StringFormat("SafeOrderSend blocked %s %.2fL @ %.2f (see ORDER_BLOCKED)", cmt, lots, entryPx));
  }

void UpdateDoubleLHLLDetector()
  {
   if(!IsOptimization())
      ManageDoubleLHLLOrders();

   if(!InpEnableDoubleLHLLDetector || IsOptimization())
     {
      if(!InpEnableDoubleLHLLDetector && g_lhllBackfilled24h)
         ResetDoubleLHLLState(true);
      return;
     }

   // Run strictly once per new bar (zero per-tick overhead)
   if(Time[0] == g_lhllLastScanBarTime)
      return;
   g_lhllLastScanBarTime = Time[0];

   if(!g_lhllBackfilled24h && Bars >= MathMax(20, InpEMA200Period) + 60)
     {
      BackfillDoubleLHLL24h();
      return;
     }
   if(!g_lhllBackfilled24h)
      return;

   int keepHrs = MathMax(1, MathMin(72, InpLHLLBackfillHours));
   LHLLPruneOldVisuals(Time[0] - keepHrs * 3600);

   int dummyW = 0, dummyL = 0;
   double dummyNet = 0.0;
   LHLLVerifyOpenSlots(Time[1], High[1], Low[1], Close[1], dummyW, dummyL, dummyNet, true);

   double revRaw = MathMax(30.0, InpLHLLZigZagRevRaw);
   if(!LHLLStepZigZagBar(Time[1], High[1], Low[1], Close[1], revRaw))
      return;
   if(g_lhllPivCount < 3)
      return;

   int    i4      = g_lhllPivCount - 1;
   int    p4Sh    = iBarShift(Symbol(), Period(), g_lhllPivTime[i4], false);
   double emaP4   = (p4Sh >= 1) ? iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, p4Sh) : 0.0;
   double emaConf = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 1);

   double dropRaw = 0.0, bncPct = 0.0;
   int sig = (g_lhllPivCount >= 5) ? LHLLCheckPatternAtConfirm(emaP4, emaConf, Close[1], dropRaw, bncPct) : 0;
   if(sig == 0)
     {
      if(g_lhllPivCount >= 4)
        {
         double d4 = 0.0, b4 = 0.0;
         int sig4 = LHLL4CheckPatternAtConfirm(emaP4, emaConf, Close[1], d4, b4);
         if(sig4 != 0)
           {
            bool   isS4 = (sig4 == -1);
            double sl4t = MathMax(50.0, InpLHLLVerifySLTP_Raw);
            double ent4 = Close[1];
            double tp4  = isS4 ? NormalizeDouble(ent4 - sl4t, Digits) : NormalizeDouble(ent4 + sl4t, Digits);
            double sl4  = isS4 ? NormalizeDouble(ent4 + sl4t, Digits) : NormalizeDouble(ent4 - sl4t, Digits);
            LHLL4DrawPattern(Time[1], isS4,
                             g_lhllPivTime[i4 - 3], g_lhllPivPx[i4 - 3],
                             g_lhllPivTime[i4 - 2], g_lhllPivPx[i4 - 2],
                             g_lhllPivTime[i4 - 1], g_lhllPivPx[i4 - 1],
                             g_lhllPivTime[i4],     g_lhllPivPx[i4],
                             ent4, tp4, sl4, Low[1], High[1], d4, b4);
            LHLLRegisterOpen(sig4, Time[1], ent4, tp4, sl4, Low[1], High[1], g_lhllPivPx[i4 - 1], d4, b4, true);
            LogEAEvent("INFO", "LHLL4_SIGNAL_DETECTED",
                       StringFormat("%s @ %.2f | Drop=$%.0f Bnc=%.0f%% [DISPLAY ONLY - NO REAL ORDERS]",
                                    (isS4 ? "4P-SELL" : "4P-BUY"), ent4, d4, b4 * 100.0));
           }
        }
      double p3_0 = 0.0, p3_1 = 0.0, p3_2 = 0.0;
      int sig3 = LHLL3CheckPatternAtConfirm(p3_0, p3_1, p3_2);
      if(sig3 != 0)
         TryOpenLHLL3Order((sig3 == -1), p3_0, p3_1, p3_2, emaConf, Time[1]);
      return;
     }

   bool   isSell = (sig == -1);
   double sltp   = MathMax(50.0, InpLHLLVerifySLTP_Raw);
   double ent    = Close[1];
   double tpPx   = isSell ? NormalizeDouble(ent - sltp, Digits) : NormalizeDouble(ent + sltp, Digits);
   double slPx   = isSell ? NormalizeDouble(ent + sltp, Digits) : NormalizeDouble(ent - sltp, Digits);

   LHLLDrawPattern(Time[1], isSell,
                   g_lhllPivTime[i4 - 4], g_lhllPivPx[i4 - 4],
                   g_lhllPivTime[i4 - 3], g_lhllPivPx[i4 - 3],
                   g_lhllPivTime[i4 - 2], g_lhllPivPx[i4 - 2],
                   g_lhllPivTime[i4 - 1], g_lhllPivPx[i4 - 1],
                   g_lhllPivTime[i4],     g_lhllPivPx[i4],
                   ent, tpPx, slPx, Low[1], High[1], dropRaw, bncPct);
   LHLLRegisterOpen(sig, Time[1], ent, tpPx, slPx, Low[1], High[1], g_lhllPivPx[i4 - 1], dropRaw, bncPct);

   LogEAEvent("INFO", "LHLL_SIGNAL_DETECTED",
              StringFormat("%s @ %.2f | Drop=$%.0f Bnc=%.0f%% Neck=%.2f TP=%.2f SL=%.2f [Trade=%s]",
                           (isSell ? "LH2-SELL" : "HL2-BUY"), ent, dropRaw, bncPct * 100.0,
                           g_lhllPivPx[i4 - 1], tpPx, slPx, (InpLHLLTradeEnable ? "ON" : "OFF")));

   TryOpenDoubleLHLLOrder(isSell, dropRaw, bncPct, g_lhllPivPx[i4 - 1]);
  }

#endif
//+------------------------------------------------------------------+
