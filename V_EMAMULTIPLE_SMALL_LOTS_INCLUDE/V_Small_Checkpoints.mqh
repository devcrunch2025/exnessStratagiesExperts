//+------------------------------------------------------------------+
//| V_Small_Checkpoints.mqh                                          |
//| LIVE 1013: Auto-named L-CP1..N / H-CP1..N Endpoint Checkpoints   |
//| LIVE 1014: 24h backfill on EA reload (BackfillCheckpointsLast24h)|
//| LIVE 1015: BTC M1 Scalper Visual Bias Classification (FULL LINES)|
//|   - STRICTLY VISUAL + LOG ONLY (InpCheckpointBlockEntries=false) |
//|   - GREEN  (Lime / LimeGreen) : Good for BUY  (BUY++ / BUY)      |
//|   - RED    (Red / Tomato)     : Good for SELL (SELL++ / SELL)    |
//|   - YELLOW (Yellow)           : Doubtful / Keep SILENT (WAIT)    |
//|   - Merges opposing L-CP & H-CP within +/-$80 into 1 CONFLICT    |
//|     YELLOW line (eliminates label/line collisions like 48640/41) |
//|   - Based on 10-month BTCUSD M1 test (440,400 bars, exact $20    |
//|     spread): E-HL break >=$250/$400, weak $100 E-HL bounce fails |
//|     (needs >=$300 + stair rev), conflict/mid-chop/ctr-EMA=SILENT |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_CHECKPOINTS_MQH__
#define __V_SMALL_CHECKPOINTS_MQH__

#define CP_OBJ_PREFIX     "SSL_CP_"
#define CP_MAX_TRACKED    48

#define CP_CLEAR          0
#define CP_APPROACHING    1
#define CP_OBSERVING      2
#define CP_BROKEN         3
#define CP_REJECTED       4

#define CP_BIAS_SELL_STRONG  -2
#define CP_BIAS_SELL         -1
#define CP_BIAS_SILENT        0
#define CP_BIAS_BUY           1
#define CP_BIAS_BUY_STRONG    2

// Active sorted checkpoint snapshot (updated once per M1 bar)
double   g_cpLowPx[CP_MAX_TRACKED];
string   g_cpLowSrc[CP_MAX_TRACKED];
int      g_cpLowState[CP_MAX_TRACKED];
int      g_cpLowBias[CP_MAX_TRACKED];
string   g_cpLowReason[CP_MAX_TRACKED];
int      g_cpLowCount = 0;

double   g_cpHighPx[CP_MAX_TRACKED];
string   g_cpHighSrc[CP_MAX_TRACKED];
int      g_cpHighState[CP_MAX_TRACKED];
int      g_cpHighBias[CP_MAX_TRACKED];
string   g_cpHighReason[CP_MAX_TRACKED];
int      g_cpHighCount = 0;

// Persistent transition history keyed by (isSupport, price within dedupe gap)
double   g_cpHistPx[CP_MAX_TRACKED];
bool     g_cpHistIsSup[CP_MAX_TRACKED];
int      g_cpHistState[CP_MAX_TRACKED];
int      g_cpHistBias[CP_MAX_TRACKED];
datetime g_cpHistSeenT[CP_MAX_TRACKED];
int      g_cpHistCount = 0;
datetime g_cpLastBarT  = 0;

// LIVE 1014: 24h backfill seed levels loaded on EA reload (read-only swing & extreme scan)
double   g_cpSeedPx[CP_MAX_TRACKED];
bool     g_cpSeedIsSup[CP_MAX_TRACKED];
string   g_cpSeedSrc[CP_MAX_TRACKED];
int      g_cpSeedPri[CP_MAX_TRACKED];
datetime g_cpSeedTime[CP_MAX_TRACKED];
int      g_cpSeedCount = 0;

void DeleteCheckpointObjects()
  {
   ObjectsDeleteAll(0, CP_OBJ_PREFIX);
  }

void ResetCheckpointState()
  {
   ArrayInitialize(g_cpLowPx, 0.0);
   ArrayInitialize(g_cpLowState, CP_CLEAR);
   ArrayInitialize(g_cpLowBias, CP_BIAS_SILENT);
   ArrayInitialize(g_cpHighPx, 0.0);
   ArrayInitialize(g_cpHighState, CP_CLEAR);
   ArrayInitialize(g_cpHighBias, CP_BIAS_SILENT);
   ArrayInitialize(g_cpHistPx, 0.0);
   ArrayInitialize(g_cpHistIsSup, false);
   ArrayInitialize(g_cpHistState, CP_CLEAR);
   ArrayInitialize(g_cpHistBias, -99);
   ArrayInitialize(g_cpHistSeenT, 0);
   for(int i = 0; i < CP_MAX_TRACKED; i++)
     {
      g_cpLowSrc[i]     = "";
      g_cpLowReason[i]  = "";
      g_cpHighSrc[i]    = "";
      g_cpHighReason[i] = "";
     }
   g_cpLowCount  = 0;
   g_cpHighCount = 0;
   g_cpHistCount = 0;
   g_cpLastBarT  = 0;
   ArrayInitialize(g_cpSeedPx, 0.0);
   ArrayInitialize(g_cpSeedIsSup, false);
   ArrayInitialize(g_cpSeedPri, 0);
   ArrayInitialize(g_cpSeedTime, 0);
   for(int s = 0; s < CP_MAX_TRACKED; s++)
      g_cpSeedSrc[s] = "";
   g_cpSeedCount = 0;
   DeleteCheckpointObjects();
  }

string CheckpointStateTag(int st)
  {
   if(st == CP_APPROACHING) return "WAIT";
   if(st == CP_OBSERVING)   return "OBS";
   if(st == CP_BROKEN)      return "BRK";
   if(st == CP_REJECTED)    return "REJ";
   return "IDLE";
  }

string CheckpointBiasTag(int bias)
  {
   if(bias == CP_BIAS_BUY_STRONG)  return "BUY++";
   if(bias == CP_BIAS_BUY)         return "BUY";
   if(bias == CP_BIAS_SELL_STRONG) return "SELL++";
   if(bias == CP_BIAS_SELL)        return "SELL";
   return "SILENT";
  }

color CheckpointBiasColor(int bias)
  {
   if(bias == CP_BIAS_BUY_STRONG)  return clrLime;
   if(bias == CP_BIAS_BUY)         return clrLimeGreen;
   if(bias == CP_BIAS_SELL_STRONG) return clrRed;
   if(bias == CP_BIAS_SELL)        return clrTomato;
   return clrYellow;
  }

void AddCheckpointCandidate(double &pxArr[], bool &supArr[], string &srcArr[], int &priArr[], int &cnt,
                            double px, bool isSup, string src, int pri, double dedupeGap)
  {
   if(px <= 0.0 || cnt >= CP_MAX_TRACKED)
      return;
   for(int i = 0; i < cnt; i++)
     {
      if(supArr[i] == isSup && MathAbs(pxArr[i] - px) <= dedupeGap)
        {
         if(pri > priArr[i])
           {
            pxArr[i]  = px;
            srcArr[i] = src;
            priArr[i] = pri;
           }
         return;
        }
     }
   pxArr[cnt]  = px;
   supArr[cnt] = isSup;
   srcArr[cnt] = src;
   priArr[cnt] = pri;
   cnt++;
  }

int EvaluateCheckpointState(double lvl, bool isSup, double midPx, bool &strongBrkOut, bool &strongRejOut, bool &weakRejOut)
  {
   strongBrkOut = false;
   strongRejOut = false;
   weakRejOut   = false;

   double appBuf    = MathMax(20.0, InpCheckpointApproachRaw);
   double obsBuf    = MathMax(10.0, InpCheckpointObserveBandRaw);
   double brkBuf    = MathMax(20.0, InpCheckpointBreakRaw);
   double strongBuf = MathMax(brkBuf, InpCheckpointStrongBreakRaw);
   double rejBuf    = MathMax(20.0, InpCheckpointRejectBounceRaw);
   double strongRej = MathMax(rejBuf, InpCheckpointStrongRejRaw);

   if(Bars < 12)
      return CP_CLEAR;

   // 1. Check breakout confirmation on closed M1 bars (1 & 2)
   if(isSup)
     {
      bool sBrk = (Close[1] <= lvl - strongBuf);
      bool tCl  = (Close[1] <= lvl - brkBuf && Close[2] <= lvl - brkBuf);
      if(sBrk || tCl)
        {
         strongBrkOut = sBrk;
         return CP_BROKEN;
        }
     }
   else
     {
      bool sBrk = (Close[1] >= lvl + strongBuf);
      bool tCl  = (Close[1] >= lvl + brkBuf && Close[2] >= lvl + brkBuf);
      if(sBrk || tCl)
        {
         strongBrkOut = sBrk;
         return CP_BROKEN;
        }
     }

   // 2. Check recent touch in last 10 closed bars for rejection strength ($100 weak vs >=$300 strong)
   bool touchedRecent = false;
   int  maxShift = MathMin(10, Bars - 2);
   for(int s = 1; s <= maxShift; s++)
     {
      if(isSup  && Low[s]  <= lvl + obsBuf && High[s] >= lvl - strongBuf) { touchedRecent = true; break; }
      if(!isSup && High[s] >= lvl - obsBuf && Low[s]  <= lvl + strongBuf) { touchedRecent = true; break; }
     }
   if(touchedRecent)
     {
      if(isSup)
        {
         if(Close[1] >= lvl + strongRej) { strongRejOut = true; return CP_REJECTED; }
         if(Close[1] >= lvl + rejBuf)    { weakRejOut   = true; return CP_REJECTED; }
        }
      else
        {
         if(Close[1] <= lvl - strongRej) { strongRejOut = true; return CP_REJECTED; }
         if(Close[1] <= lvl - rejBuf)    { weakRejOut   = true; return CP_REJECTED; }
        }
     }

   // 3. Check live observing band (+/- obsBuf)
   if(MathAbs(midPx - lvl) <= obsBuf)
      return CP_OBSERVING;

   // 4. Check approach zone (within appBuf before checkpoint)
   if(isSup && midPx > lvl && (midPx - lvl) <= appBuf)
      return CP_APPROACHING;
   if(!isSup && midPx < lvl && (lvl - midPx) <= appBuf)
      return CP_APPROACHING;

   return CP_CLEAR;
  }

// LIVE 1015: Professional BTC M1 scalper classification grounded in 440,400-bar BTCUSD test
int ClassifyCheckpointBias(double lvl, bool isSup, string src, int st,
                           bool isConflict, bool nearConflict,
                           bool strongBrk, bool strongRej, bool weakRej,
                           double midPx, double emaVal, double emaAng,
                           double rangeLo, double rangeHi,
                           int stairUpSteps, int stairDnSteps,
                           string &reasonOut)
  {
   reasonOut = "";
   if(isConflict)
     {
      reasonOut = "CONFLICT-CHOP";
      return CP_BIAS_SILENT;
     }

   double angThr   = MathMax(0.2, InpCheckpointBiasEmaAngleDeg);
   bool   emaUp    = (emaAng >=  angThr);
   bool   emaDn    = (emaAng <= -angThr);
   bool   isEHigh  = (StringFind(src, "E-HIGH") >= 0);
   bool   isELow   = (StringFind(src, "E-LOW")  >= 0);
   bool   isEqPool = (StringFind(src, "EQL") >= 0 || StringFind(src, "EQH") >= 0);
   bool   isMajor  = (isELow || isEHigh || src == "TOP" || src == "BOT" || StringFind(src, "BOX-") == 0);
   bool   nearEma  = (emaVal > 0.0 && MathAbs(lvl - emaVal) <= 150.0);
   double posPct   = (rangeHi > rangeLo + 100.0) ? ((lvl - rangeLo) / (rangeHi - rangeLo)) : 0.5;
   bool   midChop  = (posPct >= 0.30 && posPct <= 0.70);

   // 1. Clean strong breakout (>= $250 single M1 close)
   if(st == CP_BROKEN)
     {
      if(isELow && strongBrk && midPx < lvl)
        {
         reasonOut = "E-LOW-BRK250";
         return CP_BIAS_SELL_STRONG;
        }
      if(isEHigh && strongBrk && midPx > lvl)
        {
         reasonOut = "E-HI-BRK250";
         return CP_BIAS_BUY_STRONG;
        }
      if(isSup && emaDn && midPx < lvl)
        {
         reasonOut = strongBrk ? "SUP-BRK250-DN" : "SUP-BRK-DN";
         return strongBrk ? CP_BIAS_SELL_STRONG : CP_BIAS_SELL;
        }
      reasonOut = "WEAK-BRK-WAIT";
      return CP_BIAS_SILENT;
     }

   // 2. Non-major swing sitting right inside live noise or right next to a CONFLICT zone
   if(!isMajor && (nearConflict || (st == CP_OBSERVING && MathAbs(midPx - lvl) <= 35.0 && !strongRej)))
     {
      reasonOut = nearConflict ? "NEAR-CONFLICT" : "LIVE-CHOP";
      return CP_BIAS_SILENT;
     }

   // 3. SUPPORT (L-CP) -> BUY vs SILENT
   if(isSup)
     {
      if(emaDn)
        {
         if(isMajor)
           {
            if(strongRej && stairUpSteps >= 2)
              {
               reasonOut = "MAJ-REV-H2+";
               return CP_BIAS_BUY;
              }
            reasonOut = weakRej ? "WK-REJ-WAIT" : "FLOOR-WAIT";
            return CP_BIAS_SILENT;
           }
         reasonOut = isEqPool ? "LIQ-SWEEP-RSK" : "CTR-EMA-DN";
         return CP_BIAS_SILENT;
        }
      if(emaUp)
        {
         if(emaVal > 0.0 && lvl >= emaVal - 150.0)
           {
            if(nearEma || isMajor || strongRej)
              {
               reasonOut = nearEma ? "EMA+SUP" : (strongRej ? "REJ300+UP" : "MAJ+UP");
               return CP_BIAS_BUY_STRONG;
              }
            if(midChop)
              {
               reasonOut = "MID-CHOP";
               return CP_BIAS_SILENT;
              }
            reasonOut = "SUP+UP";
            return CP_BIAS_BUY;
           }
         if(isMajor || strongRej)
           {
            reasonOut = isMajor ? "MAJ-SUP+UP" : "DEEP-REJ300";
            return CP_BIAS_BUY;
           }
         reasonOut = "DEEP-WAIT";
         return CP_BIAS_SILENT;
        }
      // Flat EMA
      if(isMajor && (strongRej || posPct <= 0.25))
        {
         reasonOut = strongRej ? "RNG-REJ300" : "RNG-LOW";
         return CP_BIAS_BUY;
        }
      reasonOut = "FLAT-CHOP";
      return CP_BIAS_SILENT;
     }

   // 4. RESISTANCE (H-CP) -> SELL vs SILENT
   if(emaUp)
     {
      if(isMajor)
        {
         if(strongRej && stairDnSteps >= 2)
           {
            reasonOut = "MAJ-REV-L2+";
            return CP_BIAS_SELL;
           }
         reasonOut = weakRej ? "WK-REJ-WAIT" : "CEIL-WAIT";
         return CP_BIAS_SILENT;
        }
      reasonOut = isEqPool ? "LIQ-SWEEP-RSK" : "CTR-EMA-UP";
      return CP_BIAS_SILENT;
     }
   if(emaDn)
     {
      if(strongRej || (st == CP_REJECTED && (nearEma || isMajor || (emaVal > 0.0 && lvl <= emaVal + 250.0))))
        {
         reasonOut = nearEma ? "EMA+REJ" : (strongRej ? "REJ300+DN" : "SUPP-REJ");
         return CP_BIAS_SELL_STRONG;
        }
      if(nearEma && !isEqPool)
        {
         reasonOut = "EMA+RES";
         return CP_BIAS_SELL_STRONG;
        }
      if(isMajor || posPct >= 0.65 || (emaVal > 0.0 && lvl > emaVal))
        {
         reasonOut = isMajor ? "MAJ+DN" : "SUPPLY+DN";
         return CP_BIAS_SELL;
        }
      if(midChop)
        {
         reasonOut = "MID-CHOP";
         return CP_BIAS_SILENT;
        }
      reasonOut = "RES+DN";
      return CP_BIAS_SELL;
     }
   // Flat EMA
   if(isMajor && (strongRej || posPct >= 0.75))
     {
      reasonOut = strongRej ? "RNG-REJ300" : "RNG-HIGH";
      return CP_BIAS_SELL;
     }
   reasonOut = "FLAT-CHOP";
   return CP_BIAS_SILENT;
  }

int GetAndLogCheckpointTransition(bool isSup, double px, string cpName, string src, int newState, int newBias, string reason, double midPx)
  {
   double dedupe = MathMax(20.0, InpCheckpointDedupeGapRaw);
   int idx = -1;
   for(int i = 0; i < g_cpHistCount; i++)
     {
      if(g_cpHistIsSup[i] == isSup && MathAbs(g_cpHistPx[i] - px) <= dedupe)
        {
         idx = i;
         break;
        }
     }
   int prevState = CP_CLEAR;
   int prevBias  = -99;
   if(idx >= 0)
     {
      prevState = g_cpHistState[idx];
      prevBias  = g_cpHistBias[idx];
      g_cpHistPx[idx]    = px;
      g_cpHistState[idx] = newState;
      g_cpHistBias[idx]  = newBias;
      g_cpHistSeenT[idx] = TimeCurrent();
     }
   else if(g_cpHistCount < CP_MAX_TRACKED)
     {
      idx = g_cpHistCount++;
      g_cpHistIsSup[idx] = isSup;
      g_cpHistPx[idx]    = px;
      g_cpHistState[idx] = newState;
      g_cpHistBias[idx]  = newBias;
      g_cpHistSeenT[idx] = TimeCurrent();
     }

   if((newState != prevState && newState != CP_CLEAR) || (prevBias != -99 && newBias != prevBias))
     {
      double dist = px - midPx;
      string msg = StringFormat("%s (%s) %.2f -> %s [%s] | Bias=%s (%s) | Mid=%.2f Dist=%s$%.0f",
                                cpName, src, px, CheckpointStateTag(newState), CheckpointStateTag(prevState),
                                CheckpointBiasTag(newBias), reason,
                                midPx, (dist >= 0 ? "+" : "-"), MathAbs(dist));
      if(InpCheckpointPrintToExperts)
         PrintFormat(">>> [CHECKPOINT] %s", msg);
      LogEAEvent("INFO", "CHECKPOINT_STATE", msg);
     }
   return newState;
  }

void DrawCheckpointLineAndLabel(string nameBase, double px, bool isSup, int st, int bias, int textShiftBars, string text, string tip)
  {
   color col = CheckpointBiasColor(bias);
   int   wid = (bias == CP_BIAS_BUY_STRONG || bias == CP_BIAS_SELL_STRONG) ? 2 : 1;
   string lnName  = CP_OBJ_PREFIX + nameBase + "_LN";
   string txtName = CP_OBJ_PREFIX + nameBase + "_TXT";

   bool hasShift = (ChartGetInteger(0, CHART_SHIFT) != 0);
   int  pSec     = MathMax(60, Period() * 60);
   int  extraB   = MathMax(2, InpCheckpointLineRightExtra);
   int  anchor   = isSup ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER;
   datetime tTxt = 0;
   datetime tEnd = 0;

   if(hasShift)
     {
      int sh = MathMax(2, (textShiftBars > 12 ? 22 : 2));
      tTxt = Time[0] + pSec * sh;
      tEnd = tTxt + pSec * (extraB + 14);
      anchor = isSup ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER;
     }
   else
     {
      int backB = (textShiftBars > 12 ? 28 : 1);
      if(backB >= Bars - 1) backB = 0;
      tTxt = Time[backB];
      tEnd = Time[0] + pSec * extraB;
      anchor = isSup ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER;
     }

   if(InpCheckpointBiasFullLines)
     {
      if(ObjectFind(0, lnName) < 0)
        {
         if(ObjectCreate(0, lnName, OBJ_HLINE, 0, 0, px))
           {
            ObjectSetInteger(0, lnName, OBJPROP_STYLE, STYLE_SOLID);
            ObjectSetInteger(0, lnName, OBJPROP_BACK, true);
            ObjectSetInteger(0, lnName, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, lnName, OBJPROP_HIDDEN, true);
           }
        }
      if(ObjectFind(0, lnName) >= 0)
        {
         ObjectSetDouble(0,  lnName, OBJPROP_PRICE, px);
         ObjectSetInteger(0, lnName, OBJPROP_COLOR, col);
         ObjectSetInteger(0, lnName, OBJPROP_STYLE, STYLE_SOLID);
         ObjectSetInteger(0, lnName, OBJPROP_WIDTH, wid);
         ObjectSetString(0,  lnName, OBJPROP_TOOLTIP, tip);
        }
     }
   else
     {
      // LIVE 1016: Short solid line ending at/just past the label (never full chart width)
      int leftShift = MathMin(Bars - 2, MathMax(15, InpCheckpointLineLeftBars));
      if(leftShift < 1) leftShift = 1;
      datetime tLeft = Time[leftShift];
      if(ObjectFind(0, lnName) < 0)
        {
         if(ObjectCreate(0, lnName, OBJ_TREND, 0, tLeft, px, tEnd, px))
           {
            ObjectSetInteger(0, lnName, OBJPROP_RAY_RIGHT, false);
            ObjectSetInteger(0, lnName, OBJPROP_BACK, true);
            ObjectSetInteger(0, lnName, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, lnName, OBJPROP_HIDDEN, true);
           }
        }
      if(ObjectFind(0, lnName) >= 0)
        {
         ObjectMove(0, lnName, 0, tLeft, px);
         ObjectMove(0, lnName, 1, tEnd, px);
         ObjectSetInteger(0, lnName, OBJPROP_COLOR, col);
         ObjectSetInteger(0, lnName, OBJPROP_STYLE, STYLE_SOLID);
         ObjectSetInteger(0, lnName, OBJPROP_WIDTH, wid);
         ObjectSetString(0,  lnName, OBJPROP_TOOLTIP, tip);
        }
     }

   // LIVE 1029: Push E-HIGH/E-LOW checkpoint text onto the opposite side of the thick horizontal line so it never overlaps E-HIGH/E-LOW labels
   double txtPx = px;
   int    txtAnchor = anchor;
   bool   isEHighSrc = (StringFind(tip, "Source: E-HIGH") >= 0);
   bool   isELowSrc  = (StringFind(tip, "Source: E-LOW") >= 0);
   if(isEHighSrc || isELowSrc)
     {
      double sep = MathMax(Point * 120.0, iATR(Symbol(), Period(), 14, 1) * 0.70);
      if(isEHighSrc)
        {
         txtPx = px - sep;
         txtAnchor = hasShift ? ANCHOR_LEFT_UPPER : ANCHOR_RIGHT_UPPER;
        }
      else
        {
         txtPx = px + sep;
         txtAnchor = hasShift ? ANCHOR_LEFT_LOWER : ANCHOR_RIGHT_LOWER;
        }
     }

   if(ObjectFind(0, txtName) < 0)
     {
      if(ObjectCreate(0, txtName, OBJ_TEXT, 0, tTxt, txtPx))
        {
         ObjectSetString(0,  txtName, OBJPROP_FONT, "Arial Bold");
         ObjectSetInteger(0, txtName, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, txtName, OBJPROP_ANCHOR, txtAnchor);
         ObjectSetInteger(0, txtName, OBJPROP_BACK, false);
         ObjectSetInteger(0, txtName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, txtName, OBJPROP_HIDDEN, true);
        }
     }
   if(ObjectFind(0, txtName) >= 0)
     {
      ObjectMove(0, txtName, 0, tTxt, txtPx);
      ObjectSetString(0,  txtName, OBJPROP_TEXT, text);
      ObjectSetInteger(0, txtName, OBJPROP_COLOR, col);
      ObjectSetInteger(0, txtName, OBJPROP_ANCHOR, txtAnchor);
      ObjectSetString(0,  txtName, OBJPROP_TOOLTIP, tip);
     }
  }

void DrawCheckpointLegend(double emaAng, int buyCnt, int sellCnt, int silentCnt)
  {
   string lgName = CP_OBJ_PREFIX + "LEGEND";
   if(ObjectFind(0, lgName) < 0)
     {
      if(ObjectCreate(0, lgName, OBJ_LABEL, 0, 0, 0))
        {
         ObjectSetInteger(0, lgName, OBJPROP_CORNER, CORNER_LEFT_LOWER);
         ObjectSetInteger(0, lgName, OBJPROP_XDISTANCE, 10);
         ObjectSetInteger(0, lgName, OBJPROP_YDISTANCE, 54);
         ObjectSetString(0,  lgName, OBJPROP_FONT, "Arial Bold");
         ObjectSetInteger(0, lgName, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, lgName, OBJPROP_BACK, false);
         ObjectSetInteger(0, lgName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, lgName, OBJPROP_HIDDEN, true);
        }
     }
   if(ObjectFind(0, lgName) >= 0)
     {
      string txt = StringFormat("CP (VISUAL ONLY | EMA30 %.1fd):  GREEN=BUY(%d)  |  RED=SELL(%d)  |  YELLOW=SILENT(%d)",
                                emaAng, buyCnt, sellCnt, silentCnt);
      ObjectSetString(0,  lgName, OBJPROP_TEXT, txt);
      ObjectSetInteger(0, lgName, OBJPROP_COLOR, clrSilver);
      ObjectSetString(0,  lgName, OBJPROP_TOOLTIP, "Checkpoints are visual+log only (no orders opened/blocked). Thick line = A+ confluence.");
     }
  }

void UpdateCheckpointsMonitor(bool forceDraw = false)
  {
   if(!InpCheckpointEnable || Bars < 15)
      return;
   // Update once per new M1 bar to keep Strategy Tester & Live charts fast
   if(!forceDraw && g_cpLastBarT == Time[0])
      return;
   g_cpLastBarT = Time[0];

   RefreshRates();
   double midPx   = (Bid + Ask) * 0.5;
   double dedupe  = MathMax(20.0, InpCheckpointDedupeGapRaw);
   double confGap = MathMax(20.0, InpCheckpointConflictGapRaw);
   double obsBuf  = MathMax(10.0, InpCheckpointObserveBandRaw);
   int    lookSec = MathMax(1, InpCheckpointLookbackHours) * 3600;
   datetime nowT  = TimeCurrent();

   // Read-only EMA300 context & angle for BTC scalper bias
   double emaVal = iMA(Symbol(), Period(), InpEMA200Period, 0, MODE_EMA, PRICE_CLOSE, 1);
   double emaAng = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);

   double pxArr[CP_MAX_TRACKED];
   bool   supArr[CP_MAX_TRACKED];
   string srcArr[CP_MAX_TRACKED];
   int    priArr[CP_MAX_TRACKED];
   int    cnt = 0;

   // 1. E-LOW / E-HIGH (highest priority; read-only)
   double eLow  = (g_single24hELowPrice  > 0.0) ? g_single24hELowPrice  : g_rngRevLowLevel;
   double eHigh = (g_single24hEHighPrice > 0.0) ? g_single24hEHighPrice : g_rngRevHighLevel;
   AddCheckpointCandidate(pxArr, supArr, srcArr, priArr, cnt, eLow,  true,  "E-LOW",  3, dedupe);
   AddCheckpointCandidate(pxArr, supArr, srcArr, priArr, cnt, eHigh, false, "E-HIGH", 3, dedupe);

   // 2. Staircase TOP / BOT
   if(g_stairLowTopPrice > 0.0 && g_stairLowCount > 0)
      AddCheckpointCandidate(pxArr, supArr, srcArr, priArr, cnt, g_stairLowTopPrice, false, "TOP", 2, dedupe);
   if(g_stairHighBotPrice > 0.0 && g_stairHighCount > 0)
      AddCheckpointCandidate(pxArr, supArr, srcArr, priArr, cnt, g_stairHighBotPrice, true, "BOT", 2, dedupe);

   // 3. Sideways Box edges (when active)
   if(g_sdwActive)
     {
      if(g_sdwTop > 0.0) AddCheckpointCandidate(pxArr, supArr, srcArr, priArr, cnt, g_sdwTop, false, "BOX-TOP", 2, dedupe);
      if(g_sdwBot > 0.0) AddCheckpointCandidate(pxArr, supArr, srcArr, priArr, cnt, g_sdwBot, true,  "BOX-BOT", 2, dedupe);
     }

   // 4. Prior S/R array (EQH-R, EQL-G, L-LOW, H-HIGH, V, V-R)
   for(int j = 0; j < g_srLvlCount; j++)
     {
      double lvl = g_srLvlPrice[j];
      if(lvl <= 0.0 || g_srLvlTime[j] <= 0)
         continue;
      if(nowT > g_srLvlTime[j] && (nowT - g_srLvlTime[j]) > lookSec)
         continue;
      string tag = (g_srLvlTag[j] != "") ? g_srLvlTag[j] : (g_srLvlIsSupport[j] ? "SUP" : "RES");
      int pri = (StringFind(tag, "E-LOW") >= 0 || StringFind(tag, "E-HIGH") >= 0) ? 3 :
                (StringFind(tag, "EQH") >= 0 || StringFind(tag, "EQL") >= 0 ? 2 : 1);
      AddCheckpointCandidate(pxArr, supArr, srcArr, priArr, cnt, lvl, g_srLvlIsSupport[j], tag, pri, dedupe);
     }

   // 5. LIVE 1014: Include 24h backfill seed swings/extremes
   for(int sd = 0; sd < g_cpSeedCount; sd++)
     {
      if(g_cpSeedPx[sd] <= 0.0)
         continue;
      if(g_cpSeedTime[sd] > 0 && nowT > g_cpSeedTime[sd] && (nowT - g_cpSeedTime[sd]) > lookSec)
         continue;
      AddCheckpointCandidate(pxArr, supArr, srcArr, priArr, cnt, g_cpSeedPx[sd], g_cpSeedIsSup[sd], g_cpSeedSrc[sd], g_cpSeedPri[sd], dedupe);
     }

   // Compute 24h range for mid-range chop vs edge classification
   double rangeLo = eLow, rangeHi = eHigh;
   int bars24 = MathMin(Bars - 2, (int)MathCeil((MathMax(1, InpCheckpointLookbackHours) * 60.0) / MathMax(1, Period())));
   if(bars24 > 5)
     {
      int li = iLowest(Symbol(), Period(), MODE_LOW, bars24, 1);
      int hi = iHighest(Symbol(), Period(), MODE_HIGH, bars24, 1);
      if(li >= 1 && (rangeLo <= 0.0 || Low[li] < rangeLo)) rangeLo = Low[li];
      if(hi >= 1 && High[hi] > rangeHi) rangeHi = High[hi];
     }

   // Split into floors below/at price (L-CP) and ceilings above/at price (H-CP)
   double lowP[CP_MAX_TRACKED]; string lowS[CP_MAX_TRACKED]; int lowN = 0;
   double hiP[CP_MAX_TRACKED];  string hiS[CP_MAX_TRACKED];  int hiN  = 0;
   ArrayInitialize(lowP, 0.0);
   ArrayInitialize(hiP, 0.0);
   for(int c = 0; c < cnt; c++)
     {
      if(supArr[c] && pxArr[c] <= midPx + obsBuf)
        { lowP[lowN] = pxArr[c]; lowS[lowN] = srcArr[c]; lowN++; }
      else if(!supArr[c] && pxArr[c] >= midPx - obsBuf)
        { hiP[hiN] = pxArr[c]; hiS[hiN] = srcArr[c]; hiN++; }
     }

   // Sort by nearest distance to midPx
   for(int a = 0; a < lowN - 1; a++)
      for(int b = a + 1; b < lowN; b++)
         if(MathAbs(midPx - lowP[b]) < MathAbs(midPx - lowP[a]))
           { double tp = lowP[a]; lowP[a] = lowP[b]; lowP[b] = tp; string ts = lowS[a]; lowS[a] = lowS[b]; lowS[b] = ts; }
   for(int a = 0; a < hiN - 1; a++)
      for(int b = a + 1; b < hiN; b++)
         if(MathAbs(hiP[b] - midPx) < MathAbs(hiP[a] - midPx))
           { double tp = hiP[a]; hiP[a] = hiP[b]; hiP[b] = tp; string ts = hiS[a]; hiS[a] = hiS[b]; hiS[b] = ts; }

   int maxShow = MathMax(1, MathMin(CP_MAX_TRACKED, InpCheckpointMaxPerSide));
   g_cpLowCount  = MathMin(lowN, maxShow);
   g_cpHighCount = MathMin(hiN,  maxShow);

   // Detect opposing L-CP / H-CP conflicts within +/-confGap (merge visually into 1 YELLOW line)
   bool   lowConflict[CP_MAX_TRACKED];
   bool   hiConflict[CP_MAX_TRACKED];
   string lowConfPair[CP_MAX_TRACKED];
   double confPxArr[CP_MAX_TRACKED];
   int    confCount = 0;
   ArrayInitialize(lowConflict, false);
   ArrayInitialize(hiConflict,  false);
   ArrayInitialize(confPxArr,   0.0);
   for(int ci = 0; ci < CP_MAX_TRACKED; ci++) lowConfPair[ci] = "";

   for(int i = 0; i < g_cpLowCount; i++)
     {
      for(int k = 0; k < g_cpHighCount; k++)
        {
         if(MathAbs(lowP[i] - hiP[k]) <= confGap)
           {
            lowConflict[i] = true;
            hiConflict[k]  = true;
            if(lowConfPair[i] == "")
              {
               lowConfPair[i] = lowS[i] + "/" + hiS[k];
               if(confCount < CP_MAX_TRACKED)
                  confPxArr[confCount++] = (lowP[i] + hiP[k]) * 0.5;
              }
           }
        }
     }

   bool showVisual = (InpCheckpointShowLabels && !IsOptimization() && !g_testerFastVisualsActive && !g_dashboardsUserHidden);
   if(showVisual)
      DeleteCheckpointObjects();

   int buyVis = 0, sellVis = 0, silentVis = 0;
   double drawnPx[CP_MAX_TRACKED];
   int    drawnN = 0;
   ArrayInitialize(drawnPx, 0.0);

   for(int i = 0; i < g_cpLowCount; i++)
     {
      string cpName = "L-CP" + IntegerToString(i + 1);
      bool sBrk = false, sRej = false, wRej = false;
      int st = EvaluateCheckpointState(lowP[i], true, midPx, sBrk, sRej, wRej);
      bool nearConf = false;
      for(int cf = 0; cf < confCount; cf++)
         if(!lowConflict[i] && MathAbs(lowP[i] - confPxArr[cf]) <= confGap) { nearConf = true; break; }
      string reason = "";
      int bias = ClassifyCheckpointBias(lowP[i], true, lowS[i], st, lowConflict[i], nearConf,
                                        sBrk, sRej, wRej, midPx, emaVal, emaAng, rangeLo, rangeHi,
                                        g_stairHighCount, g_stairLowCount, reason);
      st = GetAndLogCheckpointTransition(true, lowP[i], cpName, lowS[i], st, bias, reason, midPx);
      g_cpLowPx[i]     = lowP[i];
      g_cpLowSrc[i]    = lowS[i];
      g_cpLowState[i]  = st;
      g_cpLowBias[i]   = bias;
      g_cpLowReason[i] = reason;

      if(showVisual)
        {
         double drawPx = lowP[i];
         double dist   = drawPx - midPx;
         int    txtSh  = 12;
         for(int dp = 0; dp < drawnN; dp++)
            if(MathAbs(drawnPx[dp] - drawPx) <= 55.0) { txtSh = 34; break; }
         if(drawnN < CP_MAX_TRACKED) drawnPx[drawnN++] = drawPx;

         if(lowConflict[i])
           {
            // Merged single YELLOW CONFLICT line (prevents overlap with colliding H-CP)
            string srcTxt = (lowConfPair[i] != "") ? lowConfPair[i] : lowS[i];
            string lbl = StringFormat("CP %s %.0f (%s$%.0f) | SILENT [%s]", srcTxt, drawPx, (dist >= 0 ? "+" : "-"), MathAbs(dist), reason);
            string tip = StringFormat("CONFLICT ZONE %s | Price: %.2f | Verdict: SILENT (DOUBTFUL - opposing S/R overlap) | EMA30: %.2f deg",
                                      srcTxt, drawPx, emaAng);
            DrawCheckpointLineAndLabel("L" + IntegerToString(i + 1), drawPx, true, st, CP_BIAS_SILENT, txtSh, lbl, tip);
            silentVis++;
           }
         else
           {
            string lbl = StringFormat("%s %s %.0f (%s$%.0f) | %s [%s]", cpName, lowS[i], drawPx,
                                      (dist >= 0 ? "+" : "-"), MathAbs(dist), CheckpointBiasTag(bias), reason);
            string tip = StringFormat("%s | Source: %s | Price: %.2f | State: %s | Verdict: %s (%s) | EMA30: %.2f deg",
                                      cpName, lowS[i], drawPx, CheckpointStateTag(st), CheckpointBiasTag(bias), reason, emaAng);
            DrawCheckpointLineAndLabel("L" + IntegerToString(i + 1), drawPx, true, st, bias, txtSh, lbl, tip);
            if(bias > 0) buyVis++; else if(bias < 0) sellVis++; else silentVis++;
           }
        }
     }

   for(int i = 0; i < g_cpHighCount; i++)
     {
      string cpName = "H-CP" + IntegerToString(i + 1);
      bool sBrk = false, sRej = false, wRej = false;
      int st = EvaluateCheckpointState(hiP[i], false, midPx, sBrk, sRej, wRej);
      bool nearConf = false;
      for(int cf = 0; cf < confCount; cf++)
         if(!hiConflict[i] && MathAbs(hiP[i] - confPxArr[cf]) <= confGap) { nearConf = true; break; }
      string reason = "";
      int bias = ClassifyCheckpointBias(hiP[i], false, hiS[i], st, hiConflict[i], nearConf,
                                        sBrk, sRej, wRej, midPx, emaVal, emaAng, rangeLo, rangeHi,
                                        g_stairHighCount, g_stairLowCount, reason);
      st = GetAndLogCheckpointTransition(false, hiP[i], cpName, hiS[i], st, bias, reason, midPx);
      g_cpHighPx[i]     = hiP[i];
      g_cpHighSrc[i]    = hiS[i];
      g_cpHighState[i]  = st;
      g_cpHighBias[i]   = bias;
      g_cpHighReason[i] = reason;

      if(showVisual && !hiConflict[i])
        {
         double drawPx = hiP[i];
         double dist   = drawPx - midPx;
         int    txtSh  = 12;
         for(int dp = 0; dp < drawnN; dp++)
            if(MathAbs(drawnPx[dp] - drawPx) <= 55.0) { txtSh = 34; break; }
         if(drawnN < CP_MAX_TRACKED) drawnPx[drawnN++] = drawPx;

         string lbl = StringFormat("%s %s %.0f (%s$%.0f) | %s [%s]", cpName, hiS[i], drawPx,
                                   (dist >= 0 ? "+" : "-"), MathAbs(dist), CheckpointBiasTag(bias), reason);
         string tip = StringFormat("%s | Source: %s | Price: %.2f | State: %s | Verdict: %s (%s) | EMA30: %.2f deg",
                                   cpName, hiS[i], drawPx, CheckpointStateTag(st), CheckpointBiasTag(bias), reason, emaAng);
         DrawCheckpointLineAndLabel("H" + IntegerToString(i + 1), drawPx, false, st, bias, txtSh, lbl, tip);
         if(bias > 0) buyVis++; else if(bias < 0) sellVis++; else silentVis++;
        }
     }

   if(showVisual)
     {
      DrawCheckpointLegend(emaAng, buyVis, sellVis, silentVis);
      if(forceDraw)
         ChartRedraw(0);
     }
  }

// LIVE 1014: Scan last 24h (InpCheckpointLookbackHours) on EA reload so L-CP / H-CP appear immediately
void BackfillCheckpointsLast24h()
  {
   if(!InpCheckpointEnable || Bars < 40)
      return;

   int periodMin = MathMax(1, Period());
   int barsBack  = (int)MathCeil((MathMax(1, InpCheckpointLookbackHours) * 60.0) / periodMin);
   int swing     = 15;
   if(barsBack > Bars - swing - 2)
      barsBack = Bars - swing - 2;
   if(barsBack < swing + 5)
      return;

   double dedupe = MathMax(20.0, InpCheckpointDedupeGapRaw);
   ArrayInitialize(g_cpSeedPx, 0.0);
   ArrayInitialize(g_cpSeedIsSup, false);
   ArrayInitialize(g_cpSeedPri, 0);
   ArrayInitialize(g_cpSeedTime, 0);
   for(int z = 0; z < CP_MAX_TRACKED; z++)
      g_cpSeedSrc[z] = "";
   g_cpSeedCount = 0;

   // 1. 24h extreme low/high (read-only fallback if E-LOW/E-HIGH globals aren't populated yet)
   int loIdx = iLowest(Symbol(), Period(), MODE_LOW, barsBack, 1);
   int hiIdx = iHighest(Symbol(), Period(), MODE_HIGH, barsBack, 1);
   if(loIdx >= 1 && loIdx < Bars && g_cpSeedCount < CP_MAX_TRACKED)
     {
      g_cpSeedPx[g_cpSeedCount]    = Low[loIdx];
      g_cpSeedIsSup[g_cpSeedCount] = true;
      g_cpSeedSrc[g_cpSeedCount]   = "E-LOW";
      g_cpSeedPri[g_cpSeedCount]   = 2;
      g_cpSeedTime[g_cpSeedCount]  = Time[loIdx];
      g_cpSeedCount++;
     }
   if(hiIdx >= 1 && hiIdx < Bars && g_cpSeedCount < CP_MAX_TRACKED)
     {
      g_cpSeedPx[g_cpSeedCount]    = High[hiIdx];
      g_cpSeedIsSup[g_cpSeedCount] = false;
      g_cpSeedSrc[g_cpSeedCount]   = "E-HIGH";
      g_cpSeedPri[g_cpSeedCount]   = 2;
      g_cpSeedTime[g_cpSeedCount]  = Time[hiIdx];
      g_cpSeedCount++;
     }

   // 2. Scan recent-to-old 24h swing lows/highs (+/-15 bar pivots, deduped by dedupeGap)
   for(int s = swing + 1; s <= barsBack && g_cpSeedCount < CP_MAX_TRACKED; s++)
     {
      bool isLow  = true;
      bool isHigh = true;
      double lVal = Low[s];
      double hVal = High[s];
      for(int k = 1; k <= swing; k++)
        {
         if(Low[s - k]  <= lVal || Low[s + k]  < lVal) isLow  = false;
         if(High[s - k] >= hVal || High[s + k] > hVal) isHigh = false;
         if(!isLow && !isHigh) break;
        }
      if(isLow)
        {
         bool dup = false;
         for(int d = 0; d < g_cpSeedCount; d++)
            if(g_cpSeedIsSup[d] && MathAbs(g_cpSeedPx[d] - lVal) <= dedupe) { dup = true; break; }
         if(!dup && g_cpSeedCount < CP_MAX_TRACKED)
           {
            g_cpSeedPx[g_cpSeedCount]    = lVal;
            g_cpSeedIsSup[g_cpSeedCount] = true;
            g_cpSeedSrc[g_cpSeedCount]   = "SWG-L";
            g_cpSeedPri[g_cpSeedCount]   = 1;
            g_cpSeedTime[g_cpSeedCount]  = Time[s];
            g_cpSeedCount++;
           }
        }
      if(isHigh && g_cpSeedCount < CP_MAX_TRACKED)
        {
         bool dup = false;
         for(int d = 0; d < g_cpSeedCount; d++)
            if(!g_cpSeedIsSup[d] && MathAbs(g_cpSeedPx[d] - hVal) <= dedupe) { dup = true; break; }
         if(!dup && g_cpSeedCount < CP_MAX_TRACKED)
           {
            g_cpSeedPx[g_cpSeedCount]    = hVal;
            g_cpSeedIsSup[g_cpSeedCount] = false;
            g_cpSeedSrc[g_cpSeedCount]   = "SWG-H";
            g_cpSeedPri[g_cpSeedCount]   = 1;
            g_cpSeedTime[g_cpSeedCount]  = Time[s];
            g_cpSeedCount++;
           }
        }
     }

   g_cpLastBarT = 0;
   UpdateCheckpointsMonitor(true);
   PrintFormat(">>> [CHECKPOINT BACKFILL] Scanned last %dh (%d bars) -> %d seeds | Active L-CP=%d H-CP=%d | BlockEntries=%s",
               InpCheckpointLookbackHours, barsBack, g_cpSeedCount, g_cpLowCount, g_cpHighCount,
               (InpCheckpointBlockEntries ? "ON" : "OFF (visual+log only)"));
  }

// Ready-to-enable entry guard (default OFF via InpCheckpointBlockEntries = false; kept visual-only per user)
bool IsBlockedByCheckpointGuard(int orderType, double proposedPrice, string comment)
  {
   if(!InpCheckpointEnable || !InpCheckpointBlockEntries)
      return false;
   if(IsSpikeIndependentForStaircaseGate(comment))
      return false;

   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);
   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   if(!isBuy && !isSell)
      return false;

   RefreshRates();
   double px = (proposedPrice > 0.0) ? proposedPrice : (isBuy ? Ask : Bid);
   double appBuf = MathMax(20.0, InpCheckpointApproachRaw);
   double obsBuf = MathMax(10.0, InpCheckpointObserveBandRaw);

   if(isSell)
     {
      for(int i = 0; i < g_cpLowCount; i++)
        {
         int st = g_cpLowState[i];
         if(st == CP_BROKEN) continue;
         if((px >= g_cpLowPx[i] - obsBuf && (px - g_cpLowPx[i]) <= appBuf) &&
            (st == CP_APPROACHING || st == CP_OBSERVING || st == CP_REJECTED))
           {
            RecordLastOrderCreationBlock("SELL BLOCKED | L-CP" + IntegerToString(i + 1) + " " + CheckpointStateTag(st),
                                         StringFormat("%s %.2f (Dist=$%.0f) -> '%s'", g_cpLowSrc[i], g_cpLowPx[i], MathAbs(px - g_cpLowPx[i]), comment),
                                         orderType, comment);
            return true;
           }
        }
     }
   else
     {
      for(int i = 0; i < g_cpHighCount; i++)
        {
         int st = g_cpHighState[i];
         if(st == CP_BROKEN) continue;
         if((px <= g_cpHighPx[i] + obsBuf && (g_cpHighPx[i] - px) <= appBuf) &&
            (st == CP_APPROACHING || st == CP_OBSERVING || st == CP_REJECTED))
           {
            RecordLastOrderCreationBlock("BUY BLOCKED | H-CP" + IntegerToString(i + 1) + " " + CheckpointStateTag(st),
                                         StringFormat("%s %.2f (Dist=$%.0f) -> '%s'", g_cpHighSrc[i], g_cpHighPx[i], MathAbs(px - g_cpHighPx[i]), comment),
                                         orderType, comment);
            return true;
           }
        }
     }
   return false;
  }

#endif
//+------------------------------------------------------------------+
