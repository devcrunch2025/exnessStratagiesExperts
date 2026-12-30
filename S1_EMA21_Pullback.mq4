//+------------------------------------------------------------------+
//|                                            S1_EMA21_Pullback.mq4 |
//|   Standalone isolated M1 EMA21 Pullback EA (max 2: base+add-on)  |
//|   SL $30, Initial TP $15 -> Step Ladder SL & TP on closed M1 bar |
//|   Prior 24h H/L guard (M1 shift>=2): live profit protect default |
//|   Add-on Order #2 on closed M1 bar once Order #1 SL locked >=+$5 |
//+------------------------------------------------------------------+
#property strict
#property version     "1.30"
#property description "Standalone S1 EMA21 Pullback (SL $30, step-ladder, 24h H/L, 1 profit add-on)"

//--- Inputs
input int    InpMagicNumber       = 771021;   // Isolated MagicNumber (keep separate from main EA)
input double InpFixedLot          = 0.01;     // Fixed lot size (used when InpScaleByBalance = false)
input bool   InpScaleByBalance    = false;    // True = scale 0.01L per InpBalancePer001Lot
input double InpBalancePer001Lot  = 2000.0;   // Balance step per 0.01L when scaling enabled
input int    InpEmaFastPeriod     = 21;       // Fast EMA period (M1)
input int    InpEmaMidPeriod      = 50;       // Mid EMA period (M1)
input int    InpEmaSlowPeriod     = 200;      // Slow EMA period (M1)
input int    InpSlopeLookbackBars = 3;        // EMA21 slope lookback bars (closed M1)
input double InpMinBodyRaw        = 20.0;     // Min signal candle body ($ raw BTC move)
input double InpStopLossUSD       = 30.0;     // Initial Stop Loss ($ per 0.01L -> $3000 raw on BTCUSD)
input double InpTakeProfitUSD     = 15.0;     // Initial Take Profit ($ per 0.01L -> $1500 raw on BTCUSD)
input bool   InpEnableStepLadder  = true;     // Enable closed-M1-bar SL/TP step ladder (no TP cap)
input double InpLockTriggerUSD    = 10.0;     // Ladder L1 trigger ($ per 0.01L) on closed M1 bar
input double InpLockProfitUSD     = 5.0;      // Ladder L1 locked SL profit ($ per 0.01L)
input double InpLadderStepUSD     = 5.0;      // Trigger & SL increment per step above L1 ($ per 0.01L)
input double InpLadderTpStepUSD   = 5.0;      // TP extension per step starting at L1 ($ per 0.01L)
input bool   InpEnableAddOn       = true;     // Open 1 add-on order (closed M1 bar) once Order #1 SL locked
input int    InpMaxOpenOrders     = 2;        // Max simultaneous open orders (1 = disable add-on)
input double InpAddOnMinLockedUSD = 5.0;      // Min locked SL profit ($ per 0.01L) on Order #1 to add Order #2
input bool   Inp24hHLEnable           = true;   // Enable prior 24h High/Low guard (M1 shift>=2)
input int    Inp24hHLLookbackHours    = 24;     // Prior lookback hours on M1 (24h = 1440 bars)
input bool   Inp24hHLProtectProfit    = true;   // Live on-tick: protect winning trade near prior 24h H/L
input double Inp24hHLProtectBufferRaw = 200.0;  // Protect trigger distance ($ raw from prior 24h H/L)
input double Inp24hHLProtectMinUSD    = 0.50;   // Min floating profit ($ per 0.01L) to lock SL
input double Inp24hHLProtectSLGapRaw  = 50.0;   // Profit SL cushion ($ raw from Bid/Ask, clamped to BE)
input bool   Inp24hHLBlockEntry       = false;  // Optional: block approaching entry near prior 24h H/L
input double Inp24hHLEntryBufferRaw   = 500.0;  // Entry block buffer ($ raw approaching prior 24h H/L)
input bool   Inp24hHLCapTP            = false;  // Optional: cap initial & ladder TP before prior 24h H/L
input double Inp24hHLTpGapRaw         = 500.0;  // TP cap buffer ($ raw before prior 24h H/L wall)
input int    InpMaxHoldHours      = 48;       // Max hold time in hours (0 = disabled)
input int    InpCooldownBars      = 3;        // M1 bars to wait after close before next entry
input int    InpSlippagePoints    = 50;       // Max slippage points for OrderSend/OrderClose
input double InpMaxSpreadRaw      = 30.0;     // Skip new entry if live spread > $ raw (0 = off)
input bool   InpShowDashboard     = true;     // Show compact status HUD on chart

//--- Structs & Globals
struct S1Pos
  {
   int      ticket;
   int      type;
   double   lots;
   double   openPx;
   double   sl;
   double   tp;
   datetime openTime;
   double   netPL;
   string   comment;
  };

string   g_prefix              = "S1_EMA21_";
datetime g_lastM1BarTime       = 0;
datetime g_lastCloseTime       = 0;
int      g_lastHistTotal       = -1;
int      g_statWins            = 0;
int      g_statLosses          = 0;
double   g_statNetUSD          = 0.0;
double   g_statGrossW          = 0.0;
double   g_statGrossL          = 0.0;
datetime g_24hCacheBarT        = 0;
double   g_24hCacheHi          = 0.0;
double   g_24hCacheLo          = 0.0;
datetime g_last24hProtFailT    = 0;
int      g_last24hProtFailTk   = -1;
int      g_lastAddOnBaseTicket = -1;
int      g_addOnChkBaseTicket  = -1;
int      g_addOnChkHistTotal   = -1;
bool     g_addOnChkResult      = false;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double GetUsdPerRawPer1Lot()
  {
   double tickVal = MarketInfo(Symbol(), MODE_TICKVALUE);
   double tickSz  = MarketInfo(Symbol(), MODE_TICKSIZE);
   if(tickVal > 0.0 && tickSz > 0.0)
      return tickVal / tickSz;
   return 1.0; // BTCUSD fallback: $1 raw move * 1.00 lot = $1
  }

double UsdPer001ToRaw(double usdPer001)
  {
   double per1Lot = usdPer001 / 0.01;
   double denom   = GetUsdPerRawPer1Lot();
   if(denom <= 0.0) denom = 1.0;
   return per1Lot / denom;
  }

double RawToUsdPer001(double rawDist)
  {
   return rawDist * GetUsdPerRawPer1Lot() * 0.01;
  }

string FormatSignedUsd(double val)
  {
   return StringFormat("%s$%.1f", (val >= 0.0 ? "+" : "-"), MathAbs(val));
  }

double NormalizeLots(double rawLots)
  {
   double minLot  = MarketInfo(Symbol(), MODE_MINLOT);
   double maxLot  = MarketInfo(Symbol(), MODE_MAXLOT);
   double lotStep = MarketInfo(Symbol(), MODE_LOTSTEP);
   if(minLot <= 0.0)  minLot  = 0.01;
   if(maxLot <= 0.0)  maxLot  = 100.0;
   if(lotStep <= 0.0) lotStep = 0.01;
   double clamped = MathMax(minLot, MathMin(maxLot, rawLots));
   double stepped = MathFloor((clamped + 1e-9) / lotStep) * lotStep;
   int digits = 2;
   if(lotStep >= 1.0) digits = 0;
   else if(lotStep >= 0.1) digits = 1;
   else if(lotStep >= 0.01) digits = 2;
   else if(lotStep >= 0.001) digits = 3;
   return NormalizeDouble(MathMax(minLot, stepped), digits);
  }

double ResolveEntryLots()
  {
   if(!InpScaleByBalance || InpBalancePer001Lot <= 0.0)
      return NormalizeLots(InpFixedLot);
   int mult = (int)MathFloor(AccountBalance() / InpBalancePer001Lot);
   if(mult < 1) mult = 1;
   return NormalizeLots(0.01 * mult);
  }

double GetMinStopDistance()
  {
   double stopLvl   = MarketInfo(Symbol(), MODE_STOPLEVEL) * Point;
   double freezeLvl = MarketInfo(Symbol(), MODE_FREEZELEVEL) * Point;
   double floorDist = MathMax(stopLvl, freezeLvl);
   return MathMax(floorDist, Point * 10.0);
  }

// Prior 24h High/Low strictly on M1 before current forming bar (0) and signal bar (1) -> shift >= 2.
bool GetPrior24hHighLowCached(double &outHi, double &outLo)
  {
   outHi = 0.0;
   outLo = 0.0;
   int barsM1 = iBars(Symbol(), PERIOD_M1);
   if(barsM1 < 15)
      return false;

   datetime bar0T = iTime(Symbol(), PERIOD_M1, 0);
   if(bar0T <= 0)
      return false;

   if(g_24hCacheBarT != bar0T || g_24hCacheHi <= 0.0 || g_24hCacheLo <= 0.0)
     {
      int lb  = MathMax(10, MathMax(1, Inp24hHLLookbackHours) * 60);
      int eff = MathMin(barsM1 - 3, lb);
      int hiIdx = iHighest(Symbol(), PERIOD_M1, MODE_HIGH, eff, 2);
      int loIdx = iLowest(Symbol(),  PERIOD_M1, MODE_LOW,  eff, 2);
      if(hiIdx >= 0 && loIdx >= 0)
        {
         double hi = iHigh(Symbol(), PERIOD_M1, hiIdx);
         double lo = iLow(Symbol(),  PERIOD_M1, loIdx);
         if(hi > 0.0 && lo > 0.0 && hi >= lo)
           {
            g_24hCacheHi   = hi;
            g_24hCacheLo   = lo;
            g_24hCacheBarT = bar0T;
           }
        }
     }

   outHi = g_24hCacheHi;
   outLo = g_24hCacheLo;
   return (outHi > 0.0 && outLo > 0.0 && outHi >= outLo);
  }

void Apply24hHLTpCap(int ot, double openPx, double priorHi, double priorLo, double &ioTP, bool logCap)
  {
   if(!Inp24hHLEnable || !Inp24hHLCapTP || Inp24hHLTpGapRaw <= 0.0 || openPx <= 0.0)
      return;
   if(priorHi <= 0.0 || priorLo <= 0.0)
      return;

   double minStop = GetMinStopDistance();
   double gapRaw  = Inp24hHLTpGapRaw;
   if(ot == OP_BUY && openPx < priorHi)
     {
      double wallTP = NormalizeDouble(priorHi - gapRaw, Digits);
      if(wallTP >= openPx + minStop && (ioTP <= 0.0 || wallTP < ioTP - Point * 0.5))
        {
         if(logCap)
            PrintFormat(">>> [S1 24hHL TP CAP] BUY TP %.2f -> %.2f ($%.0f before prior 24hH=%.2f)", ioTP, wallTP, gapRaw, priorHi);
         ioTP = wallTP;
        }
     }
   else if(ot == OP_SELL && openPx > priorLo)
     {
      double wallTP = NormalizeDouble(priorLo + gapRaw, Digits);
      if(wallTP <= openPx - minStop && (ioTP <= 0.0 || wallTP > ioTP + Point * 0.5))
        {
         if(logCap)
            PrintFormat(">>> [S1 24hHL TP CAP] SELL TP %.2f -> %.2f ($%.0f before prior 24hL=%.2f)", ioTP, wallTP, gapRaw, priorLo);
         ioTP = wallTP;
        }
     }
  }

bool IsAddOnComment(string cmt)
  {
   return (StringFind(cmt, "S1_ADD_", 0) == 0);
  }

bool HasAddOnForBaseTicket(int baseTicket)
  {
   if(baseTicket <= 0)
      return true;
   if(baseTicket == g_lastAddOnBaseTicket)
      return true;

   string key = StringFormat("S1_ADD_%d_", baseTicket);
   int openTot = OrdersTotal();
   for(int i = 0; i < openTot; i++)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != InpMagicNumber)
         continue;
      if(StringFind(OrderComment(), key, 0) == 0)
         return true;
     }

   int histTot = OrdersHistoryTotal();
   if(baseTicket == g_addOnChkBaseTicket && histTot == g_addOnChkHistTotal)
      return g_addOnChkResult;

   bool found = false;
   for(int h = histTot - 1; h >= 0; h--)
     {
      if(!OrderSelect(h, SELECT_BY_POS, MODE_HISTORY))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != InpMagicNumber)
         continue;
      if(StringFind(OrderComment(), key, 0) == 0)
        { found = true; break; }
     }
   g_addOnChkBaseTicket = baseTicket;
   g_addOnChkHistTotal  = histTot;
   g_addOnChkResult     = found;
   return found;
  }

int CollectActivePositions(S1Pos &outPos[])
  {
   ArrayResize(outPos, 0);
   int cnt = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != InpMagicNumber)
         continue;
      int ot = OrderType();
      if(ot != OP_BUY && ot != OP_SELL)
         continue;
      ArrayResize(outPos, cnt + 1);
      outPos[cnt].ticket   = OrderTicket();
      outPos[cnt].type     = ot;
      outPos[cnt].lots     = OrderLots();
      outPos[cnt].openPx   = OrderOpenPrice();
      outPos[cnt].sl       = OrderStopLoss();
      outPos[cnt].tp       = OrderTakeProfit();
      outPos[cnt].openTime = OrderOpenTime();
      outPos[cnt].netPL    = OrderProfit() + OrderSwap() + OrderCommission();
      outPos[cnt].comment  = OrderComment();
      cnt++;
     }

   // Sort oldest first (Order #1 = outPos[0], Order #2 = outPos[1])
   for(int a = 1; a < cnt; a++)
     {
      S1Pos key = outPos[a];
      int b = a - 1;
      while(b >= 0 && (outPos[b].openTime > key.openTime ||
            (outPos[b].openTime == key.openTime && outPos[b].ticket > key.ticket)))
        {
         outPos[b + 1] = outPos[b];
         b--;
        }
      outPos[b + 1] = key;
     }
   return cnt;
  }

void RefreshHistoryStats()
  {
   int total = OrdersHistoryTotal();
   if(total == g_lastHistTotal)
      return;
   g_lastHistTotal = total;
   g_statWins = 0; g_statLosses = 0;
   g_statNetUSD = 0.0; g_statGrossW = 0.0; g_statGrossL = 0.0;
   datetime latestClose = 0;

   for(int i = 0; i < total; i++)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != InpMagicNumber)
         continue;
      int ot = OrderType();
      if(ot != OP_BUY && ot != OP_SELL)
         continue;
      double pl = OrderProfit() + OrderSwap() + OrderCommission();
      g_statNetUSD += pl;
      if(pl > 0.0) { g_statWins++; g_statGrossW += pl; }
      else         { g_statLosses++; g_statGrossL += MathAbs(pl); }
      if(OrderCloseTime() > latestClose)
         latestClose = OrderCloseTime();
     }
   if(latestClose > g_lastCloseTime)
      g_lastCloseTime = latestClose;
  }

void DeleteHud()
  {
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
     {
      string nm = ObjectName(i);
      if(StringFind(nm, g_prefix, 0) == 0)
         ObjectDelete(nm);
     }
  }

void SetHudLine(int row, string text, color clr)
  {
   string nm = g_prefix + "L" + IntegerToString(row);
   if(ObjectFind(nm) < 0)
     {
      ObjectCreate(nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, 18 + row * 15);
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_BACK, false);
     }
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
  }

void ClearHudRowsFrom(int startRow)
  {
   for(int r = startRow; r < 16; r++)
     {
      string nm = g_prefix + "L" + IntegerToString(r);
      if(ObjectFind(nm) >= 0)
         ObjectDelete(nm);
     }
  }

void UpdateHud(const S1Pos &pos[], int actCnt)
  {
   if(!InpShowDashboard)
      return;
   double sprRaw = Ask - Bid;
   int tot = g_statWins + g_statLosses;
   double wr = (tot > 0) ? (100.0 * g_statWins / tot) : 0.0;
   double pf = (g_statGrossL > 0.0) ? (g_statGrossW / g_statGrossL) : 0.0;

   int row = 0;
   SetHudLine(row++, StringFormat("S1 EMA21 Pullback v1.30 | Magic=%d | M%d", InpMagicNumber, Period()), clrAqua);
   if(Period() != PERIOD_M1)
      SetHudLine(row++, "Note: Signal runs on M1 data (recommended chart: M1)", clrGold);
   else
     {
      string ladStr = (InpEnableStepLadder && InpLockTriggerUSD > 0.0)
                      ? StringFormat("Ladder +$%.0f/+TP$%.0f@+$%.0f(+$%.0f)", InpLockProfitUSD, InpLadderTpStepUSD, InpLockTriggerUSD, InpLadderStepUSD)
                      : "Ladder OFF";
      string addStr = (InpEnableAddOn && InpMaxOpenOrders >= 2)
                      ? StringFormat("AddOn>=+$%.0f(max %d)", InpAddOnMinLockedUSD, InpMaxOpenOrders)
                      : "AddOn OFF";
      SetHudLine(row++, StringFormat("SL $%.0f | TP $%.0f | %s | %s | %dh",
                                     InpStopLossUSD, InpTakeProfitUSD, ladStr, addStr, InpMaxHoldHours), clrSilver);
     }

   if(actCnt > 0)
     {
      int showCnt = MathMin(actCnt, 3);
      double totalPL = 0.0;
      for(int s = 0; s < actCnt; s++)
         totalPL += pos[s].netPL;

      for(int i = 0; i < showCnt; i++)
        {
         string side = (pos[i].type == OP_BUY) ? "BUY" : "SELL";
         string role = IsAddOnComment(pos[i].comment) ? "ADD" : "BASE";
         bool locked = (pos[i].type == OP_BUY && pos[i].sl > pos[i].openPx) ||
                       (pos[i].type == OP_SELL && pos[i].sl > 0.0 && pos[i].sl < pos[i].openPx);
         double slUsd = 0.0, tpUsd = 0.0;
         if(pos[i].type == OP_BUY)
           {
            slUsd = (pos[i].sl > 0.0) ? RawToUsdPer001(pos[i].sl - pos[i].openPx) : 0.0;
            tpUsd = (pos[i].tp > 0.0) ? RawToUsdPer001(pos[i].tp - pos[i].openPx) : 0.0;
           }
         else
           {
            slUsd = (pos[i].sl > 0.0) ? RawToUsdPer001(pos[i].openPx - pos[i].sl) : 0.0;
            tpUsd = (pos[i].tp > 0.0) ? RawToUsdPer001(pos[i].openPx - pos[i].tp) : 0.0;
           }
         string lockTag = locked ? StringFormat(" [LOCK %s]", FormatSignedUsd(slUsd)) : "";
         SetHudLine(row++, StringFormat("P%d[%s] #%d %s %.2fL @ %.2f | PL %s$%.2f%s",
                                        i + 1, role, pos[i].ticket, side, pos[i].lots, pos[i].openPx,
                                        (pos[i].netPL >= 0.0 ? "+" : ""), pos[i].netPL, lockTag),
                    pos[i].netPL >= 0.0 ? clrLime : clrOrangeRed);
         SetHudLine(row++, StringFormat("  SL: %.2f (%s) | TP: %.2f (%s)",
                                        pos[i].sl, (pos[i].sl > 0.0 ? FormatSignedUsd(slUsd) : "OFF"),
                                        pos[i].tp, (pos[i].tp > 0.0 ? FormatSignedUsd(tpUsd) : "OFF")), clrWhite);
        }
      if(actCnt > 1)
         SetHudLine(row++, StringFormat("OPEN TOTAL: %d/%d | Net PL: %s$%.2f | Spread: $%.2f",
                                        actCnt, InpMaxOpenOrders, (totalPL >= 0.0 ? "+" : ""), totalPL, sprRaw),
                    totalPL >= 0.0 ? clrLime : clrOrangeRed);
      else
         SetHudLine(row++, StringFormat("OPEN: 1/%d | Spread: $%.2f | AddOn: %s",
                                        InpMaxOpenOrders, sprRaw,
                                        (!InpEnableAddOn || InpMaxOpenOrders < 2) ? "OFF" :
                                        (IsAddOnComment(pos[0].comment) ? "N/A (is ADD)" :
                                         (HasAddOnForBaseTicket(pos[0].ticket) ? "used for cycle" : StringFormat("wait SL>=+$%.1f", InpAddOnMinLockedUSD)))),
                    clrSilver);
     }
   else
     {
      int coolLeft = 0;
      if(g_lastCloseTime > 0 && InpCooldownBars > 0)
        {
         int elapsedSec = (int)(TimeCurrent() - g_lastCloseTime);
         int needSec = InpCooldownBars * 60;
         if(elapsedSec < needSec) coolLeft = needSec - elapsedSec;
        }
      SetHudLine(row++, coolLeft > 0 ? StringFormat("FLAT | Cooldown: %ds", coolLeft) : "FLAT | Scanning M1 EMA21 pullback...", clrSilver);
      SetHudLine(row++, StringFormat("Spread: $%.2f | Next lot: %.2fL", sprRaw, ResolveEntryLots()), clrWhite);
     }

   SetHudLine(row++, StringFormat("History: %d tr (%dW/%dL, %.1f%%) | PF %.2f | Net %s$%.2f",
                                  tot, g_statWins, g_statLosses, wr, pf, (g_statNetUSD >= 0.0 ? "+" : ""), g_statNetUSD),
              g_statNetUSD >= 0.0 ? clrLime : clrSalmon);

   if(Inp24hHLEnable)
     {
      double priorHi = 0.0, priorLo = 0.0;
      if(GetPrior24hHighLowCached(priorHi, priorLo))
        {
         double midPx = (Bid + Ask) * 0.5;
         double remHi = priorHi - midPx;
         double remLo = midPx - priorLo;
         bool nearWall = (Inp24hHLProtectBufferRaw > 0.0) &&
                         (MathAbs(remHi) <= Inp24hHLProtectBufferRaw || MathAbs(remLo) <= Inp24hHLProtectBufferRaw);
         string flags = "";
         if(Inp24hHLProtectProfit) flags += StringFormat("P$%.0f ", Inp24hHLProtectBufferRaw);
         if(Inp24hHLBlockEntry)    flags += StringFormat("E$%.0f ", Inp24hHLEntryBufferRaw);
         if(Inp24hHLCapTP)         flags += StringFormat("TP$%.0f", Inp24hHLTpGapRaw);
         if(flags == "") flags = "ViewOnly";
         SetHudLine(row++, StringFormat("24hH %.2f (rem $%.0f) | 24hL %.2f (rem $%.0f) | %s",
                                        priorHi, remHi, priorLo, remLo, flags),
                    nearWall ? clrGold : clrSilver);
        }
      else
         SetHudLine(row++, "24h H/L: waiting for M1 history...", clrSilver);
     }
   else
      SetHudLine(row++, "24h H/L Guard: OFF", clrGray);

   ClearHudRowsFrom(row);
  }

//+------------------------------------------------------------------+
//| Live Prior 24h H/L Profit Protection (called on every tick)      |
//+------------------------------------------------------------------+
bool ProtectOpenProfitNear24hHL(const S1Pos &p)
  {
   if(!Inp24hHLEnable || !Inp24hHLProtectProfit || Inp24hHLProtectBufferRaw <= 0.0)
      return false;
   if(p.ticket <= 0 || p.lots <= 0.0)
      return false;

   double priorHi = 0.0, priorLo = 0.0;
   if(!GetPrior24hHighLowCached(priorHi, priorLo))
      return false;

   RefreshRates();
   double midPx = (Bid + Ask) * 0.5;
   double dHi   = MathAbs(midPx - priorHi);
   double dLo   = MathAbs(midPx - priorLo);
   double buf   = Inp24hHLProtectBufferRaw;
   if(dHi > buf && dLo > buf)
      return false;

   double minProfUSD = MathMax(0.0, Inp24hHLProtectMinUSD) * (p.lots / 0.01);
   if(p.netPL < minProfUSD)
      return false;

   datetime nowT = TimeCurrent();
   if(g_last24hProtFailTk == p.ticket && g_last24hProtFailT > 0 && (nowT - g_last24hProtFailT) < 5 && nowT >= g_last24hProtFailT)
      return false;

   string hitTag  = (dLo <= dHi) ? "24hLOW" : "24hHIGH";
   double hitLvl  = (dLo <= dHi) ? priorLo : priorHi;
   double hitDst  = (dLo <= dHi) ? dLo : dHi;
   double minStop = GetMinStopDistance();
   double lockGap = MathMax(minStop, MathMax(0.0, Inp24hHLProtectSLGapRaw));
   double eps     = Point * 5.0;
   double newSL   = 0.0;
   string kind    = "";

   if(p.type == OP_BUY)
     {
      if(Bid <= p.openPx)
         return false;
      double candLive = NormalizeDouble(Bid - lockGap, Digits);
      if(candLive >= p.openPx)
        { newSL = candLive; kind = StringFormat("Live-$%.0f", lockGap); }
      else if((Bid - p.openPx) >= minStop)
        { newSL = NormalizeDouble(p.openPx, Digits); kind = "BE"; }
      else
         return false;
      if(newSL > Bid - minStop)
         return false;
      if(p.sl > 0.0 && newSL <= p.sl + eps)
         return false;
     }
   else if(p.type == OP_SELL)
     {
      if(Ask >= p.openPx)
         return false;
      double candLive = NormalizeDouble(Ask + lockGap, Digits);
      if(candLive <= p.openPx)
        { newSL = candLive; kind = StringFormat("Live+$%.0f", lockGap); }
      else if((p.openPx - Ask) >= minStop)
        { newSL = NormalizeDouble(p.openPx, Digits); kind = "BE"; }
      else
         return false;
      if(newSL < Ask + minStop)
         return false;
      if(p.sl > 0.0 && newSL >= p.sl - eps)
         return false;
     }
   else
      return false;

   ResetLastError();
   if(OrderModify(p.ticket, p.openPx, newSL, p.tp, 0, clrGold))
     {
      g_last24hProtFailT  = 0;
      g_last24hProtFailTk = -1;
      double lockUsd = (p.type == OP_BUY) ? RawToUsdPer001(newSL - p.openPx) : RawToUsdPer001(p.openPx - newSL);
      PrintFormat(">>> [S1 24hHL PROTECT] #%d %s near %s %.2f (d=$%.0f<=$%.0f) SL %.2f->%.2f (%s, %s, PL=+$%.2f)",
                  p.ticket, (p.type == OP_BUY ? "BUY" : "SELL"), hitTag, hitLvl, hitDst, buf, p.sl, newSL, kind, FormatSignedUsd(lockUsd), p.netPL);
      return true;
     }
   else
     {
      int err = GetLastError();
      if(err != 1)
        {
         g_last24hProtFailT  = nowT;
         g_last24hProtFailTk = p.ticket;
         PrintFormat(">>> [S1 24hHL PROTECT FAIL] #%d Err=%d SL %.2f->%.2f Bid=%.2f Ask=%.2f",
                     p.ticket, err, p.sl, newSL, Bid, Ask);
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Trade Management (called once per closed M1 bar)                 |
//+------------------------------------------------------------------+
void ManageOpenPositionOnNewBar(const S1Pos &p)
  {
   int      tkt      = p.ticket;
   int      ot       = p.type;
   double   lots     = p.lots;
   double   openPx   = p.openPx;
   double   curSL    = p.sl;
   double   curTP    = p.tp;
   datetime openTime = p.openTime;

   RefreshRates();
   double close1 = iClose(Symbol(), PERIOD_M1, 1);
   if(close1 <= 0.0)
      return;

   // 1. Max Hold Timeout (48h default)
   if(InpMaxHoldHours > 0 && openTime > 0 && (TimeCurrent() - openTime) >= InpMaxHoldHours * 3600)
     {
      double clsPx = (ot == OP_BUY) ? Bid : Ask;
      ResetLastError();
      uint t0 = GetTickCount();
      if(OrderClose(tkt, lots, NormalizeDouble(clsPx, Digits), InpSlippagePoints, clrYellow))
        {
         PrintFormat(">>> [S1 TIMEOUT CLOSE] #%d closed after %dh (%dms)", tkt, InpMaxHoldHours, GetTickCount() - t0);
         g_lastCloseTime = TimeCurrent();
        }
      else
        {
         PrintFormat(">>> [S1 TIMEOUT CLOSE FAIL] #%d Err=%d", tkt, GetLastError());
        }
      return;
     }

   // 2. Step-Ladder SL & TP Ratchet (strictly on closed M1 bar, no TP cap)
   //    Default (per 0.01L): L1 @ +$10 -> SL +$5 & TP +$20; each +$5 step: SL +$5, TP +$5
   if(!InpEnableStepLadder || InpLockTriggerUSD <= 0.0)
      return;

   double trigRaw   = UsdPer001ToRaw(InpLockTriggerUSD);
   double minStop   = GetMinStopDistance();
   double safetyGap = MathMax(minStop, 5.0); // >= $5 raw safety vs bar close
   double eps       = Point * 0.5;

   double priorHi = 0.0, priorLo = 0.0;
   if(Inp24hHLEnable && Inp24hHLCapTP)
      GetPrior24hHighLowCached(priorHi, priorLo);

   if(ot == OP_BUY)
     {
      double fav = close1 - openPx;
      if(fav + 1e-9 < trigRaw)
         return;

      int steps = 0;
      if(InpLadderStepUSD > 0.0)
        {
         double stepRaw = UsdPer001ToRaw(InpLadderStepUSD);
         if(stepRaw > 0.0)
            steps = (int)MathFloor(((fav - trigRaw) + 1e-9) / stepRaw);
        }
      int level = 1 + steps;
      double targetLockUsd = InpLockProfitUSD + steps * MathMax(0.0, InpLadderStepUSD);
      double targetTpUsd   = InpTakeProfitUSD + (steps + 1) * MathMax(0.0, InpLadderTpStepUSD);
      double targetSL      = NormalizeDouble(openPx + UsdPer001ToRaw(targetLockUsd), Digits);
      double targetTP      = NormalizeDouble(openPx + UsdPer001ToRaw(targetTpUsd), Digits);
      if(Inp24hHLEnable && Inp24hHLCapTP)
         Apply24hHLTpCap(OP_BUY, openPx, priorHi, priorLo, targetTP, false);

      bool slAlreadyAtOrBetter = (curSL >= targetSL - eps);
      bool canMoveSL = (targetSL > curSL + eps) && (targetSL <= Bid - minStop) && (targetSL <= close1 - safetyGap);
      bool canMoveTP = (InpLadderTpStepUSD > 0.0) && (canMoveSL || slAlreadyAtOrBetter) &&
                       (curTP <= 0.0 || targetTP > curTP + eps) &&
                       (targetTP >= Ask + minStop) && (targetTP >= close1 + safetyGap);

      if(canMoveSL || canMoveTP)
        {
         double newSL = canMoveSL ? targetSL : curSL;
         double newTP = canMoveTP ? targetTP : curTP;
         string newSlTag = (newSL > 0.0) ? FormatSignedUsd(RawToUsdPer001(newSL - openPx)) : "OFF";
         string newTpTag = (newTP > 0.0) ? FormatSignedUsd(RawToUsdPer001(newTP - openPx)) : "OFF";
         ResetLastError();
         if(OrderModify(tkt, openPx, newSL, newTP, 0, clrLime))
            PrintFormat(">>> [S1 LADDER L%d] #%d BUY SL %.2f->%.2f (%s) | TP %.2f->%.2f (%s) | close1=%.2f fav=$%.1f",
                        level, tkt, curSL, newSL, newSlTag, curTP, newTP, newTpTag, close1, fav);
         else if(GetLastError() != 1)
            PrintFormat(">>> [S1 LADDER FAIL L%d] #%d BUY Err=%d SL %.2f->%.2f TP %.2f->%.2f Bid=%.2f Ask=%.2f",
                        level, tkt, GetLastError(), curSL, newSL, curTP, newTP, Bid, Ask);
        }
     }
   else if(ot == OP_SELL)
     {
      double askClose1 = close1 + (Ask - Bid); // mirror conservative ask-close estimate
      double fav = openPx - askClose1;
      if(fav + 1e-9 < trigRaw)
         return;

      int steps = 0;
      if(InpLadderStepUSD > 0.0)
        {
         double stepRaw = UsdPer001ToRaw(InpLadderStepUSD);
         if(stepRaw > 0.0)
            steps = (int)MathFloor(((fav - trigRaw) + 1e-9) / stepRaw);
        }
      int level = 1 + steps;
      double targetLockUsd = InpLockProfitUSD + steps * MathMax(0.0, InpLadderStepUSD);
      double targetTpUsd   = InpTakeProfitUSD + (steps + 1) * MathMax(0.0, InpLadderTpStepUSD);
      double targetSL      = NormalizeDouble(openPx - UsdPer001ToRaw(targetLockUsd), Digits);
      double targetTP      = NormalizeDouble(openPx - UsdPer001ToRaw(targetTpUsd), Digits);
      if(Inp24hHLEnable && Inp24hHLCapTP)
         Apply24hHLTpCap(OP_SELL, openPx, priorHi, priorLo, targetTP, false);

      bool slAlreadyAtOrBetter = (curSL > 0.0 && curSL <= targetSL + eps);
      bool slImproves = (curSL <= 0.0) || (targetSL < curSL - eps);
      bool canMoveSL  = slImproves && (targetSL >= Ask + minStop) && (targetSL >= askClose1 + safetyGap);
      bool canMoveTP  = (InpLadderTpStepUSD > 0.0) && (canMoveSL || slAlreadyAtOrBetter) &&
                        (curTP <= 0.0 || targetTP < curTP - eps) &&
                        (targetTP <= Bid - minStop) && (targetTP <= askClose1 - safetyGap);

      if(canMoveSL || canMoveTP)
        {
         double newSL = canMoveSL ? targetSL : curSL;
         double newTP = canMoveTP ? targetTP : curTP;
         string newSlTag = (newSL > 0.0) ? FormatSignedUsd(RawToUsdPer001(openPx - newSL)) : "OFF";
         string newTpTag = (newTP > 0.0) ? FormatSignedUsd(RawToUsdPer001(openPx - newTP)) : "OFF";
         ResetLastError();
         if(OrderModify(tkt, openPx, newSL, newTP, 0, clrLime))
            PrintFormat(">>> [S1 LADDER L%d] #%d SELL SL %.2f->%.2f (%s) | TP %.2f->%.2f (%s) | askClose1=%.2f fav=$%.1f",
                        level, tkt, curSL, newSL, newSlTag, curTP, newTP, newTpTag, askClose1, fav);
         else if(GetLastError() != 1)
            PrintFormat(">>> [S1 LADDER FAIL L%d] #%d SELL Err=%d SL %.2f->%.2f TP %.2f->%.2f Bid=%.2f Ask=%.2f",
                        level, tkt, GetLastError(), curSL, newSL, curTP, newTP, Bid, Ask);
        }
     }
  }

int SendS1Order(int ot, double lots, string cmt, string tag)
  {
   RefreshRates();
   double sprRaw = Ask - Bid;
   if(InpMaxSpreadRaw > 0.0 && sprRaw > InpMaxSpreadRaw)
     {
      PrintFormat(">>> [S1 %s SKIP] Spread too wide: $%.2f > $%.2f", tag, sprRaw, InpMaxSpreadRaw);
      return -1;
     }

   bool isBuy   = (ot == OP_BUY);
   double slRaw = MathMax(GetMinStopDistance(), UsdPer001ToRaw(InpStopLossUSD));
   double tpRaw = MathMax(GetMinStopDistance(), UsdPer001ToRaw(InpTakeProfitUSD));
   double px    = NormalizeDouble(isBuy ? Ask : Bid, Digits);
   double sl    = NormalizeDouble(isBuy ? (px - slRaw) : (px + slRaw), Digits);
   double tp    = NormalizeDouble(isBuy ? (px + tpRaw) : (px - tpRaw), Digits);
   color  clr   = isBuy ? clrDodgerBlue : clrTomato;

   if(Inp24hHLEnable && (Inp24hHLBlockEntry || Inp24hHLCapTP))
     {
      double priorHi = 0.0, priorLo = 0.0;
      if(GetPrior24hHighLowCached(priorHi, priorLo))
        {
         if(Inp24hHLBlockEntry && Inp24hHLEntryBufferRaw > 0.0)
           {
            if(isBuy)
              {
               double distHi = priorHi - px;
               if(distHi >= 0.0 && distHi <= Inp24hHLEntryBufferRaw)
                 {
                  PrintFormat(">>> [S1 %s 24hHL BLOCK] BUY skipped: dist=$%.1f <= $%.0f below prior 24hH=%.2f (px=%.2f)",
                              tag, distHi, Inp24hHLEntryBufferRaw, priorHi, px);
                  return -1;
                 }
              }
            else
              {
               double distLo = px - priorLo;
               if(distLo >= 0.0 && distLo <= Inp24hHLEntryBufferRaw)
                 {
                  PrintFormat(">>> [S1 %s 24hHL BLOCK] SELL skipped: dist=$%.1f <= $%.0f above prior 24hL=%.2f (px=%.2f)",
                              tag, distLo, Inp24hHLEntryBufferRaw, priorLo, px);
                  return -1;
                 }
              }
           }
         if(Inp24hHLCapTP)
            Apply24hHLTpCap(ot, px, priorHi, priorLo, tp, true);
        }
     }

   if(!IsTradeAllowed() && !IsTesting())
     {
      PrintFormat(">>> [S1 %s SKIP] Trade not allowed (check AutoTrading button).", tag);
      return -1;
     }

   ResetLastError();
   uint t0 = GetTickCount();
   int ticket = OrderSend(Symbol(), ot, lots, px, InpSlippagePoints, sl, tp, cmt, InpMagicNumber, 0, clr);
   uint latMs = GetTickCount() - t0;
   if(ticket > 0)
     {
      double fillPx = px;
      if(OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES))
         fillPx = OrderOpenPrice();
      double slipRaw = isBuy ? (px - fillPx) : (fillPx - px);
      PrintFormat(">>> [S1 %s OPENED] #%d %s %.2fL req=%.2f fill=%.2f slip=$%.2f SL=%.2f TP=%.2f spr=$%.2f (%dms) [%s]",
                  tag, ticket, (isBuy ? "BUY" : "SELL"), lots, px, fillPx, slipRaw, sl, tp, sprRaw, latMs, cmt);
     }
   else
     {
      PrintFormat(">>> [S1 %s OPEN FAIL] %s %.2fL Err=%d px=%.2f SL=%.2f TP=%.2f spr=$%.2f (%dms)",
                  tag, (isBuy ? "BUY" : "SELL"), lots, GetLastError(), px, sl, tp, sprRaw, latMs);
     }
   return ticket;
  }

void TryOpenAddOnOnNewBar(const S1Pos &basePos)
  {
   if(!InpEnableAddOn || InpMaxOpenOrders < 2 || InpAddOnMinLockedUSD <= 0.0)
      return;
   if(basePos.ticket <= 0 || basePos.lots <= 0.0)
      return;
   // Prevent chain pyramiding: only a base order (never an add-on) can spawn 1 add-on
   if(IsAddOnComment(basePos.comment))
      return;
   if(HasAddOnForBaseTicket(basePos.ticket))
      return;

   bool isBuy = (basePos.type == OP_BUY);
   double lockedRaw = isBuy ? (basePos.sl - basePos.openPx)
                            : ((basePos.sl > 0.0) ? (basePos.openPx - basePos.sl) : -1.0);
   if(lockedRaw <= 0.0)
      return;
   double lockedUsd = RawToUsdPer001(lockedRaw);
   if(lockedUsd + 1e-6 < InpAddOnMinLockedUSD)
      return;

   RefreshRates();
   // Confirm live price has not already crossed back into Order #1's locked SL
   if(isBuy && Bid <= basePos.sl)
      return;
   if(!isBuy && Ask >= basePos.sl)
      return;

   string cmt = StringFormat("S1_ADD_%d_%s", basePos.ticket, (isBuy ? "B" : "S"));
   string tag = StringFormat("ADD#%d(locked%s)", basePos.ticket, FormatSignedUsd(lockedUsd));
   int ticket = SendS1Order(basePos.type, basePos.lots, cmt, tag);
   if(ticket > 0)
      g_lastAddOnBaseTicket = basePos.ticket;
  }

void TryOpenSignalOnNewBar()
  {
   if(InpCooldownBars > 0 && g_lastCloseTime > 0 && (TimeCurrent() - g_lastCloseTime) < InpCooldownBars * 60)
      return;
   if(iBars(Symbol(), PERIOD_M1) < InpEmaSlowPeriod + InpSlopeLookbackBars + 10)
      return;

   // Closed bar shift 1 (exact zero-lookahead match to s1_full_report_11m.js)
   double o1 = iOpen(Symbol(), PERIOD_M1, 1);
   double h1 = iHigh(Symbol(), PERIOD_M1, 1);
   double l1 = iLow(Symbol(), PERIOD_M1, 1);
   double c1 = iClose(Symbol(), PERIOD_M1, 1);
   double b1 = c1 - o1;

   double ema21_1  = iMA(Symbol(), PERIOD_M1, InpEmaFastPeriod, 0, MODE_EMA, PRICE_CLOSE, 1);
   double ema21_p  = iMA(Symbol(), PERIOD_M1, InpEmaFastPeriod, 0, MODE_EMA, PRICE_CLOSE, 1 + InpSlopeLookbackBars);
   double ema50_1  = iMA(Symbol(), PERIOD_M1, InpEmaMidPeriod,  0, MODE_EMA, PRICE_CLOSE, 1);
   double ema200_1 = iMA(Symbol(), PERIOD_M1, InpEmaSlowPeriod, 0, MODE_EMA, PRICE_CLOSE, 1);

   int sig = 0;
   if(ema21_1 > ema50_1 && ema50_1 > ema200_1 && ema21_1 > ema21_p && l1 <= ema21_1 && c1 > ema21_1 && b1 >= InpMinBodyRaw)
      sig = 1;
   else if(ema21_1 < ema50_1 && ema50_1 < ema200_1 && ema21_1 < ema21_p && h1 >= ema21_1 && c1 < ema21_1 && b1 <= -InpMinBodyRaw)
      sig = -1;

   if(sig == 0)
      return;

   double lots = ResolveEntryLots();
   int    ot   = (sig == 1) ? OP_BUY : OP_SELL;
   string cmt  = (sig == 1) ? "S1_EMA21_BUY" : "S1_EMA21_SELL";
   SendS1Order(ot, lots, cmt, "BASE");
  }

//+------------------------------------------------------------------+
//| Lifecycle                                                        |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_lastM1BarTime       = iTime(Symbol(), PERIOD_M1, 0);
   g_lastHistTotal       = -1;
   g_24hCacheBarT        = 0;
   g_24hCacheHi          = 0.0;
   g_24hCacheLo          = 0.0;
   g_last24hProtFailT    = 0;
   g_last24hProtFailTk   = -1;
   g_lastAddOnBaseTicket = -1;
   g_addOnChkBaseTicket  = -1;
   g_addOnChkHistTotal   = -1;
   g_addOnChkResult      = false;
   RefreshHistoryStats();
   PrintFormat(">>> [S1 EMA21 Pullback v1.30 INIT] Symbol=%s Period=M%d Magic=%d SL=$%.0f TP=$%.0f Ladder=%s(L1:+$%.0f/+TP+$%.0f@+$%.0f,step=$%.0f/TPstep=$%.0f) AddOn=%s(max=%d,minLock=$%.1f) 24hHL=%s(P:%s/$%.0f,E:%s/$%.0f,TP:%s/$%.0f) Hold=%dh",
               Symbol(), Period(), InpMagicNumber, InpStopLossUSD, InpTakeProfitUSD,
               (InpEnableStepLadder ? "ON" : "OFF"), InpLockProfitUSD, InpLadderTpStepUSD, InpLockTriggerUSD, InpLadderStepUSD, InpLadderTpStepUSD,
               (InpEnableAddOn ? "ON" : "OFF"), InpMaxOpenOrders, InpAddOnMinLockedUSD,
               (Inp24hHLEnable ? "ON" : "OFF"),
               (Inp24hHLProtectProfit ? "ON" : "OFF"), Inp24hHLProtectBufferRaw,
               (Inp24hHLBlockEntry ? "ON" : "OFF"), Inp24hHLEntryBufferRaw,
               (Inp24hHLCapTP ? "ON" : "OFF"), Inp24hHLTpGapRaw,
               InpMaxHoldHours);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   DeleteHud();
  }

void OnTick()
  {
   RefreshHistoryStats();

   S1Pos pos[];
   int actCnt = CollectActivePositions(pos);

   bool didNewBar = false;
   datetime curM1Time = iTime(Symbol(), PERIOD_M1, 0);
   if(curM1Time > 0 && curM1Time != g_lastM1BarTime)
     {
      g_lastM1BarTime = curM1Time;
      didNewBar = true;
      if(actCnt > 0)
        {
         for(int i = 0; i < actCnt; i++)
            ManageOpenPositionOnNewBar(pos[i]);

         actCnt = CollectActivePositions(pos);
         if(actCnt == 1 && InpEnableAddOn && actCnt < InpMaxOpenOrders)
            TryOpenAddOnOnNewBar(pos[0]);
        }
      else
        {
         TryOpenSignalOnNewBar();
        }
     }

   if(didNewBar)
      actCnt = CollectActivePositions(pos);

   if(actCnt > 0)
     {
      bool protModified = false;
      for(int j = 0; j < actCnt; j++)
        {
         if(ProtectOpenProfitNear24hHL(pos[j]))
            protModified = true;
        }
      if(protModified)
         actCnt = CollectActivePositions(pos);
     }

   UpdateHud(pos, actCnt);
  }
//+------------------------------------------------------------------+
