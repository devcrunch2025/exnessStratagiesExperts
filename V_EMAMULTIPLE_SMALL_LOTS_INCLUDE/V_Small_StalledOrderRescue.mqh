//+------------------------------------------------------------------+
//| V_Small_StalledOrderRescue.mqh                                   |
//| 3-Layer Zero-Loss Stalled Order Rescue (ALL market order types)  |
//|                                                                  |
//| Monitors every open OP_BUY / OP_SELL order (incl. SSL Long/Short)|
//| whose SL is still untouched/on the loss side and max favorable   |
//| move has not yet reached $200 raw:                               |
//|  - Layer 2 (Half-Step BE Lock): Age >= 30m & Fav >= $100 raw     |
//|    (net >= +$0.05) -> Move SL to Open +/- $15 raw (strict profit)|
//|  - Layer 1 (Bounce-to-BE Exit): (Age >= 30m OR MaxAdv >= $250)   |
//|    & Fav >= $15 raw & net >= +$0.05 -> Close at small profit     |
//|    (never closes any single order in loss in Layer 1 or Layer 2) |
//|  - Layer 3 (Winner-Offset Pair Close): Age >= 60m & net < 0      |
//|    -> Pair oldest/worst stalled loser with open winner(s) once   |
//|       combined net >= +$0.50 * mult. Closes winner(s) FIRST and  |
//|       checks realized winner profit + live loser PL >= minPairNet|
//|       before closing the loser ticket.                           |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_STALLED_ORDER_RESCUE_MQH__
#define __V_SMALL_STALLED_ORDER_RESCUE_MQH__

int      g_srTickets[];
double   g_srMaxFav[];
double   g_srMaxAdv[];
datetime g_srLastPairCloseTime = 0;

int      g_srL1CloseCount = 0;
int      g_srL2LockCount  = 0;
int      g_srL3PairCount  = 0;
double   g_srL3NetBooked  = 0.0;

void ResetStalledOrderRescueState()
  {
   ArrayResize(g_srTickets, 0);
   ArrayResize(g_srMaxFav, 0);
   ArrayResize(g_srMaxAdv, 0);
   g_srLastPairCloseTime = 0;
   g_srL1CloseCount      = 0;
   g_srL2LockCount       = 0;
   g_srL3PairCount       = 0;
   g_srL3NetBooked       = 0.0;
  }

int StalledRescueFindOrAddTicket(int ticket, double favRaw, double advRaw)
  {
   int n = ArraySize(g_srTickets);
   for(int i = 0; i < n; i++)
     {
      if(g_srTickets[i] == ticket)
        {
         if(favRaw > g_srMaxFav[i])
            g_srMaxFav[i] = favRaw;
         if(advRaw > g_srMaxAdv[i])
            g_srMaxAdv[i] = advRaw;
         return i;
        }
     }
   ArrayResize(g_srTickets, n + 1);
   ArrayResize(g_srMaxFav, n + 1);
   ArrayResize(g_srMaxAdv, n + 1);
   g_srTickets[n] = ticket;
   g_srMaxFav[n]  = MathMax(0.0, favRaw);
   g_srMaxAdv[n]  = MathMax(0.0, advRaw);
   return n;
  }

void StalledRescuePruneClosedTickets(const int &openTickets[])
  {
   int openCnt = ArraySize(openTickets);
   int curCnt  = ArraySize(g_srTickets);
   int keep    = 0;
   for(int i = 0; i < curCnt; i++)
     {
      bool stillOpen = false;
      for(int j = 0; j < openCnt; j++)
        {
         if(g_srTickets[i] == openTickets[j])
           {
            stillOpen = true;
            break;
           }
        }
      if(stillOpen)
        {
         if(keep != i)
           {
            g_srTickets[keep] = g_srTickets[i];
            g_srMaxFav[keep]  = g_srMaxFav[i];
            g_srMaxAdv[keep]  = g_srMaxAdv[i];
           }
         keep++;
        }
     }
   if(keep != curCnt)
     {
      ArrayResize(g_srTickets, keep);
      ArrayResize(g_srMaxFav, keep);
      ArrayResize(g_srMaxAdv, keep);
     }
  }

bool IsStalledRescueExcludedSpikeOrder(string cmt)
  {
   return (IsSpikeFallOrHikeOrderComment(cmt) ||
           StringFind(cmt, "SPK_REV_", 0) == 0 ||
           StringFind(cmt, "M7_", 0) == 0);
  }

bool IsStalledRescueSLOnLossSide(int orderType, double openPrice, double curSL)
  {
   if(curSL <= 0.0)
      return true;
   if(orderType == OP_BUY)
      return (curSL < openPrice - Point * 0.5);
   if(orderType == OP_SELL)
      return (curSL > openPrice + Point * 0.5);
   return false;
  }

double GetOrderRealizedNetPLFromHistory(int ticket, double fallbackPL)
  {
   if(ticket > 0 && OrderSelect(ticket, SELECT_BY_TICKET, MODE_HISTORY) && OrderCloseTime() > 0)
      return (OrderProfit() + OrderSwap() + OrderCommission());
   return fallbackPL;
  }

void ManageStalledOrderZeroLossRescue()
  {
   if(!InpEnableStalledOrderRescue)
      return;
   if(!IsConnected() || TradeOperationFailedThisTick)
      return;
   if(GetTotalEAOrders() <= 0)
     {
      if(ArraySize(g_srTickets) > 0)
        {
         ArrayResize(g_srTickets, 0);
         ArrayResize(g_srMaxFav, 0);
         ArrayResize(g_srMaxAdv, 0);
        }
      return;
     }

   RefreshRates();
   datetime nowT       = TimeCurrent();
   double   minStop    = MathMax(Point * 10.0, GetRequiredStopDistance());
   double   ladderCap  = MathMax(150.0, InpStalledRescueMaxPriorFavRaw);
   double   beOffset   = MathMax(5.0, InpStalledRescueBELockOffsetRaw);
   double   minBounce  = MathMax(0.01, InpStalledRescueMinBounceProfitUSD);
   double   l2Trigger  = MathMax(beOffset + 10.0, InpStalledRescueL2TriggerFavRaw);
   double   l1DipArm   = MathMax(50.0, InpStalledRescueL1ArmDipRaw);
   int      l1AgeSec   = MathMax(0, InpStalledRescueL1MinAgeMin) * 60;
   int      l2AgeSec   = MathMax(0, InpStalledRescueL2MinAgeMin) * 60;
   int      l3AgeSec   = MathMax(0, InpStalledRescueL3MinAgeMin) * 60;
   int      mult       = (balancelomultipler > 0) ? balancelomultipler : 1;
   double   minPairNet = MathMax(0.10, InpStalledRescueL3PairMinNetUSD) * mult;

   // Snapshot pass: track excursions & collect candidates (safe from OrdersTotal mutation)
   int    openTkts[];
   int    l1Tkts[];
   double l1Lots[];
   double l1PL[];
   double l1Fav[];
   double l1MaxAdv[];
   int    l1Age[];
   int    l2Tkts[];
   double l2Open[];
   double l2SL[];
   double l2TP[];
   int    l2Type[];
   double l2Fav[];
   double l2PL[];
   int    l2Age[];

   int      stalledLoserTkt  = -1;
   datetime stalledLoserOpen = 0;
   double   stalledLoserPL   = 0.0;
   string   stalledLoserCmt  = "";

   int    winTkts[];
   double winPL[];
   double winLots[];
   string winCmt[];

   ArrayResize(openTkts, 0);
   ArrayResize(l1Tkts, 0);  ArrayResize(l1Lots, 0); ArrayResize(l1PL, 0);
   ArrayResize(l1Fav, 0);   ArrayResize(l1MaxAdv, 0); ArrayResize(l1Age, 0);
   ArrayResize(l2Tkts, 0);  ArrayResize(l2Open, 0); ArrayResize(l2SL, 0);
   ArrayResize(l2TP, 0);    ArrayResize(l2Type, 0); ArrayResize(l2Fav, 0);
   ArrayResize(l2PL, 0);    ArrayResize(l2Age, 0);
   ArrayResize(winTkts, 0); ArrayResize(winPL, 0);  ArrayResize(winLots, 0); ArrayResize(winCmt, 0);

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int tType = OrderType();
      if(tType != OP_BUY && tType != OP_SELL)
         continue;

      int      tkt     = OrderTicket();
      double   openPx  = OrderOpenPrice();
      double   curSL   = OrderStopLoss();
      double   curTP   = OrderTakeProfit();
      double   lots    = OrderLots();
      datetime openT   = OrderOpenTime();
      string   cmt     = OrderComment();
      double   livePx  = (tType == OP_BUY) ? Bid : Ask;
      double   moveRaw = (tType == OP_BUY) ? (livePx - openPx) : (openPx - livePx);
      double   favRaw  = (moveRaw > 0.0) ? moveRaw : 0.0;
      double   advRaw  = (moveRaw < 0.0) ? -moveRaw : 0.0;
      double   netPL   = OrderProfit() + OrderSwap() + OrderCommission();
      int      ageSec  = (nowT > openT) ? (int)(nowT - openT) : 0;

      int oSz = ArraySize(openTkts);
      ArrayResize(openTkts, oSz + 1);
      openTkts[oSz] = tkt;

      // Exclude all Spike family orders (SPIKE/FALL/HIKE/RISE/SPK_REV_/M7_) from L1, L2, and L3 (including L3 winner pool)
      if(IsStalledRescueExcludedSpikeOrder(cmt))
         continue;
      // LIVE 9007: Exempt STKOPP_* rescue hedges from L1/L2/L3 (keeps hedge alive to offset stuck parent)
      if(InpPriorSrExemptStuckOppHedge && StringFind(cmt, "STKOPP_") >= 0)
         continue;

      int idx    = StalledRescueFindOrAddTicket(tkt, favRaw, advRaw);
      double mFav = g_srMaxFav[idx];
      double mAdv = g_srMaxAdv[idx];

      // Collect profitable tickets for Layer 3 winner-offset pool (any open order with netPL > 0)
      if(InpStalledRescueEnableLayer3 && netPL > 0.0)
        {
         int wSz = ArraySize(winTkts);
         ArrayResize(winTkts, wSz + 1);
         ArrayResize(winPL, wSz + 1);
         ArrayResize(winLots, wSz + 1);
         ArrayResize(winCmt, wSz + 1);
         winTkts[wSz] = tkt;
         winPL[wSz]   = netPL;
         winLots[wSz] = lots;
         winCmt[wSz]  = cmt;
        }

      // Layers 1, 2, 3 target strictly orders whose SL is still untouched/on the loss side and maxFav < $200
      if(!IsStalledRescueSLOnLossSide(tType, openPx, curSL))
         continue;
      if(mFav >= ladderCap)
         continue;

      // Layer 2 runs before Layer 1 when fav >= $100 so strong bounces lock BE+$15 and keep upside
      if(InpStalledRescueEnableLayer2 && ageSec >= l2AgeSec && favRaw >= l2Trigger && netPL >= minBounce)
        {
         int k = ArraySize(l2Tkts);
         ArrayResize(l2Tkts, k + 1); ArrayResize(l2Open, k + 1); ArrayResize(l2SL, k + 1);
         ArrayResize(l2TP, k + 1);   ArrayResize(l2Type, k + 1); ArrayResize(l2Fav, k + 1);
         ArrayResize(l2PL, k + 1);   ArrayResize(l2Age, k + 1);
         l2Tkts[k] = tkt;  l2Open[k] = openPx; l2SL[k] = curSL; l2TP[k] = curTP;
         l2Type[k] = tType; l2Fav[k] = favRaw; l2PL[k] = netPL; l2Age[k] = ageSec;
         continue;
        }

      // Layer 1: Bounce-to-BE Exit — ONLY when strictly profitable (netPL >= +$0.05), never closes solo in loss
      bool l1Armed = (ageSec >= l1AgeSec || mAdv >= l1DipArm);
      if(InpStalledRescueEnableLayer1 && l1Armed && favRaw >= beOffset && favRaw < l2Trigger && netPL >= minBounce)
        {
         int k = ArraySize(l1Tkts);
         ArrayResize(l1Tkts, k + 1); ArrayResize(l1Lots, k + 1); ArrayResize(l1PL, k + 1);
         ArrayResize(l1Fav, k + 1);  ArrayResize(l1MaxAdv, k + 1); ArrayResize(l1Age, k + 1);
         l1Tkts[k] = tkt; l1Lots[k] = lots; l1PL[k] = netPL;
         l1Fav[k] = favRaw; l1MaxAdv[k] = mAdv; l1Age[k] = ageSec;
         continue;
        }

      // Layer 3 candidate: oldest stalled losing order (tie-break: deeper loss)
      if(InpStalledRescueEnableLayer3 && ageSec >= l3AgeSec && netPL < 0.0)
        {
         if(stalledLoserTkt < 0 ||
            openT < stalledLoserOpen ||
            (openT == stalledLoserOpen && netPL < stalledLoserPL))
           {
            stalledLoserTkt  = tkt;
            stalledLoserOpen = openT;
            stalledLoserPL   = netPL;
            stalledLoserCmt  = cmt;
           }
        }
     }

   StalledRescuePruneClosedTickets(openTkts);

   // Execute Layers 1, 2, and 3 only when open market order count > 5 (6+ open orders)
   // Excursion tracking above still runs so maxFav/maxAdv are accurate when count crosses > 5
   if(ArraySize(openTkts) <= MathMax(0, InpStalledRescueMinOpenOrders))
      return;

   // --- Execute Layer 2: Half-Step BE Lock ($100 -> SL = Open +/- $15) ---
   for(int i = 0; i < ArraySize(l2Tkts); i++)
     {
      int    tkt    = l2Tkts[i];
      int    tType  = l2Type[i];
      double openPx = l2Open[i];
      double curSL  = l2SL[i];
      double targetSL = (tType == OP_BUY)
                        ? NormalizeDouble(openPx + beOffset, Digits)
                        : NormalizeDouble(openPx - beOffset, Digits);

      bool validDist = (tType == OP_BUY) ? ((Bid - targetSL) >= minStop) : ((targetSL - Ask) >= minStop);
      if(!validDist)
         continue;
      bool improves = (tType == OP_BUY)
                      ? (curSL <= 0.0 || targetSL > curSL + Point)
                      : (curSL <= 0.0 || targetSL < curSL - Point);
      if(!improves)
         continue;

      string reason = StringFormat("Stalled L2 BE lock +$%.0f (Age=%dm Fav=$%.0f PL=+$%.2f)",
                                   beOffset, l2Age[i] / 60, l2Fav[i], l2PL[i]);
      if(SafeOrderModify(tkt, openPx, targetSL, l2TP[i], 0, clrAqua, "StalledRescueL2BELock", reason))
        {
         g_srL2LockCount++;
         LogEAEvent("INFO", "STALLED_RESCUE_L2_BE_LOCK", StringFormat("#%d %s", tkt, reason));
        }
     }

   // --- Execute Layer 1: Bounce-to-BE Small-Profit Close (never < $0.00) ---
   bool closedAny = false;
   for(int i = 0; i < ArraySize(l1Tkts); i++)
     {
      int tkt = l1Tkts[i];
      if(!OrderSelect(tkt, SELECT_BY_TICKET, MODE_TRADES) || OrderCloseTime() > 0)
         continue;
      double livePL = OrderProfit() + OrderSwap() + OrderCommission();
      if(livePL < minBounce)
         continue;

      string reason = StringFormat("Stalled L1 bounce BE profit close +$%.2f (Age=%dm Fav=$%.0f MaxDip=$%.0f)",
                                   livePL, l1Age[i] / 60, l1Fav[i], l1MaxAdv[i]);
      if(SafeOrderCloseMarket(tkt, OrderLots(), Slippage, clrLime, "StalledRescueL1BounceBE", reason))
        {
         g_srL1CloseCount++;
         closedAny = true;
         LogEAEvent("INFO", "STALLED_RESCUE_L1_CLOSE", StringFormat("#%d %s", tkt, reason));
        }
     }

   // Do not also fire Layer 3 in the exact same tick after Layer 1 closed orders
   if(closedAny || !InpStalledRescueEnableLayer3 || stalledLoserTkt < 0)
      return;
   if(g_srLastPairCloseTime > 0 && (nowT - g_srLastPairCloseTime) < 5)
      return;

   int wCnt = ArraySize(winTkts);
   if(wCnt <= 0)
      return;

   // Sort winners descending by live profit so fewest winning tickets are used
   for(int a = 0; a < wCnt - 1; a++)
     {
      for(int b = a + 1; b < wCnt; b++)
        {
         if(winPL[b] > winPL[a])
           {
            int ti = winTkts[a]; winTkts[a] = winTkts[b]; winTkts[b] = ti;
            double td = winPL[a]; winPL[a] = winPL[b]; winPL[b] = td;
            double tl = winLots[a]; winLots[a] = winLots[b]; winLots[b] = tl;
            string ts = winCmt[a]; winCmt[a] = winCmt[b]; winCmt[b] = ts;
           }
        }
     }

   // Check if available winner(s) can cover the stalled loser + minPairNet
   double sumWinPL = 0.0;
   int    pickCnt  = 0;
   for(int w = 0; w < wCnt; w++)
     {
      if(winTkts[w] == stalledLoserTkt || winPL[w] <= 0.0)
         continue;
      sumWinPL += winPL[w];
      pickCnt++;
      if(sumWinPL + stalledLoserPL >= minPairNet)
         break;
     }

   if(pickCnt <= 0 || (sumWinPL + stalledLoserPL) < minPairNet)
      return;

   // Re-verify loser is still open and still negative before closing winner(s)
   if(!OrderSelect(stalledLoserTkt, SELECT_BY_TICKET, MODE_TRADES) || OrderCloseTime() > 0)
      return;
   double curLoserPL = OrderProfit() + OrderSwap() + OrderCommission();
   if(curLoserPL >= 0.0 || (sumWinPL + curLoserPL) < minPairNet)
      return;

   // Close selected winner(s) FIRST and bank actual realized profit before touching the loser
   double realizedWinPL = 0.0;
   int    closedWins    = 0;
   string winSummary    = "";
   for(int w = 0; w < pickCnt; w++)
     {
      int wTkt = winTkts[w];
      if(!OrderSelect(wTkt, SELECT_BY_TICKET, MODE_TRADES) || OrderCloseTime() > 0)
         continue;
      double liveWPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(liveWPL <= 0.0)
         continue;
      string wReason = StringFormat("Stalled L3 pair offset winner (+$%.2f) for loser #%d (%.2f)",
                                    liveWPL, stalledLoserTkt, curLoserPL);
      if(SafeOrderCloseMarket(wTkt, OrderLots(), Slippage, clrGold, "StalledRescueL3PairWin", wReason))
        {
         double actualWPL = GetOrderRealizedNetPLFromHistory(wTkt, liveWPL);
         realizedWinPL += actualWPL;
         closedWins++;
         winSummary += (winSummary == "" ? "" : ",") + StringFormat("#%d(+$%.2f)", wTkt, actualWPL);
         if(realizedWinPL + curLoserPL >= minPairNet)
            break;
        }
     }

   if(closedWins <= 0)
      return;

   // Verify realized winner profit still covers live loser loss + minPairNet before closing loser!
   if(!OrderSelect(stalledLoserTkt, SELECT_BY_TICKET, MODE_TRADES) || OrderCloseTime() > 0)
      return;
   double finalLoserPL = OrderProfit() + OrderSwap() + OrderCommission();
   if(realizedWinPL + finalLoserPL < minPairNet)
     {
      LogEAEvent("WARN", "STALLED_RESCUE_L3_ABORT_LOSER",
                 StringFormat("Kept loser #%d open (PL=$%.2f) because realized winners %s (+$%.2f) < required net +$%.2f",
                              stalledLoserTkt, finalLoserPL, winSummary, realizedWinPL, minPairNet));
      g_srLastPairCloseTime = nowT;
      return;
     }

   string lReason = StringFormat("Stalled L3 pair offset loser ($%.2f) vs %s (+$%.2f) -> Net +$%.2f",
                                 finalLoserPL, winSummary, realizedWinPL, (realizedWinPL + finalLoserPL));
   if(SafeOrderCloseMarket(stalledLoserTkt, OrderLots(), Slippage, clrOrange, "StalledRescueL3PairLoser", lReason))
     {
      double actualLPL = GetOrderRealizedNetPLFromHistory(stalledLoserTkt, finalLoserPL);
      double actualNet = realizedWinPL + actualLPL;
      g_srL3PairCount++;
      g_srL3NetBooked += actualNet;
      g_srLastPairCloseTime = nowT;
      LogEAEvent("INFO", "STALLED_RESCUE_L3_PAIR_CLOSE",
                 StringFormat("Loser #%d (%s, $%.2f) offset by %s -> ActualNet=$%.2f | Pairs=%d TotalNet=$%.2f",
                              stalledLoserTkt, stalledLoserCmt, actualLPL, winSummary, actualNet, g_srL3PairCount, g_srL3NetBooked));
     }
  }

#endif
