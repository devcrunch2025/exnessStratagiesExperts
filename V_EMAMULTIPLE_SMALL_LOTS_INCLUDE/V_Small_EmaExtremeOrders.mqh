//+------------------------------------------------------------------+
//| V_Small_EmaExtremeOrders.mqh                                     |
//| LIVE 9054: Method A (EMA curve peak/trough) & Method B (price    |
//| stretch extreme from EMA) pending reversal orders.               |
//| - 1 pending/filled order per confirmed EMA highest (SELL STOP)   |
//|   and 1 per confirmed EMA lowest (BUY STOP).                     |
//| - $500 raw SL distance; regular TP; regular same-side min gap.   |
//| - Cancels unfilled pending if peak/trough is broken before fill. |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_EMA_EXTREME_ORDERS_MQH__
#define __V_SMALL_EMA_EXTREME_ORDERS_MQH__

datetime g_emaExtLastBarTime       = 0;
bool     g_emaExtIconsBackfilled   = false;
datetime g_emaExtLastATopTime      = 0;
datetime g_emaExtLastALowTime      = 0;
double   g_emaExtATopPendPeak      = 0.0;
double   g_emaExtALowPendTrough    = 0.0;

int      g_emaExtBState            = 0;   // 0=idle, 1=stretched above EMA, -1=stretched below EMA
double   g_emaExtBPeakPx           = 0.0;
datetime g_emaExtBPeakTime         = 0;
double   g_emaExtBTroughPx         = 0.0;
datetime g_emaExtBTroughTime       = 0;
datetime g_emaExtLastBTopTime      = 0;
datetime g_emaExtLastBLowTime      = 0;
double   g_emaExtBTopPendPeak      = 0.0;
double   g_emaExtBLowPendTrough    = 0.0;

bool IsEmaExtremeOrderComment(string comment)
{
   return (StringFind(comment, "EMAA_TOP_SELL", 0) == 0 ||
           StringFind(comment, "EMAA_LOW_BUY",  0) == 0 ||
           StringFind(comment, "EMAB_TOP_SELL", 0) == 0 ||
           StringFind(comment, "EMAB_LOW_BUY",  0) == 0);
}

// LIVE 9057: Draw EMA High / Low signal icons & compact labels on chart (EMA-HI/EMA-LO = Method A, ES-HI/ES-LO = Method B)
void DrawEmaExtremeIcon(string idTag, datetime t, double refPrice, bool isTop, string labelTxt, color clr, int arrowCode, string tip, int atrShift = 1)
{
   if(!InpEmaExtShowIcons || IsOptimization() || t <= 0 || refPrice <= 0.0)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   if(atrShift < 1) atrShift = 1;
   double atr1 = iATR(Symbol(), Period(), 14, atrShift);
   double padI = MathMax(Point * 70.0, atr1 * 0.40);
   double padT = MathMax(Point * 155.0, atr1 * 0.95);
   double yArr = isTop ? (refPrice + padI) : (refPrice - padI);
   double yTxt = isTop ? (refPrice + padT) : (refPrice - padT);
   string base = "EMAEXT_" + idTag + "_" + IntegerToString((int)t);
   string nArr = base + "_A";
   string nTxt = base + "_T";

   if(ObjectFind(0, nArr) < 0)
   {
      ObjectCreate(0, nArr, OBJ_ARROW, 0, t, yArr);
      ObjectSetInteger(0, nArr, OBJPROP_ARROWCODE, arrowCode);
      ObjectSetInteger(0, nArr, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, nArr, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, nArr, OBJPROP_ANCHOR, isTop ? ANCHOR_BOTTOM : ANCHOR_TOP);
      ObjectSetInteger(0, nArr, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nArr, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nArr, OBJPROP_TOOLTIP, tip);
   }
   if(ObjectFind(0, nTxt) < 0)
   {
      ObjectCreate(0, nTxt, OBJ_TEXT, 0, t, yTxt);
      ObjectSetString(0, nTxt, OBJPROP_TEXT, labelTxt);
      ObjectSetString(0, nTxt, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, nTxt, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, nTxt, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, nTxt, OBJPROP_ANCHOR, isTop ? ANCHOR_BOTTOM : ANCHOR_TOP);
      ObjectSetInteger(0, nTxt, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nTxt, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nTxt, OBJPROP_TOOLTIP, tip);
   }
}

int FindActiveEmaExtremePending(string prefix, int pendType)
{
   int prevTkt = OrderTicket();
   int found = -1;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderType() == pendType && StringFind(OrderComment(), prefix, 0) == 0)
      {
         found = OrderTicket();
         break;
      }
   }
   if(prevTkt > 0 && !OrderSelect(prevTkt, SELECT_BY_TICKET))
      prevTkt = 0;
   return found;
}

// LIVE 9077: Signed minimum distance from EMA300 (BUY must be >= minDist BELOW EMA, SELL must be >= minDist ABOVE EMA)
bool IsEmaExtremeSignedDistOk(bool isBuy, double price, double emaVal, double &outSignedDist)
{
   outSignedDist = isBuy ? (emaVal - price) : (price - emaVal);
   if(InpEmaExtMinEmaDistanceRaw <= 0.0)
      return true;
   return (emaVal > 0.0 && outSignedDist >= InpEmaExtMinEmaDistanceRaw);
}

void CleanupOneEmaExtremePending(string cmtPrefix, int pendType, bool isBuy, double &refPendPx, double curEma1)
{
   if(refPendPx <= 0.0)
      return;
   int tkt = FindActiveEmaExtremePending(cmtPrefix, pendType);
   if(tkt <= 0)
   {
      refPendPx = 0.0;
      return;
   }
   bool brokenExtreme = isBuy ? (Close[1] < refPendPx) : (Close[1] > refPendPx);
   if(brokenExtreme)
   {
      string why = isBuy ? StringFormat("%s invalidated (Close[1]=%.2f < Trough=%.2f)", cmtPrefix, Close[1], refPendPx)
                         : StringFormat("%s invalidated (Close[1]=%.2f > Peak=%.2f)", cmtPrefix, Close[1], refPendPx);
      if(SafeOrderDelete(tkt, clrOrange, "EmaExtremePendingCleanup", why))
         refPendPx = 0.0;
      return;
   }
   // LIVE 9077: Cancel unfilled pending if either Close[1] or pending entry is no longer >= $500 on the proper side of EMA300
   if(InpEmaExtMinEmaDistanceRaw > 0.0 && curEma1 > 0.0 && OrderSelect(tkt, SELECT_BY_TICKET))
   {
      double ordPx = OrderOpenPrice();
      double dClose = 0.0, dEntry = 0.0;
      bool okClose = IsEmaExtremeSignedDistOk(isBuy, Close[1], curEma1, dClose);
      bool okEntry = IsEmaExtremeSignedDistOk(isBuy, ordPx,    curEma1, dEntry);
      if(!okClose || !okEntry)
      {
         string sideTxt = isBuy ? "below" : "above";
         string why = StringFormat("%s cancelled: EMA dist < $%.0f %s EMA300 (CloseDist=$%.1f, EntryDist=$%.1f, Entry=%.2f, EMA=%.2f)",
                                   cmtPrefix, InpEmaExtMinEmaDistanceRaw, sideTxt, dClose, dEntry, ordPx, curEma1);
         if(SafeOrderDelete(tkt, clrOrange, "EmaExtremePendingCleanup", why))
            refPendPx = 0.0;
      }
   }
}

void CleanupInvalidatedEmaExtremePendings()
{
   double curEma1 = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 1);
   CleanupOneEmaExtremePending("EMAA_TOP_SELL", OP_SELLSTOP, false, g_emaExtATopPendPeak,   curEma1);
   CleanupOneEmaExtremePending("EMAA_LOW_BUY",  OP_BUYSTOP,  true,  g_emaExtALowPendTrough, curEma1);
   CleanupOneEmaExtremePending("EMAB_TOP_SELL", OP_SELLSTOP, false, g_emaExtBTopPendPeak,   curEma1);
   CleanupOneEmaExtremePending("EMAB_LOW_BUY",  OP_BUYSTOP,  true,  g_emaExtBLowPendTrough, curEma1);
}

// LIVE 9065: Block EMAA_/EMAB_ orders while an unbroken opposite staircase is active (wait until L(N-1)/H(N-1) is broken)
bool IsEmaExtremeBlockedByUnbrokenOppStaircase(bool isBuy, string &outReason)
{
   outReason = "";
   if(!InpEmaExtWaitOppStairBreak || !InpEnableOvernightStaircaseGuard || !IsOvernightStaircaseWindowGST() || IsStaircasePausedByActiveSpike())
      return false;
   int minSteps = MathMax(2, InpStaircaseOrderMinSteps);
   if(isBuy)
   {
      if(g_stairLowCount >= minSteps && !g_stairLowSellBlocked && !g_stairLowArmed &&
         Close[1] <= g_stairLowPrices[g_stairLowCount - 2])
      {
         outReason = StringFormat("Unbroken DOWN staircase L%d (L%d=%.2f not reclaimed, Close[1]=%.2f)",
                                  g_stairLowCount, g_stairLowCount - 1, g_stairLowPrices[g_stairLowCount - 2], Close[1]);
         return true;
      }
   }
   else
   {
      if(g_stairHighCount >= minSteps && !g_stairHighBuyBlocked && !g_stairHighArmed &&
         Close[1] >= g_stairHighPrices[g_stairHighCount - 2])
      {
         outReason = StringFormat("Unbroken UP staircase H%d (H%d=%.2f not broken, Close[1]=%.2f)",
                                  g_stairHighCount, g_stairHighCount - 1, g_stairHighPrices[g_stairHighCount - 2], Close[1]);
         return true;
      }
   }
   return false;
}

// LIVE 9079: Block new EMAA_/EMAB_ orders while current EMA-flip area has seen a Spike signal (until EMADirection flips)
bool IsEmaExtremeBlockedBySpikeInEmaFlip(string &outReason)
{
   outReason = "";
   if(!InpEmaExtBlockOnSpikeUntilEmaFlip)
      return false;
   if(!g_blockProfitReEntryAfterSpikeUntilEmaFlip)
      return false;
   outReason = StringFormat("Spike detected in this EMA-flip leg at %s (EMADir=%+d) -> EMAA_/EMAB_ blocked until EMA flips",
                            TimeToString(g_profitReEntrySpikeBlockTime, TIME_DATE|TIME_MINUTES),
                            g_profitReEntrySpikeBlockEmaDir);
   return true;
}

int PlaceEmaExtremePendingOrder(bool isBuy, string cmtPrefix, double refExtremePx, string reasonTxt)
{
   if(!EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return -1;
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return -1;

   string spkFlipRsn = "";
   if(IsEmaExtremeBlockedBySpikeInEmaFlip(spkFlipRsn))
   {
      int blkOpS = isBuy ? OP_BUYSTOP : OP_SELLSTOP;
      RecordLastOrderCreationBlock((isBuy ? "BUY BLOCKED | SPIKE IN EMA FLIP" : "SELL BLOCKED | SPIKE IN EMA FLIP"),
                                   spkFlipRsn, blkOpS, cmtPrefix);
      return -1;
   }

   // LIVE 1076: Block counter-EMA waterfall knife catching (EMAB_LOW_BUY in bear dump / EMAA_HIGH_SELL in bull surge)
   if(InpEmaExtBlockCounterStrongEma && InpEmaExtBlockCounterEmaAngleDeg > 0.0)
   {
      double angExt = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
      bool ctrBear = (isBuy  && EMADirection == -1 && angExt <= -InpEmaExtBlockCounterEmaAngleDeg);
      bool ctrBull = (!isBuy && EMADirection ==  1 && angExt >=  InpEmaExtBlockCounterEmaAngleDeg);
      if(ctrBear || ctrBull)
      {
         int blkOpE = isBuy ? OP_BUYSTOP : OP_SELLSTOP;
         RecordLastOrderCreationBlock((isBuy ? "BUY BLOCKED | WATERFALL KNIFE" : "SELL BLOCKED | WATERFALL SURGE"),
                                      StringFormat("EMADir=%+d Angle30=%.1f deg (limit +/-%.1f) -> skipped '%s'",
                                                   EMADirection, angExt, InpEmaExtBlockCounterEmaAngleDeg, cmtPrefix),
                                      blkOpE, cmtPrefix);
         return -1;
      }
   }

   string oppStairRsn = "";
   if(IsEmaExtremeBlockedByUnbrokenOppStaircase(isBuy, oppStairRsn))
   {
      int blkOp = isBuy ? OP_BUYSTOP : OP_SELLSTOP;
      RecordLastOrderCreationBlock((isBuy ? "BUY BLOCKED | UNBROKEN DN STAIR" : "SELL BLOCKED | UNBROKEN UP STAIR"),
                                   oppStairRsn, blkOp, cmtPrefix);
      return -1;
   }

   int pendType = isBuy ? OP_BUYSTOP : OP_SELLSTOP;
   if(FindActiveEmaExtremePending(cmtPrefix, pendType) > 0)
      return -1;

   RefreshRates();
   double minStop = GetRequiredStopDistance();
   double pendGap = (InpEmaExtPendingGapRaw > 0.0) ? InpEmaExtPendingGapRaw : GetSSLLongShortPendingGapRaw(pendType, false);
   if(pendGap < minStop)
      pendGap = minStop;

   double entryPx = NormalizeDouble(isBuy ? (Ask + pendGap) : (Bid - pendGap), Digits);

   // LIVE 9077: Enforce signed min distance from EMA300 on BOTH Close[1] and pending entryPx (BUY below EMA, SELL above EMA)
   if(InpEmaExtMinEmaDistanceRaw > 0.0)
   {
      double curEma1 = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 1);
      double dClose = 0.0, dEntry = 0.0;
      bool okClose = IsEmaExtremeSignedDistOk(isBuy, Close[1], curEma1, dClose);
      bool okEntry = IsEmaExtremeSignedDistOk(isBuy, entryPx,  curEma1, dEntry);
      if(!okClose || !okEntry)
      {
         string gate = StringFormat("%s BLOCKED | EMA DIST < $%.0f", (isBuy ? "BUY" : "SELL"), InpEmaExtMinEmaDistanceRaw);
         string why  = StringFormat("Need >= $%.0f %s EMA300 (EMA=%.2f | Close[1]=%.2f Dist=$%.1f | Entry=%.2f Dist=$%.1f)",
                                    InpEmaExtMinEmaDistanceRaw, (isBuy ? "below" : "above"),
                                    curEma1, Close[1], dClose, entryPx, dEntry);
         RecordLastOrderCreationBlock(gate, why, pendType, cmtPrefix);
         return -1;
      }
   }

   double slDist  = MathMax(minStop, ((InpEmaExtStopLossRaw > 0.0) ? InpEmaExtStopLossRaw : 500.0));
   double tpDist  = MathMax(minStop, GetDynamicTakeProfitRawPriceGap(cmtPrefix));
   double slPx    = NormalizeDouble(isBuy ? (entryPx - slDist) : (entryPx + slDist), Digits);
   double tpPx    = NormalizeDouble(isBuy ? (entryPx + tpDist) : (entryPx - tpDist), Digits);

   double mult = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double baseLot = (InpEmaExtLotBase > 0.0) ? InpEmaExtLotBase : 0.01;
   double lots = NormalizeLots(baseLot * mult);
   if(lots <= 0.0)
      return -1;

   color clr = isBuy ? clrLime : clrTomato;
   int tkt = SafeOrderSend(Symbol(), pendType, lots, entryPx, Slippage, slPx, tpPx,
                           cmtPrefix, MagicNumber, clr, "EmaExtremeOrders", reasonTxt);
   if(tkt > 0)
   {
      LogEAEvent("INFO", "EMA_EXTREME_PENDING",
                 StringFormat("#%d %s %s %.2fL @ %.2f | SL=%.2f ($%.0f) TP=%.2f | Ref=%.2f | %s",
                              tkt, cmtPrefix, (isBuy ? "BUY STOP" : "SELL STOP"),
                              lots, entryPx, slPx, slDist, tpPx, refExtremePx, reasonTxt));
   }
   return tkt;
}

// LIVE 9058: Backfill historical EMA-HI/EMA-LO (Method A) and ES-HI/ES-LO (Method B) icons on load (icons only; no orders)
void BackfillEmaExtremeIcons()
{
   if(g_emaExtIconsBackfilled)
      return;
   if(!InpEmaExtShowIcons || InpEmaExtIconBackfillBars <= 0 || IsOptimization())
   {
      g_emaExtIconsBackfilled = true;
      return;
   }
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   int pivN = MathMax(2, InpEmaExtMethodAPivotBars);
   int maxAvail = Bars - InpEMA200Period - 5;
   if(maxAvail < pivN * 2 + 5)
      return;

   int count = MathMin(maxAvail, InpEmaExtIconBackfillBars + pivN + 2);
   double emaArr[];
   ArrayResize(emaArr, count);
   // Index 0 = oldest shift (count), index (count-1) = shift 1
   for(int i = 0; i < count; i++)
   {
      int s = count - i;
      emaArr[i] = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, s);
   }

   int cntA = 0, cntB = 0;

   // Method A backfill: yellow EMA curve swing pivots
   if(InpEmaExtEnableMethodA)
   {
      double minTurn = MathMax(0.0, InpEmaExtMethodAMinTurnRaw);
      for(int i = pivN; i < count - pivN; i++)
      {
         int s = count - i;
         int confShift = s - pivN;
         if(confShift < 1)
            continue;
         double emaPiv = emaArr[i];
         if(emaPiv <= 0.0)
            continue;
         bool isTop = true, isLow = true;
         for(int j = 1; j <= pivN; j++)
         {
            if(emaPiv <= emaArr[i - j] || emaPiv < emaArr[i + j]) isTop = false;
            if(emaPiv >= emaArr[i - j] || emaPiv > emaArr[i + j]) isLow = false;
         }
         double emaL = emaArr[i - pivN];
         double emaR = emaArr[i + pivN];
         datetime pivT = Time[s];
         double confEma = emaArr[i + pivN];
         double dTopConf = 0.0, dLowConf = 0.0;
         bool topDistOk = IsEmaExtremeSignedDistOk(false, Close[confShift], confEma, dTopConf);
         bool lowDistOk = IsEmaExtremeSignedDistOk(true,  Close[confShift], confEma, dLowConf);

         if(isTop && topDistOk && (minTurn <= 0.0 || ((emaPiv - emaL) >= minTurn && (emaPiv - emaR) >= minTurn)))
         {
            if(Close[confShift] < Close[confShift + 1] || Close[confShift] < emaPiv)
            {
               string rsnA = StringFormat("EMA%d TOP pivot %.2f @ %s (turn $%.1f/$%.1f) [HIST]",
                                          InpEMA200Period, emaPiv, TimeToString(pivT, TIME_MINUTES), emaPiv - emaL, emaPiv - emaR);
               DrawEmaExtremeIcon("ATOP", pivT, emaPiv, true, "EMA-HI", clrGold, 226, rsnA, s);
               cntA++;
            }
         }
         if(isLow && lowDistOk && (minTurn <= 0.0 || ((emaL - emaPiv) >= minTurn && (emaR - emaPiv) >= minTurn)))
         {
            if(Close[confShift] > Close[confShift + 1] || Close[confShift] > emaPiv)
            {
               string rsnAL = StringFormat("EMA%d LOW pivot %.2f @ %s (turn $%.1f/$%.1f) [HIST]",
                                           InpEMA200Period, emaPiv, TimeToString(pivT, TIME_MINUTES), emaL - emaPiv, emaR - emaPiv);
               DrawEmaExtremeIcon("ALOW", pivT, emaPiv, false, "EMA-LO", clrAqua, 225, rsnAL, s);
               cntA++;
            }
         }
      }
   }

   // Method B backfill: price stretch extremes away from EMA300 + reversal close confirm
   if(InpEmaExtEnableMethodB && InpEmaExtMethodBMinDistRaw > 0.0)
   {
      int st = 0;
      double pk = 0.0, tr = 0.0;
      datetime pkT = 0, trT = 0, lastTop = 0, lastLow = 0;
      int pkShift = 1, trShift = 1;
      double minD = InpEmaExtMethodBMinDistRaw;

      for(int i = 1; i < count; i++)
      {
         int s = count - i;
         double ema1 = emaArr[i];
         if(ema1 <= 0.0)
            continue;
         double dist = Close[s] - ema1;

         if(dist >= minD)
         {
            if(st != 1)
            {
               st = 1; pk = High[s]; pkT = Time[s]; pkShift = s;
            }
            else if(High[s] > pk)
            {
               pk = High[s]; pkT = Time[s]; pkShift = s;
            }
            else if(pkT != lastTop && Close[s] < Low[s + 1] && Close[s] < Close[s + 1])
            {
               string rsnB = StringFormat("EMA%d stretch TOP +$%.0f (Peak=%.2f @ %s) [HIST]",
                                          InpEMA200Period, pk - ema1, pk, TimeToString(pkT, TIME_MINUTES));
               DrawEmaExtremeIcon("BTOP", pkT, pk, true, "ES-HI", clrOrangeRed, 242, rsnB, pkShift);
               lastTop = pkT;
               st = 0;
               cntB++;
            }
         }
         else if(dist <= -minD)
         {
            if(st != -1)
            {
               st = -1; tr = Low[s]; trT = Time[s]; trShift = s;
            }
            else if(Low[s] < tr)
            {
               tr = Low[s]; trT = Time[s]; trShift = s;
            }
            else if(trT != lastLow && Close[s] > High[s + 1] && Close[s] > Close[s + 1])
            {
               string rsnBL = StringFormat("EMA%d stretch LOW -$%.0f (Trough=%.2f @ %s) [HIST]",
                                           InpEMA200Period, ema1 - tr, tr, TimeToString(trT, TIME_MINUTES));
               DrawEmaExtremeIcon("BLOW", trT, tr, false, "ES-LO", clrSpringGreen, 241, rsnBL, trShift);
               lastLow = trT;
               st = 0;
               cntB++;
            }
         }
         else if(MathAbs(dist) < minD * 0.5)
         {
            st = 0;
         }
      }
   }

   g_emaExtIconsBackfilled = true;
   if(!IsTesting() && !IsOptimization())
      ChartRedraw(0);
   LogEAEvent("INFO", "EMA_EXTREME_BACKFILL",
              StringFormat("Backfilled EMA extreme icons (bars=%d | MethodA=%d | MethodB=%d | MinTurn=$%.1f | MinDist=$%.0f | icons only)",
                           count, cntA, cntB, InpEmaExtMethodAMinTurnRaw, InpEmaExtMethodBMinDistRaw));
}

void ProcessEmaExtremePendingOrders()
{
   if(!InpEnableEmaExtremeOrders || !EAStartupComplete || Bars < InpEMA200Period + InpEmaExtMethodAPivotBars * 2 + 5)
      return;
   if(!g_emaExtIconsBackfilled)
      BackfillEmaExtremeIcons();
   if(Time[0] == g_emaExtLastBarTime)
      return;

   CleanupInvalidatedEmaExtremePendings();

   // LIVE 9056: Pause creating new EMAA_/EMAB_ orders while SPIKE signal is active
   if(IsStaircasePausedByActiveSpike())
      return;

   g_emaExtLastBarTime = Time[0];

   // LIVE 9079: Do not create EMAA_/EMAB_ orders if the current EMA-flip area has seen a Spike signal (until EMADirection flips)
   string spkFlipRsnBar = "";
   if(IsEmaExtremeBlockedBySpikeInEmaFlip(spkFlipRsnBar))
   {
      static datetime s_lastEmaExtSpkFlipLogT = 0;
      if(s_lastEmaExtSpkFlipLogT != g_profitReEntrySpikeBlockTime)
      {
         s_lastEmaExtSpkFlipLogT = g_profitReEntrySpikeBlockTime;
         RecordLastOrderCreationBlock("EMAEXT BLOCKED | SPIKE IN EMA FLIP", spkFlipRsnBar, OP_BUYSTOP, "EMAA/EMAB");
         PrintFormat(">>> [EMA_EXTREME BLOCKED] %s", spkFlipRsnBar);
      }
      g_emaExtBState = 0;
      return;
   }

   // LIVE 9063: Require minimum raw $ |Close[1] - EMA300| before evaluating Method A / Method B signals & orders
   double curEma1    = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 1);
   double curEmaDist = (curEma1 > 0.0) ? MathAbs(Close[1] - curEma1) : 0.0;
   if(InpEmaExtMinEmaDistanceRaw > 0.0 && curEmaDist < InpEmaExtMinEmaDistanceRaw)
   {
      if(InpEmaExtMethodBMinDistRaw > 0.0 && curEmaDist < InpEmaExtMethodBMinDistRaw * 0.5)
         g_emaExtBState = 0;
      return;
   }

   // ===== METHOD A: Yellow EMA300 curve confirmed swing high (TOP->SELL) / swing low (LOW->BUY) =====
   if(InpEmaExtEnableMethodA)
   {
      int pivN = MathMax(2, InpEmaExtMethodAPivotBars);
      int pivIdx = 1 + pivN;
      if(pivIdx + pivN < Bars)
      {
         double emaPiv = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, pivIdx);
         bool isTop = true, isLow = true;
         for(int j = 1; j <= pivN; j++)
         {
            double emaOlder = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, pivIdx + j);
            double emaNewer = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, pivIdx - j);
            if(emaPiv <= emaOlder || emaPiv < emaNewer) isTop = false;
            if(emaPiv >= emaOlder || emaPiv > emaNewer) isLow = false;
         }
         double emaL = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, pivIdx + pivN);
         double emaR = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, pivIdx - pivN);
         double minTurn = MathMax(0.0, InpEmaExtMethodAMinTurnRaw);
         datetime pivT = Time[pivIdx];

         if(isTop && pivT != g_emaExtLastATopTime &&
            (minTurn <= 0.0 || ((emaPiv - emaL) >= minTurn && (emaPiv - emaR) >= minTurn)))
         {
            // Confirm price already below peak candle close/momentum before placing SELL STOP
            if(Close[1] < Close[2] || Close[1] < emaPiv)
            {
               double dAT = 0.0;
               string oppBlkAT = "";
               if(!IsEmaExtremeSignedDistOk(false, Close[1], curEma1, dAT))
               {
                  RecordLastOrderCreationBlock(StringFormat("SELL BLOCKED | EMA DIST < $%.0f", InpEmaExtMinEmaDistanceRaw),
                                               StringFormat("Need >= $%.0f above EMA300 (EMA=%.2f | Close[1]=%.2f | SignedDist=$%.1f)",
                                                            InpEmaExtMinEmaDistanceRaw, curEma1, Close[1], dAT),
                                               OP_SELLSTOP, "EMAA_TOP_SELL");
               }
               else if(IsEmaExtremeBlockedByUnbrokenOppStaircase(false, oppBlkAT))
               {
                  RecordLastOrderCreationBlock("SELL BLOCKED | UNBROKEN UP STAIR", oppBlkAT, OP_SELLSTOP, "EMAA_TOP_SELL");
               }
               else
               {
                  int hiBar = iHighest(Symbol(), Period(), MODE_HIGH, pivN * 2 + 1, 1);
                  double peakPx = (hiBar >= 1) ? High[hiBar] : High[pivIdx];
                  string rsnA = StringFormat("EMA%d TOP pivot %.2f @ %s (turn $%.1f/$%.1f)",
                                             InpEMA200Period, emaPiv, TimeToString(pivT, TIME_MINUTES), emaPiv - emaL, emaPiv - emaR);
                  DrawEmaExtremeIcon("ATOP", pivT, emaPiv, true, "EMA-HI", clrGold, 226, rsnA);
                  int tkt = PlaceEmaExtremePendingOrder(false, "EMAA_TOP_SELL", peakPx, rsnA);
                  if(tkt > 0)
                  {
                     g_emaExtLastATopTime = pivT;
                     g_emaExtATopPendPeak = peakPx;
                  }
               }
            }
         }
         if(isLow && pivT != g_emaExtLastALowTime &&
            (minTurn <= 0.0 || ((emaL - emaPiv) >= minTurn && (emaR - emaPiv) >= minTurn)))
         {
            if(Close[1] > Close[2] || Close[1] > emaPiv)
            {
               double dAL = 0.0;
               string oppBlkAL = "";
               if(!IsEmaExtremeSignedDistOk(true, Close[1], curEma1, dAL))
               {
                  RecordLastOrderCreationBlock(StringFormat("BUY BLOCKED | EMA DIST < $%.0f", InpEmaExtMinEmaDistanceRaw),
                                               StringFormat("Need >= $%.0f below EMA300 (EMA=%.2f | Close[1]=%.2f | SignedDist=$%.1f)",
                                                            InpEmaExtMinEmaDistanceRaw, curEma1, Close[1], dAL),
                                               OP_BUYSTOP, "EMAA_LOW_BUY");
               }
               else if(IsEmaExtremeBlockedByUnbrokenOppStaircase(true, oppBlkAL))
               {
                  RecordLastOrderCreationBlock("BUY BLOCKED | UNBROKEN DN STAIR", oppBlkAL, OP_BUYSTOP, "EMAA_LOW_BUY");
               }
               else
               {
                  int loBar = iLowest(Symbol(), Period(), MODE_LOW, pivN * 2 + 1, 1);
                  double troughPx = (loBar >= 1) ? Low[loBar] : Low[pivIdx];
                  string rsnAL = StringFormat("EMA%d LOW pivot %.2f @ %s (turn $%.1f/$%.1f)",
                                              InpEMA200Period, emaPiv, TimeToString(pivT, TIME_MINUTES), emaL - emaPiv, emaR - emaPiv);
                  DrawEmaExtremeIcon("ALOW", pivT, emaPiv, false, "EMA-LO", clrAqua, 225, rsnAL);
                  int tkt = PlaceEmaExtremePendingOrder(true, "EMAA_LOW_BUY", troughPx, rsnAL);
                  if(tkt > 0)
                  {
                     g_emaExtLastALowTime   = pivT;
                     g_emaExtALowPendTrough = troughPx;
                  }
               }
            }
         }
      }
   }

   // ===== METHOD B: Price stretch extreme away from EMA300 + reversal close confirmation =====
   if(InpEmaExtEnableMethodB && InpEmaExtMethodBMinDistRaw > 0.0)
   {
      double ema1 = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 1);
      if(ema1 > 0.0)
      {
         double dist = Close[1] - ema1;
         double minD = InpEmaExtMethodBMinDistRaw;

         if(dist >= minD)
         {
            if(g_emaExtBState != 1)
            {
               g_emaExtBState    = 1;
               g_emaExtBPeakPx   = High[1];
               g_emaExtBPeakTime = Time[1];
            }
            else if(High[1] > g_emaExtBPeakPx)
            {
               g_emaExtBPeakPx   = High[1];
               g_emaExtBPeakTime = Time[1];
            }
            else if(g_emaExtBPeakTime != g_emaExtLastBTopTime &&
                    Close[1] < Low[2] && Close[1] < Close[2])
            {
               string oppBlkBT = "";
               if(IsEmaExtremeBlockedByUnbrokenOppStaircase(false, oppBlkBT))
               {
                  RecordLastOrderCreationBlock("SELL BLOCKED | UNBROKEN UP STAIR", oppBlkBT, OP_SELLSTOP, "EMAB_TOP_SELL");
               }
               else
               {
                  string rsnB = StringFormat("EMA%d stretch TOP +$%.0f (Peak=%.2f @ %s, Close[1]=%.2f < Low[2]=%.2f)",
                                             InpEMA200Period, g_emaExtBPeakPx - ema1, g_emaExtBPeakPx,
                                             TimeToString(g_emaExtBPeakTime, TIME_MINUTES), Close[1], Low[2]);
                  DrawEmaExtremeIcon("BTOP", g_emaExtBPeakTime, g_emaExtBPeakPx, true, "ES-HI", clrOrangeRed, 242, rsnB);
                  int tkt = PlaceEmaExtremePendingOrder(false, "EMAB_TOP_SELL", g_emaExtBPeakPx, rsnB);
                  g_emaExtLastBTopTime = g_emaExtBPeakTime;
                  g_emaExtBState       = 0;
                  if(tkt > 0)
                     g_emaExtBTopPendPeak = g_emaExtBPeakPx;
               }
            }
         }
         else if(dist <= -minD)
         {
            if(g_emaExtBState != -1)
            {
               g_emaExtBState      = -1;
               g_emaExtBTroughPx   = Low[1];
               g_emaExtBTroughTime = Time[1];
            }
            else if(Low[1] < g_emaExtBTroughPx)
            {
               g_emaExtBTroughPx   = Low[1];
               g_emaExtBTroughTime = Time[1];
            }
            else if(g_emaExtBTroughTime != g_emaExtLastBLowTime &&
                    Close[1] > High[2] && Close[1] > Close[2])
            {
               string oppBlkBL = "";
               if(IsEmaExtremeBlockedByUnbrokenOppStaircase(true, oppBlkBL))
               {
                  RecordLastOrderCreationBlock("BUY BLOCKED | UNBROKEN DN STAIR", oppBlkBL, OP_BUYSTOP, "EMAB_LOW_BUY");
               }
               else
               {
                  string rsnBL = StringFormat("EMA%d stretch LOW -$%.0f (Trough=%.2f @ %s, Close[1]=%.2f > High[2]=%.2f)",
                                              InpEMA200Period, ema1 - g_emaExtBTroughPx, g_emaExtBTroughPx,
                                              TimeToString(g_emaExtBTroughTime, TIME_MINUTES), Close[1], High[2]);
                  DrawEmaExtremeIcon("BLOW", g_emaExtBTroughTime, g_emaExtBTroughPx, false, "ES-LO", clrSpringGreen, 241, rsnBL);
                  int tkt = PlaceEmaExtremePendingOrder(true, "EMAB_LOW_BUY", g_emaExtBTroughPx, rsnBL);
                  g_emaExtLastBLowTime = g_emaExtBTroughTime;
                  g_emaExtBState       = 0;
                  if(tkt > 0)
                     g_emaExtBLowPendTrough = g_emaExtBTroughPx;
               }
            }
         }
         else if(MathAbs(dist) < minD * 0.5)
         {
            g_emaExtBState = 0;
         }
      }
   }
}

#endif
