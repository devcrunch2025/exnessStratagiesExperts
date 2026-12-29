//+------------------------------------------------------------------+
//| V_Small_OvernightStaircase.mqh                                   |
//| Overnight (22:00-14:00 GST) Dynamic Staircase Reversal Guard     |
//|  - LOW 1..N from TOP HIGH going down:                            |
//|      Reclaim LOW(N-1) = Arm | Reclaim LOW(N-2) = Block SELL      |
//|      + Tighten open profitable SELL winners ($100 raw buf)       |
//|      Break below LOW(N) = Unlock SELL immediately                |
//|  - HIGH 1..N from BOTTOM LOW going up (exact mirror):            |
//|      Drop below HIGH(N-1) = Arm | HIGH(N-2) = Block BUY          |
//|      + Tighten open profitable BUY winners ($100 raw buf)        |
//|      Break above HIGH(N) = Unlock BUY immediately                |
//|  - Step gap: $100 raw | N>=2: max 0.01L & 2x min same-order gap |
//|  - Step 5 (Block & SL Lock on N-2): controlled by input (OFF)   |
//|  - Exempts SPIKE_*, SPK_REV_*, M7_*, and SSL 30MIN/60MIN (block) |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_OVERNIGHT_STAIRCASE_MQH__
#define __V_SMALL_OVERNIGHT_STAIRCASE_MQH__

#define STAIR_MAX_LEVELS 50 // LIVE 9042: Raised pivot history cap from 20 to 50
#define STAIR_OBJ_PREFIX "EA_STAIR_"

// LIVE 1022: Read-only dual-line channel slope verdicts (updated whenever visuals redraw)
bool g_stairLowFullBearish  = false;
bool g_stairHighFullBullish = false;

// LIVE 1023: Outer yellow break lines + 12h archived broken staircase channels
#define STAIR_HIST_MAX  12
#define STAIR_HIST_PTS  24

double   g_stairLowBreakLvl   = 0.0;
datetime g_stairLowBreakTime  = 0;
double   g_stairHighBreakLvl  = 0.0;
datetime g_stairHighBreakTime = 0;
datetime g_stairLastBreakTime = 0;

bool     g_shIsLow[STAIR_HIST_MAX];
datetime g_shEndTime[STAIR_HIST_MAX];
int      g_shMainCnt[STAIR_HIST_MAX];
double   g_shMainP[STAIR_HIST_MAX][STAIR_HIST_PTS];
datetime g_shMainT[STAIR_HIST_MAX][STAIR_HIST_PTS];
int      g_shOuterCnt[STAIR_HIST_MAX];
double   g_shOuterP[STAIR_HIST_MAX][STAIR_HIST_PTS];
datetime g_shOuterT[STAIR_HIST_MAX][STAIR_HIST_PTS];
double   g_shBrkLvl[STAIR_HIST_MAX];
datetime g_shBrkTime[STAIR_HIST_MAX];
int      g_shCount = 0;

// LOW ladder (protects against late SELLs after bottom reversal)
double   g_stairLowTopPrice      = 0.0;
datetime g_stairLowTopTime       = 0;
double   g_stairLowPrices[STAIR_MAX_LEVELS];
datetime g_stairLowTimes[STAIR_MAX_LEVELS];
int      g_stairLowCount         = 0;
bool     g_stairLowArmed         = false;
bool     g_stairLowSellBlocked   = false;
datetime g_stairLowLastPivotTime = 0;

// HIGH ladder (protects against late BUYs after top reversal)
double   g_stairHighBotPrice      = 0.0;
datetime g_stairHighBotTime       = 0;
double   g_stairHighPrices[STAIR_MAX_LEVELS];
datetime g_stairHighTimes[STAIR_MAX_LEVELS];
int      g_stairHighCount         = 0;
bool     g_stairHighArmed         = false;
bool     g_stairHighBuyBlocked    = false;
datetime g_stairHighLastPivotTime = 0;

datetime g_stairLastBarTime       = 0;
datetime g_stairContLastBarTime   = 0;
bool     g_stairWasInWindow       = false;
int      g_stairBuyBlockHits      = 0;
int      g_stairSellBlockHits     = 0;
string   g_stairLowReason         = "";
string   g_stairHighReason        = "";

// LIVE 8033: Strict 1-max-order-per-staircase-step tracking (monotonic Seq prevents collisions across shifts/resets)
int      g_stairLowSeq              = 0;
int      g_stairLowPendSeq          = 0;
int      g_stairLowPendStepNum      = 0;
double   g_stairLowPendPrice        = 0.0;
datetime g_stairLowPendTime         = 0;
datetime g_stairLowPendBarTime      = 0;
int      g_stairLowLastOrdSeq       = 0;
datetime g_stairLowLastOrdPivotTime = 0;
int      g_stairLowOrdersOpened     = 0;
int      g_stairLowWaitLoggedSeq    = 0;
int      g_stairLowLastOppCloseSeq     = 0;
int      g_stairLowSeededFromHighCount = 0;
datetime g_stairLowRevBreakBarTime     = 0;
string   g_stairLowOrderStatus      = "IDLE";

int      g_stairHighSeq              = 0;
int      g_stairHighPendSeq          = 0;
int      g_stairHighPendStepNum      = 0;
double   g_stairHighPendPrice        = 0.0;
datetime g_stairHighPendTime         = 0;
datetime g_stairHighPendBarTime      = 0;
int      g_stairHighLastOrdSeq       = 0;
datetime g_stairHighLastOrdPivotTime = 0;
int      g_stairHighOrdersOpened     = 0;
int      g_stairHighWaitLoggedSeq    = 0;
int      g_stairHighLastOppCloseSeq    = 0;
int      g_stairHighSeededFromLowCount = 0;
datetime g_stairHighRevBreakBarTime    = 0;
string   g_stairHighOrderStatus      = "IDLE";

// LIVE 8035: Confirmed staircase reversal loss-close monitor (< half of today's collected profit)
int      g_stairRevLossDayKey        = 0;
double   g_stairRevLossSpentTodayUSD = 0.0;
int      g_stairRevLossClosedCount   = 0;
datetime g_stairRevLossLastCloseTime = 0;
string   g_stairRevLossStatus        = "IDLE";

// LIVE 8037: 3-stage Warning Ladder after staircase stops & moves sideways (W1 Watch -> W2 Safety SL -> W3 Close < 50%)
int      g_stairHighWarnStage        = 0;
int      g_stairHighWarnStallMin     = 0;
int      g_stairHighWarn2ModCount    = 0;
int      g_stairLowWarnStage         = 0;
int      g_stairLowWarnStallMin      = 0;
int      g_stairLowWarn2ModCount     = 0;

// LIVE 9071: Track partial-closed STAIR_* parents & spawned "from #<ticket>" 0.01L children so EA keeps treating remainders as STAIR_*
int      g_stairPartialDoneTkts[];
int      g_stairPartialChildTkts[];

int ParseParentTicketFromComment(string cmt)
{
   int pos = StringFind(cmt, "from #", 0);
   if(pos < 0)
      return -1;
   string tail = StringSubstr(cmt, pos + 6);
   int endIdx = 0;
   while(endIdx < StringLen(tail))
   {
      int ch = StringGetCharacter(tail, endIdx);
      if(ch < '0' || ch > '9')
         break;
      endIdx++;
   }
   if(endIdx <= 0)
      return -1;
   return (int)StringToInteger(StringSubstr(tail, 0, endIdx));
}

bool IsStaircaseTicketPartialClosed(int ticket)
{
   for(int i = 0; i < ArraySize(g_stairPartialDoneTkts); i++)
      if(g_stairPartialDoneTkts[i] == ticket)
         return true;
   return false;
}

void RecordStaircasePartialClose(int oldTicket, int newChildTicket)
{
   if(oldTicket > 0 && !IsStaircaseTicketPartialClosed(oldTicket))
   {
      int n = ArraySize(g_stairPartialDoneTkts);
      ArrayResize(g_stairPartialDoneTkts, n + 1);
      g_stairPartialDoneTkts[n] = oldTicket;
   }
   if(newChildTicket > 0)
   {
      bool exists = false;
      for(int j = 0; j < ArraySize(g_stairPartialChildTkts); j++)
         if(g_stairPartialChildTkts[j] == newChildTicket) { exists = true; break; }
      if(!exists)
      {
         int m = ArraySize(g_stairPartialChildTkts);
         ArrayResize(g_stairPartialChildTkts, m + 1);
         g_stairPartialChildTkts[m] = newChildTicket;
      }
   }
}

// Returns true for STAIR_* orders AND MT4 partial-close remainder tickets whose comment became "from #<parentTicket>"
bool IsStaircaseOrderRecord(int ticket, string comment)
{
   if(StringFind(comment, "STAIR_", 0) == 0)
      return true;
   if(ticket > 0)
   {
      for(int k = 0; k < ArraySize(g_stairPartialChildTkts); k++)
         if(g_stairPartialChildTkts[k] == ticket)
            return true;
   }
   string curCmt = comment;
   int prevSel = OrderTicket();
   bool found = false;
   for(int hop = 0; hop < 4; hop++)
   {
      int parentTkt = ParseParentTicketFromComment(curCmt);
      if(parentTkt <= 0)
         break;
      if(!OrderSelect(parentTkt, SELECT_BY_TICKET, MODE_HISTORY))
         break;
      curCmt = OrderComment();
      if(StringFind(curCmt, "STAIR_", 0) == 0)
      {
         found = true;
         break;
      }
   }
   if(prevSel > 0 && !OrderSelect(prevSel, SELECT_BY_TICKET))
      prevSel = 0;
   return found;
}

// LIVE 9071: When a staircase ends (N-1 armed / N-2 blocked), partial-close 0.01*mult off open 0.02*mult+ STAIR_* orders
// and track the spawned "from #<parent>" remainder ticket so all EA staircase rules continue seamlessly.
int StaircasePartialCloseOnEnd(bool isBuySide, string tag)
{
   if(!InpStaircaseEndPartialCloseEnable || !EAStartupComplete || !EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return 0;

   double mult       = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double closeBase  = (InpStaircaseEndPartialCloseLot > 0.0) ? InpStaircaseEndPartialCloseLot : 0.01;
   double closeLot   = NormalizeLots(closeBase * mult);
   double minFullLot = NormalizeLots(((InpStaircaseOrderLotSize > 0.0) ? InpStaircaseOrderLotSize : 0.02) * mult);
   double minBroker  = MarketInfo(Symbol(), MODE_MINLOT);
   if(minBroker <= 0.0)
      minBroker = 0.01;
   if(closeLot <= 0.0 || minFullLot <= closeLot)
      return 0;

   int targetType = isBuySide ? OP_BUY : OP_SELL;
   int tkts[];
   double lotsArr[];
   string cmts[];
   double slsArr[];
   double tpsArr[];
   int cnt = 0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != targetType)
         continue;
      int tkt = OrderTicket();
      string cmt = OrderComment();
      if(!IsStaircaseOrderRecord(tkt, cmt))
         continue;
      if(IsStaircaseTicketPartialClosed(tkt))
         continue;
      double curLot = OrderLots();
      if(curLot < minFullLot - 1e-6)
         continue;
      if((curLot - closeLot) < minBroker - 1e-6)
         continue;
      ArrayResize(tkts, cnt + 1);
      ArrayResize(lotsArr, cnt + 1);
      ArrayResize(cmts, cnt + 1);
      ArrayResize(slsArr, cnt + 1);
      ArrayResize(tpsArr, cnt + 1);
      tkts[cnt]    = tkt;
      lotsArr[cnt] = curLot;
      cmts[cnt]    = cmt;
      slsArr[cnt]  = OrderStopLoss();
      tpsArr[cnt]  = OrderTakeProfit();
      cnt++;
   }

   int done = 0;
   for(int k = 0; k < cnt; k++)
   {
      int    oldTkt  = tkts[k];
      double oldLot  = lotsArr[k];
      double remLot  = NormalizeLots(oldLot - closeLot);
      string origCmt = cmts[k];

      // LIVE 1010: Close full 0.02L*mult & reopen fresh 0.01L*mult with exact original STAIR_* comment (no MT4 'from #')
      if(InpStaircaseEndCloseAndReopenOrigCmt)
      {
         string whyFull = StringFormat("Staircase end (%s): close full %.2fL '%s' & reopen %.2fL with original comment",
                                       tag, oldLot, origCmt, remLot);
         if(SafeOrderCloseMarket(oldTkt, oldLot, Slippage, (isBuySide ? clrGold : clrOrange), "StairEndCloseReopen", whyFull))
         {
            RefreshRates();
            double minStop = GetRequiredStopDistance();
            if(minStop < Point * 10.0)
               minStop = Point * 10.0;
            double sendPx   = NormalizeDouble(isBuySide ? Ask : Bid, Digits);
            double slDist   = MathMax(minStop, ((InpStaircaseOrderStopLossRaw > 0.0) ? InpStaircaseOrderStopLossRaw : GetDynamicStopLossRawPriceGap(origCmt)));
            double reopenSL = slsArr[k];
            double reopenTP = tpsArr[k];

            if(isBuySide)
            {
               if(reopenSL <= 0.0 || reopenSL >= (Bid - minStop))
                  reopenSL = NormalizeDouble(sendPx - slDist, Digits);
               if(reopenTP > 0.0 && reopenTP <= (Ask + minStop))
                  reopenTP = 0.0;
            }
            else
            {
               if(reopenSL <= 0.0 || reopenSL <= (Ask + minStop))
                  reopenSL = NormalizeDouble(sendPx + slDist, Digits);
               if(reopenTP > 0.0 && reopenTP >= (Bid - minStop))
                  reopenTP = 0.0;
            }
            reopenSL = NormalizeDouble(reopenSL, Digits);
            reopenTP = NormalizeDouble(reopenTP, Digits);

            ResetLastError();
            int newTkt = OrderSend(Symbol(), targetType, remLot, sendPx, Slippage, reopenSL, reopenTP,
                                   origCmt, MagicNumber, 0, (isBuySide ? clrGold : clrOrange));
            int sendErr = (newTkt > 0) ? 0 : GetLastError();
            if(newTkt <= 0)
            {
               RefreshRates();
               double retryPx = NormalizeDouble(isBuySide ? Ask : Bid, Digits);
               double retrySL = (sendErr == 130) ? 0.0 : reopenSL;
               double retryTP = (sendErr == 130) ? 0.0 : reopenTP;
               ResetLastError();
               newTkt = OrderSend(Symbol(), targetType, remLot, retryPx, Slippage, retrySL, retryTP,
                                  origCmt, MagicNumber, 0, (isBuySide ? clrGold : clrOrange));
               sendErr = (newTkt > 0) ? 0 : GetLastError();
               if(newTkt > 0) { sendPx = retryPx; reopenSL = retrySL; reopenTP = retryTP; }
            }

            RecordStaircasePartialClose(oldTkt, newTkt);
            if(newTkt > 0)
            {
               string reopenWhy = StringFormat("Staircase end (%s): reopened %.2fL from closed #%d (%.2fL) keeping original comment '%s'",
                                               tag, remLot, oldTkt, oldLot, origCmt);
               InvalidateTotalEAOrdersCache();
               RegisterPostOrderSLTPVerification(newTkt, reopenSL, reopenTP);
               RegisterCreatedOrderLifecycle(newTkt, "StairEndCloseReopen", reopenWhy, (reopenSL == 0.0 ? "NoSLRequested" : ""));
               done++;
               LogEAEvent("INFO", "STAIR_END_CLOSE_REOPEN",
                          StringFormat("#%d (%.2fL) closed -> reopened #%d (%.2fL @ %s, SL=%s, TP=%s, comment='%s') | %s",
                                       oldTkt, oldLot, newTkt, remLot, DoubleToString(sendPx, Digits),
                                       DoubleToString(reopenSL, Digits), DoubleToString(reopenTP, Digits), origCmt, tag));
            }
            else
            {
               LogEAError(sendErr, "StairEndCloseReopen", oldTkt,
                          StringFormat("FAILED reopen %.2fL '%s' after closing #%d (%.2fL) | %s", remLot, origCmt, oldTkt, oldLot, tag));
            }
         }
         continue;
      }

      string why     = StringFormat("Staircase end (%s): partial-close %.2fL of %.2fL '%s' (leave %.2fL tracked as STAIR_)",
                                    tag, closeLot, oldLot, origCmt, remLot);
      if(SafeOrderCloseMarket(oldTkt, closeLot, Slippage, (isBuySide ? clrGold : clrOrange), "StairEndPartialClose", why))
      {
         int newChildTkt = -1;
         string parentMarker = "from #" + IntegerToString(oldTkt);
         for(int j = OrdersTotal() - 1; j >= 0; j--)
         {
            if(!OrderSelect(j, SELECT_BY_POS, MODE_TRADES))
               continue;
            if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != targetType)
               continue;
            if(StringFind(OrderComment(), parentMarker, 0) >= 0)
            {
               newChildTkt = OrderTicket();
               break;
            }
         }
         RecordStaircasePartialClose(oldTkt, newChildTkt);
         done++;
         LogEAEvent("INFO", "STAIR_END_PARTIAL_CLOSE",
                    StringFormat("#%d '%s' closed %.2fL -> remainder #%d (%.2fL, comment='%s', tracked as STAIR_) | %s",
                                 oldTkt, origCmt, closeLot, newChildTkt, remLot,
                                 (newChildTkt > 0 ? parentMarker : "N/A"), tag));
      }
   }
   return done;
}
bool     g_stairWasSpikePaused       = false;

// LIVE 8038: Disable ALL staircase logic while Spike signal is active (respects LIVE 8013 auto-release cap)
bool IsStaircasePausedByActiveSpike()
{
   if(!InpStaircaseDisableDuringSpike)
      return false;
   if(!(IsType3SpikeActive(false) || s_spikeLifecycleState == 1))
      return false;
   datetime nowT = TimeCurrent();
   datetime lastSpikeAct = s_lastSpikeSignalTime;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(IsSpikeOrderCommentForActiveGate(OrderComment()) && OrderOpenTime() > lastSpikeAct)
         lastSpikeAct = OrderOpenTime();
   }
   if(InpSpikeOnlyMaxLockMinutesNoNewSpike > 0 && lastSpikeAct > 0 && nowT >= lastSpikeAct &&
      (nowT - lastSpikeAct) >= (InpSpikeOnlyMaxLockMinutesNoNewSpike * 60))
      return false;
   return true;
}

bool IsOvernightStaircaseWindowGST()
{
   datetime dubaiNow = TimeCurrent() + (ServerToDubaiOffsetHours * 3600);
   int h = TimeHour(dubaiNow);
   int s = ((InpStaircaseStartHourGST % 24) + 24) % 24;
   int e = ((InpStaircaseEndHourGST   % 24) + 24) % 24;
   if(s == e)
      return true;
   if(s > e)
      return (h >= s || h < e);
   return (h >= s && h < e);
}

void StaircaseDeleteVisuals()
{
   for(int i = ObjectsTotal() - 1; i >= 0; i--)
   {
      string name = ObjectName(i);
      if(StringFind(name, STAIR_OBJ_PREFIX, 0) == 0)
         ObjectDelete(0, name);
   }
}

void ResetOvernightStaircaseState(bool deleteObjs = true)
{
   g_stairLowTopPrice       = 0.0;
   g_stairLowTopTime        = 0;
   g_stairLowCount          = 0;
   g_stairLowArmed          = false;
   g_stairLowSellBlocked    = false;
   g_stairLowLastPivotTime  = 0;
   ArrayInitialize(g_stairLowPrices, 0.0);
   ArrayInitialize(g_stairLowTimes, 0);

   g_stairHighBotPrice      = 0.0;
   g_stairHighBotTime       = 0;
   g_stairHighCount         = 0;
   g_stairHighArmed         = false;
   g_stairHighBuyBlocked    = false;
   g_stairHighLastPivotTime = 0;
   ArrayInitialize(g_stairHighPrices, 0.0);
   ArrayInitialize(g_stairHighTimes, 0);

   g_stairLastBarTime       = 0;
   g_stairContLastBarTime   = 0;
   g_stairLowBreakLvl       = 0.0;
   g_stairLowBreakTime      = 0;
   g_stairHighBreakLvl      = 0.0;
   g_stairHighBreakTime     = 0;
   g_stairLastBreakTime     = 0;
   g_shCount                = 0;
   ArrayInitialize(g_shIsLow, false);
   ArrayInitialize(g_shEndTime, 0);
   ArrayInitialize(g_shMainCnt, 0);
   ArrayInitialize(g_shOuterCnt, 0);
   ArrayInitialize(g_shBrkLvl, 0.0);
   ArrayInitialize(g_shBrkTime, 0);
   g_stairWasInWindow       = false;
   g_stairBuyBlockHits      = 0;
   g_stairSellBlockHits     = 0;
   g_stairLowReason         = "";
   g_stairHighReason        = "";

   g_stairLowSeq              = 0;
   g_stairLowPendSeq          = 0;
   g_stairLowPendStepNum      = 0;
   g_stairLowPendPrice        = 0.0;
   g_stairLowPendTime         = 0;
   g_stairLowPendBarTime      = 0;
   g_stairLowLastOrdSeq       = 0;
   g_stairLowLastOrdPivotTime = 0;
   g_stairLowOrdersOpened     = 0;
   g_stairLowWaitLoggedSeq    = 0;
   g_stairLowLastOppCloseSeq     = 0;
   g_stairLowSeededFromHighCount = 0;
   g_stairLowRevBreakBarTime     = 0;
   g_stairLowOrderStatus      = "IDLE";

   g_stairHighSeq              = 0;
   g_stairHighPendSeq          = 0;
   g_stairHighPendStepNum      = 0;
   g_stairHighPendPrice        = 0.0;
   g_stairHighPendTime         = 0;
   g_stairHighPendBarTime      = 0;
   g_stairHighLastOrdSeq       = 0;
   g_stairHighLastOrdPivotTime = 0;
   g_stairHighOrdersOpened     = 0;
   g_stairHighWaitLoggedSeq    = 0;
   g_stairHighLastOppCloseSeq    = 0;
   g_stairHighSeededFromLowCount = 0;
   g_stairHighRevBreakBarTime    = 0;
   g_stairHighOrderStatus      = "IDLE";

   g_stairRevLossLastCloseTime = 0;
   g_stairRevLossStatus        = "IDLE";
   g_stairHighWarnStage        = 0;
   g_stairHighWarnStallMin     = 0;
   g_stairHighWarn2ModCount    = 0;
   g_stairLowWarnStage         = 0;
   g_stairLowWarnStallMin      = 0;
   g_stairLowWarn2ModCount     = 0;
   ArrayResize(g_stairPartialDoneTkts, 0);
   ArrayResize(g_stairPartialChildTkts, 0);
   if(IsTesting())
   {
      g_stairRevLossDayKey        = 0;
      g_stairRevLossSpentTodayUSD = 0.0;
      g_stairRevLossClosedCount   = 0;
   }

   if(deleteObjs)
      StaircaseDeleteVisuals();
}

void StaircaseResetLowLadder(double topPrice, datetime topTime)
{
   g_stairLowTopPrice      = topPrice;
   g_stairLowTopTime       = topTime;
   g_stairLowCount         = 0;
   g_stairLowArmed         = false;
   g_stairLowSellBlocked   = false;
   g_stairLowLastPivotTime = 0;
   g_stairLowPendSeq       = 0;
   g_stairLowPendStepNum   = 0;
   g_stairLowPendPrice     = 0.0;
   g_stairLowPendTime      = 0;
   g_stairLowPendBarTime   = 0;
   g_stairLowOrderStatus   = "RESET";
   g_stairLowWarnStage     = 0;
   g_stairLowWarnStallMin  = 0;
   g_stairLowWarn2ModCount = 0;
   ArrayInitialize(g_stairLowPrices, 0.0);
   ArrayInitialize(g_stairLowTimes, 0);
}

void StaircaseResetHighLadder(double botPrice, datetime botTime)
{
   g_stairHighBotPrice      = botPrice;
   g_stairHighBotTime       = botTime;
   g_stairHighCount         = 0;
   g_stairHighArmed         = false;
   g_stairHighBuyBlocked    = false;
   g_stairHighLastPivotTime = 0;
   g_stairHighPendSeq       = 0;
   g_stairHighPendStepNum   = 0;
   g_stairHighPendPrice     = 0.0;
   g_stairHighPendTime      = 0;
   g_stairHighPendBarTime   = 0;
   g_stairHighOrderStatus   = "RESET";
   g_stairHighWarnStage     = 0;
   g_stairHighWarnStallMin  = 0;
   g_stairHighWarn2ModCount = 0;
   ArrayInitialize(g_stairHighPrices, 0.0);
   ArrayInitialize(g_stairHighTimes, 0);
}

void StaircaseAppendLow(double price, datetime t, bool queueOrder = true)
{
   bool wasMaxLow = (g_stairLowCount >= STAIR_MAX_LEVELS);
   if(wasMaxLow)
   {
      for(int i = 0; i < STAIR_MAX_LEVELS - 1; i++)
      {
         g_stairLowPrices[i] = g_stairLowPrices[i + 1];
         g_stairLowTimes[i]  = g_stairLowTimes[i + 1];
      }
      g_stairLowCount = STAIR_MAX_LEVELS - 1;
   }
   g_stairLowPrices[g_stairLowCount] = price;
   g_stairLowTimes[g_stairLowCount]  = t;
   g_stairLowCount++;
   g_stairLowLastPivotTime = t;
   if(queueOrder && (!InpStaircaseStopOrdersAtMaxLevels || !wasMaxLow))
   {
      g_stairLowSeq++;
      g_stairLowPendSeq     = g_stairLowSeq;
      g_stairLowPendStepNum = g_stairLowCount;
      g_stairLowPendPrice   = price;
      g_stairLowPendTime    = t;
      g_stairLowPendBarTime     = Time[0];
      g_stairLowRevBreakBarTime = 0;
      g_stairLowWarnStage       = 0;
      g_stairLowWarnStallMin    = 0;
      g_stairLowWarn2ModCount   = 0;
   }
   else if(queueOrder && wasMaxLow && InpStaircaseStopOrdersAtMaxLevels)
   {
      g_stairLowOrderStatus = StringFormat("MAX L%d", STAIR_MAX_LEVELS);
   }
}

void StaircaseAppendHigh(double price, datetime t, bool queueOrder = true)
{
   bool wasMaxHigh = (g_stairHighCount >= STAIR_MAX_LEVELS);
   if(wasMaxHigh)
   {
      for(int i = 0; i < STAIR_MAX_LEVELS - 1; i++)
      {
         g_stairHighPrices[i] = g_stairHighPrices[i + 1];
         g_stairHighTimes[i]  = g_stairHighTimes[i + 1];
      }
      g_stairHighCount = STAIR_MAX_LEVELS - 1;
   }
   g_stairHighPrices[g_stairHighCount] = price;
   g_stairHighTimes[g_stairHighCount]  = t;
   g_stairHighCount++;
   g_stairHighLastPivotTime = t;
   if(queueOrder && (!InpStaircaseStopOrdersAtMaxLevels || !wasMaxHigh))
   {
      g_stairHighSeq++;
      g_stairHighPendSeq     = g_stairHighSeq;
      g_stairHighPendStepNum = g_stairHighCount;
      g_stairHighPendPrice   = price;
      g_stairHighPendTime    = t;
      g_stairHighPendBarTime     = Time[0];
      g_stairHighRevBreakBarTime = 0;
      g_stairHighWarnStage       = 0;
      g_stairHighWarnStallMin    = 0;
      g_stairHighWarn2ModCount   = 0;
   }
   else if(queueOrder && wasMaxHigh && InpStaircaseStopOrdersAtMaxLevels)
   {
      g_stairHighOrderStatus = StringFormat("MAX H%d", STAIR_MAX_LEVELS);
   }
}

int StaircaseTightenOppositeWinners(int targetType, double gapRaw, string tag)
{
   if(gapRaw <= 0.0)
      return 0;

   RefreshRates();
   double minStopDist = GetRequiredStopDistance();
   if(minStopDist < Point * 10.0)
      minStopDist = Point * 10.0;
   double effGap = MathMax(gapRaw, minStopDist);
   double improveEps = Point * 5.0;
   int modifiedCount = 0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderType() != targetType)
         continue;

      string oCmt = OrderComment();
      if(IsSslIntervalPendingComment(oCmt) || IsSpikeFallOrHikeOrderComment(oCmt) ||
         StringFind(oCmt, "SPIKE", 0) >= 0 || StringFind(oCmt, "SPK_REV_", 0) == 0 ||
         StringFind(oCmt, "M7_", 0) == 0)
         continue;

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL <= 0.0)
         continue;

      int    ticket = OrderTicket();
      double openPx = OrderOpenPrice();
      double curSL  = OrderStopLoss();
      double curTP  = OrderTakeProfit();
      double newSL  = 0.0;

      if(targetType == OP_BUY)
      {
         newSL = NormalizeDouble(Bid - effGap, Digits);
         if((Bid - newSL) < minStopDist)
            continue;
         if(curSL > 0.0 && newSL <= curSL + improveEps)
            continue;
      }
      else
      {
         newSL = NormalizeDouble(Ask + effGap, Digits);
         if((newSL - Ask) < minStopDist)
            continue;
         if(curSL > 0.0 && newSL >= curSL - improveEps)
            continue;
      }

      string reason = StringFormat("%s staircase reversal: lock winner SL $%.0f from live price (PL=$%.2f)",
                                   tag, effGap, netPL);
      if(SafeOrderModify(ticket, openPx, newSL, curTP, 0, (targetType == OP_BUY ? clrMagenta : clrAqua),
                         "StaircaseProfitSL", reason))
      {
         modifiedCount++;
         PrintFormat(">>> [STAIRCASE SL LOCK] %s | #%d %s SL -> %s (PL=+$%.2f)",
                     tag, ticket, (targetType == OP_BUY ? "BUY" : "SELL"), DoubleToString(newSL, Digits), netPL);
      }
   }
   return modifiedCount;
}

void StaircaseDrawLabel(string name, datetime t, double px, string txt, color clr, bool below, int fontSize = 9)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, px);
   ObjectMove(0, name, 0, t, px);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, below ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void StaircaseDrawArrowIcon(string name, datetime t, double px, int arrowCode, color clr, bool below, string tooltip)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_ARROW, 0, t, px);
   ObjectMove(0, name, 0, t, px);
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, arrowCode);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, below ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tooltip);
}

void StaircaseDrawConnectorLine(string name, datetime t1, double p1, datetime t2, double p2, color clr, string tooltip)
{
   if(t1 <= 0 || t2 <= 0 || p1 <= 0.0 || p2 <= 0.0)
      return;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectMove(0, name, 0, t1, p1);
   ObjectMove(0, name, 1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tooltip);
}

void StaircaseDrawShelfLine(string name, datetime t1, datetime t2, double px, color clr, string tooltip)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TREND, 0, t1, px, t2, px);
   ObjectMove(0, name, 0, t1, px);
   ObjectMove(0, name, 1, t2, px);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, true);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tooltip);
}

// LIVE 1026: Shared outer channel point builder hugging every confirmed $100+ swing pullback
// (used identically by StaircaseDrawVisuals, RefreshStaircaseChannelBreakLevels, and ArchiveCurrentStaircaseChannel)
int BuildStaircaseOuterPoints(bool isLowLadder, datetime &outT[], double &outP[], bool includeTail, int maxPts)
{
   ArrayResize(outT, 0);
   ArrayResize(outP, 0);
   int stepCnt = isLowLadder ? g_stairLowCount : g_stairHighCount;
   datetime anchorT = isLowLadder ? g_stairLowTopTime  : g_stairHighBotTime;
   double   anchorP = isLowLadder ? g_stairLowTopPrice : g_stairHighBotPrice;
   if(stepCnt < 2 || anchorT <= 0 || anchorP <= 0.0 || maxPts < 2)
      return 0;

   datetime endT = isLowLadder ? g_stairLowTimes[stepCnt - 1] : g_stairHighTimes[stepCnt - 1];
   int sStart = iBarShift(Symbol(), Period(), anchorT, false);
   int sEnd   = iBarShift(Symbol(), Period(), endT, false);
   if(sStart < 0 || sEnd < 0)
      return 0;

   int cnt = 0;
   ArrayResize(outT, 1);
   ArrayResize(outP, 1);
   outT[0] = anchorT;
   outP[0] = anchorP;
   cnt = 1;

   // Tight pullback scan: keep every confirmed swing high (DN stair) / swing low (UP stair)
   // separated by >= 2*swingS bars with >= minStepGap pullback off the running extreme.
   if(InpStaircaseTightOuterSwings && sStart > sEnd)
   {
      int    swingS      = MathMax(3, InpStaircaseSwingStrength);
      int    minSepBars  = MathMax(5, swingS * 2);
      double minPull     = MathMax(20.0, InpStaircaseMinStepGapRaw);
      double runExt      = isLowLadder ? Low[sStart] : High[sStart];
      int    lastKeptBar = sStart;
      int    loLim       = MathMax(1 + swingS, sEnd);
      for(int b = sStart - 1; b >= loLim; b--)
      {
         if(isLowLadder)
         {
            if(Low[b] < runExt) runExt = Low[b];
         }
         else
         {
            if(High[b] > runExt) runExt = High[b];
         }
         if(lastKeptBar - b < minSepBars || b + swingS > sStart || b - swingS < 1)
            continue;
         if(Time[b] <= outT[cnt - 1])
            continue;

         bool isPiv = true;
         double pivPx = isLowLadder ? High[b] : Low[b];
         for(int k = 1; k <= swingS; k++)
         {
            if(isLowLadder)
            {
               if(!(pivPx > High[b + k] && pivPx >= High[b - k])) { isPiv = false; break; }
            }
            else
            {
               if(!(pivPx < Low[b + k] && pivPx <= Low[b - k])) { isPiv = false; break; }
            }
         }
         if(!isPiv)
            continue;

         double pullDepth = isLowLadder ? (pivPx - runExt) : (runExt - pivPx);
         if(pullDepth < minPull)
            continue;

         if(cnt >= maxPts - (includeTail ? 1 : 0))
         {
            // Keep anchor [0] and shift oldest interior pullback out so newest tight swings stay intact
            for(int sh = 2; sh < cnt; sh++)
            {
               outT[sh - 1] = outT[sh];
               outP[sh - 1] = outP[sh];
            }
            cnt--;
         }
         ArrayResize(outT, cnt + 1);
         ArrayResize(outP, cnt + 1);
         outT[cnt] = Time[b];
         outP[cnt] = pivPx;
         cnt++;
         lastKeptBar = b;
         runExt = isLowLadder ? Low[b] : High[b];
      }
   }

   // Fallback: classic 1-extreme-per-step if no interior pullback qualified (or tight mode OFF)
   if(cnt == 1)
   {
      for(int u = 1; u < stepCnt; u++)
      {
         int sOld = isLowLadder ? iBarShift(Symbol(), Period(), g_stairLowTimes[u - 1], false)
                                : iBarShift(Symbol(), Period(), g_stairHighTimes[u - 1], false);
         int sNew = isLowLadder ? iBarShift(Symbol(), Period(), g_stairLowTimes[u], false)
                                : iBarShift(Symbol(), Period(), g_stairHighTimes[u], false);
         if(sOld > sNew && sNew >= 0)
         {
            int eBar = isLowLadder ? iHighest(Symbol(), Period(), MODE_HIGH, sOld - sNew + 1, sNew)
                                   : iLowest(Symbol(), Period(), MODE_LOW, sOld - sNew + 1, sNew);
            double ePx = (eBar >= 0) ? (isLowLadder ? High[eBar] : Low[eBar]) : 0.0;
            if(eBar >= 0 && Time[eBar] > outT[cnt - 1] && ePx > 0.0)
            {
               if(cnt >= maxPts - (includeTail ? 1 : 0))
               {
                  for(int sh2 = 2; sh2 < cnt; sh2++)
                  {
                     outT[sh2 - 1] = outT[sh2];
                     outP[sh2 - 1] = outP[sh2];
                  }
                  cnt--;
               }
               ArrayResize(outT, cnt + 1);
               ArrayResize(outP, cnt + 1);
               outT[cnt] = Time[eBar];
               outP[cnt] = ePx;
               cnt++;
            }
         }
      }
   }

   // Optional live tail extreme after latest confirmed step (visual only; excluded from BRK>/BRK<)
   if(includeTail && sEnd > 1 && cnt < maxPts)
   {
      int tailBar = isLowLadder ? iHighest(Symbol(), Period(), MODE_HIGH, sEnd, 1)
                                : iLowest(Symbol(), Period(), MODE_LOW, sEnd, 1);
      double tailPx = (tailBar >= 1) ? (isLowLadder ? High[tailBar] : Low[tailBar]) : 0.0;
      if(tailBar >= 1 && Time[tailBar] > outT[cnt - 1] && tailPx > 0.0)
      {
         ArrayResize(outT, cnt + 1);
         ArrayResize(outP, cnt + 1);
         outT[cnt] = Time[tailBar];
         outP[cnt] = tailPx;
         cnt++;
      }
   }
   return cnt;
}

void StaircaseDrawVisuals()
{
   StaircaseDeleteVisuals();
   if(!InpStaircaseShowVisuals || IsOptimization())
      return;
   if((IsTesting() || IsOptimization()) && InpHideVisualsWhenPausedInTesting && g_dailyEquityTradingBlocked)
      return;

   double atr1 = iATR(Symbol(), Period(), 14, 1);
   double padIcon = MathMax(Point * 80.0, atr1 * 0.45);
   double padTxt  = MathMax(Point * 180.0, atr1 * 1.15);
   datetime nowT = Time[0];

   // LIVE 1022: Track dual-line slope confirmation for Bearish & Bullish staircase channels
   g_stairLowFullBearish  = false;
   g_stairHighFullBullish = false;
   bool bearDnSlopeOk = false, bearUpSlopeOk = false, hasBearCh = false;
   bool bullUpSlopeOk = false, bullLoSlopeOk = false, hasBullCh = false;

   // Draw LOW 1..N (TOP->BOTTOM down staircase): TOP anchor + dashed zigzag + thick down arrows + bold 9pt labels + shelves
   if(g_stairLowTopPrice > 0.0 && g_stairLowCount > 0)
   {
      StaircaseDrawLabel(STAIR_OBJ_PREFIX + "L_TOP", g_stairLowTopTime, g_stairLowTopPrice + padIcon, "TOP", clrAqua, false, 8);
      int startShow = 0;
      for(int i = startShow; i < g_stairLowCount; i++)
      {
         color lc = clrAqua;
         if(i == g_stairLowCount - 1) lc = clrDeepSkyBlue;
         else if(i == g_stairLowCount - 2) lc = clrGold;
         else if(i == g_stairLowCount - 3) lc = (g_stairLowSellBlocked ? clrRed : clrLime);

         datetime prevT = (i == 0) ? g_stairLowTopTime  : g_stairLowTimes[i - 1];
         double   prevP = (i == 0) ? g_stairLowTopPrice : g_stairLowPrices[i - 1];
         StaircaseDrawConnectorLine(StringFormat("%sLSEG_%d", STAIR_OBJ_PREFIX, i + 1),
                                    prevT, prevP, g_stairLowTimes[i], g_stairLowPrices[i], clrDeepSkyBlue,
                                    StringFormat("DOWN step L%d: %.2f -> %.2f", i + 1, prevP, g_stairLowPrices[i]));

         string tipL = StringFormat("Staircase LOW L%d @ %.2f (%s)", i + 1, g_stairLowPrices[i], TimeToString(g_stairLowTimes[i], TIME_MINUTES));
         StaircaseDrawArrowIcon(StringFormat("%sLI_%d", STAIR_OBJ_PREFIX, i + 1),
                                g_stairLowTimes[i], g_stairLowPrices[i] - padIcon, 234, lc, true, tipL);
         StaircaseDrawLabel(StringFormat("%sL_%d", STAIR_OBJ_PREFIX, i + 1),
                            g_stairLowTimes[i], g_stairLowPrices[i] - padTxt,
                            StringFormat("L%d", i + 1), lc, true, 9);
      }
      int n = g_stairLowCount;
      // LIVE 1021 / 1022 / 1026: Draw tight outer upper channel line hugging every $100+ swing pullback + check slope
      if(InpStaircaseShowUpperLine && n >= 2)
      {
         datetime upT[];
         double   upP[];
         int upCnt = BuildStaircaseOuterPoints(true, upT, upP, true, STAIR_HIST_PTS);
         int upSeg = 0;
         color lastTipClr = clrAqua;
         for(int u = 1; u < upCnt; u++)
         {
            upSeg++;
            color segClr = (upP[u] < upP[u - 1]) ? clrAqua : clrGold;
            lastTipClr = segClr;
            StaircaseDrawConnectorLine(StringFormat("%sLUSEG_%d", STAIR_OBJ_PREFIX, upSeg),
                                       upT[u - 1], upP[u - 1], upT[u], upP[u], segClr,
                                       StringFormat("DOWN upper line %d: %.2f -> %.2f [%s]",
                                                    upSeg, upP[u - 1], upP[u],
                                                    (upP[u] < upP[u - 1] ? "SLOPE DN" : "FLAT/UP")));
         }
         if(upSeg >= 1)
         {
            string tipObjL = STAIR_OBJ_PREFIX + "LU_TIP";
            if(ObjectFind(0, tipObjL) < 0) ObjectCreate(0, tipObjL, OBJ_ARROW, 0, upT[upCnt - 1], upP[upCnt - 1]);
            ObjectMove(0, tipObjL, 0, upT[upCnt - 1], upP[upCnt - 1]);
            ObjectSetInteger(0, tipObjL, OBJPROP_ARROWCODE, 159);
            ObjectSetInteger(0, tipObjL, OBJPROP_COLOR, lastTipClr);
            ObjectSetInteger(0, tipObjL, OBJPROP_WIDTH, 2);
            ObjectSetInteger(0, tipObjL, OBJPROP_BACK, false);
            ObjectSetInteger(0, tipObjL, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, tipObjL, OBJPROP_HIDDEN, true);

            hasBearCh     = true;
            bearDnSlopeOk = (g_stairLowPrices[n - 1] < g_stairLowPrices[n - 2] && g_stairLowPrices[n - 1] < g_stairLowTopPrice);
            bearUpSlopeOk = (upP[upCnt - 1] < upP[upCnt - 2] && upP[upCnt - 1] < g_stairLowTopPrice);
            g_stairLowFullBearish = (bearDnSlopeOk && bearUpSlopeOk);
         }
      }
      StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "LN",  g_stairLowTimes[n - 1], nowT, g_stairLowPrices[n - 1], clrDeepSkyBlue, StringFormat("LOW %d (Latest down step)", n));
      if(n >= 2)
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "LN1", g_stairLowTimes[n - 2], nowT, g_stairLowPrices[n - 2], clrGold, StringFormat("LOW %d (Arm SELL warning)", n - 1));
      if(n >= 3)
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "LN2", g_stairLowTimes[n - 3], nowT, g_stairLowPrices[n - 3], (g_stairLowSellBlocked ? clrRed : clrLime), StringFormat("LOW %d (Block SELL above)", n - 2));
   }

   // Draw HIGH 1..N (BOTTOM->TOP up staircase): BOT anchor + dashed zigzag + thick up arrows + bold 9pt labels + shelves
   if(g_stairHighBotPrice > 0.0 && g_stairHighCount > 0)
   {
      StaircaseDrawLabel(STAIR_OBJ_PREFIX + "H_BOT", g_stairHighBotTime, g_stairHighBotPrice - padIcon, "BOT", clrGold, true, 8);
      int startShowH = 0;
      for(int j = startShowH; j < g_stairHighCount; j++)
      {
         color hc = clrMagenta;
         if(j == g_stairHighCount - 1) hc = clrViolet;
         else if(j == g_stairHighCount - 2) hc = clrGold;
         else if(j == g_stairHighCount - 3) hc = (g_stairHighBuyBlocked ? clrRed : clrOrange);

         datetime prevHT = (j == 0) ? g_stairHighBotTime  : g_stairHighTimes[j - 1];
         double   prevHP = (j == 0) ? g_stairHighBotPrice : g_stairHighPrices[j - 1];
         StaircaseDrawConnectorLine(StringFormat("%sHSEG_%d", STAIR_OBJ_PREFIX, j + 1),
                                    prevHT, prevHP, g_stairHighTimes[j], g_stairHighPrices[j], clrMagenta,
                                    StringFormat("UP step H%d: %.2f -> %.2f", j + 1, prevHP, g_stairHighPrices[j]));

         string tipH = StringFormat("Staircase HIGH H%d @ %.2f (%s)", j + 1, g_stairHighPrices[j], TimeToString(g_stairHighTimes[j], TIME_MINUTES));
         StaircaseDrawArrowIcon(StringFormat("%sHI_%d", STAIR_OBJ_PREFIX, j + 1),
                                g_stairHighTimes[j], g_stairHighPrices[j] + padIcon, 233, hc, false, tipH);
         StaircaseDrawLabel(StringFormat("%sH_%d", STAIR_OBJ_PREFIX, j + 1),
                            g_stairHighTimes[j], g_stairHighPrices[j] + padTxt,
                            StringFormat("H%d", j + 1), hc, false, 9);
      }
      int m = g_stairHighCount;
      // LIVE 1022 / 1026: Draw tight lower channel line hugging every $100+ swing pullback + check upward slope
      if(InpStaircaseShowLowerLine && m >= 2)
      {
         datetime loT[];
         double   loP[];
         int loCnt = BuildStaircaseOuterPoints(false, loT, loP, true, STAIR_HIST_PTS);
         int loSeg = 0;
         color lastTipClrH = clrViolet;
         for(int v = 1; v < loCnt; v++)
         {
            loSeg++;
            color loClr = (loP[v] > loP[v - 1]) ? clrViolet : clrGold;
            lastTipClrH = loClr;
            StaircaseDrawConnectorLine(StringFormat("%sHLSEG_%d", STAIR_OBJ_PREFIX, loSeg),
                                       loT[v - 1], loP[v - 1], loT[v], loP[v], loClr,
                                       StringFormat("UP lower line %d: %.2f -> %.2f [%s]",
                                                    loSeg, loP[v - 1], loP[v],
                                                    (loP[v] > loP[v - 1] ? "SLOPE UP" : "FLAT/DN")));
         }
         if(loSeg >= 1)
         {
            string tipObjH = STAIR_OBJ_PREFIX + "HL_TIP";
            if(ObjectFind(0, tipObjH) < 0) ObjectCreate(0, tipObjH, OBJ_ARROW, 0, loT[loCnt - 1], loP[loCnt - 1]);
            ObjectMove(0, tipObjH, 0, loT[loCnt - 1], loP[loCnt - 1]);
            ObjectSetInteger(0, tipObjH, OBJPROP_ARROWCODE, 159);
            ObjectSetInteger(0, tipObjH, OBJPROP_COLOR, lastTipClrH);
            ObjectSetInteger(0, tipObjH, OBJPROP_WIDTH, 2);
            ObjectSetInteger(0, tipObjH, OBJPROP_BACK, false);
            ObjectSetInteger(0, tipObjH, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, tipObjH, OBJPROP_HIDDEN, true);

            hasBullCh     = true;
            bullUpSlopeOk = (g_stairHighPrices[m - 1] > g_stairHighPrices[m - 2] && g_stairHighPrices[m - 1] > g_stairHighBotPrice);
            bullLoSlopeOk = (loP[loCnt - 1] > loP[loCnt - 2] && loP[loCnt - 1] > g_stairHighBotPrice);
            g_stairHighFullBullish = (bullUpSlopeOk && bullLoSlopeOk);
         }
      }
      StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "HN",  g_stairHighTimes[m - 1], nowT, g_stairHighPrices[m - 1], clrViolet, StringFormat("HIGH %d (Latest up step)", m));
      if(m >= 2)
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "HN1", g_stairHighTimes[m - 2], nowT, g_stairHighPrices[m - 2], clrGold, StringFormat("HIGH %d (Arm BUY warning)", m - 1));
      if(m >= 3)
         StaircaseDrawShelfLine(STAIR_OBJ_PREFIX + "HN2", g_stairHighTimes[m - 3], nowT, g_stairHighPrices[m - 3], (g_stairHighBuyBlocked ? clrRed : clrOrange), StringFormat("HIGH %d (Block BUY below)", m - 2));
   }

   // LIVE 1023: Draw faded 12h archived broken staircases + yellow outer break trigger lines
   DrawArchivedStaircaseHistory();
   int pSecBrk = MathMax(60, Period() * 60);
   if(g_stairLowCount >= 2 && g_stairLowBreakLvl > 0.0 && g_stairLowBreakTime > 0)
   {
      datetime bEndL = Time[0] + pSecBrk * 12;
      string blnL = STAIR_OBJ_PREFIX + "L_BRK_LN";
      if(ObjectFind(0, blnL) < 0) ObjectCreate(0, blnL, OBJ_TREND, 0, g_stairLowBreakTime, g_stairLowBreakLvl, bEndL, g_stairLowBreakLvl);
      ObjectMove(0, blnL, 0, g_stairLowBreakTime, g_stairLowBreakLvl);
      ObjectMove(0, blnL, 1, bEndL, g_stairLowBreakLvl);
      ObjectSetInteger(0, blnL, OBJPROP_COLOR, clrGold);
      ObjectSetInteger(0, blnL, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, blnL, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, blnL, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, blnL, OBJPROP_BACK, true);
      ObjectSetInteger(0, blnL, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, blnL, OBJPROP_HIDDEN, true);
      ObjectSetString(0,  blnL, OBJPROP_TOOLTIP, StringFormat("BEAR STAIR BREAK LINE: Close[1] must close ABOVE %.2f to break stair & unlock Sideways", g_stairLowBreakLvl));
      StaircaseDrawLabel(STAIR_OBJ_PREFIX + "L_BRK_TXT", bEndL, g_stairLowBreakLvl + padIcon * 0.6,
                         StringFormat("BRK>%.0f", g_stairLowBreakLvl), clrGold, false, 7);
   }
   if(g_stairHighCount >= 2 && g_stairHighBreakLvl > 0.0 && g_stairHighBreakTime > 0)
   {
      datetime bEndH = Time[0] + pSecBrk * 12;
      string blnH = STAIR_OBJ_PREFIX + "H_BRK_LN";
      if(ObjectFind(0, blnH) < 0) ObjectCreate(0, blnH, OBJ_TREND, 0, g_stairHighBreakTime, g_stairHighBreakLvl, bEndH, g_stairHighBreakLvl);
      ObjectMove(0, blnH, 0, g_stairHighBreakTime, g_stairHighBreakLvl);
      ObjectMove(0, blnH, 1, bEndH, g_stairHighBreakLvl);
      ObjectSetInteger(0, blnH, OBJPROP_COLOR, clrGold);
      ObjectSetInteger(0, blnH, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, blnH, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, blnH, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, blnH, OBJPROP_BACK, true);
      ObjectSetInteger(0, blnH, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, blnH, OBJPROP_HIDDEN, true);
      ObjectSetString(0,  blnH, OBJPROP_TOOLTIP, StringFormat("BULL STAIR BREAK LINE: Close[1] must close BELOW %.2f to break stair & unlock Sideways", g_stairHighBreakLvl));
      StaircaseDrawLabel(STAIR_OBJ_PREFIX + "H_BRK_TXT", bEndH, g_stairHighBreakLvl - padIcon * 0.6,
                         StringFormat("BRK<%.0f", g_stairHighBreakLvl), clrGold, true, 7);
   }

   // LIVE 1022: Compact bottom-left slope verdict badge (above CP legend at y=54)
   if(hasBearCh || hasBullCh)
   {
      string chBadgeName = STAIR_OBJ_PREFIX + "CH_BADGE";
      string bPart = hasBearCh ? (g_stairLowFullBearish ? "BEAR: FULL BEARISH [UP+DN SLOPE DN]" : (bearDnSlopeOk ? "BEAR: MIXED [UPPER BREAK/UP]" : "BEAR: WEAK")) : "";
      string uPart = hasBullCh ? (g_stairHighFullBullish ? "BULL: FULL BULLISH [UP+DN SLOPE UP]" : (bullUpSlopeOk ? "BULL: MIXED [LOWER BREAK/DN]" : "BULL: WEAK")) : "";
      string chTxt = (bPart != "" && uPart != "") ? (bPart + "  |  " + uPart) : (bPart != "" ? bPart : uPart);
      color  chClr = (g_stairLowFullBearish && !g_stairHighFullBullish) ? clrTomato :
                     ((g_stairHighFullBullish && !g_stairLowFullBearish) ? clrLime : clrGold);
      if(ObjectFind(0, chBadgeName) < 0)
         ObjectCreate(0, chBadgeName, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, chBadgeName, OBJPROP_CORNER, CORNER_LEFT_LOWER);
      ObjectSetInteger(0, chBadgeName, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(0, chBadgeName, OBJPROP_YDISTANCE, 70);
      ObjectSetString(0,  chBadgeName, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, chBadgeName, OBJPROP_FONTSIZE, 8);
      ObjectSetString(0,  chBadgeName, OBJPROP_TEXT, "STAIR CH: " + chTxt);
      ObjectSetInteger(0, chBadgeName, OBJPROP_COLOR, chClr);
      ObjectSetInteger(0, chBadgeName, OBJPROP_BACK, false);
      ObjectSetInteger(0, chBadgeName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, chBadgeName, OBJPROP_HIDDEN, true);
      ObjectSetString(0,  chBadgeName, OBJPROP_TOOLTIP, "Dual-line staircase slope verdict (visual only; gold segment = counter-slope warning)");
   }

   ChartRedraw(0);
}

// LIVE 1023 / 1026: Refresh confirmed outer channel break levels using shared tight pullback builder
void RefreshStaircaseChannelBreakLevels()
{
   g_stairLowBreakLvl  = 0.0;
   g_stairLowBreakTime = 0;
   if(g_stairLowCount >= 2 && g_stairLowTopPrice > 0.0)
   {
      datetime upT[];
      double   upP[];
      int upCnt = BuildStaircaseOuterPoints(true, upT, upP, false, STAIR_HIST_PTS);
      if(upCnt >= 1)
      {
         g_stairLowBreakTime = upT[upCnt - 1];
         g_stairLowBreakLvl  = upP[upCnt - 1];
      }
   }

   g_stairHighBreakLvl  = 0.0;
   g_stairHighBreakTime = 0;
   if(g_stairHighCount >= 2 && g_stairHighBotPrice > 0.0)
   {
      datetime loT[];
      double   loP[];
      int loCnt = BuildStaircaseOuterPoints(false, loT, loP, false, STAIR_HIST_PTS);
      if(loCnt >= 1)
      {
         g_stairHighBreakTime = loT[loCnt - 1];
         g_stairHighBreakLvl  = loP[loCnt - 1];
      }
   }
}

// LIVE 1023: True while at least one 2-line staircase channel is unbroken (locks Sideways Box start)
bool IsStaircaseDualChannelActive()
{
   if(!InpEnableOvernightStaircaseGuard || IsStaircasePausedByActiveSpike() || Bars < 5)
      return false;
   if(g_stairLowCount >= 2 && g_stairLowBreakLvl > 0.0 && Close[1] <= g_stairLowBreakLvl)
      return true;
   if(g_stairHighCount >= 2 && g_stairHighBreakLvl > 0.0 && Close[1] >= g_stairHighBreakLvl)
      return true;
   return false;
}

// LIVE 1023: Archive completed/broken staircase into 12h chart ring buffer before reset
void ArchiveCurrentStaircaseChannel(bool isLowLadder, datetime brkTime, double brkPx)
{
   int cnt = isLowLadder ? g_stairLowCount : g_stairHighCount;
   if(cnt < 2)
      return;

   // Shift left if full
   int slot = g_shCount;
   if(slot >= STAIR_HIST_MAX)
   {
      for(int k = 1; k < STAIR_HIST_MAX; k++)
      {
         g_shIsLow[k - 1]    = g_shIsLow[k];
         g_shEndTime[k - 1]  = g_shEndTime[k];
         g_shMainCnt[k - 1]  = g_shMainCnt[k];
         g_shOuterCnt[k - 1] = g_shOuterCnt[k];
         g_shBrkLvl[k - 1]   = g_shBrkLvl[k];
         g_shBrkTime[k - 1]  = g_shBrkTime[k];
         for(int p = 0; p < STAIR_HIST_PTS; p++)
         {
            g_shMainP[k - 1][p]  = g_shMainP[k][p];
            g_shMainT[k - 1][p]  = g_shMainT[k][p];
            g_shOuterP[k - 1][p] = g_shOuterP[k][p];
            g_shOuterT[k - 1][p] = g_shOuterT[k][p];
         }
      }
      slot = STAIR_HIST_MAX - 1;
   }
   else
      g_shCount++;

   g_shIsLow[slot]   = isLowLadder;
   g_shEndTime[slot] = (brkTime > 0) ? brkTime : TimeCurrent();
   g_shBrkLvl[slot]  = isLowLadder ? g_stairLowBreakLvl : g_stairHighBreakLvl;
   g_shBrkTime[slot] = (brkTime > 0) ? brkTime : TimeCurrent();

   int mc = 0;
   if(isLowLadder)
   {
      g_shMainP[slot][mc] = g_stairLowTopPrice; g_shMainT[slot][mc] = g_stairLowTopTime; mc++;
      for(int i = 0; i < g_stairLowCount && mc < STAIR_HIST_PTS; i++)
      { g_shMainP[slot][mc] = g_stairLowPrices[i]; g_shMainT[slot][mc] = g_stairLowTimes[i]; mc++; }
      g_shMainCnt[slot] = mc;
   }
   else
   {
      g_shMainP[slot][mc] = g_stairHighBotPrice; g_shMainT[slot][mc] = g_stairHighBotTime; mc++;
      for(int j = 0; j < g_stairHighCount && mc < STAIR_HIST_PTS; j++)
      { g_shMainP[slot][mc] = g_stairHighPrices[j]; g_shMainT[slot][mc] = g_stairHighTimes[j]; mc++; }
      g_shMainCnt[slot] = mc;
   }

   datetime outT[];
   double   outP[];
   int oc = BuildStaircaseOuterPoints(isLowLadder, outT, outP, false, STAIR_HIST_PTS - 1);
   for(int pIdx = 0; pIdx < oc; pIdx++)
   {
      g_shOuterT[slot][pIdx] = outT[pIdx];
      g_shOuterP[slot][pIdx] = outP[pIdx];
   }
   if(oc >= 1 && brkPx > 0.0 && brkTime > g_shOuterT[slot][oc - 1] && oc < STAIR_HIST_PTS)
   { g_shOuterP[slot][oc] = brkPx; g_shOuterT[slot][oc] = brkTime; oc++; }
   g_shOuterCnt[slot] = oc;
}

void DrawArchivedStaircaseHistory()
{
   int keepSec = MathMax(1, InpStaircaseHistoryHours) * 3600;
   datetime cutoff = TimeCurrent() - keepSec;
   for(int s = 0; s < g_shCount; s++)
   {
      if(g_shEndTime[s] < cutoff)
         continue;
      color mainClr  = g_shIsLow[s] ? C'35,120,170' : C'135,60,135';
      color outerClr = g_shIsLow[s] ? C'40,150,155' : C'125,85,175';
      for(int i = 1; i < g_shMainCnt[s]; i++)
      {
         string nm = StringFormat("%sHIST_M_%d_%d", STAIR_OBJ_PREFIX, s, i);
         if(ObjectFind(0, nm) < 0)
            ObjectCreate(0, nm, OBJ_TREND, 0, g_shMainT[s][i - 1], g_shMainP[s][i - 1], g_shMainT[s][i], g_shMainP[s][i]);
         ObjectMove(0, nm, 0, g_shMainT[s][i - 1], g_shMainP[s][i - 1]);
         ObjectMove(0, nm, 1, g_shMainT[s][i], g_shMainP[s][i]);
         ObjectSetInteger(0, nm, OBJPROP_COLOR, mainClr);
         ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, nm, OBJPROP_BACK, true);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      }
      for(int j = 1; j < g_shOuterCnt[s]; j++)
      {
         bool isBrkSeg = (j == g_shOuterCnt[s] - 1 &&
                          ((g_shIsLow[s] && g_shOuterP[s][j] > g_shOuterP[s][j - 1]) ||
                           (!g_shIsLow[s] && g_shOuterP[s][j] < g_shOuterP[s][j - 1])));
         string nm = StringFormat("%sHIST_O_%d_%d", STAIR_OBJ_PREFIX, s, j);
         if(ObjectFind(0, nm) < 0)
            ObjectCreate(0, nm, OBJ_TREND, 0, g_shOuterT[s][j - 1], g_shOuterP[s][j - 1], g_shOuterT[s][j], g_shOuterP[s][j]);
         ObjectMove(0, nm, 0, g_shOuterT[s][j - 1], g_shOuterP[s][j - 1]);
         ObjectMove(0, nm, 1, g_shOuterT[s][j], g_shOuterP[s][j]);
         ObjectSetInteger(0, nm, OBJPROP_COLOR, (isBrkSeg ? clrGold : outerClr));
         ObjectSetInteger(0, nm, OBJPROP_STYLE, (isBrkSeg ? STYLE_DASH : STYLE_DOT));
         ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, nm, OBJPROP_BACK, true);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      }
   }
}

// LIVE 1024 (Option A): When Close[barIdx] closes past ANY stair's yellow outer break line (BRK>/BRK<),
// archive completed channel(s) into 12h history, end broken-side STAIR_ order(s), and reset ALL stair signals cleanly.
bool ApplyStaircaseYellowLineReset(int barIdx, bool logEvent, bool &ioVisualDirty)
{
   if(!InpStaircaseResetAllOnYellowBreak)
      return false;

   double closePx    = Close[barIdx];
   bool   lowYelBrk  = (g_stairLowCount  >= 2 && g_stairLowBreakLvl  > 0.0 && closePx > g_stairLowBreakLvl);
   bool   highYelBrk = (g_stairHighCount >= 2 && g_stairHighBreakLvl > 0.0 && closePx < g_stairHighBreakLvl);
   if(!lowYelBrk && !highYelBrk)
      return false;

   int      oldL    = g_stairLowCount;
   double   oldLBrk = g_stairLowBreakLvl;
   int      oldH    = g_stairHighCount;
   double   oldHBrk = g_stairHighBreakLvl;
   datetime brkT    = Time[barIdx];

   if(oldL >= 2)
      ArchiveCurrentStaircaseChannel(true, brkT, closePx);
   if(oldH >= 2)
      ArchiveCurrentStaircaseChannel(false, brkT, closePx);

   if(logEvent)
   {
      if(lowYelBrk)
         StaircasePartialCloseOnEnd(false, StringFormat("LOW%d_YEL_BRK", oldL));
      if(highYelBrk)
         StaircasePartialCloseOnEnd(true, StringFormat("HIGH%d_YEL_BRK", oldH));
      g_stairLastBreakTime = brkT;
   }
   else if(brkT > g_stairLastBreakTime)
      g_stairLastBreakTime = brkT;

   StaircaseResetLowLadder(High[barIdx], brkT);
   StaircaseResetHighLadder(Low[barIdx], brkT);
   g_stairLowLastPivotTime       = brkT;
   g_stairHighLastPivotTime      = brkT;
   g_stairLowSeededFromHighCount = 0;
   g_stairHighSeededFromLowCount = 0;
   g_stairLowRevBreakBarTime     = 0;
   g_stairHighRevBreakBarTime    = 0;
   g_stairLowLastOppCloseSeq     = 0;
   g_stairHighLastOppCloseSeq    = 0;
   g_stairLowBreakLvl            = 0.0;
   g_stairLowBreakTime           = 0;
   g_stairHighBreakLvl           = 0.0;
   g_stairHighBreakTime          = 0;
   g_stairLowFullBearish         = false;
   g_stairHighFullBullish        = false;
   g_stairLowReason              = "Reset on yellow break - watching fresh";
   g_stairHighReason             = "Reset on yellow break - watching fresh";
   ioVisualDirty                 = true;

   if(logEvent)
      LogEAEvent("INFO", "STAIRCASE_YELLOW_BREAK_RESET_ALL",
                 StringFormat("Yellow break (%s%s) @ Close[1]=%.2f | Archived & reset ALL stair signals (old L=%d Brk>%.2f, H=%d Brk<%.2f) -> starting fresh",
                              (lowYelBrk  ? StringFormat("L%d>%.0f", oldL, oldLBrk) : ""),
                              (highYelBrk ? StringFormat("%sH%d<%.0f", (lowYelBrk ? "+" : ""), oldH, oldHBrk) : ""),
                              closePx, oldL, oldLBrk, oldH, oldHBrk));
   return true;
}

// LIVE 8034: Replay recent closed bars on startup so existing staircases & icons appear immediately (no retroactive orders)
// LIVE 9047 (Option A): Re-seed fresh opposite ladder from peak/trough when UP/DN ladder breaks N-1 (offset=2) or N-2 (offset=3).
// LIVE 1023: Hold active stair until Close[1] closes past yellow outer break line; archive old stair to 12h history on break.
bool ApplyStaircaseLocalReversalReset(double closePx, bool logEvent, bool &ioVisualDirty)
{
   if(!InpStaircaseLocalReversalReset)
      return false;
   int off = MathMax(2, InpStaircaseLocalResetOffset);
   int minReq = MathMax(off, InpStaircaseMinLevels);
   bool didReset = false;

   if(g_stairHighCount >= minReq && closePx < g_stairHighPrices[g_stairHighCount - off])
   {
      bool outerBrokenH = (!InpStaircaseHoldUntilOuterBreak || g_stairHighBreakLvl <= 0.0 || closePx < g_stairHighBreakLvl);
      if(outerBrokenH)
      {
         int      m      = g_stairHighCount;
         double   peakPx = g_stairHighPrices[m - 1];
         datetime peakT  = g_stairHighTimes[m - 1];
         if(g_stairLowTopTime < peakT)
         {
            if(logEvent)
            {
               ArchiveCurrentStaircaseChannel(false, Time[1], closePx);
               StaircasePartialCloseOnEnd(true, StringFormat("HIGH%d_OUTER_BRK", m));
               g_stairLastBreakTime = Time[1];
            }
            StaircaseResetLowLadder(peakPx, peakT);
            g_stairLowSeededFromHighCount = m;
            g_stairLowLastPivotTime = peakT;
            g_stairLowReason        = StringFormat("Fresh from H%d peak (brk<%.0f)", m, g_stairHighBreakLvl);
            ioVisualDirty           = true;
            didReset                = true;
            if(logEvent)
               LogEAEvent("INFO", "STAIRCASE_LOCAL_RESET_LOW",
                          StringFormat("H%d broke yellow lower line %.2f (Close[1]=%.2f) -> archived & fresh LOW ladder seeded @ TOP=%.2f (%s)",
                                       m, g_stairHighBreakLvl, closePx, peakPx,
                                       TimeToString(peakT, TIME_DATE|TIME_MINUTES)));
         }
      }
   }

   if(g_stairLowCount >= minReq && closePx > g_stairLowPrices[g_stairLowCount - off])
   {
      bool outerBrokenL = (!InpStaircaseHoldUntilOuterBreak || g_stairLowBreakLvl <= 0.0 || closePx > g_stairLowBreakLvl);
      if(outerBrokenL)
      {
         int      n     = g_stairLowCount;
         double   botPx = g_stairLowPrices[n - 1];
         datetime botT  = g_stairLowTimes[n - 1];
         if(g_stairHighBotTime < botT)
         {
            if(logEvent)
            {
               ArchiveCurrentStaircaseChannel(true, Time[1], closePx);
               StaircasePartialCloseOnEnd(false, StringFormat("LOW%d_OUTER_BRK", n));
               g_stairLastBreakTime = Time[1];
            }
            StaircaseResetHighLadder(botPx, botT);
            g_stairHighSeededFromLowCount = n;
            g_stairHighLastPivotTime = botT;
            g_stairHighReason        = StringFormat("Fresh from L%d bottom (brk>%.0f)", n, g_stairLowBreakLvl);
            ioVisualDirty            = true;
            didReset                 = true;
            if(logEvent)
               LogEAEvent("INFO", "STAIRCASE_LOCAL_RESET_HIGH",
                          StringFormat("L%d broke yellow upper line %.2f (Close[1]=%.2f) -> archived & fresh HIGH ladder seeded @ BOT=%.2f (%s)",
                                       n, g_stairLowBreakLvl, closePx, botPx,
                                       TimeToString(botT, TIME_DATE|TIME_MINUTES)));
         }
      }
   }
   return didReset;
}

void StaircaseBackfillFromHistory(int lookbackBars)
{
   int swingS = MathMax(1, InpStaircaseSwingStrength);
   int maxSafe = Bars - (swingS * 2) - 3;
   if(maxSafe < 2)
      return;
   int scanBars = MathMin(MathMax(20, lookbackBars), maxSafe);
   double minGap = MathMax(20.0, InpStaircaseMinStepGapRaw);
   int    minN   = MathMax(3, InpStaircaseMinLevels);

   g_shCount = 0;
   StaircaseResetLowLadder(High[scanBars], Time[scanBars]);
   StaircaseResetHighLadder(Low[scanBars], Time[scanBars]);
   g_stairLowReason  = "Building down steps";
   g_stairHighReason = "Building up steps";

   for(int barIdx = scanBars - 1; barIdx >= 1; barIdx--)
   {
      int pivIdx = barIdx + swingS;

      // LOW ladder replay
      if(g_stairLowTopPrice <= 0.0 || Close[barIdx] > g_stairLowTopPrice)
      {
         StaircaseResetLowLadder(High[barIdx], Time[barIdx]);
         g_stairLowReason = "Unblocked - broke past top";
      }
      else
      {
         if(g_stairLowCount == 0 && High[barIdx] > g_stairLowTopPrice)
         {
            g_stairLowTopPrice = High[barIdx];
            g_stairLowTopTime  = Time[barIdx];
         }
         if(Time[pivIdx] > g_stairLowLastPivotTime)
         {
            double pLow = Low[pivIdx];
            bool isSwingLow = true;
            for(int k = 1; k <= swingS; k++)
            {
               if(!(pLow < Low[pivIdx + k] && pLow <= Low[pivIdx - k]))
               {
                  isSwingLow = false;
                  break;
               }
            }
            if(isSwingLow)
            {
               double refTop = (g_stairLowCount == 0) ? g_stairLowTopPrice : g_stairLowPrices[g_stairLowCount - 1];
               if(pLow <= refTop - minGap)
                  StaircaseAppendLow(pLow, Time[pivIdx], false);
            }
         }
         if(g_stairLowCount >= 1 && Close[barIdx] < g_stairLowPrices[g_stairLowCount - 1])
         {
            g_stairLowArmed       = false;
            g_stairLowSellBlocked = false;
            g_stairLowReason      = "Unblocked - drop continued";
         }
         if(g_stairLowCount >= minN && !g_stairLowSellBlocked)
         {
            double lvlN1 = g_stairLowPrices[g_stairLowCount - 2];
            double lvlN2 = g_stairLowPrices[g_stairLowCount - 3];
            if(InpStaircaseEnableN2BlockAndSLLock && Close[barIdx] > lvlN2)
            {
               g_stairLowArmed       = true;
               g_stairLowSellBlocked = true;
               g_stairLowReason      = "Bounced past 2nd step";
            }
            else if(!g_stairLowArmed && Close[barIdx] > lvlN1)
            {
               g_stairLowArmed  = true;
               g_stairLowReason = "Bounced past 1st step";
            }
         }
      }

      // HIGH ladder replay
      if(g_stairHighBotPrice <= 0.0 || Close[barIdx] < g_stairHighBotPrice)
      {
         StaircaseResetHighLadder(Low[barIdx], Time[barIdx]);
         g_stairHighReason = "Unblocked - broke past bottom";
      }
      else
      {
         if(g_stairHighCount == 0 && Low[barIdx] < g_stairHighBotPrice)
         {
            g_stairHighBotPrice = Low[barIdx];
            g_stairHighBotTime  = Time[barIdx];
         }
         if(Time[pivIdx] > g_stairHighLastPivotTime)
         {
            double pHigh = High[pivIdx];
            bool isSwingHigh = true;
            for(int k2 = 1; k2 <= swingS; k2++)
            {
               if(!(pHigh > High[pivIdx + k2] && pHigh >= High[pivIdx - k2]))
               {
                  isSwingHigh = false;
                  break;
               }
            }
            if(isSwingHigh)
            {
               double refBot = (g_stairHighCount == 0) ? g_stairHighBotPrice : g_stairHighPrices[g_stairHighCount - 1];
               if(pHigh >= refBot + minGap)
                  StaircaseAppendHigh(pHigh, Time[pivIdx], false);
            }
         }
         if(g_stairHighCount >= 1 && Close[barIdx] > g_stairHighPrices[g_stairHighCount - 1])
         {
            g_stairHighArmed      = false;
            g_stairHighBuyBlocked = false;
            g_stairHighReason     = "Unblocked - rally continued";
         }
         if(g_stairHighCount >= minN && !g_stairHighBuyBlocked)
         {
            double hLvlN1 = g_stairHighPrices[g_stairHighCount - 2];
            double hLvlN2 = g_stairHighPrices[g_stairHighCount - 3];
            if(InpStaircaseEnableN2BlockAndSLLock && Close[barIdx] < hLvlN2)
            {
               g_stairHighArmed      = true;
               g_stairHighBuyBlocked = true;
               g_stairHighReason     = "Dropped past 2nd step";
            }
            else if(!g_stairHighArmed && Close[barIdx] < hLvlN1)
            {
               g_stairHighArmed  = true;
               g_stairHighReason = "Dropped past 1st step";
            }
         }
      }

      bool dummyVis = false;
      RefreshStaircaseChannelBreakLevels();
      if(!ApplyStaircaseYellowLineReset(barIdx, false, dummyVis))
         ApplyStaircaseLocalReversalReset(Close[barIdx], false, dummyVis);
   }

   // Mark historical steps as already seen so NO retroactive orders fire on startup
   g_stairLowPendSeq           = 0;
   g_stairLowLastOrdSeq        = g_stairLowSeq;
   g_stairLowLastOrdPivotTime  = g_stairLowLastPivotTime;
   g_stairLowOrderStatus       = (g_stairLowCount > 0) ? StringFormat("WARM L%d", g_stairLowCount) : "IDLE";

   g_stairHighPendSeq          = 0;
   g_stairHighLastOrdSeq       = g_stairHighSeq;
   g_stairHighLastOrdPivotTime = g_stairHighLastPivotTime;
   g_stairHighOrderStatus      = (g_stairHighCount > 0) ? StringFormat("WARM H%d", g_stairHighCount) : "IDLE";
}

void UpdateOvernightStaircaseGuard()
{
   if(!InpEnableOvernightStaircaseGuard)
   {
      if(g_stairWasInWindow || g_stairLowSellBlocked || g_stairHighBuyBlocked)
         ResetOvernightStaircaseState(true);
      g_stairWasSpikePaused = false;
      return;
   }

   // LIVE 8038: Disable ALL staircase updates, orders, and W1/W2/W3 monitoring while Spike signal is active
   if(IsStaircasePausedByActiveSpike())
   {
      if(!g_stairWasSpikePaused)
      {
         g_stairWasSpikePaused = true;
         LogEAEvent("INFO", "STAIRCASE_SPIKE_PAUSE", "Spike signal active -> staircase logic paused until spike ends");
      }
      return;
   }
   if(g_stairWasSpikePaused)
   {
      g_stairWasSpikePaused = false;
      LogEAEvent("INFO", "STAIRCASE_SPIKE_RESUME", "Spike signal cleared -> staircase logic resumed");
   }

   bool inWindow = IsOvernightStaircaseWindowGST();
   if(!inWindow)
   {
      if(g_stairWasInWindow)
      {
         LogEAEvent("INFO", "STAIRCASE_WINDOW_END",
                    StringFormat("Overnight staircase cleared at %02d:00 GST (SELL_BLK=%s BUY_BLK=%s)",
                                 InpStaircaseEndHourGST,
                                 (g_stairLowSellBlocked ? "YES" : "NO"),
                                 (g_stairHighBuyBlocked ? "YES" : "NO")));
         ResetOvernightStaircaseState(true);
      }
      return;
   }

   int swingS = MathMax(1, InpStaircaseSwingStrength);
   int minBars = MathMax(25, swingS * 2 + 5);
   if(Bars < minBars)
      return;

   if(!g_stairWasInWindow)
   {
      StaircaseBackfillFromHistory(InpStaircaseBackfillBars);
      RefreshStaircaseChannelBreakLevels();
      g_stairWasInWindow = true;
      g_stairLastBarTime = Time[0];
      StaircaseDrawVisuals();
      LogEAEvent("INFO", "STAIRCASE_WINDOW_START",
                 StringFormat("Staircase started (%02d:00-%02d:00 GST | Backfill=%db | StepGap=$%.0f | MinN=%d | MaxLot=%.2f@N>=%d | GapMult=%.1fx@N>=%d | BlockSL=%s) | L=%d (Top=%.2f) H=%d (Bot=%.2f)",
                              InpStaircaseStartHourGST, InpStaircaseEndHourGST, InpStaircaseBackfillBars,
                              InpStaircaseMinStepGapRaw, InpStaircaseMinLevels,
                              InpStaircaseMaxLotFromN2, InpStaircaseLotCapMinLevels,
                              InpStaircaseGapMultFromN2, InpStaircaseLotCapMinLevels,
                              (InpStaircaseEnableN2BlockAndSLLock ? "ON" : "OFF"),
                              g_stairLowCount, g_stairLowTopPrice, g_stairHighCount, g_stairHighBotPrice));
   }

   if(Time[0] == g_stairLastBarTime)
   {
      ProtectOrdersNearL1H1();
      return;
   }
   g_stairLastBarTime = Time[0];

   double minGap = MathMax(20.0, InpStaircaseMinStepGapRaw);
   int    minN   = MathMax(3, InpStaircaseMinLevels);
   int    pivIdx = 1 + swingS;
   bool   visualDirty = false;

   // ---------- 1. LOW 1..N LADDER (Blocks SELL on reclaim of N-1 & N-2) ----------
   if(g_stairLowTopPrice <= 0.0 || Close[1] > g_stairLowTopPrice)
   {
      if(g_stairLowSellBlocked)
         LogEAEvent("INFO", "STAIRCASE_SELL_UNLOCKED",
                    StringFormat("Full flip above TOP HIGH %.2f (Close[1]=%.2f) -> LOW ladder reset",
                                 g_stairLowTopPrice, Close[1]));
      if(g_stairLowCount >= 1)
      {
         ArchiveCurrentStaircaseChannel(true, Time[1], Close[1]);
         StaircasePartialCloseOnEnd(false, StringFormat("LOW%d_FULL_RESET", g_stairLowCount));
         g_stairLastBreakTime = Time[1];
      }
      StaircaseResetLowLadder(High[1], Time[1]);
      g_stairLowReason = "Unblocked - broke past top";
      visualDirty = true;
   }
   else
   {
      if(g_stairLowCount == 0 && High[1] > g_stairLowTopPrice)
      {
         g_stairLowTopPrice = High[1];
         g_stairLowTopTime  = Time[1];
      }

      // Detect newly confirmed swing low at pivIdx
      if(Time[pivIdx] > g_stairLowLastPivotTime && pivIdx + swingS < Bars)
      {
         double pLow = Low[pivIdx];
         bool isSwingLow = true;
         for(int k = 1; k <= swingS; k++)
         {
            if(!(pLow < Low[pivIdx + k] && pLow <= Low[pivIdx - k]))
            {
               isSwingLow = false;
               break;
            }
         }
         if(isSwingLow)
         {
            double refTop = (g_stairLowCount == 0) ? g_stairLowTopPrice : g_stairLowPrices[g_stairLowCount - 1];
            if(pLow <= refTop - minGap)
            {
               StaircaseAppendLow(pLow, Time[pivIdx]);
               visualDirty = true;
            }
         }
      }

      // Auto-unlock immediately if Close[1] breaks back below LOW N (fakeout / trend resumes)
      if(g_stairLowCount >= 1 && Close[1] < g_stairLowPrices[g_stairLowCount - 1])
      {
         if(g_stairLowSellBlocked || g_stairLowArmed)
         {
            LogEAEvent("INFO", "STAIRCASE_SELL_UNLOCKED",
                       StringFormat("Dead-cat break below LOW %d (%.2f | Close[1]=%.2f) -> SELL unlocked",
                                    g_stairLowCount, g_stairLowPrices[g_stairLowCount - 1], Close[1]));
            g_stairLowArmed       = false;
            g_stairLowSellBlocked = false;
            g_stairLowReason      = "Unblocked - drop continued";
            visualDirty = true;
         }
      }

      if(!InpStaircaseEnableN2BlockAndSLLock && g_stairLowSellBlocked)
         g_stairLowSellBlocked = false;

      // Arm on LOW(N-1) and Block SELL / Lock winner SL on LOW(N-2) (if enabled)
      if(g_stairLowCount >= minN && !g_stairLowSellBlocked)
      {
         double lvlN1 = g_stairLowPrices[g_stairLowCount - 2];
         double lvlN2 = g_stairLowPrices[g_stairLowCount - 3];
         if(InpStaircaseEnableN2BlockAndSLLock && Close[1] > lvlN2)
         {
            g_stairLowArmed       = true;
            g_stairLowSellBlocked = true;
            g_stairLowReason      = "Bounced past 2nd step";
            visualDirty           = true;
            string tag = StringFormat("LOW%d->LOW%d", g_stairLowCount, g_stairLowCount - 2);
            if(!InpStaircaseHoldUntilOuterBreak || g_stairLowBreakLvl <= 0.0 || Close[1] > g_stairLowBreakLvl)
               StaircasePartialCloseOnEnd(false, tag + "_END_BLK");
            int mods = StaircaseTightenOppositeWinners(OP_SELL, InpStaircaseLockProfitSLGapRaw, tag);
            LogEAEvent("WARN", "STAIRCASE_SELL_BLOCKED",
                       StringFormat("%s reclaimed | L%d=%.2f L%d=%.2f L%d=%.2f Close[1]=%.2f | SELL blocked & %d winner SL locked",
                                    tag, g_stairLowCount, g_stairLowPrices[g_stairLowCount - 1],
                                    g_stairLowCount - 1, lvlN1, g_stairLowCount - 2, lvlN2, Close[1], mods));
         }
         else if(!g_stairLowArmed && Close[1] > lvlN1)
         {
            g_stairLowArmed  = true;
            g_stairLowReason = "Bounced past 1st step";
            LogEAEvent("INFO", "STAIRCASE_SELL_ARMED",
                       StringFormat("LOW %d (%.2f) reclaimed | Close[1]=%.2f | Watching LOW %d (%.2f)",
                                    g_stairLowCount - 1, lvlN1, Close[1], g_stairLowCount - 2, lvlN2));
         }
      }
   }

   // ---------- 2. HIGH 1..N LADDER (Mirror: Blocks BUY on drop below N-1 & N-2) ----------
   if(g_stairHighBotPrice <= 0.0 || Close[1] < g_stairHighBotPrice)
   {
      if(g_stairHighBuyBlocked)
         LogEAEvent("INFO", "STAIRCASE_BUY_UNLOCKED",
                    StringFormat("Full flip below BOTTOM LOW %.2f (Close[1]=%.2f) -> HIGH ladder reset",
                                 g_stairHighBotPrice, Close[1]));
      if(g_stairHighCount >= 1)
      {
         ArchiveCurrentStaircaseChannel(false, Time[1], Close[1]);
         StaircasePartialCloseOnEnd(true, StringFormat("HIGH%d_FULL_RESET", g_stairHighCount));
         g_stairLastBreakTime = Time[1];
      }
      StaircaseResetHighLadder(Low[1], Time[1]);
      g_stairHighReason = "Unblocked - broke past bottom";
      visualDirty = true;
   }
   else
   {
      if(g_stairHighCount == 0 && Low[1] < g_stairHighBotPrice)
      {
         g_stairHighBotPrice = Low[1];
         g_stairHighBotTime  = Time[1];
      }

      if(Time[pivIdx] > g_stairHighLastPivotTime && pivIdx + swingS < Bars)
      {
         double pHigh = High[pivIdx];
         bool isSwingHigh = true;
         for(int k = 1; k <= swingS; k++)
         {
            if(!(pHigh > High[pivIdx + k] && pHigh >= High[pivIdx - k]))
            {
               isSwingHigh = false;
               break;
            }
         }
         if(isSwingHigh)
         {
            double refBot = (g_stairHighCount == 0) ? g_stairHighBotPrice : g_stairHighPrices[g_stairHighCount - 1];
            if(pHigh >= refBot + minGap)
            {
               StaircaseAppendHigh(pHigh, Time[pivIdx]);
               visualDirty = true;
            }
         }
      }

      if(g_stairHighCount >= 1 && Close[1] > g_stairHighPrices[g_stairHighCount - 1])
      {
         if(g_stairHighBuyBlocked || g_stairHighArmed)
         {
            LogEAEvent("INFO", "STAIRCASE_BUY_UNLOCKED",
                       StringFormat("Breakout above HIGH %d (%.2f | Close[1]=%.2f) -> BUY unlocked",
                                    g_stairHighCount, g_stairHighPrices[g_stairHighCount - 1], Close[1]));
            g_stairHighArmed      = false;
            g_stairHighBuyBlocked = false;
            g_stairHighReason     = "Unblocked - rally continued";
            visualDirty = true;
         }
      }

      if(!InpStaircaseEnableN2BlockAndSLLock && g_stairHighBuyBlocked)
         g_stairHighBuyBlocked = false;

      if(g_stairHighCount >= minN && !g_stairHighBuyBlocked)
      {
         double hLvlN1 = g_stairHighPrices[g_stairHighCount - 2];
         double hLvlN2 = g_stairHighPrices[g_stairHighCount - 3];
         if(InpStaircaseEnableN2BlockAndSLLock && Close[1] < hLvlN2)
         {
            g_stairHighArmed      = true;
            g_stairHighBuyBlocked = true;
            g_stairHighReason     = "Dropped past 2nd step";
            visualDirty           = true;
            string hTag = StringFormat("HIGH%d->HIGH%d", g_stairHighCount, g_stairHighCount - 2);
            if(!InpStaircaseHoldUntilOuterBreak || g_stairHighBreakLvl <= 0.0 || Close[1] < g_stairHighBreakLvl)
               StaircasePartialCloseOnEnd(true, hTag + "_END_BLK");
            int hMods = StaircaseTightenOppositeWinners(OP_BUY, InpStaircaseLockProfitSLGapRaw, hTag);
            LogEAEvent("WARN", "STAIRCASE_BUY_BLOCKED",
                       StringFormat("%s dropped | H%d=%.2f H%d=%.2f H%d=%.2f Close[1]=%.2f | BUY blocked & %d winner SL locked",
                                    hTag, g_stairHighCount, g_stairHighPrices[g_stairHighCount - 1],
                                    g_stairHighCount - 1, hLvlN1, g_stairHighCount - 2, hLvlN2, Close[1], hMods));
         }
         else if(!g_stairHighArmed && Close[1] < hLvlN1)
         {
            g_stairHighArmed  = true;
            g_stairHighReason = "Dropped past 1st step";
            LogEAEvent("INFO", "STAIRCASE_BUY_ARMED",
                       StringFormat("HIGH %d (%.2f) dropped | Close[1]=%.2f | Watching HIGH %d (%.2f)",
                                    g_stairHighCount - 1, hLvlN1, Close[1], g_stairHighCount - 2, hLvlN2));
         }
      }
   }

   RefreshStaircaseChannelBreakLevels();
   bool didYellowReset = ApplyStaircaseYellowLineReset(1, true, visualDirty);
   bool didLocalReset  = (!didYellowReset && ApplyStaircaseLocalReversalReset(Close[1], true, visualDirty));
   if(didYellowReset || didLocalReset)
      RefreshStaircaseChannelBreakLevels();
   if(visualDirty)
   {
      if(didYellowReset || didLocalReset)
         StaircaseDeleteVisuals();
      StaircaseDrawVisuals();
   }

   CloseOppositeOrdersOnSecondStaircase();
   CloseLastStaircaseOrderSmallProfit();
   TryExecuteStaircaseStepOrders();
   MonitorStaircaseRevCloseSmallLoss();
   ProtectOrdersNearL1H1();
}

// LIVE 9073: Close last/ended STAIR_* order (when ladder is armed/blocked) OR any partial-closed 0.01*mult remainder
// once its floating net profit reaches >= $0.50 * balancelomultipler.
void CloseLastStaircaseOrderSmallProfit()
{
   if(!InpStairLastOrderSmallProfEnable || InpStairLastOrderMinProfitUSD <= 0.0 ||
      !EAStartupComplete || !EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return;

   double mult      = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double minProfit = InpStairLastOrderMinProfitUSD * mult;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int ot = OrderType();
      if(ot != OP_BUY && ot != OP_SELL)
         continue;
      int    tkt = OrderTicket();
      string cmt = OrderComment();
      if(!IsStaircaseOrderRecord(tkt, cmt))
         continue;

      bool isRemainder = (StringFind(cmt, "STAIR_", 0) != 0); // partial-closed "from #<parent>" 0.01*mult child
      bool sideEnded   = (ot == OP_BUY) ? (g_stairHighArmed || g_stairHighBuyBlocked)
                                        : (g_stairLowArmed  || g_stairLowSellBlocked);
      if(!isRemainder && !sideEnded)
         continue;

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL < minProfit)
         continue;

      double lots = OrderLots();
      string tag  = isRemainder ? "REMAINDER" : (ot == OP_BUY ? (g_stairHighBuyBlocked ? "HIGH_BLK" : "HIGH_ARMED")
                                                              : (g_stairLowSellBlocked ? "LOW_BLK"  : "LOW_ARMED"));
      string why  = StringFormat("Last/ended STAIR_ %s [%s]: net profit +$%.2f >= +$%.2f (%.2fL, %.0fX)",
                                 (ot == OP_BUY ? "BUY" : "SELL"), tag, netPL, minProfit, lots, mult);
      if(SafeOrderCloseMarket(tkt, lots, Slippage, clrLime, "StairLastSmallProfit", why))
      {
         LogEAEvent("INFO", "STAIR_LAST_SMALL_PROFIT",
                    StringFormat("#%d %s %.2fL closed +$%.2f >= +$%.2f [%s] (cmt='%s')",
                                 tkt, (ot == OP_BUY ? "BUY" : "SELL"), lots, netPL, minProfit, tag, cmt));
      }
   }
}

// LIVE 9067: Close all opposite market orders when the 2nd staircase step confirms (L2 -> close BUY, H2 -> close SELL).
void CloseOppositeOrdersOnSecondStaircase()
{
   if(!InpStaircaseCloseOppOnStep2 || !InpEnableOvernightStaircaseGuard || !EAStartupComplete ||
      !IsOvernightStaircaseWindowGST() || IsStaircasePausedByActiveSpike())
      return;
   if(!EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return;

   bool dnCntOk = InpStaircaseCloseOppStep2OnlyOnce ? (g_stairLowCount == 2) : (g_stairLowCount >= 2);
   bool upCntOk = InpStaircaseCloseOppStep2OnlyOnce ? (g_stairHighCount == 2) : (g_stairHighCount >= 2);

   bool dnReady = (dnCntOk && g_stairLowSeq > 0 && g_stairLowSeq != g_stairLowLastOppCloseSeq &&
                   !g_stairLowArmed && !g_stairLowSellBlocked &&
                   Close[1] <= g_stairLowPrices[g_stairLowCount - 2]);
   bool upReady = (upCntOk && g_stairHighSeq > 0 && g_stairHighSeq != g_stairHighLastOppCloseSeq &&
                   !g_stairHighArmed && !g_stairHighBuyBlocked &&
                   Close[1] >= g_stairHighPrices[g_stairHighCount - 2]);

   if(!dnReady && !upReady)
      return;
   if(dnReady && upReady)
   {
      int sFlow = GetStaircaseFlowDirection(2);
      if(sFlow == -1)      upReady = false;
      else if(sFlow == 1)  dnReady = false;
      else                 return;
   }

   bool   closeBuys   = dnReady;
   int    targetType  = closeBuys ? OP_BUY : OP_SELL;
   int    stepNum     = closeBuys ? g_stairLowCount : g_stairHighCount;
   int    prevOppCnt  = closeBuys
                        ? ((g_stairLowSeededFromHighCount > 0) ? g_stairLowSeededFromHighCount : g_stairHighCount)
                        : ((g_stairHighSeededFromLowCount > 0) ? g_stairHighSeededFromLowCount : g_stairLowCount);
   int    minPrevReq  = MathMax(0, InpStaircaseCloseOppMinPrevSteps);
   string stepTag     = (closeBuys ? "L" : "H") + IntegerToString(stepNum);
   string prevOppLbl  = (closeBuys ? "H" : "L") + IntegerToString(prevOppCnt);
   string sideLbl     = closeBuys ? "BUY" : "SELL";

   // LIVE 9072: Do NOT close opposite STAIR_ orders while the new L2/H2 step itself is blocked by STRONG COUNTER EMA
   if(InpStaircaseCloseOppSkipStrongCtrEma && InpBlockCounterStrongEmaEntries && InpBlockCounterStrongEmaAngleDeg > 0.0)
   {
      double ang30 = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
      bool ctrBlocked = (!closeBuys && EMADirection == -1 && ang30 <= -InpBlockCounterStrongEmaAngleDeg) ||
                        ( closeBuys && EMADirection ==  1 && ang30 >=  InpBlockCounterStrongEmaAngleDeg);
      if(ctrBlocked)
         return;
   }

   if(closeBuys) g_stairLowLastOppCloseSeq  = g_stairLowSeq;
   else          g_stairHighLastOppCloseSeq = g_stairHighSeq;

   // LIVE 9068: Require prior opposite staircase to have >= minPrevReq steps (e.g. L2 needs prior H>=6; H2 needs prior L>=6)
   if(prevOppCnt < minPrevReq)
      return;

   int    closedCnt = 0;
   double netSum    = 0.0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != targetType)
         continue;
      string cmt = OrderComment();
      // LIVE 9069/9071: Close ONLY opposite STAIR_* market orders (incl. partial-closed "from #<parent>" remainders)
      if(!IsStaircaseOrderRecord(OrderTicket(), cmt))
         continue;
      if(!InpStaircaseCloseOppStep2InclSpike && IsSpikeIndependentForStaircaseGate(cmt))
         continue;
      int    tkt   = OrderTicket();
      double lots  = OrderLots();
      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      string why   = StringFormat("Staircase %s confirmed (prev %s>=%d) -> close opposite STAIR_ %s order (PL=$%.2f)",
                                  stepTag, prevOppLbl, minPrevReq, sideLbl, netPL);
      if(DeferLossCloseWithExtraSL(tkt, "StairStep2CloseOpp", StringFormat("%s opp STAIR_ %s", stepTag, sideLbl)))
         continue;
      if(SafeOrderCloseMarket(tkt, lots, Slippage, (closeBuys ? clrOrangeRed : clrAqua), "StairStep2CloseOpp", why))
      {
         closedCnt++;
         netSum += netPL;
      }
   }
   if(closedCnt > 0)
   {
      LogEAEvent("INFO", "STAIR_STEP2_CLOSE_OPP",
                 StringFormat("%s confirmed (prev %s>=%d) -> closed %d opposite STAIR_ %s order(s) | EstNet=$%.2f",
                              stepTag, prevOppLbl, minPrevReq, closedCnt, sideLbl, netSum));
   }
}

// LIVE 9050: Return +(0.01 * mult) lot boost for new STAIR_* orders when any opposite STAIR_* market order
// with base lot == (0.01 * mult) is > $500 raw price distance in the loss direction (BUY: Open-Bid>$500, SELL: Ask-Open>$500).
double GetStaircaseOppLossLotAdd(int orderType, string orderComment = "")
{
   if(!InpStaircaseOppLossLotBoostEnable || InpStaircaseOppLossDistRaw <= 0.0 || InpStaircaseOppLossAddLot <= 0.0)
      return 0.0;
   if(orderComment != "" && StringFind(orderComment, "STAIR_", 0) != 0)
      return 0.0;
   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);
   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   if(!isBuy && !isSell)
      return 0.0;

   double mult      = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double baseUnit  = NormalizeLots(((InpStaircaseOrderLotSize > 0.0) ? InpStaircaseOrderLotSize : 0.01) * mult);
   double addScaled = NormalizeLots(InpStaircaseOppLossAddLot * mult);
   if(baseUnit <= 0.0 || addScaled <= 0.0)
      return 0.0;

   int prevTkt = OrderTicket();
   RefreshRates();
   int oppType = isBuy ? OP_SELL : OP_BUY;
   bool matched = false;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != oppType)
         continue;
      if(!IsStaircaseOrderRecord(OrderTicket(), OrderComment()))
         continue;
      if(MathAbs(OrderLots() - baseUnit) > 1e-6)
         continue;
      double lossDist = (oppType == OP_BUY) ? (OrderOpenPrice() - Bid) : (Ask - OrderOpenPrice());
      if(lossDist > InpStaircaseOppLossDistRaw)
      {
         matched = true;
         break;
      }
   }
   if(prevTkt > 0 && !OrderSelect(prevTkt, SELECT_BY_TICKET))
      prevTkt = 0;

   return matched ? addScaled : 0.0;
}

double GetEffectiveStaircaseOrderLot(bool isBuy, string orderComment)
{
   double mult    = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double baseLot = NormalizeLots(((InpStaircaseOrderLotSize > 0.0) ? InpStaircaseOrderLotSize : 0.01) * mult);
   double addLot  = GetStaircaseOppLossLotAdd(isBuy ? OP_BUY : OP_SELL, orderComment);
   double effLot  = NormalizeLots(baseLot + addLot);
   if(addLot > 0.0)
   {
      static datetime s_lastStairBoostLogT = 0;
      datetime nowB = TimeCurrent();
      if(s_lastStairBoostLogT == 0 || (nowB - s_lastStairBoostLogT) >= 60 || nowB < s_lastStairBoostLogT)
      {
         s_lastStairBoostLogT = nowB;
         PrintFormat(">>> [STAIRCASE OPP LOSS LOT BOOST] '%s' %s lot %.2f -> %.2f (opp STAIR_%s %.2fL > $%.0f raw loss dist | mult=%.0fX)",
                     orderComment, (isBuy ? "BUY" : "SELL"), baseLot, effLot,
                     (isBuy ? "SELL" : "BUY"), baseLot, InpStaircaseOppLossDistRaw, mult);
      }
   }
   return effLot;
}

// LIVE 8033: Execute strictly 1 max order per confirmed staircase step based on staircase flow & H-line observation
// LIVE 9014/9015: Strict min raw $ price gap between same-side STAIR_* and pattern-family orders (BUY vs BUY, SELL vs SELL).
bool IsStaircaseOrderBlockedBySameTypeGap(bool isBuy, double entryPx, string stepTag, int pendSeq, int &loggedSeqRef)
{
   // LIVE 9036: STAIR_* uses only InpStaircaseOrderMinSameGapRaw (excluded from shared $2000 pattern gap)
   double minGap = InpStaircaseOrderMinSameGapRaw;
   if(minGap <= 0.0 || entryPx <= 0.0)
      return false;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      string oc = OrderComment();
      if(!IsStaircaseOrderRecord(OrderTicket(), oc))
         continue;
      int ot = OrderType();
      bool sameDir = isBuy
                     ? (ot == OP_BUY || ot == OP_BUYSTOP || ot == OP_BUYLIMIT)
                     : (ot == OP_SELL || ot == OP_SELLSTOP || ot == OP_SELLLIMIT);
      if(!sameDir)
         continue;

      double refPx = OrderOpenPrice();
      double gap   = MathAbs(entryPx - refPx);
      if(gap < minGap)
      {
         if(loggedSeqRef != pendSeq)
         {
            loggedSeqRef = pendSeq;
            LogEAEvent("INFO", "STAIR_GAP_BLOCK",
                       StringFormat("%s %s blocked: Gap=$%.1f < Min=$%.0f vs #%d '%s' @ %.2f (Proposed=%.2f)",
                                    (isBuy ? "BUY" : "SELL"), stepTag, gap, minGap,
                                    OrderTicket(), oc, refPx, entryPx));
         }
         return true;
      }
   }
   return false;
}

// LIVE 9034: Staircase pending-order helpers (uses SSL pending gap + regular SSL SL/TP; max 1 per side; cleanup on flip / N-1 reclaim)
int CountActiveStaircasePendings(bool isBuy)
{
   int cnt = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(StringFind(OrderComment(), "STAIR_", 0) != 0)
         continue;
      int ot = OrderType();
      if(isBuy  && (ot == OP_BUYSTOP || ot == OP_BUYLIMIT))
         cnt++;
      if(!isBuy && (ot == OP_SELLSTOP || ot == OP_SELLLIMIT))
         cnt++;
   }
   return cnt;
}

void DeleteStaircasePendingsForSide(bool isBuy, string reason)
{
   int tkts[];
   int n = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(StringFind(OrderComment(), "STAIR_", 0) != 0)
         continue;
      int ot = OrderType();
      bool match = isBuy ? (ot == OP_BUYSTOP || ot == OP_BUYLIMIT)
                         : (ot == OP_SELLSTOP || ot == OP_SELLLIMIT);
      if(!match)
         continue;
      ArrayResize(tkts, n + 1);
      tkts[n++] = OrderTicket();
   }
   for(int k = 0; k < n; k++)
   {
      if(SafeOrderDelete(tkts[k], clrOrange, "StaircasePendingCleanup", reason))
         LogEAEvent("INFO", "STAIR_PEND_DELETED",
                    StringFormat("#%d %s pending deleted | %s", tkts[k], (isBuy ? "BUY" : "SELL"), reason));
   }
}

void CleanupStaircasePendingOrders()
{
   if(!InpStaircaseUsePendingOrders)
      return;
   int minSteps = MathMax(2, InpStaircaseOrderMinSteps);
   if(InpStaircaseOrderMode == 1)
   {
      bool highOk = (g_stairHighCount >= minSteps && Close[1] < g_stairHighPrices[g_stairHighCount - 2]);
      bool lowOk  = (g_stairLowCount  >= minSteps && Close[1] > g_stairLowPrices[g_stairLowCount - 2]);
      if(!highOk) DeleteStaircasePendingsForSide(false, "STAIR REVH SELL invalidated");
      if(!lowOk)  DeleteStaircasePendingsForSide(true,  "STAIR REVH BUY invalidated");
      return;
   }

   int sFlow = GetStaircaseFlowDirection(minSteps);
   if(sFlow == 1)
   {
      DeleteStaircasePendingsForSide(false, "Staircase flipped UP -> delete opposite SELL pending");
      if(g_stairHighArmed || g_stairHighBuyBlocked || g_stairHighCount < minSteps ||
         Close[1] < g_stairHighPrices[g_stairHighCount - 2])
         DeleteStaircasePendingsForSide(true, "UP staircase reclaimed H(N-1) / stalled");
   }
   else if(sFlow == -1)
   {
      DeleteStaircasePendingsForSide(true, "Staircase flipped DOWN -> delete opposite BUY pending");
      if(g_stairLowArmed || g_stairLowSellBlocked || g_stairLowCount < minSteps ||
         Close[1] > g_stairLowPrices[g_stairLowCount - 2])
         DeleteStaircasePendingsForSide(false, "DOWN staircase reclaimed L(N-1) / stalled");
   }
   else
   {
      DeleteStaircasePendingsForSide(true,  "Staircase flow inactive / reclaimed N-1");
      DeleteStaircasePendingsForSide(false, "Staircase flow inactive / reclaimed N-1");
   }
}

void ResolveStaircaseOrderTypeAndPrice(bool isBuy, int &outOrderType, double &outEntryPx)
{
   RefreshRates();
   if(!InpStaircaseUsePendingOrders)
   {
      outOrderType = isBuy ? OP_BUY : OP_SELL;
      outEntryPx   = isBuy ? Ask : Bid;
      return;
   }
   double minStop = GetRequiredStopDistance();
   int    pendOp  = isBuy ? OP_BUYSTOP : OP_SELLSTOP;
   double pendGap = GetSSLLongShortPendingGapRaw(pendOp, false);
   if(pendGap < minStop)
      pendGap = minStop;
   outOrderType = pendOp;
   outEntryPx   = NormalizeDouble(isBuy ? (Ask + pendGap) : (Bid - pendGap), Digits);
}

void TryExecuteStaircaseStepOrderForSide(bool isBuy)
{
   if(!InpEnableOvernightStaircaseGuard || !InpStaircaseEnableOrders)
      return;

   int    pendSeq  = isBuy ? g_stairHighPendSeq     : g_stairLowPendSeq;
   int    lastSeq  = isBuy ? g_stairHighLastOrdSeq  : g_stairLowLastOrdSeq;
   int    stepNum  = isBuy ? g_stairHighPendStepNum : g_stairLowPendStepNum;
   double stepPx   = isBuy ? g_stairHighPendPrice   : g_stairLowPendPrice;
   datetime pivT   = isBuy ? g_stairHighPendTime    : g_stairLowPendTime;
   datetime barT   = isBuy ? g_stairHighPendBarTime : g_stairLowPendBarTime;
   datetime lastPT = isBuy ? g_stairHighLastOrdPivotTime : g_stairLowLastOrdPivotTime;
   int    cnt      = isBuy ? g_stairHighCount       : g_stairLowCount;
   bool   armed    = isBuy ? g_stairHighArmed       : g_stairLowArmed;
   bool   blocked  = isBuy ? g_stairHighBuyBlocked  : g_stairLowSellBlocked;
   string sideLbl  = isBuy ? "BUY" : "SELL";
   string stepTag  = (isBuy ? "H" : "L") + IntegerToString(stepNum);

   if(pendSeq <= 0 || pendSeq == lastSeq)
      return;
   if(pivT > 0 && pivT == lastPT)
   {
      if(isBuy) { g_stairHighPendSeq = 0; g_stairHighOrderStatus = "SKIP DUP " + stepTag; }
      else      { g_stairLowPendSeq  = 0; g_stairLowOrderStatus  = "SKIP DUP " + stepTag; }
      return;
   }

   int minSteps = MathMax(2, InpStaircaseOrderMinSteps);
   if(cnt < minSteps)
   {
      if(isBuy) { g_stairHighPendSeq = 0; g_stairHighOrderStatus = StringFormat("WAIT %d/%d", cnt, minSteps); }
      else      { g_stairLowPendSeq  = 0; g_stairLowOrderStatus  = StringFormat("WAIT %d/%d", cnt, minSteps); }
      return;
   }

   // Cancel if staircase bounced/armed, reversed, or closed back past the previous step
   bool reclaimedPrev = false;
   if(cnt >= 2)
   {
      if(isBuy  && Close[1] < g_stairHighPrices[cnt - 2]) reclaimedPrev = true;
      if(!isBuy && Close[1] > g_stairLowPrices[cnt - 2])  reclaimedPrev = true;
   }
   if(armed || blocked || reclaimedPrev)
   {
      string dropWhy = blocked ? "BLOCKED" : (armed ? "ARMED" : "RECLAIMED PREV STEP");
      if(isBuy) { g_stairHighPendSeq = 0; g_stairHighOrderStatus = "DROP " + stepTag + " (" + dropWhy + ")"; }
      else      { g_stairLowPendSeq  = 0; g_stairLowOrderStatus  = "DROP " + stepTag + " (" + dropWhy + ")"; }
      return;
   }

   // Expire stale held step after max wait bars
   int waitBars = (barT > 0) ? iBarShift(Symbol(), Period(), barT, false) : 0;
   if(waitBars < 0) waitBars = 0;
   if(InpStaircaseOrderMaxWaitBars > 0 && waitBars > InpStaircaseOrderMaxWaitBars)
   {
      if(isBuy) { g_stairHighPendSeq = 0; g_stairHighOrderStatus = "EXP " + stepTag; }
      else      { g_stairLowPendSeq  = 0; g_stairLowOrderStatus  = "EXP " + stepTag; }
      LogEAEvent("INFO", "STAIR_ORDER_EXPIRED",
                 StringFormat("%s %s expired after %d bars (max %d)", sideLbl, stepTag, waitBars, InpStaircaseOrderMaxWaitBars));
      return;
   }

   // Only follow dominant staircase flow (no whipsaw in chop)
   int sFlow = GetStaircaseFlowDirection(minSteps);
   int reqFlow = isBuy ? 1 : -1;
   if(sFlow != reqFlow)
   {
      string waitTxt = "WAIT FLOW " + stepTag;
      if(isBuy) g_stairHighOrderStatus = waitTxt;
      else      g_stairLowOrderStatus  = waitTxt;
      return;
   }

   // Horizontal line observation: do NOT buy into unbroken resistance / sell into unbroken support
   string rlTag = "";
   double rlLvl = 0.0;
   if(InpStaircaseUseHLineRelaxZone && IsStaircaseRelaxingAtHLine(isBuy, rlTag, rlLvl))
   {
      if(!InpStaircaseOrderWaitHLineBreak || InpStaircaseOrderMaxWaitBars <= 0)
      {
         string skipTxt = StringFormat("SKIP %s @ %s %.0f", stepTag, rlTag, rlLvl);
         if(isBuy) { g_stairHighLastOrdSeq = pendSeq; g_stairHighPendSeq = 0; g_stairHighOrderStatus = skipTxt; }
         else      { g_stairLowLastOrdSeq  = pendSeq; g_stairLowPendSeq  = 0; g_stairLowOrderStatus  = skipTxt; }
         LogEAEvent("INFO", "STAIR_ORDER_SKIPPED_HLINE",
                    StringFormat("%s %s skipped inside H-line relax zone %s %.2f", sideLbl, stepTag, rlTag, rlLvl));
         return;
      }
      string holdTxt = StringFormat("WAIT BRK %s %.0f", rlTag, rlLvl);
      if(isBuy)
      {
         g_stairHighOrderStatus = holdTxt;
         if(g_stairHighWaitLoggedSeq != pendSeq)
         {
            g_stairHighWaitLoggedSeq = pendSeq;
            LogEAEvent("INFO", "STAIR_ORDER_WAIT_HLINE",
                       StringFormat("BUY %s held (relaxing @ %s %.2f) - waits for clear/break", stepTag, rlTag, rlLvl));
         }
      }
      else
      {
         g_stairLowOrderStatus = holdTxt;
         if(g_stairLowWaitLoggedSeq != pendSeq)
         {
            g_stairLowWaitLoggedSeq = pendSeq;
            LogEAEvent("INFO", "STAIR_ORDER_WAIT_HLINE",
                       StringFormat("SELL %s held (relaxing @ %s %.2f) - waits for clear/break", stepTag, rlTag, rlLvl));
         }
      }
      return;
   }

   // Respect global trading / pause / order-count safety gates (retry on next bar until expired)
   if(!EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return;
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return;

   RefreshRates();
   double lots = GetEffectiveStaircaseOrderLot(isBuy, "STAIR_" + sideLbl + "_" + stepTag);
   if(lots <= 0.0)
      return;

   if(InpStaircaseUsePendingOrders && InpStaircaseMaxPendPerSide > 0 &&
      CountActiveStaircasePendings(isBuy) >= InpStaircaseMaxPendPerSide)
   {
      string pTxt = "PEND FULL " + stepTag;
      if(isBuy) g_stairHighOrderStatus = pTxt;
      else      g_stairLowOrderStatus  = pTxt;
      return;
   }

   int    orderType = isBuy ? OP_BUY : OP_SELL;
   double entryPx   = isBuy ? Ask : Bid;
   ResolveStaircaseOrderTypeAndPrice(isBuy, orderType, entryPx);
   bool   gapBlk    = isBuy
                      ? IsStaircaseOrderBlockedBySameTypeGap(true,  entryPx, stepTag, pendSeq, g_stairHighWaitLoggedSeq)
                      : IsStaircaseOrderBlockedBySameTypeGap(false, entryPx, stepTag, pendSeq, g_stairLowWaitLoggedSeq);
   if(gapBlk)
      return;
   double minStop   = GetRequiredStopDistance();
   string cmt       = StringFormat("STAIR_%s_%s", sideLbl, stepTag);
   double slDist    = MathMax(minStop, ((InpStaircaseOrderStopLossRaw > 0.0) ? InpStaircaseOrderStopLossRaw : GetDynamicStopLossRawPriceGap(cmt)));
   double tpDist    = MathMax(minStop, GetDynamicTakeProfitRawPriceGap(cmt));
   double slPx      = NormalizeDouble(isBuy ? (entryPx - slDist) : (entryPx + slDist), Digits);
   double tpPx      = NormalizeDouble(isBuy ? (entryPx + tpDist) : (entryPx - tpDist), Digits);

   string tgtTag = "";
   double tgtLvl = 0.0;
   bool hasTgt = GetStaircaseRevisitTargetHLine(sFlow, tgtTag, tgtLvl);
   string tgtTxt = hasTgt ? StringFormat("TGT %s %.2f ($%.0f)", tgtTag, tgtLvl, MathAbs(tgtLvl - entryPx)) : "NO H-LINE AHEAD";
   string why = StringFormat("Staircase %s %s (StepPx=%.2f, Steps=%d, Wait=%db) | OPEN AIR | %s | TP=%.2f SL=%.2f",
                             (isBuy ? "BOTTOM->TOP" : "TOP->BOTTOM"), stepTag, stepPx, cnt, waitBars, tgtTxt, tpPx, slPx);

   int tkt = SafeOrderSend(Symbol(), orderType, lots, entryPx, Slippage, slPx, tpPx, cmt, MagicNumber,
                           (isBuy ? clrDodgerBlue : clrOrangeRed), "StaircaseStepOrders", why);
   if(tkt > 0)
   {
      if(isBuy)
      {
         g_stairHighLastOrdSeq       = pendSeq;
         g_stairHighLastOrdPivotTime = pivT;
         g_stairHighPendSeq          = 0;
         g_stairHighOrdersOpened++;
         g_stairHighOrderStatus      = "OPENED " + stepTag;
      }
      else
      {
         g_stairLowLastOrdSeq       = pendSeq;
         g_stairLowLastOrdPivotTime = pivT;
         g_stairLowPendSeq          = 0;
         g_stairLowOrdersOpened++;
         g_stairLowOrderStatus      = "OPENED " + stepTag;
      }
      LogEAEvent("INFO", isBuy ? "STAIR_BUY_OPENED" : "STAIR_SELL_OPENED",
                 StringFormat("#%d %s %.2fL | %s", tkt, cmt, lots, why));
   }
   else
   {
      string blkTxt = "RETRY " + stepTag;
      if(isBuy) g_stairHighOrderStatus = blkTxt;
      else      g_stairLowOrderStatus  = blkTxt;
   }
}

// LIVE 8036 Option B: Reversal-Confirmed Return-to-Home (max 1 order per staircase step)
//   isUpLadder == true  -> UP ladder H1..HN breaks below H(N-1) -> SELL back to BOT/EMA200 home
//   isUpLadder == false -> DN ladder L1..LN breaks above L(N-1) -> BUY  back to TOP/EMA200 home
void TryExecuteStaircaseRevHomeOrderForSide(bool isUpLadder)
{
   if(!InpEnableOvernightStaircaseGuard || !InpStaircaseEnableOrders)
      return;

   int      pendSeq   = isUpLadder ? g_stairHighPendSeq     : g_stairLowPendSeq;
   int      lastSeq   = isUpLadder ? g_stairHighLastOrdSeq  : g_stairLowLastOrdSeq;
   int      stepNum   = isUpLadder ? g_stairHighPendStepNum : g_stairLowPendStepNum;
   double   stepPx    = isUpLadder ? g_stairHighPendPrice   : g_stairLowPendPrice;
   datetime pivT      = isUpLadder ? g_stairHighPendTime    : g_stairLowPendTime;
   datetime lastPT    = isUpLadder ? g_stairHighLastOrdPivotTime : g_stairLowLastOrdPivotTime;
   datetime brkBarT   = isUpLadder ? g_stairHighRevBreakBarTime  : g_stairLowRevBreakBarTime;
   int      cnt       = isUpLadder ? g_stairHighCount       : g_stairLowCount;
   double   originPx  = isUpLadder ? g_stairHighBotPrice    : g_stairLowTopPrice;
   datetime originT   = isUpLadder ? g_stairHighBotTime     : g_stairLowTopTime;
   string   stepTag   = (isUpLadder ? "H" : "L") + IntegerToString(stepNum);
   bool     orderBuy  = !isUpLadder; // UP ladder reversal -> SELL | DN ladder reversal -> BUY
   string   sideLbl   = orderBuy ? "BUY" : "SELL";

   if(pendSeq <= 0 || pendSeq == lastSeq)
      return;
   if(pivT > 0 && pivT == lastPT)
   {
      if(isUpLadder) { g_stairHighPendSeq = 0; g_stairHighOrderStatus = "SKIP DUP " + stepTag; }
      else           { g_stairLowPendSeq  = 0; g_stairLowOrderStatus  = "SKIP DUP " + stepTag; }
      return;
   }

   int minSteps = MathMax(2, InpStaircaseOrderMinSteps);
   if(cnt < minSteps)
   {
      if(isUpLadder) { g_stairHighPendSeq = 0; g_stairHighOrderStatus = StringFormat("WAIT %d/%d", cnt, minSteps); }
      else           { g_stairLowPendSeq  = 0; g_stairLowOrderStatus  = StringFormat("WAIT %d/%d", cnt, minSteps); }
      return;
   }

   // Option B trigger: wait until Close[1] reclaims/breaks back past the previous step (H(N-1) / L(N-1))
   double prevStepPx = isUpLadder ? g_stairHighPrices[cnt - 2] : g_stairLowPrices[cnt - 2];
   bool revConfirmed = isUpLadder ? (Close[1] < prevStepPx) : (Close[1] > prevStepPx);
   if(!revConfirmed)
   {
      string wTxt = isUpLadder
                    ? StringFormat("WATCH %s<%.0f", stepTag, prevStepPx)
                    : StringFormat("WATCH %s>%.0f", stepTag, prevStepPx);
      if(isUpLadder) g_stairHighOrderStatus = wTxt;
      else           g_stairLowOrderStatus  = wTxt;
      return;
   }

   // Start expiry timer only AFTER H(N-1)/L(N-1) reversal confirms
   if(brkBarT == 0)
   {
      brkBarT = Time[0];
      if(isUpLadder) g_stairHighRevBreakBarTime = brkBarT;
      else           g_stairLowRevBreakBarTime  = brkBarT;
   }
   int waitBars = (brkBarT > 0) ? iBarShift(Symbol(), Period(), brkBarT, false) : 0;
   if(waitBars < 0) waitBars = 0;
   if(InpStaircaseOrderMaxWaitBars > 0 && waitBars > InpStaircaseOrderMaxWaitBars)
   {
      if(isUpLadder) { g_stairHighPendSeq = 0; g_stairHighRevBreakBarTime = 0; g_stairHighOrderStatus = "EXP " + stepTag; }
      else           { g_stairLowPendSeq  = 0; g_stairLowRevBreakBarTime  = 0; g_stairLowOrderStatus  = "EXP " + stepTag; }
      LogEAEvent("INFO", "STAIR_REVH_EXPIRED",
                 StringFormat("%s %s expired %d bars after reclaim of %.2f", sideLbl, stepTag, waitBars, prevStepPx));
      return;
   }

   RefreshRates();
   double entryPx = orderBuy ? Ask : Bid;
   datetime nowT  = TimeCurrent();

   // Home target: fresh (<=24h) ladder origin BOT/TOP first, fallback to M1 EMA200
   double homePx  = 0.0;
   string homeLbl = "";
   bool originFresh = (originPx > 0.0 && originT > 0 && (nowT >= originT) && (nowT - originT) <= 86400);
   bool originAhead = originFresh && (orderBuy ? (originPx > entryPx) : (originPx < entryPx));
   if(originAhead)
   {
      homePx  = originPx;
      homeLbl = isUpLadder ? "BOT" : "TOP";
   }
   else
   {
      double ema200 = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 1);
      if(ema200 > 0.0 && (orderBuy ? (ema200 > entryPx) : (ema200 < entryPx)))
      {
         homePx  = ema200;
         homeLbl = "EMA200";
      }
   }
   if(homePx <= 0.0)
   {
      if(isUpLadder) { g_stairHighLastOrdSeq = pendSeq; g_stairHighPendSeq = 0; g_stairHighRevBreakBarTime = 0; g_stairHighOrderStatus = "HOME HIT " + stepTag; }
      else           { g_stairLowLastOrdSeq  = pendSeq; g_stairLowPendSeq  = 0; g_stairLowRevBreakBarTime  = 0; g_stairLowOrderStatus  = "HOME HIT " + stepTag; }
      return;
   }

   double distHome = MathAbs(homePx - entryPx);
   double minDist  = MathMax(0.0, InpStaircaseRevHomeMinDistRaw);
   double maxDist  = InpStaircaseRevHomeMaxDistRaw;
   if(distHome < minDist)
   {
      string sTxt = StringFormat("NEAR %s ($%.0f)", homeLbl, distHome);
      if(isUpLadder) { g_stairHighLastOrdSeq = pendSeq; g_stairHighPendSeq = 0; g_stairHighRevBreakBarTime = 0; g_stairHighOrderStatus = sTxt; }
      else           { g_stairLowLastOrdSeq  = pendSeq; g_stairLowPendSeq  = 0; g_stairLowRevBreakBarTime  = 0; g_stairLowOrderStatus  = sTxt; }
      return;
   }
   if(maxDist > 0.0 && distHome > maxDist)
   {
      string mTxt = StringFormat("FAR %s ($%.0f)", homeLbl, distHome);
      if(isUpLadder) { g_stairHighLastOrdSeq = pendSeq; g_stairHighPendSeq = 0; g_stairHighRevBreakBarTime = 0; g_stairHighOrderStatus = mTxt; }
      else           { g_stairLowLastOrdSeq  = pendSeq; g_stairLowPendSeq  = 0; g_stairLowRevBreakBarTime  = 0; g_stairLowOrderStatus  = mTxt; }
      LogEAEvent("INFO", "STAIR_REVH_SKIP_FAR",
                 StringFormat("%s %s skipped: dist $%.0f > Max $%.0f (%s=%.2f)", sideLbl, stepTag, distHome, maxDist, homeLbl, homePx));
      return;
   }

   // Horizontal line observation: don't sell into unbroken support / buy into unbroken resistance on the way home
   string rlTag = "";
   double rlLvl = 0.0;
   if(InpStaircaseUseHLineRelaxZone && IsStaircaseRelaxingAtHLine(orderBuy, rlTag, rlLvl))
   {
      if(!InpStaircaseOrderWaitHLineBreak || InpStaircaseOrderMaxWaitBars <= 0)
      {
         string skipTxt = StringFormat("SKIP %s @ %s %.0f", stepTag, rlTag, rlLvl);
         if(isUpLadder) { g_stairHighLastOrdSeq = pendSeq; g_stairHighPendSeq = 0; g_stairHighRevBreakBarTime = 0; g_stairHighOrderStatus = skipTxt; }
         else           { g_stairLowLastOrdSeq  = pendSeq; g_stairLowPendSeq  = 0; g_stairLowRevBreakBarTime  = 0; g_stairLowOrderStatus  = skipTxt; }
         return;
      }
      string holdTxt = StringFormat("WAIT BRK %s %.0f", rlTag, rlLvl);
      if(isUpLadder)
      {
         g_stairHighOrderStatus = holdTxt;
         if(g_stairHighWaitLoggedSeq != pendSeq)
         {
            g_stairHighWaitLoggedSeq = pendSeq;
            LogEAEvent("INFO", "STAIR_REVH_WAIT_HLINE",
                       StringFormat("REVH SELL %s held @ %s %.2f (Home=%s %.2f)", stepTag, rlTag, rlLvl, homeLbl, homePx));
         }
      }
      else
      {
         g_stairLowOrderStatus = holdTxt;
         if(g_stairLowWaitLoggedSeq != pendSeq)
         {
            g_stairLowWaitLoggedSeq = pendSeq;
            LogEAEvent("INFO", "STAIR_REVH_WAIT_HLINE",
                       StringFormat("REVH BUY %s held @ %s %.2f (Home=%s %.2f)", stepTag, rlTag, rlLvl, homeLbl, homePx));
         }
      }
      return;
   }

   if(!EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return;
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return;

   double lots = GetEffectiveStaircaseOrderLot(orderBuy, "STAIR_REVH_" + (orderBuy ? "BUY_" : "SELL_") + stepTag);
   if(lots <= 0.0)
      return;

   if(InpStaircaseUsePendingOrders && InpStaircaseMaxPendPerSide > 0 &&
      CountActiveStaircasePendings(orderBuy) >= InpStaircaseMaxPendPerSide)
   {
      string pTxtR = "PEND FULL " + stepTag;
      if(isUpLadder) g_stairHighOrderStatus = pTxtR;
      else           g_stairLowOrderStatus  = pTxtR;
      return;
   }

   int    orderType = orderBuy ? OP_BUY : OP_SELL;
   ResolveStaircaseOrderTypeAndPrice(orderBuy, orderType, entryPx);
   bool   gapBlkR   = isUpLadder
                      ? IsStaircaseOrderBlockedBySameTypeGap(orderBuy, entryPx, stepTag, pendSeq, g_stairHighWaitLoggedSeq)
                      : IsStaircaseOrderBlockedBySameTypeGap(orderBuy, entryPx, stepTag, pendSeq, g_stairLowWaitLoggedSeq);
   if(gapBlkR)
      return;
   double minStop   = GetRequiredStopDistance();
   string cmt       = StringFormat("STAIR_REVH_%s_%s", sideLbl, stepTag);
   double slDist    = MathMax(minStop, ((InpStaircaseOrderStopLossRaw > 0.0) ? InpStaircaseOrderStopLossRaw : GetDynamicStopLossRawPriceGap(cmt)));
   double tpDist    = InpStaircaseRevHomeUseHomeAsTP
                      ? MathMax(minStop, distHome)
                      : MathMax(minStop, GetDynamicTakeProfitRawPriceGap(cmt));
   double slPx      = NormalizeDouble(orderBuy ? (entryPx - slDist) : (entryPx + slDist), Digits);
   double tpPx      = NormalizeDouble(orderBuy ? (entryPx + tpDist) : (entryPx - tpDist), Digits);

   string why = StringFormat("Staircase OptB REV-HOME %s (StepPx=%.2f, Reclaim=%.2f, N=%d, Wait=%db) -> %s %.2f ($%.0f) | TP=%.2f SL=%.2f",
                             stepTag, stepPx, prevStepPx, cnt, waitBars, homeLbl, homePx, distHome, tpPx, slPx);

   int tkt = SafeOrderSend(Symbol(), orderType, lots, entryPx, Slippage, slPx, tpPx, cmt, MagicNumber,
                           (orderBuy ? clrLimeGreen : clrTomato), "StaircaseRevHomeOptB", why);
   if(tkt > 0)
   {
      if(isUpLadder)
      {
         g_stairHighLastOrdSeq       = pendSeq;
         g_stairHighLastOrdPivotTime = pivT;
         g_stairHighPendSeq          = 0;
         g_stairHighRevBreakBarTime  = 0;
         g_stairHighOrdersOpened++;
         g_stairHighOrderStatus      = "REVH " + stepTag;
      }
      else
      {
         g_stairLowLastOrdSeq       = pendSeq;
         g_stairLowLastOrdPivotTime = pivT;
         g_stairLowPendSeq          = 0;
         g_stairLowRevBreakBarTime  = 0;
         g_stairLowOrdersOpened++;
         g_stairLowOrderStatus      = "REVH " + stepTag;
      }
      LogEAEvent("INFO", orderBuy ? "STAIR_REVH_BUY_OPENED" : "STAIR_REVH_SELL_OPENED",
                 StringFormat("#%d %s %.2fL | %s", tkt, cmt, lots, why));
   }
   else
   {
      string blkTxt = "RETRY " + stepTag;
      if(isUpLadder) g_stairHighOrderStatus = blkTxt;
      else           g_stairLowOrderStatus  = blkTxt;
   }
}

// LIVE 9025: While in FOLLOW mode (Mode 0) and 0 open STAIR_* market orders exist, send 1 new order
// every new M1 candle in the active staircase direction (respects H-line relax zone & trading gates).
void TryExecuteStaircaseFollowContinueWhenEmpty()
{
   if(!InpEnableOvernightStaircaseGuard || !InpStaircaseEnableOrders || !InpStaircaseKeepOrderingWhenEmpty)
      return;
   if(InpStaircaseOrderMode != 0 || IsStaircasePausedByActiveSpike())
      return;
   if(Time[0] == g_stairContLastBarTime)
      return;

   int openStairCnt = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int ot = OrderType();
      if((ot == OP_BUY || ot == OP_SELL || ot == OP_BUYSTOP || ot == OP_SELLSTOP) &&
         IsStaircaseOrderRecord(OrderTicket(), OrderComment()))
         openStairCnt++;
   }
   if(openStairCnt > 0)
      return;

   int minSteps = MathMax(2, InpStaircaseOrderMinSteps);
   int sFlow    = GetStaircaseFlowDirection(minSteps);
   if(sFlow == 0)
      return;

   bool   isBuy   = (sFlow == 1);
   int    cnt     = isBuy ? g_stairHighCount       : g_stairLowCount;
   bool   armed   = isBuy ? g_stairHighArmed       : g_stairLowArmed;
   bool   blocked = isBuy ? g_stairHighBuyBlocked  : g_stairLowSellBlocked;
   string sideLbl = isBuy ? "BUY" : "SELL";
   string stepTag = (isBuy ? "H" : "L") + IntegerToString(cnt);

   if(cnt < minSteps || armed || blocked)
      return;
   if(InpStaircaseStopOrdersAtMaxLevels && cnt >= STAIR_MAX_LEVELS)
   {
      if(isBuy) g_stairHighOrderStatus = StringFormat("MAX H%d", STAIR_MAX_LEVELS);
      else      g_stairLowOrderStatus  = StringFormat("MAX L%d", STAIR_MAX_LEVELS);
      return;
   }
   if(isBuy  && Close[1] < g_stairHighPrices[cnt - 2])
      return;
   if(!isBuy && Close[1] > g_stairLowPrices[cnt - 2])
      return;

   string rlTag = "";
   double rlLvl = 0.0;
   if(InpStaircaseUseHLineRelaxZone && IsStaircaseRelaxingAtHLine(isBuy, rlTag, rlLvl))
   {
      string holdTxt = StringFormat("WAIT BRK %s %.0f", rlTag, rlLvl);
      if(isBuy) g_stairHighOrderStatus = holdTxt;
      else      g_stairLowOrderStatus  = holdTxt;
      return;
   }

   if(!EnableTrading || g_dailyEquityTradingBlocked || IsDubaiTradingPauseHour())
      return;
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return;

   RefreshRates();
   double lots = GetEffectiveStaircaseOrderLot(isBuy, "STAIR_" + sideLbl + "_" + stepTag + "_C");
   if(lots <= 0.0)
      return;

   if(InpStaircaseUsePendingOrders && InpStaircaseMaxPendPerSide > 0 &&
      CountActiveStaircasePendings(isBuy) >= InpStaircaseMaxPendPerSide)
      return;

   int    orderType = isBuy ? OP_BUY : OP_SELL;
   double entryPx   = isBuy ? Ask : Bid;
   ResolveStaircaseOrderTypeAndPrice(isBuy, orderType, entryPx);
   double minStop   = GetRequiredStopDistance();
   string cmt       = StringFormat("STAIR_%s_%s_C", sideLbl, stepTag);
   double slDist    = MathMax(minStop, ((InpStaircaseOrderStopLossRaw > 0.0) ? InpStaircaseOrderStopLossRaw : GetDynamicStopLossRawPriceGap(cmt)));
   double tpDist    = MathMax(minStop, GetDynamicTakeProfitRawPriceGap(cmt));
   double slPx      = NormalizeDouble(isBuy ? (entryPx - slDist) : (entryPx + slDist), Digits);
   double tpPx      = NormalizeDouble(isBuy ? (entryPx + tpDist) : (entryPx - tpDist), Digits);

   string tgtTag = "";
   double tgtLvl = 0.0;
   bool hasTgt = GetStaircaseRevisitTargetHLine(sFlow, tgtTag, tgtLvl);
   string tgtTxt = hasTgt ? StringFormat("TGT %s %.2f ($%.0f)", tgtTag, tgtLvl, MathAbs(tgtLvl - entryPx)) : "NO H-LINE AHEAD";
   string why = StringFormat("Staircase CONT %s %s (No open STAIR_ orders, new M1 candle) | %s | TP=%.2f SL=%.2f",
                             (isBuy ? "BOTTOM->TOP" : "TOP->BOTTOM"), stepTag, tgtTxt, tpPx, slPx);

   g_stairContLastBarTime = Time[0];
   int tkt = SafeOrderSend(Symbol(), orderType, lots, entryPx, Slippage, slPx, tpPx, cmt, MagicNumber,
                           (isBuy ? clrDodgerBlue : clrOrangeRed), "StaircaseStepOrders", why);
   if(tkt > 0)
   {
      if(isBuy)
      {
         g_stairHighLastOrdSeq  = g_stairHighSeq;
         g_stairHighPendSeq     = 0;
         g_stairHighOrdersOpened++;
         g_stairHighOrderStatus = "CONT " + stepTag;
      }
      else
      {
         g_stairLowLastOrdSeq   = g_stairLowSeq;
         g_stairLowPendSeq      = 0;
         g_stairLowOrdersOpened++;
         g_stairLowOrderStatus  = "CONT " + stepTag;
      }
      LogEAEvent("INFO", isBuy ? "STAIR_BUY_CONT_OPENED" : "STAIR_SELL_CONT_OPENED",
                 StringFormat("#%d %s %.2fL | %s", tkt, cmt, lots, why));
   }
   else
   {
      string retryTxt = "RETRY C_" + stepTag;
      if(isBuy) g_stairHighOrderStatus = retryTxt;
      else      g_stairLowOrderStatus  = retryTxt;
   }
}

void TryExecuteStaircaseStepOrders()
{
   if(!InpEnableOvernightStaircaseGuard || !InpStaircaseEnableOrders || IsStaircasePausedByActiveSpike())
      return;
   CleanupStaircasePendingOrders(); // LIVE 9034: Delete opposite/stale STAIR_* pendings on flip or N-1 reclaim
   if(InpStaircaseOrderMode == 1)
   {
      TryExecuteStaircaseRevHomeOrderForSide(false); // Down ladder L(N-1) reclaim -> BUY back to TOP/EMA200
      TryExecuteStaircaseRevHomeOrderForSide(true);  // Up ladder   H(N-1) break   -> SELL back to BOT/EMA200
      return;
   }
   TryExecuteStaircaseStepOrderForSide(false); // Mode 0 FOLLOW: Down staircase (L2..LN -> SELL)
   TryExecuteStaircaseStepOrderForSide(true);  // Mode 0 FOLLOW: Up staircase   (H2..HN -> BUY)
   TryExecuteStaircaseFollowContinueWhenEmpty(); // LIVE 9024: Keep sending 1 new signal per candle when no order exists
}

// LIVE 8035: Monitor & close opposite losing order when |loss| < half of profit collected today
// and staircase ladder detects a confirmed market reversal.
string StaircaseRevLossGvKey(string suffix)
{
   return StringFormat("STAIRREV_%s_%d_%d", suffix, AccountNumber(), MagicNumber);
}

int GetStaircaseDubaiDayKey(datetime serverTime)
{
   datetime dubaiT = serverTime + (ServerToDubaiOffsetHours * 3600);
   return (TimeYear(dubaiT) * 1000) + TimeDayOfYear(dubaiT);
}

void SyncStaircaseRevLossDayState()
{
   int todayKey = GetStaircaseDubaiDayKey(TimeCurrent());
   if(g_stairRevLossDayKey == todayKey)
      return;

   if(!IsTesting() && g_stairRevLossDayKey == 0 &&
      GlobalVariableCheck(StaircaseRevLossGvKey("DAY")) &&
      (int)GlobalVariableGet(StaircaseRevLossGvKey("DAY")) == todayKey)
   {
      g_stairRevLossDayKey        = todayKey;
      g_stairRevLossSpentTodayUSD = MathMax(0.0, GlobalVariableGet(StaircaseRevLossGvKey("SPENT")));
      g_stairRevLossClosedCount   = (int)MathMax(0.0, GlobalVariableGet(StaircaseRevLossGvKey("CNT")));
      return;
   }

   g_stairRevLossDayKey        = todayKey;
   g_stairRevLossSpentTodayUSD = 0.0;
   if(IsTesting())
      g_stairRevLossClosedCount = 0;
   if(!IsTesting())
   {
      GlobalVariableSet(StaircaseRevLossGvKey("DAY"),   (double)g_stairRevLossDayKey);
      GlobalVariableSet(StaircaseRevLossGvKey("SPENT"), 0.0);
      GlobalVariableSet(StaircaseRevLossGvKey("CNT"),   (double)g_stairRevLossClosedCount);
   }
}

void GetTodayProfitCollectedStats(double &outWinsToday, double &outNetToday)
{
   outWinsToday = 0.0;
   outNetToday  = 0.0;
   int todayKey = GetStaircaseDubaiDayKey(TimeCurrent());
   int hTotal   = OrdersHistoryTotal();

   for(int i = hTotal - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int ot = OrderType();
      if(ot != OP_BUY && ot != OP_SELL)
         continue;
      datetime closeT = OrderCloseTime();
      if(closeT <= 0)
         continue;
      if(GetStaircaseDubaiDayKey(closeT) != todayKey)
         continue;

      double pl = OrderProfit() + OrderSwap() + OrderCommission();
      outNetToday += pl;
      if(pl > 0.0)
         outWinsToday += pl;
   }
}

// LIVE 8037 Warning 2: Apply safety Stop-Loss to open opposite orders (never widens existing tighter SL)
int StaircaseApplyWarn2SafetySL(int targetType, string tag)
{
   RefreshRates();
   double minStop = GetRequiredStopDistance();
   if(minStop < Point * 10.0)
      minStop = Point * 10.0;
   double lossGap = MathMax(minStop, (InpStairWarn2SafetySLRaw > 0.0) ? InpStairWarn2SafetySLRaw : 150.0);
   double profGap = MathMax(minStop, (InpStairWarn2ProfitSLRaw > 0.0) ? InpStairWarn2ProfitSLRaw : 100.0);
   double eps     = Point * 5.0;
   int    mods    = 0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != targetType)
         continue;

      string cmt = OrderComment();
      if(!InpStaircaseRevLossIncludeSpike && (IsSpikeFallOrHikeOrderComment(cmt) || StringFind(cmt, "SPIKE", 0) >= 0))
         continue;

      double netPL  = OrderProfit() + OrderSwap() + OrderCommission();
      double gapUse = (netPL > 0.0) ? profGap : lossGap;
      int    tkt    = OrderTicket();
      double openPx = OrderOpenPrice();
      double curSL  = OrderStopLoss();
      double curTP  = OrderTakeProfit();
      double newSL  = 0.0;

      if(targetType == OP_BUY)
      {
         newSL = NormalizeDouble(Bid - gapUse, Digits);
         if((Bid - newSL) < minStop) continue;
         if(curSL > 0.0 && newSL <= curSL + eps) continue;
      }
      else
      {
         newSL = NormalizeDouble(Ask + gapUse, Digits);
         if((newSL - Ask) < minStop) continue;
         if(curSL > 0.0 && newSL >= curSL - eps) continue;
      }

      string reason = StringFormat("W2 %s safety SL $%.0f from live price (PL=$%.2f)", tag, gapUse, netPL);
      if(SafeOrderModify(tkt, openPx, newSL, curTP, 0, (targetType == OP_BUY ? clrDarkOrange : clrAqua),
                         "StairWarn2SafetySL", reason))
      {
         mods++;
         PrintFormat(">>> [STAIRCASE W2 SAFETY SL] %s | #%d %s SL -> %s (PL=$%.2f)",
                     tag, tkt, (targetType == OP_BUY ? "BUY" : "SELL"), DoubleToString(newSL, Digits), netPL);
      }
   }
   return mods;
}

// LIVE 8037: Evaluate W1 (Watch) -> W2 (Safety SL) -> W3 (Close < 50% profit) for one stalled/sideways staircase ladder
bool UpdateStaircaseSidewaysWarnStage(bool isUpLadder, datetime nowT, int revMinSteps, bool &outBrokenN2)
{
   outBrokenN2 = false;
   int      cnt      = isUpLadder ? g_stairHighCount        : g_stairLowCount;
   datetime lastPivT = isUpLadder ? g_stairHighLastPivotTime : g_stairLowLastPivotTime;
   int      stage    = isUpLadder ? g_stairHighWarnStage    : g_stairLowWarnStage;
   int      targetOp = isUpLadder ? OP_BUY                  : OP_SELL;
   string   sideLbl  = isUpLadder ? "BUY"                   : "SELL";
   string   ladLbl   = isUpLadder ? "UP"                    : "DN";

   if(cnt < revMinSteps || lastPivT <= 0)
   {
      if(isUpLadder) { g_stairHighWarnStage = 0; g_stairHighWarnStallMin = 0; g_stairHighWarn2ModCount = 0; }
      else           { g_stairLowWarnStage  = 0; g_stairLowWarnStallMin  = 0; g_stairLowWarn2ModCount  = 0; }
      return false;
   }

   int  stallMin      = (nowT >= lastPivT) ? (int)((nowT - lastPivT) / 60) : 0;
   bool reclaimedPrev = isUpLadder ? (Close[1] < g_stairHighPrices[cnt - 2]) : (Close[1] > g_stairLowPrices[cnt - 2]);
   bool brokenN2      = (cnt >= 3) && (isUpLadder ? (Close[1] < g_stairHighPrices[cnt - 3]) : (Close[1] > g_stairLowPrices[cnt - 3]));
   outBrokenN2        = brokenN2;

   int w1Min = MathMax(1, InpStairWarn1SidewaysMin);
   int w2Min = MathMax(w1Min + 1, InpStairWarn2SidewaysMin);
   int w3Min = MathMax(w2Min + 1, InpStairWarn3SidewaysMin);

   int newStage = stage;
   if(stage == 0 && (stallMin >= w1Min || reclaimedPrev || brokenN2))
   {
      newStage = brokenN2 ? 2 : 1; // Fast N-2 break jumps to W2 Safety SL immediately; W3 follows next bar
   }
   else if(stage == 1 && (stallMin >= w2Min || (reclaimedPrev && stallMin >= w1Min) || brokenN2))
   {
      newStage = 2;
   }
   else if(stage == 2 && (stallMin >= w3Min || brokenN2))
   {
      newStage = 3;
   }

   int mods = 0;
   if(newStage >= 2)
   {
      string wTag = StringFormat("%s-%s %dm", ladLbl, (brokenN2 ? "BRK" : "SDW"), stallMin);
      mods = StaircaseApplyWarn2SafetySL(targetOp, wTag);
   }

   if(isUpLadder)
   {
      g_stairHighWarnStage     = newStage;
      g_stairHighWarnStallMin  = stallMin;
      g_stairHighWarn2ModCount += mods;
   }
   else
   {
      g_stairLowWarnStage     = newStage;
      g_stairLowWarnStallMin  = stallMin;
      g_stairLowWarn2ModCount += mods;
   }

   if(newStage > stage)
   {
      if(newStage == 1)
         LogEAEvent("INFO", "STAIR_WARN_1",
                    StringFormat("W1 WATCH %s: %s ladder stalled %dm (reclaim=%s) | N=%d",
                                 sideLbl, ladLbl, stallMin, (reclaimedPrev ? "YES" : "NO"), cnt));
      else if(newStage == 2)
         LogEAEvent("WARN", "STAIR_WARN_2_SL",
                    StringFormat("W2 SAFETY SL %s: %s ladder stalled %dm (brkN2=%s) | %d order(s) modified",
                                 sideLbl, ladLbl, stallMin, (brokenN2 ? "YES" : "NO"), mods));
      else if(newStage == 3)
         LogEAEvent("WARN", "STAIR_WARN_3_ARMED",
                    StringFormat("W3 CLOSE<HALF %s: %s ladder stalled %dm (brkN2=%s) | monitoring <%.0f%% profit close",
                                 sideLbl, ladLbl, stallMin, (brokenN2 ? "YES" : "NO"), InpStaircaseRevLossProfitPct * 100.0));
   }
   return (newStage >= 3);
}

void MonitorStaircaseRevCloseSmallLoss()
{
   // LIVE 9062: PERMANENTLY DISABLED per user request
   g_stairRevLossStatus = "DISABLED";
   return;

   if(!InpEnableOvernightStaircaseGuard || !InpStaircaseEnableRevLossClose || IsStaircasePausedByActiveSpike())
      return;

   // LIVE 9061: Run W1/W2/W3 reversal loss monitor ONLY after staircase signal is OFF
   if(InpStaircaseRevLossOnlyWhenSignalOff && IsStaircaseSignalActive())
   {
      g_stairHighWarnStage     = 0;
      g_stairLowWarnStage      = 0;
      g_stairHighWarnStallMin  = 0;
      g_stairLowWarnStallMin   = 0;
      g_stairHighWarn2ModCount = 0;
      g_stairLowWarn2ModCount  = 0;
      g_stairRevLossStatus     = "WAIT STAIR OFF";
      return;
   }

   double pct = InpStaircaseRevLossProfitPct;
   if(pct <= 0.0 || pct > 1.0)
      pct = 0.50;

   SyncStaircaseRevLossDayState();

   datetime nowT = TimeCurrent();
   int revMinSteps = MathMax(2, InpStaircaseRevLossMinSteps);
   int sFlow       = GetStaircaseFlowDirection(revMinSteps);

   // Update W1 (Watch) -> W2 (Safety SL) -> W3 (Close < 50% profit) on both stopped/sideways ladders
   bool upBrokenN2 = false, dnBrokenN2 = false;
   bool upW3 = UpdateStaircaseSidewaysWarnStage(true,  nowT, revMinSteps, upBrokenN2);
   bool dnW3 = UpdateStaircaseSidewaysWarnStage(false, nowT, revMinSteps, dnBrokenN2);

   // Also allow confirmed opposite staircase flow (L2+ / H2+) to reach W3 directly (after Safety SL check)
   bool oppFlowDn = (!dnBrokenN2 && sFlow == -1 && g_stairLowCount  >= revMinSteps);
   bool oppFlowUp = (!upBrokenN2 && sFlow == 1  && g_stairHighCount >= revMinSteps);
   bool confDownRev = (upW3 || upBrokenN2 || oppFlowDn);
   bool confUpRev   = (dnW3 || dnBrokenN2 || oppFlowUp);

   // Prefer a broken N-2 ladder if both sides stalled; otherwise avoid ambiguous conflict
   if(confDownRev && confUpRev)
   {
      if(upBrokenN2 && !dnBrokenN2)      confUpRev = false;
      else if(dnBrokenN2 && !upBrokenN2) confDownRev = false;
      else
      {
         g_stairRevLossStatus = "CONFLICT";
         return;
      }
   }
   if(!confDownRev && !confUpRev)
   {
      int hiS = g_stairHighWarnStage, loS = g_stairLowWarnStage;
      if(hiS > 0 || loS > 0)
         g_stairRevLossStatus = StringFormat("W%d(B %dm)/W%d(S %dm)", hiS, g_stairHighWarnStallMin, loS, g_stairLowWarnStallMin);
      else
         g_stairRevLossStatus = "WATCH";
      return;
   }

   int cdSec = MathMax(0, InpStaircaseRevLossCooldownSec);
   if(cdSec > 0 && g_stairRevLossLastCloseTime > 0 && nowT >= g_stairRevLossLastCloseTime &&
      (nowT - g_stairRevLossLastCloseTime) < cdSec)
      return;

   int targetType = confDownRev ? OP_BUY : OP_SELL;
   bool hasOppLoser = false;
   for(int pre = OrdersTotal() - 1; pre >= 0; pre--)
   {
      if(!OrderSelect(pre, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != targetType)
         continue;
      string preCmt = OrderComment();
      if(!InpStaircaseRevLossIncludeSpike && (IsSpikeFallOrHikeOrderComment(preCmt) || StringFind(preCmt, "SPIKE", 0) >= 0))
         continue;
      if((OrderProfit() + OrderSwap() + OrderCommission()) < -0.01)
      {
         hasOppLoser = true;
         break;
      }
   }
   if(!hasOppLoser)
   {
      g_stairRevLossStatus = confDownRev ? "W3 DN (NO BUY LOSS)" : "W3 UP (NO SELL LOSS)";
      return;
   }

   double winsToday = 0.0, netToday = 0.0;
   GetTodayProfitCollectedStats(winsToday, netToday);

   // Effective collected profit before our reversal-loss spends; guarantees total spent stays < pct of BOTH wins & net
   double netPoolBefore = MathMax(0.0, netToday + g_stairRevLossSpentTodayUSD);
   double effProfit     = MathMin(winsToday, netPoolBefore);
   double maxBudget     = effProfit * pct;
   double remaining     = maxBudget - g_stairRevLossSpentTodayUSD;
   if(effProfit <= 0.0 || remaining <= 0.01)
   {
      g_stairRevLossStatus = StringFormat("W3 NO BUDGET (P=$%.2f)", effProfit);
      return;
   }

   // Pick the largest eligible opposite losing order whose |loss| is strictly < remaining (< half of profit collected)
   int      bestTkt   = -1;
   double   bestLots  = 0.0;
   double   bestLoss  = 0.0;
   datetime bestOpenT = 0;
   string   bestCmt   = "";

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != targetType)
         continue;

      string cmt = OrderComment();
      if(!InpStaircaseRevLossIncludeSpike && (IsSpikeFallOrHikeOrderComment(cmt) || StringFind(cmt, "SPIKE", 0) >= 0))
         continue;

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL >= -0.01)
         continue;
      double lossAbs = MathAbs(netPL);
      if(lossAbs >= remaining)
         continue;

      datetime openT = OrderOpenTime();
      if(bestTkt < 0 || lossAbs > bestLoss || (MathAbs(lossAbs - bestLoss) < 0.005 && openT < bestOpenT))
      {
         bestTkt   = OrderTicket();
         bestLots  = OrderLots();
         bestLoss  = lossAbs;
         bestOpenT = openT;
         bestCmt   = cmt;
      }
   }

   if(bestTkt <= 0)
   {
      g_stairRevLossStatus = StringFormat("W3 LOSS>=REM ($%.2f)", remaining);
      return;
   }

   string revTag = confDownRev
                   ? (upBrokenN2 ? StringFormat("W3 UP->DN BRK H%d", g_stairHighCount - 2)
                                 : (upW3 ? StringFormat("W3 UP SDW %dm", g_stairHighWarnStallMin) : StringFormat("W3 DN FLOW L%d", g_stairLowCount)))
                   : (dnBrokenN2 ? StringFormat("W3 DN->UP BRK L%d", g_stairLowCount - 2)
                                 : (dnW3 ? StringFormat("W3 DN SDW %dm", g_stairLowWarnStallMin) : StringFormat("W3 UP FLOW H%d", g_stairHighCount)));
   string sideStr = (targetType == OP_BUY) ? "BUY" : "SELL";
   string reason  = StringFormat("Staircase [%s]: %s loss -$%.2f < %.0f%% of profit collected ($%.2f, Rem=$%.2f)",
                                 revTag, sideStr, bestLoss, pct * 100.0, effProfit, remaining);

   if(SafeOrderCloseMarket(bestTkt, bestLots, Slippage, clrCrimson, "StairWarn3HalfProfitClose", reason))
   {
      double actualLoss = bestLoss;
      if(OrderSelect(bestTkt, SELECT_BY_TICKET, MODE_HISTORY))
      {
         double hPL = OrderProfit() + OrderSwap() + OrderCommission();
         if(hPL < 0.0)
            actualLoss = MathAbs(hPL);
      }
      g_stairRevLossSpentTodayUSD += actualLoss;
      g_stairRevLossClosedCount++;
      g_stairRevLossLastCloseTime = nowT;
      g_stairRevLossStatus = StringFormat("W3 CLS #%d -$%.2f", bestTkt, actualLoss);

      if(!IsTesting())
      {
         GlobalVariableSet(StaircaseRevLossGvKey("DAY"),   (double)g_stairRevLossDayKey);
         GlobalVariableSet(StaircaseRevLossGvKey("SPENT"), g_stairRevLossSpentTodayUSD);
         GlobalVariableSet(StaircaseRevLossGvKey("CNT"),   (double)g_stairRevLossClosedCount);
      }
      LogEAEvent("INFO", "STAIR_WARN_3_CLOSE",
                 StringFormat("#%d %s '%s' %.2fL closed -$%.2f | %s | SpentToday=$%.2f / Max=$%.2f",
                              bestTkt, sideStr, bestCmt, bestLots, actualLoss, revTag,
                              g_stairRevLossSpentTodayUSD, maxBudget));
   }
}

bool IsStaircaseLotGapWindowGST()
{
   if(!InpStaircaseLotGapOvernightOnly)
      return true;
   datetime dubaiNow = TimeCurrent() + (ServerToDubaiOffsetHours * 3600);
   int h = TimeHour(dubaiNow);
   int s = ((InpStaircaseLotGapStartHourGST % 24) + 24) % 24;
   int e = ((InpStaircaseLotGapEndHourGST   % 24) + 24) % 24;
   if(s == e)
      return true;
   if(s > e)
      return (h >= s || h < e);
   return (h >= s && h < e);
}

double GetOvernightStaircaseMaxLot(int orderType, string orderComment = "")
{
   if(!InpEnableOvernightStaircaseGuard || !IsOvernightStaircaseWindowGST() || !IsStaircaseLotGapWindowGST() || IsStaircasePausedByActiveSpike())
      return 0.0;
   if(InpStaircaseMaxLotFromN2 <= 0.0 || orderType < 0)
      return 0.0;
   // LIVE 9043: Apply staircase max-lot rule only while staircase signal is active
   if(!IsStaircaseSignalActive())
      return 0.0;

   int  minLotN = MathMax(1, InpStaircaseLotCapMinLevels);
   int  sFlow   = GetStaircaseFlowDirection(minLotN);
   bool isSell  = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   bool isBuy   = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);

   if(isSell && sFlow == -1)
      return InpStaircaseMaxLotFromN2;
   if(isBuy && sFlow == 1)
      return InpStaircaseMaxLotFromN2;

   return 0.0;
}

double GetOvernightStaircaseGapMultiplier(int orderType)
{
   if(!InpEnableOvernightStaircaseGuard || !IsOvernightStaircaseWindowGST() || !IsStaircaseLotGapWindowGST() || IsStaircasePausedByActiveSpike())
      return 1.0;
   if(InpStaircaseGapMultFromN2 <= 1.0 || orderType < 0)
      return 1.0;
   // LIVE 9043: Apply staircase 2x counter-trend gap rule only while staircase signal is active
   if(!IsStaircaseSignalActive())
      return 1.0;

   int  minGapN = MathMax(1, InpStaircaseLotCapMinLevels);
   int  sFlow   = GetStaircaseFlowDirection(minGapN);
   bool isSell  = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   bool isBuy   = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);

   // Counter-trend spacing protection:
   // - Active UP staircase   (sFlow == +1) -> 2x gap for SELL orders only
   // - Active DOWN staircase (sFlow == -1) -> 2x gap for BUY orders only
   if(isSell && sFlow == 1)
      return InpStaircaseGapMultFromN2;
   if(isBuy && sFlow == -1)
      return InpStaircaseGapMultFromN2;

   return 1.0;
}

// LIVE 8028/9043: Read ACTIVE staircase direction from previous steps (no EMA angle needed).
// Returns: -1 = active TOP->BOTTOM (unarmed/unblocked, Close[1] <= L(N-1)),
//          +1 = active BOTTOM->TOP (unarmed/unblocked, Close[1] >= H(N-1)),
//           0 = inactive/stalled/reclaimed/sideways.
int GetStaircaseFlowDirection(int minSteps = 2)
{
   if(!InpEnableOvernightStaircaseGuard || !IsOvernightStaircaseWindowGST() || IsStaircasePausedByActiveSpike())
      return 0;
   int req = (minSteps < 1) ? 1 : minSteps;
   bool downOk = (g_stairLowCount  >= req && !g_stairLowSellBlocked && !g_stairLowArmed &&
                  (g_stairLowCount < 2  || Close[1] <= g_stairLowPrices[g_stairLowCount - 2]));
   bool upOk   = (g_stairHighCount >= req && !g_stairHighBuyBlocked && !g_stairHighArmed &&
                  (g_stairHighCount < 2 || Close[1] >= g_stairHighPrices[g_stairHighCount - 2]));
   if(downOk && !upOk)
      return -1;
   if(upOk && !downOk)
      return 1;
   if(downOk && upOk)
   {
      if(g_stairLowLastPivotTime > g_stairHighLastPivotTime)  return -1;
      if(g_stairHighLastPivotTime > g_stairLowLastPivotTime) return 1;
      if(g_stairLowCount > g_stairHighCount)                 return -1;
      if(g_stairHighCount > g_stairLowCount)                 return 1;
   }
   return 0;
}

// LIVE 8040/9043: True when staircase signal is ACTIVE and STRONG in order direction (N >= minSteps)
bool IsStrongSameDirStaircase(bool isBuy, int minSteps = 3)
{
   if(!IsStaircaseSignalActive())
      return false;
   int req = (minSteps < 1) ? 1 : minSteps;
   int sFlow = GetStaircaseFlowDirection(req);
   if(isBuy)
      return (sFlow == 1 && g_stairHighCount >= req && !g_stairHighArmed && !g_stairHighBuyBlocked);
   return (sFlow == -1 && g_stairLowCount >= req && !g_stairLowArmed && !g_stairLowSellBlocked);
}

// LIVE 8029/9043: Shared staircase double-confirmation before blocking any BUY/SELL S&R, H-Line, Sweep, or Edge gate.
// Returns true (= DO NOT BLOCK) only when staircase signal is ACTIVE and confirms order flow.
bool IsStaircaseConfirmingBypassBlock(int orderType, string comment, string blockName)
{
   if(!IsStaircaseSignalActive())
      return false;
   if(!InpStaircaseDoubleConfirmAllBlocks && !InpPriorSrBypassOnStaircaseFlow)
      return false;
   if(blockName != "PRIOR_SR" && !InpStaircaseDoubleConfirmAllBlocks)
      return false;
   if(blockName == "PRIOR_SR" && !InpPriorSrBypassOnStaircaseFlow)
      return false;
   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);
   if(!isSell && !isBuy)
      return false;
   int sFlow = GetStaircaseFlowDirection(InpPriorSrStaircaseMinSteps);
   if((isSell && sFlow == -1) || (isBuy && sFlow == 1))
   {
      // LIVE 8032: Do NOT bypass S&R/H-line blocks while relaxing inside +/-$150 raw of an unbroken H-line ahead
      if(InpStaircaseUseHLineRelaxZone)
      {
         string rlTag = "";
         double rlLvl = 0.0;
         if(IsStaircaseRelaxingAtHLine(isBuy, rlTag, rlLvl))
            return false;
      }
      static datetime s_lastStairAnyBypassLog = 0;
      datetime btNow = TimeCurrent();
      if(s_lastStairAnyBypassLog == 0 || (btNow - s_lastStairAnyBypassLog) >= 60 || btNow < s_lastStairAnyBypassLog)
      {
         s_lastStairAnyBypassLog = btNow;
         PrintFormat(">>> [STAIRCASE DOUBLE-CONFIRM] %s '%s' bypassed '%s' | Flow=%s (L=%d, H=%d)",
                     (isSell ? "SELL" : "BUY"), comment, blockName,
                     (sFlow == -1 ? "TOP->BOTTOM" : "BOTTOM->TOP"),
                     g_stairLowCount, g_stairHighCount);
      }
      return true;
   }
   return false;
}

// LIVE 8031 Opt #2: Block counter-staircase chasing entries (incl. SSL_SPIKE if enabled).
// Exempts reversal, sideways, range-revisit, stuck-opposite, V, T3, M7, interval & recovery orders.
bool IsBlockedByCounterStaircaseFlow(int orderType, string comment)
{
   if(!InpEnableOvernightStaircaseGuard || !InpStaircaseBlockCounterTrendOrders)
      return false;
   bool sigActive      = IsStaircaseSignalActive();
   bool lowChUnbroken  = (InpStaircaseBlockCounterUntilYellowBreak && !IsStaircasePausedByActiveSpike() &&
                          IsOvernightStaircaseWindowGST() && Bars >= 5 &&
                          g_stairLowCount >= 2 && g_stairLowBreakLvl > 0.0 && Close[1] <= g_stairLowBreakLvl);
   bool highChUnbroken = (InpStaircaseBlockCounterUntilYellowBreak && !IsStaircasePausedByActiveSpike() &&
                          IsOvernightStaircaseWindowGST() && Bars >= 5 &&
                          g_stairHighCount >= 2 && g_stairHighBreakLvl > 0.0 && Close[1] >= g_stairHighBreakLvl);
   if(!sigActive && !lowChUnbroken && !highChUnbroken)
      return false;
   if(InpEmaExtExemptExclusiveGates && IsEmaExtremeOrderComment(comment))
      return false;
   if(IsSslIntervalPendingComment(comment) || IsAnyRecoveryOrder(0, comment) ||
      StringFind(comment, "STAIR_REVH_", 0) == 0 ||
      StringFind(comment, "SPK_REV_", 0) == 0 || StringFind(comment, "RNGREV_", 0) == 0 ||
      StringFind(comment, "SDW_", 0) == 0 || StringFind(comment, "STKOPP_", 0) == 0 ||
      StringFind(comment, "V_BUY_", 0) == 0 || StringFind(comment, "V_SELL_", 0) == 0 ||
      StringFind(comment, "T3_", 0) == 0 || StringFind(comment, "M7_", 0) == 0)
      return false;
   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);
   if(!isSell && !isBuy)
      return false;

   bool isSpk = (IsSpikeFallOrHikeOrderComment(comment) || StringFind(comment, "SPIKE", 0) >= 0);
   if(isSpk)
   {
      if(!sigActive || !InpStaircaseBlockCounterSpikeToo)
         return false;
      // LIVE 9018: Allow the FIRST spike order in the wave; block from the 2nd spike order onwards!
      int baseSpkType = isBuy ? OP_BUY : OP_SELL;
      int activeSpk   = CountActiveSpikeMarketOrders(baseSpkType);
      bool sameWave   = (s_spikeLifecycleState == 1 && s_lastSpikeSignalDir == (isBuy ? 1 : -1));
      int spkWaveCnt  = (activeSpk == 0 && !sameWave)
                        ? 0
                        : MathMax(activeSpk, (isBuy ? g_spikeWaveOrderCountBuy : g_spikeWaveOrderCountSell));
      if(spkWaveCnt <= 0)
         return false;
   }

   if(sigActive)
   {
      int sFlow = GetStaircaseFlowDirection(InpStaircaseCounterBlockMinSteps);
      if((isBuy && sFlow == -1) || (isSell && sFlow == 1))
      {
         string side = isBuy ? "BUY" : "SELL";
         string dirTxt = (sFlow == -1) ? "TOP->BOTTOM" : "BOTTOM->TOP";
         string reason = StringFormat("Staircase moving %s (L=%d, H=%d) -> counter-flow %s blocked '%s'",
                                      dirTxt, g_stairLowCount, g_stairHighCount, side, comment);
         RecordLastOrderCreationBlock(side + " BLOCKED | COUNTER STAIRCASE FLOW", reason, orderType, comment);
         return true;
      }
   }

   // LIVE 1025: Keep blocking regular counter-trend entries (e.g. SSL Long/Short) even when armed,
   // until Close[1] actually breaks the yellow BRK>/BRK< outer line.
   if(lowChUnbroken || highChUnbroken)
   {
      int chDir = 0;
      if(lowChUnbroken && !highChUnbroken)
         chDir = -1;
      else if(highChUnbroken && !lowChUnbroken)
         chDir = 1;
      else
         chDir = (g_stairLowCount >= g_stairHighCount) ? -1 : 1;

      if((isBuy && chDir == -1) || (isSell && chDir == 1))
      {
         string side   = isBuy ? "BUY" : "SELL";
         string chTag  = (chDir == -1) ? "DN-STAIR" : "UP-STAIR";
         string reason = (chDir == -1)
                         ? StringFormat("Unbroken L%d down-stair (Close[1]=%.2f <= BRK>%.2f | Armed=%s) -> %s blocked '%s'",
                                        g_stairLowCount, Close[1], g_stairLowBreakLvl, (g_stairLowArmed ? "YES" : "NO"), side, comment)
                         : StringFormat("Unbroken H%d up-stair (Close[1]=%.2f >= BRK<%.2f | Armed=%s) -> %s blocked '%s'",
                                        g_stairHighCount, Close[1], g_stairHighBreakLvl, (g_stairHighArmed ? "YES" : "NO"), side, comment);
         if(isBuy) g_stairBuyBlockHits++;
         else      g_stairSellBlockHits++;
         RecordLastOrderCreationBlock(side + " BLOCKED | UNBROKEN " + chTag, reason, orderType, comment);
         return true;
      }
   }
   return false;
}

// LIVE 9019: Confirm Range Revisit reversal (RNGREV_BUY / RNGREV_SELL) using staircase structure.
// Fail-open when staircase guard is disabled, outside window, or paused by active Spike.
// For BUY  (after E-LOW/L-LOW):  LOW ladder L(N>=req) reclaimed L(N-1) live (Close[1] > L(N-1))
//                                OR active un-reversed HIGH ladder H(N>=req) is stepping up (not broken below L(N)).
// For SELL (after E-HIGH/H-HIGH): HIGH ladder H(N>=req) broke below H(N-1) live (Close[1] < H(N-1))
//                                OR active un-reversed LOW ladder L(N>=req) is stepping down (not broken above H(N)).
bool IsStaircaseConfirmingRngRevReversal(bool isBuy, int minSteps, string &outReason)
{
   outReason = "";
   if(!InpEnableOvernightStaircaseGuard || !IsOvernightStaircaseWindowGST() || IsStaircasePausedByActiveSpike())
   {
      outReason = "staircase off/paused (fail-open)";
      return true;
   }
   int req = (minSteps < 2) ? 2 : minSteps;
   if(isBuy)
   {
      bool lowBrokenDown = (g_stairLowCount >= 1 && Close[1] < g_stairLowPrices[g_stairLowCount - 1]);
      if(lowBrokenDown)
      {
         outReason = StringFormat("LOW L%d broken down (Close[1]=%.2f < %.2f)",
                                  g_stairLowCount, Close[1], g_stairLowPrices[g_stairLowCount - 1]);
         return false;
      }
      if(g_stairLowCount >= req && Close[1] > g_stairLowPrices[g_stairLowCount - 2])
      {
         outReason = StringFormat("L%d reclaimed L%d (Close[1]=%.2f > %.2f)",
                                  g_stairLowCount, g_stairLowCount - 1,
                                  Close[1], g_stairLowPrices[g_stairLowCount - 2]);
         return true;
      }
      bool upActive = (g_stairHighCount >= req && !g_stairHighArmed && !g_stairHighBuyBlocked &&
                       (g_stairLowCount < req || g_stairHighLastPivotTime >= g_stairLowLastPivotTime));
      if(upActive)
      {
         outReason = StringFormat("UP ladder H%d active", g_stairHighCount);
         return true;
      }
      if(g_stairLowCount >= req)
         outReason = StringFormat("L%d not reclaimed L%d yet (Close[1]=%.2f <= %.2f)",
                                  g_stairLowCount, g_stairLowCount - 1,
                                  Close[1], g_stairLowPrices[g_stairLowCount - 2]);
      else
         outReason = StringFormat("no staircase reverse yet (L=%d, H=%d < %d)",
                                  g_stairLowCount, g_stairHighCount, req);
      return false;
   }

   bool highBrokenUp = (g_stairHighCount >= 1 && Close[1] > g_stairHighPrices[g_stairHighCount - 1]);
   if(highBrokenUp)
   {
      outReason = StringFormat("HIGH H%d broken up (Close[1]=%.2f > %.2f)",
                               g_stairHighCount, Close[1], g_stairHighPrices[g_stairHighCount - 1]);
      return false;
   }
   if(g_stairHighCount >= req && Close[1] < g_stairHighPrices[g_stairHighCount - 2])
   {
      outReason = StringFormat("H%d broke H%d (Close[1]=%.2f < %.2f)",
                               g_stairHighCount, g_stairHighCount - 1,
                               Close[1], g_stairHighPrices[g_stairHighCount - 2]);
      return true;
   }
   bool dnActive = (g_stairLowCount >= req && !g_stairLowArmed && !g_stairLowSellBlocked &&
                    (g_stairHighCount < req || g_stairLowLastPivotTime >= g_stairHighLastPivotTime));
   if(dnActive)
   {
      outReason = StringFormat("DN ladder L%d active", g_stairLowCount);
      return true;
   }
   if(g_stairHighCount >= req)
      outReason = StringFormat("H%d not broken H%d yet (Close[1]=%.2f >= %.2f)",
                               g_stairHighCount, g_stairHighCount - 1,
                               Close[1], g_stairHighPrices[g_stairHighCount - 2]);
   else
      outReason = StringFormat("no staircase reverse yet (L=%d, H=%d < %d)",
                               g_stairLowCount, g_stairHighCount, req);
   return false;
}

// LIVE 9032: When live price enters +/-$100 raw of L1 or H1, protect equity on ALL open non-Spike
// winning orders (incl. STAIR_*) by locking SL at live +/-$50 raw (or OpenPrice BE if closer).
// Never widens SL and never places SL on the loss side.
void ProtectOrdersNearL1H1()
{
   if(!InpEnableOvernightStaircaseGuard || !InpStairL1H1ProtectEnabled || InpStairL1H1ProtectRangeRaw <= 0.0)
      return;
   if(!IsOvernightStaircaseWindowGST() || IsStaircasePausedByActiveSpike())
      return;
   if(g_stairLowCount < 1 && g_stairHighCount < 1)
      return;

   RefreshRates();
   double midPx    = (Bid + Ask) * 0.5;
   double rangeRaw = InpStairL1H1ProtectRangeRaw;
   string hitTag   = "";
   double hitLvl   = 0.0;
   double bestDist = DBL_MAX;

   if(g_stairLowCount >= 1 && g_stairLowPrices[0] > 0.0)
   {
      double dL = MathAbs(midPx - g_stairLowPrices[0]);
      if(dL <= rangeRaw && dL < bestDist)
      {
         bestDist = dL;
         hitTag   = "L1";
         hitLvl   = g_stairLowPrices[0];
      }
   }
   if(g_stairHighCount >= 1 && g_stairHighPrices[0] > 0.0)
   {
      double dH = MathAbs(midPx - g_stairHighPrices[0]);
      if(dH <= rangeRaw && dH < bestDist)
      {
         bestDist = dH;
         hitTag   = "H1";
         hitLvl   = g_stairHighPrices[0];
      }
   }
   if(hitTag == "")
      return;

   double minStopDist = GetRequiredStopDistance();
   if(minStopDist < Point * 10.0)
      minStopDist = Point * 10.0;
   double lockGap    = MathMax(minStopDist, InpStairL1H1ProtectSLGapRaw);
   double improveEps = Point * 5.0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int ot = OrderType();
      if(ot != OP_BUY && ot != OP_SELL)
         continue;

      string oCmt = OrderComment();
      if(IsSpikeIndependentForStaircaseGate(oCmt))
         continue;

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL <= 0.0)
         continue;

      int    tkt    = OrderTicket();
      double openPx = OrderOpenPrice();
      double curSL  = OrderStopLoss();
      double curTP  = OrderTakeProfit();
      double newSL  = 0.0;
      string lockKind = "";

      if(ot == OP_BUY)
      {
         if(Bid <= openPx)
            continue;
         double candLive = NormalizeDouble(Bid - lockGap, Digits);
         if(candLive >= openPx)
         {
            newSL    = candLive;
            lockKind = StringFormat("Live-$%.0f", lockGap);
         }
         else if((Bid - openPx) >= minStopDist)
         {
            newSL    = NormalizeDouble(openPx, Digits);
            lockKind = "BE";
         }
         else
            continue;

         if((Bid - newSL) < minStopDist)
            continue;
         if(curSL > 0.0 && newSL <= curSL + improveEps)
            continue;
      }
      else
      {
         if(Ask >= openPx)
            continue;
         double candLive = NormalizeDouble(Ask + lockGap, Digits);
         if(candLive <= openPx)
         {
            newSL    = candLive;
            lockKind = StringFormat("Live+$%.0f", lockGap);
         }
         else if((openPx - Ask) >= minStopDist)
         {
            newSL    = NormalizeDouble(openPx, Digits);
            lockKind = "BE";
         }
         else
            continue;

         if((newSL - Ask) < minStopDist)
            continue;
         if(curSL > 0.0 && newSL >= curSL - improveEps)
            continue;
      }

      string reason = StringFormat("Near %s %.2f (Dist=$%.0f <= $%.0f): protect equity %s (PL=+$%.2f)",
                                   hitTag, hitLvl, bestDist, rangeRaw, lockKind, netPL);
      if(SafeOrderModify(tkt, openPx, newSL, curTP, 0, (ot == OP_BUY ? clrAqua : clrMagenta),
                         "StairL1H1ProtectSL", reason))
      {
         PrintFormat(">>> [L1/H1 PROTECT SL] #%d %s (%s) SL -> %s | %s",
                     tkt, (ot == OP_BUY ? "BUY" : "SELL"), oCmt, DoubleToString(newSL, Digits), reason);
      }
   }
}

// LIVE 9031: Spike orders are ALWAYS independent and bypass Staircase-only / Staircase-active gating.
bool IsSpikeIndependentForStaircaseGate(string comment)
{
   return (StringFind(comment, "SPIKE") >= 0 ||
           StringFind(comment, "SPK_REV_", 0) == 0 ||
           StringFind(comment, "M7_", 0) == 0 ||
           IsSpikeFallOrHikeOrderComment(comment));
}

// LIVE 1005: True while inside the N-minute (default 60m = 1h) post-SPIKE_END cooldown blocking new STAIR_* orders
bool IsStaircaseOrdersBlockedPostSpike(int &outRemainMin)
{
   outRemainMin = 0;
   if(InpStaircaseBlockAfterSpikeMinutes <= 0 || s_lastSpikeEndTime <= 0)
      return false;
   datetime nowT = TimeCurrent();
   if(nowT < s_lastSpikeEndTime)
      return false;
   int elapsedSec = (int)(nowT - s_lastSpikeEndTime);
   int limitSec   = InpStaircaseBlockAfterSpikeMinutes * 60;
   if(elapsedSec >= limitSec)
      return false;
   outRemainMin = (int)MathCeil((limitSec - elapsedSec) / 60.0);
   return true;
}

// LIVE 9031: True while a directional staircase signal is actively running (not armed/blocked/reclaimed past N-1, not Spike-paused).
bool IsStaircaseSignalActive()
{
   if(!InpEnableOvernightStaircaseGuard || !IsOvernightStaircaseWindowGST() || IsStaircasePausedByActiveSpike())
      return false;
   int remPostSpk = 0;
   if(IsStaircaseOrdersBlockedPostSpike(remPostSpk))
      return false;
   int minSteps = MathMax(2, InpStaircaseOrderMinSteps);
   int sFlow    = GetStaircaseFlowDirection(minSteps);
   if(sFlow == 0)
      return false;
   bool isUp    = (sFlow == 1);
   int  cnt     = isUp ? g_stairHighCount : g_stairLowCount;
   bool armed   = isUp ? g_stairHighArmed : g_stairLowArmed;
   bool blocked = isUp ? g_stairHighBuyBlocked : g_stairLowSellBlocked;
   if(cnt < minSteps || armed || blocked)
      return false;
   if(isUp && Close[1] < g_stairHighPrices[cnt - 2])
      return false;
   if(!isUp && Close[1] > g_stairLowPrices[cnt - 2])
      return false;
   // LIVE 9041: Prevent deadlock if max-level cap is manually enabled OR active direction is blocked by STRONG COUNTER EMA
   if(InpStaircaseStopOrdersAtMaxLevels && cnt >= STAIR_MAX_LEVELS)
      return false;
   if(InpBlockCounterStrongEmaEntries && InpBlockCounterStrongEmaAngleDeg > 0.0)
   {
      double ang30 = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
      if((isUp  && EMADirection == -1 && ang30 <= -InpBlockCounterStrongEmaAngleDeg) ||
         (!isUp && EMADirection ==  1 && ang30 >=  InpBlockCounterStrongEmaAngleDeg))
         return false;
   }
   return true;
}

// LIVE 9020/9031: Master gate for Staircase exclusivity.
//   - Spike orders are ALWAYS allowed (independent, open anytime).
//   - When InpStaircaseOnlyOrders=true: ONLY STAIR_* + Spike open.
//   - When InpStaircaseExclusiveWhenActive=true & IsStaircaseSignalActive(): ONLY STAIR_* + Spike open;
//     when no staircase signal is active, other orders open normally.
bool IsAllowedInStaircaseOnlyMode(string comment, string createCaller = "")
{
   if(IsSpikeIndependentForStaircaseGate(comment))
      return true;
   if(InpEmaExtExemptExclusiveGates && IsEmaExtremeOrderComment(comment))
      return true;
   bool isStairOrd = (StringFind(comment, "STAIR_", 0) == 0 &&
                      (createCaller == "" || createCaller == "StaircaseStepOrders" || createCaller == "StaircaseRevHomeOptB"));
   if(InpStaircaseOnlyOrders)
      return isStairOrd;
   if(InpStaircaseExclusiveWhenActive && IsStaircaseSignalActive())
      return isStairOrd;
   return true;
}

bool IsBlockedByOvernightStaircase(int orderType, string comment)
{
   if(!InpEnableOvernightStaircaseGuard || !InpStaircaseEnableN2BlockAndSLLock || !IsOvernightStaircaseWindowGST() || IsStaircasePausedByActiveSpike())
      return false;
   if(InpEmaExtExemptExclusiveGates && IsEmaExtremeOrderComment(comment))
      return false;

   // Exempt SPIKE_*, SPK_REV_*, M7_*, and SSL 30MIN/60MIN interval pendings
   if(IsSslIntervalPendingComment(comment) || IsSpikeFallOrHikeOrderComment(comment) ||
      StringFind(comment, "SPIKE", 0) >= 0 || StringFind(comment, "SPK_REV_", 0) == 0 ||
      StringFind(comment, "M7_", 0) == 0)
      return false;

   bool isSell = (orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT);
   bool isBuy  = (orderType == OP_BUY  || orderType == OP_BUYSTOP  || orderType == OP_BUYLIMIT);

   if(isSell && g_stairLowSellBlocked && g_stairLowCount >= 3)
   {
      g_stairSellBlockHits++;
      string reason = StringFormat("Overnight staircase (%02d:00-%02d:00 GST): reclaimed L%d (%.2f) & L%d (%.2f) above L%d (%.2f)",
                                   InpStaircaseStartHourGST, InpStaircaseEndHourGST,
                                   g_stairLowCount - 1, g_stairLowPrices[g_stairLowCount - 2],
                                   g_stairLowCount - 2, g_stairLowPrices[g_stairLowCount - 3],
                                   g_stairLowCount, g_stairLowPrices[g_stairLowCount - 1]);
      RecordLastOrderCreationBlock("SELL BLOCKED | STAIRCASE L(N-2) RECLAIM", reason, orderType, comment);
      return true;
   }
   if(isBuy && g_stairHighBuyBlocked && g_stairHighCount >= 3)
   {
      g_stairBuyBlockHits++;
      string reason = StringFormat("Overnight staircase (%02d:00-%02d:00 GST): dropped below H%d (%.2f) & H%d (%.2f) under H%d (%.2f)",
                                   InpStaircaseStartHourGST, InpStaircaseEndHourGST,
                                   g_stairHighCount - 1, g_stairHighPrices[g_stairHighCount - 2],
                                   g_stairHighCount - 2, g_stairHighPrices[g_stairHighCount - 3],
                                   g_stairHighCount, g_stairHighPrices[g_stairHighCount - 1]);
      RecordLastOrderCreationBlock("BUY BLOCKED | STAIRCASE H(N-2) RECLAIM", reason, orderType, comment);
      return true;
   }
   return false;
}

#endif
