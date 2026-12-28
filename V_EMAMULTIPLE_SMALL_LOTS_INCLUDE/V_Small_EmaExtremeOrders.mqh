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
void DrawEmaExtremeIcon(string idTag, datetime t, double refPrice, bool isTop, string labelTxt, color clr, int arrowCode, string tip)
{
   if(!InpEmaExtShowIcons || IsOptimization() || t <= 0 || refPrice <= 0.0)
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   double atr1 = iATR(Symbol(), Period(), 14, 1);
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

void CleanupInvalidatedEmaExtremePendings()
{
   int tkt;
   if(g_emaExtATopPendPeak > 0.0)
   {
      tkt = FindActiveEmaExtremePending("EMAA_TOP_SELL", OP_SELLSTOP);
      if(tkt <= 0)
         g_emaExtATopPendPeak = 0.0;
      else if(Close[1] > g_emaExtATopPendPeak)
      {
         if(SafeOrderDelete(tkt, clrOrange, "EmaExtremePendingCleanup",
                            StringFormat("EMAA_TOP_SELL invalidated (Close[1]=%.2f > Peak=%.2f)", Close[1], g_emaExtATopPendPeak)))
            g_emaExtATopPendPeak = 0.0;
      }
   }
   if(g_emaExtALowPendTrough > 0.0)
   {
      tkt = FindActiveEmaExtremePending("EMAA_LOW_BUY", OP_BUYSTOP);
      if(tkt <= 0)
         g_emaExtALowPendTrough = 0.0;
      else if(Close[1] < g_emaExtALowPendTrough)
      {
         if(SafeOrderDelete(tkt, clrOrange, "EmaExtremePendingCleanup",
                            StringFormat("EMAA_LOW_BUY invalidated (Close[1]=%.2f < Trough=%.2f)", Close[1], g_emaExtALowPendTrough)))
            g_emaExtALowPendTrough = 0.0;
      }
   }
   if(g_emaExtBTopPendPeak > 0.0)
   {
      tkt = FindActiveEmaExtremePending("EMAB_TOP_SELL", OP_SELLSTOP);
      if(tkt <= 0)
         g_emaExtBTopPendPeak = 0.0;
      else if(Close[1] > g_emaExtBTopPendPeak)
      {
         if(SafeOrderDelete(tkt, clrOrange, "EmaExtremePendingCleanup",
                            StringFormat("EMAB_TOP_SELL invalidated (Close[1]=%.2f > Peak=%.2f)", Close[1], g_emaExtBTopPendPeak)))
            g_emaExtBTopPendPeak = 0.0;
      }
   }
   if(g_emaExtBLowPendTrough > 0.0)
   {
      tkt = FindActiveEmaExtremePending("EMAB_LOW_BUY", OP_BUYSTOP);
      if(tkt <= 0)
         g_emaExtBLowPendTrough = 0.0;
      else if(Close[1] < g_emaExtBLowPendTrough)
      {
         if(SafeOrderDelete(tkt, clrOrange, "EmaExtremePendingCleanup",
                            StringFormat("EMAB_LOW_BUY invalidated (Close[1]=%.2f < Trough=%.2f)", Close[1], g_emaExtBLowPendTrough)))
            g_emaExtBLowPendTrough = 0.0;
      }
   }
}

int PlaceEmaExtremePendingOrder(bool isBuy, string cmtPrefix, double refExtremePx, string reasonTxt)
{
   if(!EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return -1;
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return -1;

   int pendType = isBuy ? OP_BUYSTOP : OP_SELLSTOP;
   if(FindActiveEmaExtremePending(cmtPrefix, pendType) > 0)
      return -1;

   RefreshRates();
   double minStop = GetRequiredStopDistance();
   double pendGap = (InpEmaExtPendingGapRaw > 0.0) ? InpEmaExtPendingGapRaw : GetSSLLongShortPendingGapRaw(pendType, false);
   if(pendGap < minStop)
      pendGap = minStop;

   double entryPx = NormalizeDouble(isBuy ? (Ask + pendGap) : (Bid - pendGap), Digits);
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

void ProcessEmaExtremePendingOrders()
{
   if(!InpEnableEmaExtremeOrders || !EAStartupComplete || Bars < InpEMA200Period + InpEmaExtMethodAPivotBars * 2 + 5)
      return;
   if(Time[0] == g_emaExtLastBarTime)
      return;

   CleanupInvalidatedEmaExtremePendings();

   // LIVE 9056: Pause creating new EMAA_/EMAB_ orders while SPIKE signal is active
   if(IsStaircasePausedByActiveSpike())
      return;

   g_emaExtLastBarTime = Time[0];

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
         if(isLow && pivT != g_emaExtLastALowTime &&
            (minTurn <= 0.0 || ((emaL - emaPiv) >= minTurn && (emaR - emaPiv) >= minTurn)))
         {
            if(Close[1] > Close[2] || Close[1] > emaPiv)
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
         else if(MathAbs(dist) < minD * 0.5)
         {
            g_emaExtBState = 0;
         }
      }
   }
}

#endif
