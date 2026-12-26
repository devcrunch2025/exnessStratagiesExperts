//+------------------------------------------------------------------+
//|                                   V_Small_AIPatternEngine.mqh    |
//|  LIVE 8003: Pure order-creation strategies (same MagicNumber).   |
//|  Profit collection, trailing SL, rescue, PayoffJar, partial      |
//|  closes & DayEq handling are unified with all non-SPIKE orders.  |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_AI_PATTERN_ENGINE_MQH__
#define __V_SMALL_AI_PATTERN_ENGINE_MQH__

#define AI_PAT_COUNT 12

// State tracking (per pattern cooldown & per TF closed-bar gate)
datetime g_aiLastBarM1  = 0;
datetime g_aiLastBarM5  = 0;
datetime g_aiLastBarM15 = 0;
datetime g_aiLastSigTime[AI_PAT_COUNT];
bool     g_aiPatInitDone = false;

bool IsAiPatternOrder(string comment)
  {
   return (StringFind(comment, "AIPAT_", 0) == 0);
  }

void AiPatEnsureInit()
  {
   if(g_aiPatInitDone)
      return;
   for(int i = 0; i < AI_PAT_COUNT; i++)
      g_aiLastSigTime[i] = 0;
   g_aiPatInitDone = true;
  }

string AiPatComment(int idx)
  {
   switch(idx)
     {
      case 0: return "AIPAT_M15_PB_S";
      case 1: return "AIPAT_M15_FU_B";
      case 2: return "AIPAT_M15_NYF_S";
      case 3: return "AIPAT_M15_ASX_B";
      case 4: return "AIPAT_M1_ASF_S";
      case 5: return "AIPAT_M5_NYH_S";
      case 6: return "AIPAT_M5_FIM_S";
      case 7: return "AIPAT_M1_R300_B";
      case 8: return "AIPAT_M15_NYX_S";
      case 9: return "AIPAT_M5_LBR_S";
      case 10: return "AIPAT_M15_ASX_S";
      case 11: return "AIPAT_M1_ADF_S";
     }
   return "AIPAT_UNK";
  }

int AiPatMaxHoldMin(int idx)
  {
   switch(idx)
     {
      case 0:
      case 1:
      case 2:
      case 3:
      case 8:
      case 10: return 720; // M15: 12h
      case 4:
      case 11: return 120; // M1 Asia: 2h
      case 5:
      case 6:
      case 9: return 360; // M5: 6h
      case 7: return 180; // M1 raw300: 3h
     }
   return 360;
  }

int AiPatMaxHoldFromComment(string cmt)
  {
   for(int i = 0; i < AI_PAT_COUNT; i++)
     {
      if(StringFind(cmt, AiPatComment(i), 0) == 0)
         return AiPatMaxHoldMin(i);
     }
   return 720;
  }

double AiAvgRange20(int tf, int startShift)
  {
   double sum = 0.0;
   int cnt = 0;
   for(int s = startShift; s < startShift + 20; s++)
     {
      double hi = iHigh(Symbol(), tf, s);
      double lo = iLow(Symbol(), tf, s);
      if(hi >= lo && hi > 0.0)
        {
         sum += (hi - lo);
         cnt++;
        }
     }
   return (cnt > 0) ? (sum / cnt) : 0.0;
  }

double AiNormalizeLot(double reqLot)
  {
   double minLot  = MarketInfo(Symbol(), MODE_MINLOT);
   double maxLot  = MarketInfo(Symbol(), MODE_MAXLOT);
   double lotStep = MarketInfo(Symbol(), MODE_LOTSTEP);
   if(minLot <= 0.0)  minLot  = 0.01;
   if(maxLot <= 0.0)  maxLot  = 100.0;
   if(lotStep <= 0.0) lotStep = 0.01;
   double mult = (InpAiUseBalanceMultiplier && balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double lots = reqLot * mult;
   lots = MathFloor(lots / lotStep + 1e-8) * lotStep;
   if(lots < minLot) lots = minLot;
   if(lots > maxLot) lots = maxLot;
   return NormalizeDouble(lots, 2);
  }

int AiCountOpenForPattern(string patCmt)
  {
   int cnt = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int ot = OrderType();
      if(ot != OP_BUY && ot != OP_SELL)
         continue;
      if(StringFind(OrderComment(), patCmt, 0) == 0)
         cnt++;
     }
   return cnt;
  }

int AiCountOpenTotal()
  {
   int cnt = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int ot = OrderType();
      if(ot != OP_BUY && ot != OP_SELL)
         continue;
      if(IsAiPatternOrder(OrderComment()))
         cnt++;
     }
   return cnt;
  }

bool AiCooldownOk(int idx, int tfMin, int cooldownBars, datetime closedBarTime)
  {
   if(g_aiLastSigTime[idx] <= 0)
      return true;
   int needSec = cooldownBars * tfMin * 60;
   return ((closedBarTime - g_aiLastSigTime[idx]) >= needSec);
  }

bool AiOpenPatternOrder(int idx, bool isBuy, double tpRaw, double slRaw, datetime sigBarTime, string reason)
  {
   string patCmt = AiPatComment(idx);
   if(AiCountOpenForPattern(patCmt) > 0)
      return false;
   if(InpAiMaxOpenTotal > 0 && AiCountOpenTotal() >= InpAiMaxOpenTotal)
      return false;
   if(!IsTradeAllowed() || !IsConnected())
      return false;

   RefreshRates();
   double spreadRaw = Ask - Bid;
   if(InpAiMaxSpreadRaw > 0.0 && spreadRaw > InpAiMaxSpreadRaw)
     {
      PrintFormat(">>> [AIPAT SKIP SPREAD] %s Spread=$%.2f > Max=$%.2f", patCmt, spreadRaw, InpAiMaxSpreadRaw);
      return false;
     }

   double lots = AiNormalizeLot(InpAiBaseLot);
   double minStop = GetRequiredStopDistance(1.1);
   double useTpRaw = (InpAiTakeProfitRaw > 0.0) ? InpAiTakeProfitRaw : tpRaw;
   double effTP = MathMax(useTpRaw, minStop + 5.0);
   double useSlRaw = (InpAiUseGlobalStopLoss && StopLossRawPriceGap > 0.0) ? StopLossRawPriceGap : slRaw;
   double effSL = MathMax(useSlRaw, minStop + 5.0);
   double price = isBuy ? Ask : Bid;
   double tpPx  = NormalizeDouble(isBuy ? (price + effTP) : (price - effTP), Digits);
   double slPx  = NormalizeDouble(isBuy ? (price - effSL) : (price + effSL), Digits);
   int    cmd   = isBuy ? OP_BUY : OP_SELL;
   color  clr   = isBuy ? clrAqua : clrMagenta;

   if(AccountFreeMarginCheck(Symbol(), cmd, lots) <= 0.0)
     {
      PrintFormat(">>> [AIPAT SKIP MARGIN] %s Lot=%.2f insufficient free margin", patCmt, lots);
      return false;
     }

   int tkt = OrderSend(Symbol(), cmd, lots, NormalizeDouble(price, Digits), 20, slPx, tpPx, patCmt, MagicNumber, 0, clr);
   if(tkt > 0)
     {
      g_aiLastSigTime[idx] = sigBarTime;
      PrintFormat(">>> [AIPAT OPEN] #%d %s %s %.2fL @ %s | TP=%s (+$%.0f) SL=%s (-$%.0f) | %s",
                  tkt, patCmt, (isBuy ? "BUY" : "SELL"), lots,
                  DoubleToString(price, Digits), DoubleToString(tpPx, Digits), effTP,
                  DoubleToString(slPx, Digits), effSL, reason);
      LogEAEvent("INFO", "AIPAT_OPEN",
                 StringFormat("#%d %s %s %.2fL @ %s TP=%s SL=%s | %s",
                              tkt, patCmt, (isBuy ? "BUY" : "SELL"), lots,
                              DoubleToString(price, Digits), DoubleToString(tpPx, Digits),
                              DoubleToString(slPx, Digits), reason));
      return true;
     }

   int err = GetLastError();
   PrintFormat(">>> [AIPAT ERR] %s OrderSend failed Err=%d | %s", patCmt, err, reason);
   LogEAEvent("ERROR", "AIPAT_SEND_ERR", StringFormat("%s Err=%d | %s", patCmt, err, reason));
   return false;
  }

void AiEvalM15Patterns(datetime closedBarT)
  {
   if(iBars(Symbol(), PERIOD_M15) < 220)
      return;

   double o1 = iOpen(Symbol(), PERIOD_M15, 1), h1 = iHigh(Symbol(), PERIOD_M15, 1), l1 = iLow(Symbol(), PERIOD_M15, 1), c1 = iClose(Symbol(), PERIOD_M15, 1);
   double o2 = iOpen(Symbol(), PERIOD_M15, 2), h2 = iHigh(Symbol(), PERIOD_M15, 2), l2 = iLow(Symbol(), PERIOD_M15, 2), c2 = iClose(Symbol(), PERIOD_M15, 2);
   double c3 = iClose(Symbol(), PERIOD_M15, 3), o3 = iOpen(Symbol(), PERIOD_M15, 3);
   double r1 = h1 - l1, b1 = MathAbs(c1 - o1);
   double r2 = h2 - l2, b2 = MathAbs(c2 - o2);
   if(r1 <= 0.0)
      return;

   double br1 = b1 / r1;
   double br2 = (r2 > 0.0) ? (b2 / r2) : 0.0;
   double a20 = MathMax(20.0, AiAvgRange20(PERIOD_M15, 2));
   double rel1 = r1 / a20;
   double rel2 = r2 / a20;

   datetime gstT = closedBarT + (ServerToDubaiOffsetHours * 3600);
   int hG = TimeHour(gstT);
   int mG = TimeMinute(gstT);

   // 0: AIPAT_M15_PB_S — EMA20<60<200, 2 green pullback bars -> red resume Body>=55%
   if(InpAiEnableM15PbSell && AiCooldownOk(0, 15, 4, closedBarT))
     {
      double e20  = iMA(Symbol(), PERIOD_M15, 20,  0, MODE_EMA, PRICE_CLOSE, 1);
      double e60  = iMA(Symbol(), PERIOD_M15, 60,  0, MODE_EMA, PRICE_CLOSE, 1);
      double e200 = iMA(Symbol(), PERIOD_M15, 200, 0, MODE_EMA, PRICE_CLOSE, 1);
      if(e20 < e60 && e60 < e200 && c3 > o3 && c2 > o2 && c1 < o1 && br1 >= 0.55)
        {
         string why = StringFormat("M15 EMA20<60<200 2G->R Rng=$%.0f (%.1fx ATR) Body=%.0f%%", r1, rel1, br1 * 100.0);
         AiOpenPatternOrder(0, false, 1000.0, 500.0, closedBarT, why);
        }
     }

   // 1: AIPAT_M15_FU_B — Bar2 green exp (>=1.5x ATR, Body>=60%) + Bar1 green follow-up (Body>=55%, Close>High[2])
   if(InpAiEnableM15FuBuy && AiCooldownOk(1, 15, 3, closedBarT))
     {
      if(rel2 >= 1.5 && br2 >= 0.60 && c2 > o2 && c1 > o1 && br1 >= 0.55 && c1 > h2)
        {
         string why = StringFormat("M15 Bar1 %.1fxATR(%.0f%%) -> Bar2 C>H2 Body=%.0f%%", rel2, br2 * 100.0, br1 * 100.0);
         AiOpenPatternOrder(1, true, 1000.0, 500.0, closedBarT, why);
        }
     }

   // 2: AIPAT_M15_NYF_S — 14:00-21:59 GST, close > prior 20-bar High (>=1.2x ATR, Body>=60%) -> SELL fade
   if(InpAiEnableM15NyFadeSell && hG >= 14 && hG <= 21 && rel1 >= 1.2 && br1 >= 0.60 && AiCooldownOk(2, 15, 4, closedBarT))
     {
      double hi20 = -1.0;
      for(int s = 2; s <= 21; s++)
        {
         double hs = iHigh(Symbol(), PERIOD_M15, s);
         if(hs > hi20) hi20 = hs;
        }
      if(hi20 > 0.0 && c1 > hi20)
        {
         string why = StringFormat("M15 NY %02d:%02d GST Broke Hi20=%.1f Rng=$%.0f (%.1fx ATR) Body=%.0f%% -> Fade SELL",
                                   hG, mG, hi20, r1, rel1, br1 * 100.0);
         AiOpenPatternOrder(2, false, 1000.0, 500.0, closedBarT, why);
        }
     }

   // 3: AIPAT_M15_ASX_B — 00:00-07:59 GST, strong green expansion (>=1.8x ATR, Body>=65%) -> BUY
   if(InpAiEnableM15AsiaExpBuy && hG >= 0 && hG < 8 && rel1 >= 1.8 && br1 >= 0.65 && c1 > o1 && AiCooldownOk(3, 15, 3, closedBarT))
     {
      string why = StringFormat("M15 Asia %02d:%02d GST Bull Exp Rng=$%.0f (%.1fx ATR) Body=%.0f%%", hG, mG, r1, rel1, br1 * 100.0);
      AiOpenPatternOrder(3, true, 1000.0, 500.0, closedBarT, why);
     }

   // 8: AIPAT_M15_NYX_S — LIVE 8004: 14:00-21:59 GST, strong red expansion (>=1.8x ATR, Body>=65%) -> SELL
   if(InpAiEnableM15NyExpSell && hG >= 14 && hG <= 21 && rel1 >= 1.8 && br1 >= 0.65 && c1 < o1 && AiCooldownOk(8, 15, 3, closedBarT))
     {
      string why = StringFormat("M15 NY %02d:%02d GST Bear Exp Rng=$%.0f (%.1fx ATR) Body=%.0f%%", hG, mG, r1, rel1, br1 * 100.0);
      AiOpenPatternOrder(8, false, 1000.0, 500.0, closedBarT, why);
     }

   // 10: AIPAT_M15_ASX_S — LIVE 8004: 00:00-07:59 GST, strong red expansion (>=1.8x ATR, Body>=65%) -> SELL
   if(InpAiEnableM15AsiaExpSell && hG >= 0 && hG < 8 && rel1 >= 1.8 && br1 >= 0.65 && c1 < o1 && AiCooldownOk(10, 15, 3, closedBarT))
     {
      string why = StringFormat("M15 Asia %02d:%02d GST Bear Exp Rng=$%.0f (%.1fx ATR) Body=%.0f%%", hG, mG, r1, rel1, br1 * 100.0);
      AiOpenPatternOrder(10, false, 1000.0, 500.0, closedBarT, why);
     }
  }

void AiEvalM5Patterns(datetime closedBarT)
  {
   if(iBars(Symbol(), PERIOD_M5) < 220)
      return;

   double o1 = iOpen(Symbol(), PERIOD_M5, 1), h1 = iHigh(Symbol(), PERIOD_M5, 1), l1 = iLow(Symbol(), PERIOD_M5, 1), c1 = iClose(Symbol(), PERIOD_M5, 1);
   double o2 = iOpen(Symbol(), PERIOD_M5, 2), h2 = iHigh(Symbol(), PERIOD_M5, 2), l2 = iLow(Symbol(), PERIOD_M5, 2), c2 = iClose(Symbol(), PERIOD_M5, 2);
   double r1 = h1 - l1, b1 = MathAbs(c1 - o1);
   double r2 = h2 - l2, b2 = MathAbs(c2 - o2);
   if(r1 <= 0.0)
      return;

   double br1 = b1 / r1;
   double br2 = (r2 > 0.0) ? (b2 / r2) : 0.0;
   double a20 = MathMax(20.0, AiAvgRange20(PERIOD_M5, 2));
   double rel1 = r1 / a20;
   double rel2 = r2 / a20;

   datetime gstT = closedBarT + (ServerToDubaiOffsetHours * 3600);
   int hG = TimeHour(gstT);
   int mG = TimeMinute(gstT);

   // 5: AIPAT_M5_NYH_S — 16:00-21:59 GST on exact :00 or :30 bar, red exp (>=1.4x ATR, Body>=65%) -> SELL
   if(InpAiEnableM5NyHhmmSell && hG >= 16 && hG <= 21 && (mG == 0 || mG == 30) && rel1 >= 1.4 && br1 >= 0.65 && c1 < o1 && AiCooldownOk(5, 5, 3, closedBarT))
     {
      string why = StringFormat("M5 NY %02d:%02d GST Bear Exp Rng=$%.0f (%.1fx ATR) Body=%.0f%%", hG, mG, r1, rel1, br1 * 100.0);
      AiOpenPatternOrder(5, false, 600.0, 300.0, closedBarT, why);
     }

   // 6: AIPAT_M5_FIM_S — Bar2 huge green (>=1.8x ATR, Body>=60%), Bar1 red (Body>=50%, Close < Bar2 mid) -> SELL
   if(InpAiEnableM5FailImpSell && AiCooldownOk(6, 5, 3, closedBarT))
     {
      double mid2 = (o2 + c2) * 0.5;
      if(rel2 >= 1.8 && br2 >= 0.60 && c2 > o2 && c1 < o1 && br1 >= 0.50 && c1 < mid2)
        {
         string why = StringFormat("M5 Bar1 Bull %.1fxATR -> Bar2 Red C<Mid(%.1f) Body=%.0f%%", rel2, mid2, br1 * 100.0);
         AiOpenPatternOrder(6, false, 600.0, 300.0, closedBarT, why);
        }
     }

   // 9: AIPAT_M5_LBR_S — LIVE 8004: 08:00-13:59 GST, Close[1] < 20-bar Low (>=1.2x ATR, Body>=60%) -> SELL breakdown
   if(InpAiEnableM5LdnBrkLowSell && hG >= 8 && hG <= 13 && rel1 >= 1.2 && br1 >= 0.60 && AiCooldownOk(9, 5, 4, closedBarT))
     {
      double lo20 = DBL_MAX;
      for(int s = 2; s <= 21; s++)
        {
         double ls = iLow(Symbol(), PERIOD_M5, s);
         if(ls > 0.0 && ls < lo20) lo20 = ls;
        }
      if(lo20 < DBL_MAX && c1 < lo20)
        {
         string why = StringFormat("M5 LDN %02d:%02d GST Broke Lo20=%.1f Rng=$%.0f (%.1fx ATR) Body=%.0f%%",
                                   hG, mG, lo20, r1, rel1, br1 * 100.0);
         AiOpenPatternOrder(9, false, 600.0, 300.0, closedBarT, why);
        }
     }
  }

void AiEvalM1Patterns(datetime closedBarT)
  {
   if(iBars(Symbol(), PERIOD_M1) < 320)
      return;

   double o1 = iOpen(Symbol(), PERIOD_M1, 1), h1 = iHigh(Symbol(), PERIOD_M1, 1), l1 = iLow(Symbol(), PERIOD_M1, 1), c1 = iClose(Symbol(), PERIOD_M1, 1);
   double r1 = h1 - l1, b1 = MathAbs(c1 - o1);
   if(r1 <= 0.0)
      return;

   double br1 = b1 / r1;
   double a20 = MathMax(10.0, AiAvgRange20(PERIOD_M1, 2));
   double rel1 = r1 / a20;

   datetime gstT = closedBarT + (ServerToDubaiOffsetHours * 3600);
   int hG = TimeHour(gstT);
   int mG = TimeMinute(gstT);

   // 4: AIPAT_M1_ASF_S — 00:00-07:59 GST, uptrend (EMA20>100>300 & C>EMA20), big green spike (1.5-2.5x ATR, Body>=65%) -> SELL fade
   if(InpAiEnableM1AsiaFadeSell && hG >= 0 && hG < 8 && rel1 >= 1.5 && rel1 < 2.5 && br1 >= 0.65 && c1 > o1 && AiCooldownOk(4, 1, 15, closedBarT))
     {
      double e20  = iMA(Symbol(), PERIOD_M1, 20,  0, MODE_EMA, PRICE_CLOSE, 1);
      double e100 = iMA(Symbol(), PERIOD_M1, 100, 0, MODE_EMA, PRICE_CLOSE, 1);
      double e300 = iMA(Symbol(), PERIOD_M1, 300, 0, MODE_EMA, PRICE_CLOSE, 1);
      if(e20 > e100 && e100 > e300 && c1 > e20)
        {
         string why = StringFormat("M1 Asia Up %02d:%02d GST Spike Rng=$%.0f (%.1fx ATR) Body=%.0f%% -> Fade SELL", hG, mG, r1, rel1, br1 * 100.0);
         AiOpenPatternOrder(4, false, 400.0, 200.0, closedBarT, why);
        }
     }

   // 7: AIPAT_M1_R300_B — Any M1 bar raw range >= $300 closing bullish -> BUY
   if(InpAiEnableM1Raw300Buy && r1 >= 300.0 && c1 > o1 && AiCooldownOk(7, 1, 20, closedBarT))
     {
      string why = StringFormat("M1 Bull Spike Rng=$%.0f (>=$300 raw) Body=%.0f%%", r1, br1 * 100.0);
      AiOpenPatternOrder(7, true, 500.0, 250.0, closedBarT, why);
     }

   // 11: AIPAT_M1_ADF_S — LIVE 8004: 00:00-07:59 GST, downtrend (EMA20<100<300 & C<EMA20), weak green bounce (1.5-2.5x ATR, Body 30-65%) -> SELL
   if(InpAiEnableM1AsiaDnBounceFadeSell && hG >= 0 && hG < 8 && rel1 >= 1.5 && rel1 < 2.5 && br1 >= 0.30 && br1 < 0.65 && c1 > o1 && AiCooldownOk(11, 1, 15, closedBarT))
     {
      double e20  = iMA(Symbol(), PERIOD_M1, 20,  0, MODE_EMA, PRICE_CLOSE, 1);
      double e100 = iMA(Symbol(), PERIOD_M1, 100, 0, MODE_EMA, PRICE_CLOSE, 1);
      double e300 = iMA(Symbol(), PERIOD_M1, 300, 0, MODE_EMA, PRICE_CLOSE, 1);
      if(e20 < e100 && e100 < e300 && c1 < e20)
        {
         string why = StringFormat("M1 Asia Dn %02d:%02d GST WeakBounce Rng=$%.0f (%.1fx ATR) Body=%.0f%% -> SELL",
                                   hG, mG, r1, rel1, br1 * 100.0);
         AiOpenPatternOrder(11, false, 400.0, 200.0, closedBarT, why);
        }
     }
  }

void ManageAiPatternEngine()
  {
   if(!InpEnableAiPatternEngine)
      return;
   AiPatEnsureInit();

   if(g_manualTradingPaused)
      return;

   // Evaluate each TF once per newly closed bar (zero duplicate ticks / zero lookahead)
   datetime tM1  = iTime(Symbol(), PERIOD_M1,  0);
   datetime tM5  = iTime(Symbol(), PERIOD_M5,  0);
   datetime tM15 = iTime(Symbol(), PERIOD_M15, 0);

   if(g_aiLastBarM1 == 0 || g_aiLastBarM5 == 0 || g_aiLastBarM15 == 0)
     {
      // Seed on first attach so EA waits for the next fresh bar close rather than entering mid-bar
      g_aiLastBarM1  = tM1;
      g_aiLastBarM5  = tM5;
      g_aiLastBarM15 = tM15;
      return;
     }

   if(tM15 > 0 && tM15 != g_aiLastBarM15)
     {
      datetime closedT15 = iTime(Symbol(), PERIOD_M15, 1);
      g_aiLastBarM15 = tM15;
      if(closedT15 > 0)
         AiEvalM15Patterns(closedT15);
     }

   if(tM5 > 0 && tM5 != g_aiLastBarM5)
     {
      datetime closedT5 = iTime(Symbol(), PERIOD_M5, 1);
      g_aiLastBarM5 = tM5;
      if(closedT5 > 0)
         AiEvalM5Patterns(closedT5);
     }

   if(tM1 > 0 && tM1 != g_aiLastBarM1)
     {
      datetime closedT1 = iTime(Symbol(), PERIOD_M1, 1);
      g_aiLastBarM1 = tM1;
      if(closedT1 > 0)
         AiEvalM1Patterns(closedT1);
     }
  }

#endif
//+------------------------------------------------------------------+
