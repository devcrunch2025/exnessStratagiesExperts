//+------------------------------------------------------------------+
//|                                   V_Small_AIPatternEngine.mqh    |
//|  LIVE 8003: Pure order-creation strategies (same MagicNumber).   |
//|  Profit collection, trailing SL, rescue, PayoffJar, partial      |
//|  closes & DayEq handling are unified with all non-SPIKE orders.  |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_AI_PATTERN_ENGINE_MQH__
#define __V_SMALL_AI_PATTERN_ENGINE_MQH__

#define AI_PAT_COUNT 27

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
      case 12: return "AIPAT_M1_C_E150P";
      case 13: return "AIPAT_M1_C_E150R";
      case 14: return "AIPAT_M1_C_P150P";
      case 15: return "AIPAT_M1_C_E300P";
      case 16: return "AIPAT_M1_C_P300P";
      case 17: return "AIPAT_M1_C_P500R";
      case 18: return "AIPAT_M5_NYFB_B";
      case 19: return "AIPAT_M5_ASFB_S";
      case 20: return "AIPAT_M1_LTDF_B";
      case 21: return "AIPAT_M5_LTHF_S";
      case 22: return "AIPAT_M15_LDHF_S";
      case 23: return "AIPAT_M1_C_E300R";
      case 24: return "AIPAT_M1_C_P300R";
      case 25: return "AIPAT_M1_C_P1200";
      case 26: return "AIPAT_M1_C_P2000";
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
      case 10:
      case 22: return 720; // M15: 12h
      case 4:
      case 11:
      case 20: return 120; // M1 Asia / Late: 2h
      case 5:
      case 6:
      case 9:
      case 18:
      case 19:
      case 21: return 360; // M5: 6h
      case 7: return 180; // M1 raw300: 3h
      case 12:
      case 13:
      case 14:
      case 15:
      case 16:
      case 17:
      case 23:
      case 24:
      case 25:
      case 26: return 480; // M1 Priority #1 Comeback: 8h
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

   // LIVE 9020: Block AI patterns in Staircase-Only mode (raw OrderSend bypasses SafeOrderSend)
   if(!IsAllowedInStaircaseOnlyMode(patCmt))
      return false;
   // LIVE 9028: Block SELL near E-LOW / BUY near E-HIGH (+/-$100, Spike exempt)
   if(IsBlockedByELowEHigh100Zone(cmd, price, patCmt))
      return false;
   // LIVE 1076: Block counter-EMA AIPAT_M1_C_P1200 / P2000 falling-knife entries during strong opposing EMA30 waterfall
   if(InpAiBlockCounterStrongEmaP1200 && InpAiCounterEmaAngleDeg > 0.0 &&
      (StringFind(patCmt, "AIPAT_M1_C_P1200", 0) == 0 || StringFind(patCmt, "AIPAT_M1_C_P2000", 0) == 0))
     {
      double angAi = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
      bool ctrAiBear = (isBuy  && EMADirection == -1 && angAi <= -InpAiCounterEmaAngleDeg);
      bool ctrAiBull = (!isBuy && EMADirection ==  1 && angAi >=  InpAiCounterEmaAngleDeg);
      if(ctrAiBear || ctrAiBull)
        {
         RecordLastOrderCreationBlock((isBuy ? "BUY BLOCKED | WATERFALL KNIFE" : "SELL BLOCKED | WATERFALL SURGE"),
                                      StringFormat("EMADir=%+d Angle30=%.1f deg (limit +/-%.1f) -> skipped '%s'",
                                                   EMADirection, angAi, InpAiCounterEmaAngleDeg, patCmt),
                                      cmd, patCmt);
         return false;
        }
     }
   // LIVE 1069: 1HR candle confirmation gate (AIPAT_* selected)
   if(IsBlockedByH1CandleConfirmation(cmd, patCmt, "TryOpenAiPattern"))
      return false;
   // LIVE 9038: Enforce MinimumSameOrderGapRawMatched across ALL BUY/BUY and SELL/SELL orders
   if(IsBlockedByGlobalMinSameOrderGap(cmd, price, patCmt))
      return false;
   // LIVE 9044/9045: Set/cap SL to $500 raw gap & tag comment while E-LOW/E-HIGH is active
   ApplyELowEHighDefensiveSL(cmd, price, slPx, patCmt);
   ApplyELowEHighCommentTag(patCmt);

   // LIVE 9015: Shared same-side gap across ALL pattern-family orders (raw OrderSend bypasses SafeOrderSend)
   double patGap = 0.0, patNearPx = 0.0;
   int    patNearTkt = -1;
   string patNearCmt = "";
   if(IsBlockedBySharedPatternOrderGap(cmd, price, patCmt, patGap, patNearTkt, patNearPx, patNearCmt))
     {
      static datetime s_lastAiPatGapLogT = 0;
      datetime nowG = TimeCurrent();
      if(s_lastAiPatGapLogT == 0 || (nowG - s_lastAiPatGapLogT) >= 60 || nowG < s_lastAiPatGapLogT)
        {
         s_lastAiPatGapLogT = nowG;
         RecordLastOrderCreationBlock((isBuy ? "BUY" : "SELL") + string(" BLOCKED | SHARED PATTERN GAP"),
                                      StringFormat("Gap=$%.1f <= Req=$%.0f vs #%d '%s' @ %.2f (New='%s' @ %.2f)",
                                                   patGap, InpPatternMinOrderGapRaw, patNearTkt, patNearCmt, patNearPx, patCmt, price),
                                      cmd, patCmt);
        }
      return false;
     }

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

   // 22: AIPAT_M15_LDHF_S — LIVE 8027: 08:00-13:59 GST, close > prior 20-bar High (>=1.2x ATR, Body>=60%) -> SELL fakeout fade
   if(InpAiEnableM15LdnBrk20FadeSell && hG >= 8 && hG <= 13 && rel1 >= 1.2 && br1 >= 0.60 && AiCooldownOk(22, 15, 4, closedBarT))
     {
      double hi20L = -1.0;
      for(int s = 2; s <= 21; s++)
        {
         double hs = iHigh(Symbol(), PERIOD_M15, s);
         if(hs > hi20L) hi20L = hs;
        }
      if(hi20L > 0.0 && c1 > hi20L)
        {
         string why = StringFormat("M15 LDN %02d:%02d GST Broke Hi20=%.1f Rng=$%.0f (%.1fx ATR) Body=%.0f%% -> Fade SELL",
                                   hG, mG, hi20L, r1, rel1, br1 * 100.0);
         AiOpenPatternOrder(22, false, 1000.0, 500.0, closedBarT, why);
        }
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

   // 18: AIPAT_M5_NYFB_B — LIVE 8027: 14:00-21:59 GST, Bar2 red (>=1.8x ATR, Body>=60%), Bar1 green (Body>=50%, C > Bar2 mid) -> BUY
   if(InpAiEnableM5NyFailImpBuy && hG >= 14 && hG <= 21 && AiCooldownOk(18, 5, 3, closedBarT))
     {
      double mid2 = (o2 + c2) * 0.5;
      if(rel2 >= 1.8 && br2 >= 0.60 && c2 < o2 && c1 > o1 && br1 >= 0.50 && c1 > mid2)
        {
         string why = StringFormat("M5 NY %02d:%02d GST FailedBear %.1fxATR -> Green C>Mid(%.1f) -> BUY", hG, mG, rel2, mid2);
         AiOpenPatternOrder(18, true, 600.0, 300.0, closedBarT, why);
        }
     }

   // 19: AIPAT_M5_ASFB_S — LIVE 8027: 00:00-07:59 GST, Bar2 green (>=1.8x ATR, Body>=60%), Bar1 red (Body>=50%, C < Bar2 mid) -> SELL
   if(InpAiEnableM5AsiaFailImpSell && hG >= 0 && hG < 8 && AiCooldownOk(19, 5, 3, closedBarT))
     {
      double mid2 = (o2 + c2) * 0.5;
      if(rel2 >= 1.8 && br2 >= 0.60 && c2 > o2 && c1 < o1 && br1 >= 0.50 && c1 < mid2)
        {
         string why = StringFormat("M5 Asia %02d:%02d GST FailedBull %.1fxATR -> Red C<Mid(%.1f) -> SELL", hG, mG, rel2, mid2);
         AiOpenPatternOrder(19, false, 600.0, 300.0, closedBarT, why);
        }
     }

   // 21: AIPAT_M5_LTHF_S — LIVE 8027: 22:00-23:59 GST, Close[1] > 20-bar High (>=1.2x ATR, Body>=60%) -> SELL fade
   if(InpAiEnableM5LateBrk20FadeSell && hG >= 22 && hG <= 23 && rel1 >= 1.2 && br1 >= 0.60 && AiCooldownOk(21, 5, 4, closedBarT))
     {
      double hi20Lt = -1.0;
      for(int s = 2; s <= 21; s++)
        {
         double hs = iHigh(Symbol(), PERIOD_M5, s);
         if(hs > hi20Lt) hi20Lt = hs;
        }
      if(hi20Lt > 0.0 && c1 > hi20Lt)
        {
         string why = StringFormat("M5 Late %02d:%02d GST Broke Hi20=%.1f Rng=$%.0f (%.1fx ATR) Body=%.0f%% -> Fade SELL",
                                   hG, mG, hi20Lt, r1, rel1, br1 * 100.0);
         AiOpenPatternOrder(21, false, 600.0, 300.0, closedBarT, why);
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

   // 20: AIPAT_M1_LTDF_B — LIVE 8027: 22:00-23:59 GST, downtrend (EMA20<100<300 & C<EMA20), big red bar (1.5-2.5x ATR, Body>=65%) -> BUY fade
   if(InpAiEnableM1LateDnFadeBuy && hG >= 22 && hG <= 23 && rel1 >= 1.5 && rel1 < 2.5 && br1 >= 0.65 && c1 < o1 && AiCooldownOk(20, 1, 15, closedBarT))
     {
      double e20L  = iMA(Symbol(), PERIOD_M1, 20,  0, MODE_EMA, PRICE_CLOSE, 1);
      double e100L = iMA(Symbol(), PERIOD_M1, 100, 0, MODE_EMA, PRICE_CLOSE, 1);
      double e300L = iMA(Symbol(), PERIOD_M1, 300, 0, MODE_EMA, PRICE_CLOSE, 1);
      if(e20L < e100L && e100L < e300L && c1 < e20L)
        {
         string why = StringFormat("M1 Late Dn %02d:%02d GST SpikeFade Rng=$%.0f (%.1fx ATR) Body=%.0f%% -> Fade BUY",
                                   hG, mG, r1, rel1, br1 * 100.0);
         AiOpenPatternOrder(20, true, 400.0, 200.0, closedBarT, why);
        }
     }

   // LIVE 8026/8027: Priority #1 Return-to-Previous-Price Comeback Setups (M1, 60m cooldown)
   // Anchors: EMA200[1] (yellow line) & Close[121] (2h-ago price). Push = bar dir != tradeDir; Rev = bar dir == tradeDir.
   double spreadNow = MathMax(0.0, MarketInfo(Symbol(), MODE_SPREAD) * Point);
   int d1 = (c1 > o1) ? 1 : ((c1 < o1) ? -1 : 0);
   double anc2h = iClose(Symbol(), PERIOD_M1, 121);

   if(hG >= 22 && hG <= 23)
     {
      double e200m1 = iMA(Symbol(), PERIOD_M1, 200, 0, MODE_EMA, PRICE_CLOSE, 1);
      if(e200m1 > 0.0)
        {
         double gE = c1 - e200m1;
         double absE = MathAbs(gE);
         bool isBuyE = (gE < 0.0);
         int tDirE = isBuyE ? 1 : -1;
         bool turnedBackE = (d1 == tDirE);
         double fbTpE = MathMax(40.0, absE - spreadNow);
         double fbSlE = MathMax(300.0, absE * 1.5);

         // 12: #1 EMA200 $150-300 Late 22-23 Push
         if(InpAiEnableRtpE200_150_300_Push && absE >= 150.0 && absE < 300.0 && !turnedBackE && AiCooldownOk(12, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP#1 EMA200 %02d:%02d GST Gap=%+.0f Anc=%.1f Push -> %s", hG, mG, gE, e200m1, (isBuyE ? "BUY" : "SELL"));
            AiOpenPatternOrder(12, isBuyE, fbTpE, fbSlE, closedBarT, why);
           }
         // 13: #2 EMA200 $150-300 Late 22-23 Reversal Bar
         if(InpAiEnableRtpE200_150_300_Rev && absE >= 150.0 && absE < 300.0 && turnedBackE && AiCooldownOk(13, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP#2 EMA200 %02d:%02d GST Gap=%+.0f Anc=%.1f RevBar -> %s", hG, mG, gE, e200m1, (isBuyE ? "BUY" : "SELL"));
            AiOpenPatternOrder(13, isBuyE, fbTpE, fbSlE, closedBarT, why);
           }
         // 15: #4 EMA200 $300-500 Late 22-23 Push
         if(InpAiEnableRtpE200_300_500_Push && absE >= 300.0 && absE < 500.0 && !turnedBackE && AiCooldownOk(15, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP#4 EMA200 %02d:%02d GST Gap=%+.0f Anc=%.1f Push -> %s", hG, mG, gE, e200m1, (isBuyE ? "BUY" : "SELL"));
            AiOpenPatternOrder(15, isBuyE, fbTpE, fbSlE, closedBarT, why);
           }
         // 23: EMA200 $300-500 Late 22-23 Reversal Bar (LIVE 8027 — completes EMA200 $300-500 with #15)
         if(InpAiEnableRtpE200_300_500_Rev && absE >= 300.0 && absE < 500.0 && turnedBackE && AiCooldownOk(23, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP EMA200 %02d:%02d GST Gap=%+.0f Anc=%.1f RevBar -> %s", hG, mG, gE, e200m1, (isBuyE ? "BUY" : "SELL"));
            AiOpenPatternOrder(23, isBuyE, fbTpE, fbSlE, closedBarT, why);
           }
        }

      if(anc2h > 0.0)
        {
         double g2 = c1 - anc2h;
         double abs2 = MathAbs(g2);
         bool isBuy2 = (g2 < 0.0);
         int tDir2 = isBuy2 ? 1 : -1;
         bool turnedBack2 = (d1 == tDir2);
         double fbTp2 = MathMax(40.0, abs2 - spreadNow);
         double fbSl2 = MathMax(300.0, abs2 * 1.5);

         // 14: #3 Prev2h $150-300 Late 22-23 Push
         if(InpAiEnableRtp2h_150_300_Push && abs2 >= 150.0 && abs2 < 300.0 && !turnedBack2 && AiCooldownOk(14, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP#3 Prev2h %02d:%02d GST Gap=%+.0f Anc=%.1f Push -> %s", hG, mG, g2, anc2h, (isBuy2 ? "BUY" : "SELL"));
            AiOpenPatternOrder(14, isBuy2, fbTp2, fbSl2, closedBarT, why);
           }
         // 16: #5 Prev2h $300-500 Late 22-23 Push
         if(InpAiEnableRtp2h_300_500_Push && abs2 >= 300.0 && abs2 < 500.0 && !turnedBack2 && AiCooldownOk(16, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP#5 Prev2h %02d:%02d GST Gap=%+.0f Anc=%.1f Push -> %s", hG, mG, g2, anc2h, (isBuy2 ? "BUY" : "SELL"));
            AiOpenPatternOrder(16, isBuy2, fbTp2, fbSl2, closedBarT, why);
           }
         // 24: Prev2h $300-500 Late 22-23 Reversal Bar (LIVE 8027 — completes Prev2h $300-500 with #16)
         if(InpAiEnableRtp2h_300_500_Rev && abs2 >= 300.0 && abs2 < 500.0 && turnedBack2 && AiCooldownOk(24, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP Prev2h %02d:%02d GST Gap=%+.0f Anc=%.1f RevBar -> %s", hG, mG, g2, anc2h, (isBuy2 ? "BUY" : "SELL"));
            AiOpenPatternOrder(24, isBuy2, fbTp2, fbSl2, closedBarT, why);
           }
         // 17: #6 Prev2h $500-800 Late 22-23 Reversal Bar
         if(InpAiEnableRtp2h_500_800_Rev && abs2 >= 500.0 && abs2 < 800.0 && turnedBack2 && AiCooldownOk(17, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP#6 Prev2h %02d:%02d GST Gap=%+.0f Anc=%.1f RevBar -> %s", hG, mG, g2, anc2h, (isBuy2 ? "BUY" : "SELL"));
            AiOpenPatternOrder(17, isBuy2, fbTp2, fbSl2, closedBarT, why);
           }
        }
     }

   // LIVE 8027: All-Hours Wide-Gap Prev2h Comeback Rules (25: $1200-2000, 26: $2000+)
   if(anc2h > 0.0)
     {
      double gW = c1 - anc2h;
      double absW = MathAbs(gW);
      if(absW >= 1200.0)
        {
         bool isBuyW = (gW < 0.0);
         double fbTpW = MathMax(40.0, absW - spreadNow);
         double fbSlW = MathMax(300.0, absW * 1.5);
         if(InpAiEnableRtp2h_1200_2000 && absW < 2000.0 && AiCooldownOk(25, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP AllHr Prev2h %02d:%02d GST Gap=%+.0f Anc=%.1f -> %s", hG, mG, gW, anc2h, (isBuyW ? "BUY" : "SELL"));
            AiOpenPatternOrder(25, isBuyW, fbTpW, fbSlW, closedBarT, why);
           }
         if(InpAiEnableRtp2h_2000_Plus && absW >= 2000.0 && AiCooldownOk(26, 1, 60, closedBarT))
           {
            string why = StringFormat("RTP AllHr Prev2h %02d:%02d GST Gap=%+.0f Anc=%.1f -> %s", hG, mG, gW, anc2h, (isBuyW ? "BUY" : "SELL"));
            AiOpenPatternOrder(26, isBuyW, fbTpW, fbSlW, closedBarT, why);
           }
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
