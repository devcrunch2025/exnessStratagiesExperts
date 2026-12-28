//+------------------------------------------------------------------+
//|                                       V_Small_OrderClosing.mqh |
//|         V_EMAMULTIPLE_SMALL_LOTS ORDER CLOSING & BASKET PROFIT   |
//+------------------------------------------------------------------+
#property strict


//====================================================================
// R1: Method 6, Combos & 5% Ladder
//====================================================================

//+------------------------------------------------------------------+
//| ModifyPairProfitWithStopLoss                                     |
//| Multi-Order Combination Profit Live SL Modifier:                 |
//| Evaluates 2-order pairs, 3-order triplets, and basket orders     |
//| (profit or loss). If combined profit >= $1.00 * multiplier,      |
//| modifies all qualifying orders with -$100 raw gap StopLoss.      |
//+------------------------------------------------------------------+
void ModifyPairProfitWithStopLoss()
  {
   if(!EnablePairProfitSLModify)
      return;

// 1. Scan and collect all eligible market orders
#define MAX_PAIR_SCAN_ORDERS 100
   int    candTickets[MAX_PAIR_SCAN_ORDERS];
   int    candTypes[MAX_PAIR_SCAN_ORDERS];
   double candLots[MAX_PAIR_SCAN_ORDERS];
   double candOpenPrices[MAX_PAIR_SCAN_ORDERS];
   double candStopLosses[MAX_PAIR_SCAN_ORDERS];
   double candTakeProfits[MAX_PAIR_SCAN_ORDERS];
   double candProfits[MAX_PAIR_SCAN_ORDERS];
   bool   qualifyForSL[MAX_PAIR_SCAN_ORDERS];
   int    candComboSize[MAX_PAIR_SCAN_ORDERS];
   ArrayInitialize(candTickets, 0);
   ArrayInitialize(candTypes, 0);
   ArrayInitialize(candLots, 0.0);
   ArrayInitialize(candOpenPrices, 0.0);
   ArrayInitialize(candStopLosses, 0.0);
   ArrayInitialize(candTakeProfits, 0.0);
   ArrayInitialize(candProfits, 0.0);
   ArrayInitialize(qualifyForSL, false);
   ArrayInitialize(candComboSize, 0);
   int    candCount = 0;

   double mult = (balancelomultipler > 0) ? balancelomultipler : 1.0;
   double targetThreshold = PairCombinationProfitThresholdUSD * (PairCombinationUseBalanceMultiplier ? mult : 1.0);

   if(IsEmaWEAKDistanceReduced50PercentFromPeak())
     {
      targetThreshold = targetThreshold / 2.0;
     }

   for(int i = OrdersTotal() - 1; i >= 0 && candCount < MAX_PAIR_SCAN_ORDERS; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      string cmt = GetEffectiveOrderComment(OrderTicket(), OrderComment());
      int tkt    = OrderTicket();

      // Exclude recovery and isolated Type 3 orders (M7_ always dedicated; SPIKE controlled by InpIsolateSpikeFromStandardExits)
      if(IsAnyRecoveryOrder(tkt, cmt) || IsRecoveryOrderWithActiveParent(tkt, cmt) || ShouldExcludeType3OrderFromStandardExit(tkt, cmt))
         continue;

      // Exclude FLIPBasketSupport orders unless explicitly enabled
      if(!InpPairCombinationIncludeFlipBasket)
        {
         if(IsFLIPBasketSupportOrder(tkt, cmt) || StringFind(cmt, "FLIPBasketSupport") >= 0)
            continue;
        }

      candTickets[candCount]    = tkt;
      candTypes[candCount]      = oType;
      candLots[candCount]       = OrderLots();
      candOpenPrices[candCount] = OrderOpenPrice();
      candStopLosses[candCount] = OrderStopLoss();
      candTakeProfits[candCount]= OrderTakeProfit();
      candProfits[candCount]    = OrderProfit() + OrderSwap() + OrderCommission();
      qualifyForSL[candCount]   = false;
      candCount++;
     }

   if(candCount < 2)
      return; // Need at least 2 orders to form a combination

   int qualifyingCombinationsCount = 0;

// 2A. Total Basket Check (All open orders combined)
   double totalBasketPL = 0.0;
   for(int b = 0; b < candCount; b++)
      totalBasketPL += candProfits[b];

   if(totalBasketPL >= targetThreshold)
     {
      for(int b = 0; b < candCount; b++)
        {
         qualifyForSL[b] = true;
         candComboSize[b] = candCount;
        }
      qualifyingCombinationsCount++;
      Print("COMBINATION BASKET PROFIT >= $", DoubleToString(targetThreshold, 2), " HIT: All ", candCount,
            " orders = Total $", DoubleToString(totalBasketPL, 2),
            " | Qualifying all orders for -$100 StopLoss modification.");
     }

// 2B. Evaluate all 2-order combinations (Pairs: i, j) - profit or loss
   for(int i = 0; i < candCount - 1; i++)
     {
      for(int j = i + 1; j < candCount; j++)
        {
         double pairProfit = candProfits[i] + candProfits[j];
         if(pairProfit >= targetThreshold)
           {
            qualifyForSL[i] = true;
            qualifyForSL[j] = true;
            if(candComboSize[i] == 0)
               candComboSize[i] = 2;
            if(candComboSize[j] == 0)
               candComboSize[j] = 2;
            qualifyingCombinationsCount++;
            Print("COMBINATION PAIR PROFIT >= $", DoubleToString(targetThreshold, 2), " HIT: Pair [Ticket #", candTickets[i],
                  " ($", DoubleToString(candProfits[i], 2), ") + Ticket #", candTickets[j],
                  " ($", DoubleToString(candProfits[j], 2), ")] = Total $", DoubleToString(pairProfit, 2),
                  " | Qualifying both orders for -$100 StopLoss modification.");
           }
        }
     }

// 2C. Evaluate all 3-order combinations (Triplets: i, j, k) - profit or loss
   int maxTripletSearch = MathMin(candCount, 15);
   for(int i = 0; i < maxTripletSearch - 2; i++)
     {
      for(int j = i + 1; j < maxTripletSearch - 1; j++)
        {
         for(int k = j + 1; k < maxTripletSearch; k++)
           {
            double tripletProfit = candProfits[i] + candProfits[j] + candProfits[k];
            if(tripletProfit >= targetThreshold)
              {
               qualifyForSL[i] = true;
               qualifyForSL[j] = true;
               qualifyForSL[k] = true;
               if(candComboSize[i] == 0)
                  candComboSize[i] = 3;
               if(candComboSize[j] == 0)
                  candComboSize[j] = 3;
               if(candComboSize[k] == 0)
                  candComboSize[k] = 3;
               qualifyingCombinationsCount++;
               Print("COMBINATION TRIPLET PROFIT >= $", DoubleToString(targetThreshold, 2), " HIT: Triplet [Ticket #", candTickets[i],
                     " ($", DoubleToString(candProfits[i], 2), "), #", candTickets[j],
                     " ($", DoubleToString(candProfits[j], 2), "), #", candTickets[k],
                     " ($", DoubleToString(candProfits[k], 2), ")] = Total $", DoubleToString(tripletProfit, 2),
                     " | Qualifying 3 orders for -$100 StopLoss modification.");
              }
           }
        }
     }

   if(qualifyingCombinationsCount == 0)
      return;

// 3. Modify qualifying orders with -$100 raw gap StopLoss to protect profit/loss recovery
   RefreshRates();
   double minDistance = GetRequiredStopDistance();
   if(minDistance < 20.0)
      minDistance = 20.0;

   double rawGap = (PairCombinationSLDistanceRaw > 0.0) ? PairCombinationSLDistanceRaw : 100.0;
   if(rawGap < minDistance)
      rawGap = minDistance;

   double curBid = MarketInfo(Symbol(), MODE_BID);
   double curAsk = MarketInfo(Symbol(), MODE_ASK);

   for(int k = 0; k < candCount; k++)
     {
      if(!qualifyForSL[k])
         continue;

      int    tkt   = candTickets[k];
      int    oType = candTypes[k];
      double oOpen = candOpenPrices[k];
      double curSL = candStopLosses[k];
      double curTP = candTakeProfits[k];

      RefreshRates();
      curBid = MarketInfo(Symbol(), MODE_BID);
      curAsk = MarketInfo(Symbol(), MODE_ASK);

      double curPL = candProfits[k];
      double proposedSL = GetTrendAwareStopLoss(oType, rawGap, curSL, "Method 1", curPL, oOpen);
      bool   shouldModify = false;

      double rawProfitGap = (oType == OP_BUY) ? (curBid - oOpen) : (oOpen - curAsk);
      bool isSteepAngle = (InpEnableDoubleSlGapOnSteepAngle && MathAbs(GlobalEmaAngle30) > InpDoubleSlGapAngle);
      bool isProfitGapReached = (rawProfitGap > InpDoubleSlMinProfitGapRaw);

      // Clamp proposedSL to openPrice or breathing SL if profit gap reached (USER RULE: VMULTI-1096 & VMULTI-1105)
      double beFloorM1 = GetEmaAngleBreakevenBreathingSL(oType, oOpen, oOpen);
      if(isProfitGapReached)
        {
         if(oType == OP_BUY && proposedSL < beFloorM1)
            proposedSL = beFloorM1;
         else
            if(oType == OP_SELL && proposedSL > beFloorM1)
               proposedSL = beFloorM1;
        }

      bool allowBreathingWidening = (isSteepAngle && isProfitGapReached && (oType == OP_BUY ? proposedSL >= beFloorM1 : proposedSL <= beFloorM1));

      if(oType == OP_BUY)
        {
         // Ensure SL is strictly valid below Bid
         if(proposedSL >= curBid)
            continue;

         // For BUY: Set if no SL (0.0), or move SL strictly forward (higher)
         if(curSL == 0.0 || (proposedSL > curSL && (proposedSL - curSL) >= MinimumSLModifyGapRaw))
           {
            shouldModify = true;
           }
        }
      else
         if(oType == OP_SELL)
           {
            // Ensure SL is strictly valid above Ask
            if(proposedSL <= curAsk)
               continue;

            // For SELL: Set if no SL (0.0), or move SL strictly forward (lower)
            if(curSL == 0.0 || (proposedSL < curSL && (curSL - proposedSL) >= MinimumSLModifyGapRaw))
              {
               shouldModify = true;
              }
           }

      if(shouldModify && proposedSL > 0.0)
        {
         ResetLastError();
         bool modified = SafeOrderModify(tkt, oOpen, proposedSL, curTP, 0, (oType == OP_BUY ? clrLimeGreen : clrTomato), "Method 1");
         if(modified)
           {
            RecordMethodModification(tkt, 1, (candComboSize[k] > 0 ? candComboSize[k] : 2), candProfits[k]);
            Print("COMBINATION PROFIT SL MODIFIED | Ticket #", tkt,
                  " | Type=", (oType == OP_BUY ? "BUY" : "SELL"),
                  " | P/L=$", DoubleToString(candProfits[k], 2),
                  " | Old SL=", DoubleToString(curSL, Digits),
                  " | New SL=", DoubleToString(proposedSL, Digits),
                  " (Gap=$", DoubleToString(rawGap, 1), ")");
           }
         else
           {
            Print("COMBINATION PROFIT SL MODIFY FAILED | Ticket #", tkt, " | Error=", GetLastError());
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| METHOD 6: Multi-Order Combination (> 2 Orders) Execution         |
//| Checks combinations of >= 2 orders (pairs, triplets, quartets,   |
//| basket) when the configured M6 threshold table is reached.        |
//| USER ACTION:                                                     |
//| 1) FIRST: Close losing orders in the combination at market       |
//| 2) THEN:  Modify winning orders with StopLoss at Current Price   |
//+------------------------------------------------------------------+
double GetMethod6CombinationThresholdUSD(bool isSameType, bool isEmaAligned, bool highAngle)
  {
   double thresholdUSD = 0.0;
   if(!isSameType)
      thresholdUSD = highAngle ? InpMethod6MixedSteepAngleProfitUSD : InpMethod6MixedLowAngleProfitUSD;
   else if(isEmaAligned)
      thresholdUSD = highAngle ? InpMethod6AlignedSteepAngleProfitUSD : InpMethod6AlignedLowAngleProfitUSD;
   else
      thresholdUSD = highAngle ? InpMethod6SameSteepAngleProfitUSD : InpMethod6SameLowAngleProfitUSD;

   int mult = (balancelomultipler > 0) ? balancelomultipler : 1;
   return thresholdUSD * mult;
  }

void ExecuteMethod6CombinationAction(int &comboIndices[], int comboCount, double comboSum,
                                     int &candTickets[], int &candTypes[], double &candLots[],
                                     double &candOpenPrices[], double &candTakeProfits[],
                                     double &candProfits[], bool &isProcessed[])
  {
   int m6Tkts[10];
   double m6Pls[10];
   for(int m6i = 0; m6i < comboCount && m6i < 10; m6i++)
     {
      m6Tkts[m6i] = candTickets[comboIndices[m6i]];
      m6Pls[m6i]  = candProfits[comboIndices[m6i]];
     }
   RecordMethodActionCluster(6, m6Tkts, m6Pls, comboCount, comboSum, "1) Close losing orders at market, 2) Modify winning orders with SL at current price");

   double curEmaAng = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   double absEmaAng = MathAbs(curEmaAng);
   bool isEmaWeak = IsEmaWEAKDistanceReduced50PercentFromPeak();
   // Check if all orders in combo are same type (all BUY or all SELL)
   bool isAllSameType = true;
   int firstComboType = candTypes[comboIndices[0]];
   for(int c = 1; c < comboCount; c++)
     {
      if(candTypes[comboIndices[c]] != firstComboType)
        {
         isAllSameType = false;
         break;
        }
     }

   bool highAngleThreshold = (!isEmaWeak && absEmaAng > InpMethod6SteepAngleDegrees);
   bool isEmaAligned   = isAllSameType && ((firstComboType == OP_BUY && EMADirection == 1) || (firstComboType == OP_SELL && EMADirection == -1));
   double activeThresholdUSD = GetMethod6CombinationThresholdUSD(isAllSameType, isEmaAligned, highAngleThreshold);
   string emaAlignStr = isEmaAligned ? " [EMA ALIGNED]" : "";

   string sameTypeStr = isAllSameType ? (firstComboType == OP_BUY ? " [SAME TYPE ALL-BUY]" : " [SAME TYPE ALL-SELL]") : " [MIXED BUY/SELL]";
   string angleStr    = highAngleThreshold ? " [STRONG EMA ANGLE >4: HIGH THRESHOLD]" : "";
   string weakEmaStr  = isEmaWeak ? " [EMA WEAK: LOW-ANGLE THRESHOLD]" : "";

   Print(">>> [METHOD 6 TRIGGERED] Combination of ", comboCount, " orders hit Profit = $", DoubleToString(comboSum, 2),
         " >= Threshold $", DoubleToString(activeThresholdUSD, 2),
         sameTypeStr, angleStr, emaAlignStr, weakEmaStr,
         " (EMA Angle=", DoubleToString(curEmaAng, 1), " deg)",
         ". Executing Action: 1) Close losing orders at market, 2) Modify profit orders with SL at current price.");

// 1. FIRST: Close losing orders at market (Priority 1: Opposite order type, Priority 2: Same order type)
   bool allLosersClosed = true;

// Identify primary winning order type in combo
   int primaryWinType = -1;
   for(int c = 0; c < comboCount; c++)
     {
      int idx = comboIndices[c];
      if(candProfits[idx] >= 0.0)
        {
         primaryWinType = candTypes[idx];
         break;
        }
     }

// Priority 1: Close losing orders with OPPOSITE order type first
   for(int c = 0; c < comboCount; c++)
     {
      int idx = comboIndices[c];
      if(candProfits[idx] < 0.0 && (primaryWinType < 0 || candTypes[idx] != primaryWinType))
        {
         int tkt = candTickets[idx];
         double lossUSD = candProfits[idx];
         Print(">>> [METHOD 6: CLOSING OPPOSITE LOSING ORDER FIRST] Ticket #", tkt,
               " (", (candTypes[idx] == OP_BUY ? "BUY " : "SELL "), DoubleToString(candLots[idx], 2), "L)",
               " | Loss=-$", DoubleToString(MathAbs(lossUSD), 2),
               " closed at market as part of +$", DoubleToString(comboSum, 2), " combination!");

         if(CloseMarketOrderDirect(tkt))
           {
            RecordMethodModification(tkt, 6, comboCount, lossUSD);
            isProcessed[idx] = true;
           }
         else
           {
            Print(">>> [METHOD 6 ERROR] Failed to close opposite losing order Ticket #", tkt, ". Aborting combination to protect winners!");
            allLosersClosed = false;
            break;
           }
        }
     }

// Priority 2: Close losing orders with SAME order type second
   if(allLosersClosed)
     {
      for(int c = 0; c < comboCount; c++)
        {
         int idx = comboIndices[c];
         if(candProfits[idx] < 0.0 && !isProcessed[idx])
           {
            int tkt = candTickets[idx];
            double lossUSD = candProfits[idx];
            Print(">>> [METHOD 6: CLOSING SAME-TYPE LOSING ORDER SECOND] Ticket #", tkt,
                  " (", (candTypes[idx] == OP_BUY ? "BUY " : "SELL "), DoubleToString(candLots[idx], 2), "L)",
                  " | Loss=-$", DoubleToString(MathAbs(lossUSD), 2),
                  " closed at market as part of +$", DoubleToString(comboSum, 2), " combination!");

            if(CloseMarketOrderDirect(tkt))
              {
               RecordMethodModification(tkt, 6, comboCount, lossUSD);
               isProcessed[idx] = true;
              }
            else
              {
               Print(">>> [METHOD 6 ERROR] Failed to close same-type losing order Ticket #", tkt, ". Aborting combination to protect winners!");
               allLosersClosed = false;
               break;
              }
           }
        }
     }

   if(!allLosersClosed)
     {
      Print(">>> [METHOD 6 ABORTED] Not all losing orders were closed. Winning orders kept untouched.");
      return;
     }

// 2. SECOND: Modify winning orders with StopLoss at Current Price
   RefreshRates();
   double curBid = MarketInfo(Symbol(), MODE_BID);
   double curAsk = MarketInfo(Symbol(), MODE_ASK);
   double minStopDist = GetRequiredStopDistance();
   if(minStopDist < 20.0)
      minStopDist = 20.0;

   int closedWinType  = -1;
   int closedWinCount = 0;

   for(int c = 0; c < comboCount; c++)
     {
      int idx = comboIndices[c];
      if(candProfits[idx] >= 0.0)
        {
         int tkt = candTickets[idx];
         int oType = candTypes[idx];
         double oOpen = candOpenPrices[idx];
         double oTP = candTakeProfits[idx];
         double winUSD = candProfits[idx];

         if(InpMethod6CloseWinnerAtMarket)
           {
            RefreshRates();
            double curClosePrice = (oType == OP_BUY) ? Bid : Ask;
            curClosePrice = NormalizeDouble(curClosePrice, Digits);
            bool winClosed = CloseMarketOrderDirect(tkt);
            if(winClosed)
              {
               RecordMethodModification(tkt, 6, comboCount, winUSD);
               Print(">>> [METHOD 6: FULL COMBO WINNER CLOSED AT MARKET] Ticket #", tkt,
                     " (", (oType == OP_BUY ? "BUY " : "SELL "), DoubleToString(candLots[idx], 2), "L)",
                     " closed at ", DoubleToString(curClosePrice, Digits),
                     " | Realized Profit = +$", DoubleToString(winUSD, 2));
               closedWinType = oType;
               closedWinCount++;
              }
            isProcessed[idx] = true;
            continue;
           }

         RefreshRates();
         curBid = MarketInfo(Symbol(), MODE_BID);
         curAsk = MarketInfo(Symbol(), MODE_ASK);

         // Current Price StopLoss (tightest broker-allowed stop)
         double targetSL = (oType == OP_BUY) ? NormalizeDouble(curBid - minStopDist, Digits)
                           : NormalizeDouble(curAsk + minStopDist, Digits);

         // Ensure profit order maintains at least Breakeven or breathing SL (USER RULE: VMULTI-1105)
         double beFloorM6 = GetEmaAngleBreakevenBreathingSL(oType, oOpen, oOpen);
         if(oType == OP_BUY && targetSL < beFloorM6)
            targetSL = beFloorM6;
         else
            if(oType == OP_SELL && targetSL > beFloorM6)
               targetSL = beFloorM6;

         if(targetSL > 0.0)
           {
            bool modified = SafeOrderModify(tkt, oOpen, targetSL, oTP, 0, (oType == OP_BUY ? clrLimeGreen : clrTomato), "Method 6");
            if(modified)
              {
               RecordMethodModification(tkt, 6, comboCount, winUSD);
               Print(">>> [METHOD 6: WINNER SL LOCKED AT CURRENT PRICE] Ticket #", tkt,
                     " (", (oType == OP_BUY ? "BUY " : "SELL "), DoubleToString(candLots[idx], 2), "L)",
                     " | Profit=+$", DoubleToString(winUSD, 2),
                     " | Locked SL=", DoubleToString(targetSL, Digits),
                     " (Current Price - ", DoubleToString(minStopDist, Digits), ")");
              }
           }
         isProcessed[idx] = true;
        }
     }

// After all combo winners are closed at market, create the new pending order with regular SSL gap
   if(InpMethod6CloseWinnerAtMarket && InpMethod6CreatePendingOnWinnerClose && closedWinCount > 0 && closedWinType >= 0)
     {
      CreateMethod6PendingOrderAfterClose(closedWinType);
     }

// Draw chart icon
   double iconPrice = (candTypes[comboIndices[0]] == OP_BUY ? MarketInfo(Symbol(), MODE_BID) : MarketInfo(Symbol(), MODE_ASK));
   DrawMethod6HitIcon(comboCount, comboSum, TimeCurrent(), iconPrice, activeThresholdUSD);
   g_lastMethod6ActionTick = CurrentTickSequence;
   InvalidateTotalEAOrdersCache();
  }

//+------------------------------------------------------------------+
//| METHOD 6: Create Pending Re-entry Order After Closing Winner     |
//| Places new pending order (BUY STOP "SSL Long" / SELL STOP        |
//| "SSL Short") ONLY when open order count in that same direction is 0.|
//+------------------------------------------------------------------+
void CreateMethod6PendingOrderAfterClose(int winType)
  {
   if(winType != OP_BUY && winType != OP_SELL)
      return;

// USER RULE: Condition: only when openordercount is 0 in same direction
   int openCountSameDir = 0;
   int pendingCountSameDir = 0;
   int expectedPendingType = (winType == OP_BUY) ? OP_BUYSTOP : OP_SELLSTOP;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderType() == winType)
         openCountSameDir++;
      else
         if(OrderType() == expectedPendingType)
            pendingCountSameDir++;
     }

   if(openCountSameDir > 0)
     {
      Print(">>> [METHOD 6 PENDING SKIPPED] Open order count in ", (winType == OP_BUY ? "BUY" : "SELL"),
            " direction is ", openCountSameDir, " (> 0). Pending re-entry not created.");
      return;
     }

   if(pendingCountSameDir > 0)
     {
      // If a pending order already exists in same direction, delete it to ensure the fresh pending order #3 has regular SSL gap!
      for(int p_i = OrdersTotal() - 1; p_i >= 0; p_i--)
        {
         if(!OrderSelect(p_i, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         if(OrderType() == expectedPendingType)
           {
            SafeOrderDelete(OrderTicket(), clrGray);
           }
        }
     }

   RefreshRates();
   double pendingGap = GetSSLLongShortPendingGapRaw(winType, true);
   double minStopDist = GetRequiredStopDistance();
   double entryPrice = 0.0;
   double stopLoss = 0.0;
   double takeProfit = 0.0;
   string orderComment = (winType == OP_BUY) ? "SSL Long" : "SSL Short";
   color orderColor = clrNONE;

   double slDistance = GetDynamicStopLossRawPriceGap(orderComment);
   double tpDistance = (TakeProfitRawPriceGap > 0.0) ? TakeProfitRawPriceGap : 500.0;

   if(winType == OP_BUY)
     {
      entryPrice = Ask + pendingGap;
      if(entryPrice < Ask + minStopDist)
         entryPrice = Ask + minStopDist;
      entryPrice = NormalizeDouble(entryPrice, Digits);

      stopLoss = (slDistance > 0.0) ? NormalizeDouble(entryPrice - slDistance, Digits) : 0.0;
      takeProfit = (tpDistance > 0.0) ? NormalizeDouble(entryPrice + tpDistance, Digits) : 0.0;

      ChangeLots(GlobalSellPL, "SSL Long", OP_BUY, 0, "");
      Lots = NormalizeLots(Lots);
      orderComment = "SSL Long";
      orderColor = BuyColor;
     }
   else // OP_SELL
     {
      entryPrice = Bid - pendingGap;
      if(entryPrice > Bid - minStopDist)
         entryPrice = Bid - minStopDist;
      entryPrice = NormalizeDouble(entryPrice, Digits);

      stopLoss = (slDistance > 0.0) ? NormalizeDouble(entryPrice + slDistance, Digits) : 0.0;
      takeProfit = (tpDistance > 0.0) ? NormalizeDouble(entryPrice - tpDistance, Digits) : 0.0;

      ChangeLots(GlobalBuyPL, "SSL Short", OP_SELL, 0, "");
      Lots = NormalizeLots(Lots);
      orderComment = "SSL Short";
      orderColor = SellColor;
     }

   if(DeleteOppositePendingOnSignal)
      DeleteOppositePendingOrders(winType);

   int ticket = SafeOrderSend(Symbol(), expectedPendingType, Lots, entryPrice, Slippage, stopLoss, takeProfit, orderComment, MagicNumber, orderColor);
   if(ticket > 0)
     {
      OrderCreatedThisCandle = true;
      LastOrderCandleTime = Time[0];
      Print(">>> [METHOD 6 PENDING CREATED] ", orderComment, " Ticket #", ticket,
            " Lots=", DoubleToString(Lots, 2),
            " Entry=", DoubleToString(entryPrice, Digits),
            " SL=", DoubleToString(stopLoss, Digits),
            " TP=", DoubleToString(takeProfit, Digits),
            " (Open count in direction was 0)");
      InvalidateTotalEAOrdersCache();
     }
   else
     {
      Print(">>> [METHOD 6 PENDING FAILED] SafeOrderSend failed for ", orderComment, " Error=", GetLastError());
     }
  }

//+------------------------------------------------------------------+
//| METHOD 6: Partial Combo Winner Lot Helper                        |
//| USER RULE (VMULTI-1238):                                         |
//| - If winner lot == 0.01 (minLot) -> full close (0.01L)           |
//| - If winner lot >  0.01          -> half close (aligned to step) |
//+------------------------------------------------------------------+
double GetMethod6PartialWinnerCloseLots(double winLots)
  {
   double minLot  = MarketInfo(Symbol(), MODE_MINLOT);
   double lotStep = MarketInfo(Symbol(), MODE_LOTSTEP);
   if(minLot <= 0.0)
      minLot = 0.01;
   if(lotStep <= 0.0)
      lotStep = 0.01;

   double normWinLots = NormalizeDouble(winLots, 2);
   if(!InpMethod6PartialHalfCloseWinner || normWinLots <= minLot + 0.00001)
      return normWinLots; // 0.01L -> full close

// > 0.01L -> close half lot aligned to broker lotStep
   double halfLots = MathFloor(((normWinLots * 0.5) + 0.00001) / lotStep) * lotStep;
   halfLots = NormalizeDouble(halfLots, 2);
   if(halfLots < minLot)
      halfLots = minLot;

// Ensure remaining lot stays >= minLot for valid MT4 partial close
   if(normWinLots - halfLots < minLot - 0.00001)
      return normWinLots;

   return halfLots;
  }

//+------------------------------------------------------------------+
//| METHOD 6: Partial LOT Combination Action                         |
//| Closes partial lot from losing order and either closes winner    |
//| (full if 0.01L, half if >0.01L) at market or tightens SL.        |
//+------------------------------------------------------------------+
void ExecuteMethod6PartialLotAction(int winIdx, int lossIdx, double partialLots, double partialLossUSD, double netProfitUSD,
                                    int &candTickets[], int &candTypes[], double &candLots[],
                                    double &candOpenPrices[], double &candTakeProfits[],
                                    double &candProfits[], bool &isProcessed[])
  {
   int winTkt         = candTickets[winIdx];
   int winType        = candTypes[winIdx];
   double winLots     = candLots[winIdx];
   double winOpen     = candOpenPrices[winIdx];
   double winTP       = candTakeProfits[winIdx];
   double winPL       = candProfits[winIdx];

   int lossTkt        = candTickets[lossIdx];
   int lossType       = candTypes[lossIdx];
   double lossLots    = candLots[lossIdx];
   double lossPL      = candProfits[lossIdx];

   if(IsInitProtectedOrderBlockedForClose(lossTkt, "", "Method6PartialLot_Loss") ||
      IsInitProtectedOrderBlockedForClose(winTkt, "", "Method6PartialLot_Win"))
      return;

   double winCloseLots    = InpMethod6PartialCloseWinnerAtMarket ? GetMethod6PartialWinnerCloseLots(winLots) : winLots;
   bool   isFullWinClose  = (winCloseLots >= winLots - 0.00001);
   double winCloseRatio   = (winLots > 0.0) ? (winCloseLots / winLots) : 1.0;
   double winRealizedPL   = NormalizeDouble(winPL * winCloseRatio, 2);
   double winRemainLots   = NormalizeDouble(MathMax(0.0, winLots - winCloseLots), 2);

   int m6Tkts[10];
   double m6Pls[10];
   ArrayInitialize(m6Tkts, 0);
   ArrayInitialize(m6Pls, 0.0);
   m6Tkts[0] = winTkt;
   m6Pls[0]  = winRealizedPL;
   m6Tkts[1] = lossTkt;
   m6Pls[1]  = partialLossUSD;

   string actionDesc = "";
   if(InpMethod6PartialCloseWinnerAtMarket)
      actionDesc = isFullWinClose ?
                   "1) Close partial losing lot at market, 2) Full close 0.01L winning order at market" :
                   "1) Close partial losing lot at market, 2) Half close winning order at market (remaining stays open)";
   else
      actionDesc = "1) Close partial losing lot at market, 2) Modify winning order SL at live price";

   RecordMethodActionCluster(6, m6Tkts, m6Pls, 2, netProfitUSD, actionDesc);

   double curEmaAng = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   double absEmaAng = MathAbs(curEmaAng);
   bool isEmaWeak = IsEmaWEAKDistanceReduced50PercentFromPeak();
   bool isSameTypePartial = (winType == lossType);
   bool highAngleThreshold = (!isEmaWeak && absEmaAng > InpMethod6SteepAngleDegrees);
   bool isEmaAligned   = isSameTypePartial && ((winType == OP_BUY && EMADirection == 1) || (winType == OP_SELL && EMADirection == -1));
   double activeThresholdUSD = GetMethod6CombinationThresholdUSD(isSameTypePartial, isEmaAligned, highAngleThreshold);
   string emaAlignStr = isEmaAligned ? " [EMA ALIGNED]" : "";

   string sameTypeStr = isSameTypePartial ? (winType == OP_BUY ? " [SAME TYPE BUY]" : " [SAME TYPE SELL]") : " [MIXED BUY/SELL]";
   string angleStr    = highAngleThreshold ? " [STRONG EMA ANGLE >4: HIGH THRESHOLD]" : "";
   string weakEmaStr  = isEmaWeak ? " [EMA WEAK: LOW-ANGLE THRESHOLD]" : "";

   Print(">>> [METHOD 6 PARTIAL LOT TRIGGERED] Winner Ticket #", winTkt,
         " (", (winType == OP_BUY ? "BUY " : "SELL "), DoubleToString(winLots, 2), "L, Total P/L=+$", DoubleToString(winPL, 2),
         " -> ", (isFullWinClose ? "Full Close " : "Half Close "), DoubleToString(winCloseLots, 2), "L, Realized=+$", DoubleToString(winRealizedPL, 2), ")",
         " paired with Loser Ticket #", lossTkt,
         " (", (lossType == OP_BUY ? "BUY " : "SELL "), DoubleToString(lossLots, 2), "L, Total Loss=-$", DoubleToString(MathAbs(lossPL), 2), ")",
         " | Partial Cut = ", DoubleToString(partialLots, 2), "L (Loss=-$", DoubleToString(MathAbs(partialLossUSD), 2), ")",
         " | Net Combo Profit = +$", DoubleToString(netProfitUSD, 2),
         " >= Threshold $", DoubleToString(activeThresholdUSD, 2),
         sameTypeStr, angleStr, emaAlignStr, weakEmaStr,
         " (EMA Angle=", DoubleToString(curEmaAng, 1), " deg)");

// 1. FIRST: Close partial lot of losing order at market
   bool lossClosed = false;
   double lossClosePrice = 0.0;
   for(int attempt = 0; attempt < 3; attempt++)
     {
      RefreshRates();
      lossClosePrice = (lossType == OP_BUY) ? Bid : Ask;
      lossClosePrice = NormalizeDouble(lossClosePrice, Digits);
      ResetLastError();
      lossClosed = OrderClose(lossTkt, partialLots, lossClosePrice, Slippage, (lossType == OP_BUY ? clrRed : clrBlue));
      if(lossClosed)
         break;
      int err = GetLastError();
      Print("Method 6 Partial Close attempt ", (attempt + 1), " failed for Ticket #", lossTkt, " | Error=", err);
      LogEAError(err, "OrderClose(Method6-Loss)", lossTkt, StringFormat("Attempt=%d Lots=%.2f Px=%s", (attempt + 1), partialLots, DoubleToString(lossClosePrice, Digits)));
      Sleep(100);
     }

   if(!lossClosed)
     {
      Print(">>> [METHOD 6 PARTIAL LOT ABORTED] Failed to close partial lot for Ticket #", lossTkt, ". Winner #", winTkt, " kept untouched.");
      return;
     }

   string m6LossReason = StringFormat("Method 6 Partial Loss Cut (NetCombo=+$%.2f >= $%.2f)", netProfitUSD, activeThresholdUSD);
   RecordOrderCloseReasonWithCaller(lossTkt, "Method6", m6LossReason);
   LogOrderPartialCloseEvent(lossTkt, partialLots, lossLots, lossClosePrice, partialLossUSD, "Method6", m6LossReason);
   RecordMethodModification(lossTkt, 6, 2, partialLossUSD);
   Print(">>> [METHOD 6: PARTIAL LOSS CUT EXECUTED] Ticket #", lossTkt,
         " closed ", DoubleToString(partialLots, 2), "L of ", DoubleToString(lossLots, 2), "L at ",
         DoubleToString(lossClosePrice, Digits), " | Realized Loss = -$", DoubleToString(MathAbs(partialLossUSD), 2));

// 2. SECOND: Handle winning order (if 0.01L -> full close; if >0.01L -> half close)
   if(InpMethod6PartialCloseWinnerAtMarket)
     {
      bool winClosed = false;
      double winClosePrice = 0.0;
      for(int attempt = 0; attempt < 3; attempt++)
        {
         RefreshRates();
         winClosePrice = (winType == OP_BUY) ? Bid : Ask;
         winClosePrice = NormalizeDouble(winClosePrice, Digits);
         ResetLastError();
         winClosed = OrderClose(winTkt, winCloseLots, winClosePrice, Slippage, (winType == OP_BUY ? clrLimeGreen : clrTomato));
         if(winClosed)
            break;
         int err = GetLastError();
         Print("Method 6 Winner ", (isFullWinClose ? "Full" : "Half"), " Close attempt ", (attempt + 1), " failed for Ticket #", winTkt, " | Error=", err);
         LogEAError(err, "OrderClose(Method6-Win)", winTkt, StringFormat("Attempt=%d Lots=%.2f Px=%s", (attempt + 1), winCloseLots, DoubleToString(winClosePrice, Digits)));
         Sleep(100);
        }

      if(winClosed)
        {
         string m6WinReason = StringFormat("Method 6 Winner %s Close (Realized=+$%.2f)", (isFullWinClose ? "Full" : "Half"), winRealizedPL);
         RecordOrderCloseReasonWithCaller(winTkt, "Method6", m6WinReason);
         if(!isFullWinClose)
            LogOrderPartialCloseEvent(winTkt, winCloseLots, (winCloseLots * 2.0), winClosePrice, winRealizedPL, "Method6", m6WinReason);
         RecordMethodModification(winTkt, 6, 2, winRealizedPL);
         if(isFullWinClose)
           {
            Print(">>> [METHOD 6: WINNER FULL CLOSED AT MARKET] Ticket #", winTkt,
                  " (", (winType == OP_BUY ? "BUY " : "SELL "), DoubleToString(winCloseLots, 2), "L)",
                  " closed at ", DoubleToString(winClosePrice, Digits),
                  " | Realized Profit = +$", DoubleToString(winRealizedPL, 2),
                  " | Net Combo Realized = +$", DoubleToString(netProfitUSD, 2));

            if(InpMethod6CreatePendingOnWinnerClose)
              {
               CreateMethod6PendingOrderAfterClose(winType);
              }
           }
         else
           {
            Print(">>> [METHOD 6: WINNER HALF CLOSED AT MARKET] Ticket #", winTkt,
                  " (", (winType == OP_BUY ? "BUY " : "SELL "), DoubleToString(winCloseLots, 2), "L of ", DoubleToString(winLots, 2), "L closed; ",
                  DoubleToString(winRemainLots, 2), "L remains open)",
                  " at ", DoubleToString(winClosePrice, Digits),
                  " | Realized Profit = +$", DoubleToString(winRealizedPL, 2),
                  " | Net Combo Realized = +$", DoubleToString(netProfitUSD, 2));
           }
        }
      else
        {
         RefreshRates();
         double curBid = MarketInfo(Symbol(), MODE_BID);
         double curAsk = MarketInfo(Symbol(), MODE_ASK);
         double minStopDist = GetRequiredStopDistance();
         if(minStopDist < 20.0)
            minStopDist = 20.0;
         double targetSL = (winType == OP_BUY) ? NormalizeDouble(curBid - minStopDist, Digits)
                           : NormalizeDouble(curAsk + minStopDist, Digits);
         SafeOrderModify(winTkt, winOpen, targetSL, winTP, 0, (winType == OP_BUY ? clrLimeGreen : clrTomato), "Method 6 Fallback");
        }
     }
   else
     {
      // Tighten StopLoss to Live Price (Classic Method 6 runner behavior)
      RefreshRates();
      double curBid = MarketInfo(Symbol(), MODE_BID);
      double curAsk = MarketInfo(Symbol(), MODE_ASK);
      double minStopDist = GetRequiredStopDistance();
      if(minStopDist < 20.0)
         minStopDist = 20.0;
      double targetSL = (winType == OP_BUY) ? NormalizeDouble(curBid - minStopDist, Digits)
                        : NormalizeDouble(curAsk + minStopDist, Digits);

      double beFloorM6 = GetEmaAngleBreakevenBreathingSL(winType, winOpen, winOpen);
      if(winType == OP_BUY && targetSL < beFloorM6)
         targetSL = beFloorM6;
      else
         if(winType == OP_SELL && targetSL > beFloorM6)
            targetSL = beFloorM6;

      if(targetSL > 0.0)
        {
         bool modified = SafeOrderModify(winTkt, winOpen, targetSL, winTP, 0, (winType == OP_BUY ? clrLimeGreen : clrTomato), "Method 6");
         if(modified)
           {
            RecordMethodModification(winTkt, 6, 2, winPL);
            Print(">>> [METHOD 6: WINNER SL LOCKED AT CURRENT PRICE] Ticket #", winTkt,
                  " (", (winType == OP_BUY ? "BUY " : "SELL "), DoubleToString(winLots, 2), "L)",
                  " | Profit=+$", DoubleToString(winPL, 2),
                  " | Locked SL=", DoubleToString(targetSL, Digits));
           }
        }
     }

   isProcessed[winIdx]  = true;
   isProcessed[lossIdx] = true;

   double iconPrice = (winType == OP_BUY ? MarketInfo(Symbol(), MODE_BID) : MarketInfo(Symbol(), MODE_ASK));
   DrawMethod6HitIcon(2, netProfitUSD, TimeCurrent(), iconPrice, activeThresholdUSD);
   g_lastMethod6ActionTick = CurrentTickSequence;
   InvalidateTotalEAOrdersCache();
  }

//+------------------------------------------------------------------+
//| METHOD 6: Partial Lot Slice Search Helper                        |
//| targetOpposite = true  -> search strictly for OPPOSITE losers    |
//| targetOpposite = false -> search strictly for SAME-TYPE losers   |
//+------------------------------------------------------------------+
void ExecuteMethod6PartialLotSearch(bool targetOpposite, double threshold, double alignedThreshold, int candCount,
                                    int &candTickets[], int &candTypes[], double &candLots[],
                                    double &candOpenPrices[], double &candTakeProfits[],
                                    double &candProfits[], bool &isProcessed[])
  {
   if(!InpMethod6EnablePartialLotCombination)
      return;

   int searchLimitP = MathMin(candCount, 30);
   for(int i = 0; i < searchLimitP; i++)
     {
      if(isProcessed[i])
         continue;

      double winTotalLots = candLots[i];
      double winCloseLots = InpMethod6PartialCloseWinnerAtMarket ? GetMethod6PartialWinnerCloseLots(winTotalLots) : winTotalLots;
      double winCloseRatio = (winTotalLots > 0.0) ? (winCloseLots / winTotalLots) : 1.0;
      double winPL = NormalizeDouble(candProfits[i] * winCloseRatio, 2);

      double effThreshold = threshold;
      if(!targetOpposite)
        {
         bool isAligned = ((candTypes[i] == OP_BUY && EMADirection == 1) || (candTypes[i] == OP_SELL && EMADirection == -1));
         if(isAligned)
            effThreshold = (alignedThreshold > 0.0) ? alignedThreshold : threshold;
        }

      if(winPL < effThreshold)
         continue; // Realized profit of closed winner lot (half if >0.01L, full if 0.01L) must reach base threshold

      int bestLossIdx = -1;
      double bestCutLots = 0.0;
      double bestPartialLoss = 0.0;
      double bestNetProfit = 0.0;

      for(int j = 0; j < searchLimitP; j++)
        {
         if(i == j || isProcessed[j])
            continue;
         if(candProfits[j] >= 0.0)
            continue; // Target must be losing order

         // Filter by opposite vs same order type
         bool isOpp = (candTypes[j] != candTypes[i]);
         if(targetOpposite && !isOpp)
            continue; // Looking strictly for OPPOSITE losers
         if(!targetOpposite && isOpp)
            continue; // Looking strictly for SAME-TYPE losers

         double lossTotalLots = candLots[j];
         if(lossTotalLots <= 0.01)
            continue; // Cannot partially close 0.01 lots in MT4

         double lossPL = candProfits[j];
         double absLoss = MathAbs(lossPL);
         if(absLoss <= 0.0001)
            continue;

         double lossPerLot = absLoss / lossTotalLots;
         if(lossPerLot <= 0.0)
            continue;

         double maxAbsorbableLoss = winPL - effThreshold;
         if(maxAbsorbableLoss <= 0.0)
            continue;

         double maxLotsToCut = maxAbsorbableLoss / lossPerLot;
         double pLots = MathFloor((maxLotsToCut + 0.00001) / 0.01) * 0.01;
         pLots = NormalizeDouble(pLots, 2);

         // Ensure remaining lot is at least 0.01 (partial cut only)
         double maxAllowedCut = NormalizeDouble(lossTotalLots - 0.01, 2);
         if(pLots > maxAllowedCut)
            pLots = maxAllowedCut;

         // Apply user cap if specified
         if(InpMethod6PartialMaxCutLots > 0.0 && pLots > InpMethod6PartialMaxCutLots)
            pLots = NormalizeDouble(InpMethod6PartialMaxCutLots, 2);

         if(pLots < 0.01)
            continue;

         double pLossUSD = -1.0 * NormalizeDouble(lossPerLot * pLots, 2);
         double nProfitUSD = NormalizeDouble(winPL + pLossUSD, 2);

         if(nProfitUSD >= effThreshold)
           {
            if(pLots > bestCutLots || (pLots == bestCutLots && MathAbs(pLossUSD) > MathAbs(bestPartialLoss)))
              {
               bestCutLots     = pLots;
               bestLossIdx     = j;
               bestPartialLoss = pLossUSD;
               bestNetProfit   = nProfitUSD;
              }
           }
        }

      if(bestLossIdx >= 0 && bestCutLots >= 0.01)
        {
         ExecuteMethod6PartialLotAction(i, bestLossIdx, bestCutLots, bestPartialLoss, bestNetProfit,
                                        candTickets, candTypes, candLots, candOpenPrices,
                                        candTakeProfits, candProfits, isProcessed);
        }
     }
  }

//+------------------------------------------------------------------+
//| ModifyMethod6MultiOrderCombinationsOver5USD                      |
//+------------------------------------------------------------------+
void ModifyMethod6MultiOrderCombinationsOver5USD()
  {
   if(!InpEnableMethod6CombinationSLModify)
      return;
   if(InpPauseMethod6DuringSpike && (IsType3SpikeActive(false) || s_spikeLifecycleState == 1 || g_dayProfitPausedBySpike))
     {
      static datetime s_lastM6SpikePauseLog = 0;
      datetime nowT = TimeCurrent();
      if(s_lastM6SpikePauseLog == 0 || (nowT - s_lastM6SpikePauseLog) >= 60)
        {
         s_lastM6SpikePauseLog = nowT;
         PrintFormat(">>> [METHOD 6 PAUSED BY SPIKE] Active spike detected (Live=%s, Lifecycle=%d, DayPaused=%s) -> Skipping M6 combinations.",
                     (IsType3SpikeActive(false) ? "YES" : "NO"), s_spikeLifecycleState, (g_dayProfitPausedBySpike ? "YES" : "NO"));
        }
      return;
     }

#define MAX_M6_ORDERS 100
   int    candTickets[MAX_M6_ORDERS];
   int    candTypes[MAX_M6_ORDERS];
   double candLots[MAX_M6_ORDERS];
   double candOpenPrices[MAX_M6_ORDERS];
   double candStopLosses[MAX_M6_ORDERS];
   double candTakeProfits[MAX_M6_ORDERS];
   double candProfits[MAX_M6_ORDERS];
   bool   isProcessed[MAX_M6_ORDERS];
   ArrayInitialize(candTickets, 0);
   ArrayInitialize(candTypes, 0);
   ArrayInitialize(candLots, 0.0);
   ArrayInitialize(candOpenPrices, 0.0);
   ArrayInitialize(candStopLosses, 0.0);
   ArrayInitialize(candTakeProfits, 0.0);
   ArrayInitialize(candProfits, 0.0);
   ArrayInitialize(isProcessed, false);
   int candCount = 0;

   double curEmaAng = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   double absEmaAng = MathAbs(curEmaAng);
   bool isEmaWeak = IsEmaWEAKDistanceReduced50PercentFromPeak();
   // Weak EMA always uses the low-angle column, even when abs(angle) > 4 degrees.
   bool highAngleThreshold = (!isEmaWeak && absEmaAng > InpMethod6SteepAngleDegrees);
   double thresholdOpposite = GetMethod6CombinationThresholdUSD(false, false, highAngleThreshold);
   double thresholdSameType = GetMethod6CombinationThresholdUSD(true, false, highAngleThreshold);
   double thresholdSameTypeEmaAligned = GetMethod6CombinationThresholdUSD(true, true, highAngleThreshold);

   double threshold     = thresholdOpposite;
   double fullThreshold = thresholdSameType;
   int minOrders = (InpMethod6MinOrderCount >= 2) ? InpMethod6MinOrderCount : 2;

   for(int i = OrdersTotal() - 1; i >= 0 && candCount < MAX_M6_ORDERS; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      string cmt = GetEffectiveOrderComment(OrderTicket(), OrderComment());
      int tkt    = OrderTicket();

      // Exclude recovery and isolated Type 3 orders (M7_ always dedicated; SPIKE allowed in #1090 Method 6 when InpIsolateSpikeFromStandardExits=false & not shielded)
      if(IsAnyRecoveryOrder(tkt, cmt) || IsRecoveryOrderWithActiveParent(tkt, cmt) || ShouldExcludeType3OrderFromStandardExit(tkt, cmt) || ShouldShieldSpikeOrderFromExit(tkt, cmt, true))
         continue;

      // Exclude FLIPBasketSupport orders
      if(IsFLIPBasketSupportOrder(tkt, cmt) || StringFind(cmt, "FLIPBasketSupport") >= 0)
         continue;

      candTickets[candCount]    = tkt;
      candTypes[candCount]      = oType;
      candLots[candCount]       = OrderLots();
      candOpenPrices[candCount] = OrderOpenPrice();
      candStopLosses[candCount] = OrderStopLoss();
      candTakeProfits[candCount]= OrderTakeProfit();
      candProfits[candCount]    = OrderProfit() + OrderSwap() + OrderCommission();
      isProcessed[candCount]    = false;
      candCount++;
     }

   if(candCount < minOrders)
      return;

//====================================================================
// STEP 1: CLOSE OPPOSITE LOSERS FIRST
//====================================================================

// --- PLAN A: FULL ORDER LOT (Opposite Losers) ---

// 1A-1. Opposite Pairs (Full Lot)
   if(minOrders <= 2)
     {
      int searchLimit2 = MathMin(candCount, 30);
      for(int i = 0; i < searchLimit2 - 1; i++)
        {
         if(isProcessed[i])
            continue;
         for(int j = i + 1; j < searchLimit2; j++)
           {
            if(isProcessed[j])
               continue;

            if((candProfits[i] < 0.0 || candProfits[j] < 0.0) && (candTypes[i] != candTypes[j]))
              {
               double sum2 = candProfits[i] + candProfits[j];
               if(sum2 >= threshold)
                 {
                  int combo[2];
                  combo[0] = i;
                  combo[1] = j;
                  ExecuteMethod6CombinationAction(combo, 2, sum2, candTickets, candTypes, candLots,
                                                  candOpenPrices, candTakeProfits, candProfits, isProcessed);
                  break;
                 }
              }
           }
        }
     }

// 1A-2. Opposite Triplets (Full Lot)
   int searchLimit3 = MathMin(candCount, 20);
   for(int i = 0; i < searchLimit3 - 2; i++)
     {
      if(isProcessed[i])
         continue;
      for(int j = i + 1; j < searchLimit3 - 1; j++)
        {
         if(isProcessed[j])
            continue;
         for(int k = j + 1; k < searchLimit3; k++)
           {
            if(isProcessed[k])
               continue;

            if(candProfits[i] < 0.0 || candProfits[j] < 0.0 || candProfits[k] < 0.0)
              {
               bool hasBuy  = (candTypes[i] == OP_BUY  || candTypes[j] == OP_BUY  || candTypes[k] == OP_BUY);
               bool hasSell = (candTypes[i] == OP_SELL || candTypes[j] == OP_SELL || candTypes[k] == OP_SELL);
               if(hasBuy && hasSell) // Opposite order types present in combination
                 {
                  double sum3 = candProfits[i] + candProfits[j] + candProfits[k];
                  if(sum3 >= threshold)
                    {
                     int combo[3];
                     combo[0] = i;
                     combo[1] = j;
                     combo[2] = k;
                     ExecuteMethod6CombinationAction(combo, 3, sum3, candTickets, candTypes, candLots,
                                                     candOpenPrices, candTakeProfits, candProfits, isProcessed);
                     break;
                    }
                 }
              }
           }
         if(isProcessed[i])
            break;
        }
     }

// 1A-3. Opposite Quartets (Full Lot)
   int searchLimit4 = MathMin(candCount, 12);
   for(int i = 0; i < searchLimit4 - 3; i++)
     {
      if(isProcessed[i])
         continue;
      for(int j = i + 1; j < searchLimit4 - 2; j++)
        {
         if(isProcessed[j])
            continue;
         for(int k = j + 1; k < searchLimit4 - 1; k++)
           {
            if(isProcessed[k])
               continue;
            for(int m = k + 1; m < searchLimit4; m++)
              {
               if(isProcessed[m])
                  continue;

               if(candProfits[i] < 0.0 || candProfits[j] < 0.0 || candProfits[k] < 0.0 || candProfits[m] < 0.0)
                 {
                  bool hasBuy  = (candTypes[i] == OP_BUY  || candTypes[j] == OP_BUY  || candTypes[k] == OP_BUY  || candTypes[m] == OP_BUY);
                  bool hasSell = (candTypes[i] == OP_SELL || candTypes[j] == OP_SELL || candTypes[k] == OP_SELL || candTypes[m] == OP_SELL);
                  if(hasBuy && hasSell) // Opposite order types present
                    {
                     double sum4 = candProfits[i] + candProfits[j] + candProfits[k] + candProfits[m];
                     if(sum4 >= threshold)
                       {
                        int combo[4];
                        combo[0] = i;
                        combo[1] = j;
                        combo[2] = k;
                        combo[3] = m;
                        ExecuteMethod6CombinationAction(combo, 4, sum4, candTickets, candTypes, candLots,
                                                        candOpenPrices, candTakeProfits, candProfits, isProcessed);
                        break;
                       }
                    }
                 }
              }
            if(isProcessed[i])
               break;
           }
         if(isProcessed[i])
            break;
        }
     }

// --- PLAN B: PARTIAL ORDER LOT (Opposite Losers) ---
   ExecuteMethod6PartialLotSearch(true, threshold, threshold, candCount, candTickets, candTypes, candLots,
                                  candOpenPrices, candTakeProfits, candProfits, isProcessed);


//====================================================================
// STEP 2: CLOSE SAME-TYPE LOSERS SECOND
//====================================================================

// --- PLAN A: FULL ORDER LOT (Same-Type Losers) ---

// 2A-1. Same-Type Pairs (Full Lot)
   if(minOrders <= 2)
     {
      int searchLimit2 = MathMin(candCount, 30);
      for(int i = 0; i < searchLimit2 - 1; i++)
        {
         if(isProcessed[i])
            continue;
         for(int j = i + 1; j < searchLimit2; j++)
           {
            if(isProcessed[j])
               continue;

            if((candProfits[i] < 0.0 || candProfits[j] < 0.0) && (candTypes[i] == candTypes[j]))
              {
               double sum2 = candProfits[i] + candProfits[j];
               bool isAligned = ((candTypes[i] == OP_BUY && EMADirection == 1) || (candTypes[i] == OP_SELL && EMADirection == -1));
               double reqThresh = isAligned ? thresholdSameTypeEmaAligned : thresholdSameType;
               if(sum2 >= reqThresh)
                 {
                  int combo[2];
                  combo[0] = i;
                  combo[1] = j;
                  ExecuteMethod6CombinationAction(combo, 2, sum2, candTickets, candTypes, candLots,
                                                  candOpenPrices, candTakeProfits, candProfits, isProcessed);
                  break;
                 }
              }
           }
        }
     }

// 2A-2. Same-Type Triplets (Full Lot)
   for(int i = 0; i < searchLimit3 - 2; i++)
     {
      if(isProcessed[i])
         continue;
      for(int j = i + 1; j < searchLimit3 - 1; j++)
        {
         if(isProcessed[j])
            continue;
         for(int k = j + 1; k < searchLimit3; k++)
           {
            if(isProcessed[k])
               continue;

            if(candProfits[i] < 0.0 || candProfits[j] < 0.0 || candProfits[k] < 0.0)
              {
               bool hasBuy  = (candTypes[i] == OP_BUY  || candTypes[j] == OP_BUY  || candTypes[k] == OP_BUY);
               bool hasSell = (candTypes[i] == OP_SELL || candTypes[j] == OP_SELL || candTypes[k] == OP_SELL);
               if(!hasBuy || !hasSell) // All same order type
                 {
                  double sum3 = candProfits[i] + candProfits[j] + candProfits[k];
                  int comboType = hasBuy ? OP_BUY : OP_SELL;
                  bool isAligned = ((comboType == OP_BUY && EMADirection == 1) || (comboType == OP_SELL && EMADirection == -1));
                  double reqThresh = isAligned ? thresholdSameTypeEmaAligned : thresholdSameType;
                  if(sum3 >= reqThresh)
                    {
                     int combo[3];
                     combo[0] = i;
                     combo[1] = j;
                     combo[2] = k;
                     ExecuteMethod6CombinationAction(combo, 3, sum3, candTickets, candTypes, candLots,
                                                     candOpenPrices, candTakeProfits, candProfits, isProcessed);
                     break;
                    }
                 }
              }
           }
         if(isProcessed[i])
            break;
        }
     }

// 2A-3. Same-Type Quartets (Full Lot)
   for(int i = 0; i < searchLimit4 - 3; i++)
     {
      if(isProcessed[i])
         continue;
      for(int j = i + 1; j < searchLimit4 - 2; j++)
        {
         if(isProcessed[j])
            continue;
         for(int k = j + 1; k < searchLimit4 - 1; k++)
           {
            if(isProcessed[k])
               continue;
            for(int m = k + 1; m < searchLimit4; m++)
              {
               if(isProcessed[m])
                  continue;

               if(candProfits[i] < 0.0 || candProfits[j] < 0.0 || candProfits[k] < 0.0 || candProfits[m] < 0.0)
                 {
                  bool hasBuy  = (candTypes[i] == OP_BUY  || candTypes[j] == OP_BUY  || candTypes[k] == OP_BUY  || candTypes[m] == OP_BUY);
                  bool hasSell = (candTypes[i] == OP_SELL || candTypes[j] == OP_SELL || candTypes[k] == OP_SELL || candTypes[m] == OP_SELL);
                  if(!hasBuy || !hasSell) // All same order type
                    {
                     double sum4 = candProfits[i] + candProfits[j] + candProfits[k] + candProfits[m];
                     int comboType = hasBuy ? OP_BUY : OP_SELL;
                     bool isAligned = ((comboType == OP_BUY && EMADirection == 1) || (comboType == OP_SELL && EMADirection == -1));
                     double reqThresh = isAligned ? thresholdSameTypeEmaAligned : thresholdSameType;
                     if(sum4 >= reqThresh)
                       {
                        int combo[4];
                        combo[0] = i;
                        combo[1] = j;
                        combo[2] = k;
                        combo[3] = m;
                        ExecuteMethod6CombinationAction(combo, 4, sum4, candTickets, candTypes, candLots,
                                                        candOpenPrices, candTakeProfits, candProfits, isProcessed);
                        break;
                       }
                    }
                 }
              }
            if(isProcessed[i])
               break;
           }
         if(isProcessed[i])
            break;
        }
     }

// --- PLAN B: PARTIAL ORDER LOT (Same-Type Losers) ---
   ExecuteMethod6PartialLotSearch(false, thresholdSameType, thresholdSameTypeEmaAligned, candCount, candTickets, candTypes, candLots,
                                  candOpenPrices, candTakeProfits, candProfits, isProcessed);


//====================================================================
// STEP 3: PURE WINNING COMBINATIONS (No Losers)
//====================================================================

// 5. ANY REMAINING PAIRS (e.g. 2 Wins >= threshold)
   if(minOrders <= 2)
     {
      int searchLimit2 = MathMin(candCount, 30);
      for(int i = 0; i < searchLimit2 - 1; i++)
        {
         if(isProcessed[i])
            continue;
         for(int j = i + 1; j < searchLimit2; j++)
           {
            if(isProcessed[j])
               continue;

            // Same-direction winners use the configured same-type threshold tier.
            //bool isSameTypeBothProfit = (candTypes[i] == candTypes[j] && candProfits[i] >= 0.0 && candProfits[j] >= 0.0);
           
           
           // Same direction is determined by order type, NOT profit/loss.
bool isSameTypeBoth = (candTypes[i] == candTypes[j]);

bool isAligned = isSameTypeBoth &&
   ((candTypes[i] == OP_BUY && EMADirection == 1) ||
    (candTypes[i] == OP_SELL && EMADirection == -1));

double reqThreshold = isSameTypeBoth
   ? (isAligned ? thresholdSameTypeEmaAligned : fullThreshold)
   : threshold;

           // bool isAligned = isSameTypeBothProfit && ((candTypes[i] == OP_BUY && EMADirection == 1) || (candTypes[i] == OP_SELL && EMADirection == -1));
            //double reqThreshold = isSameTypeBothProfit ? (isAligned ? thresholdSameTypeEmaAligned : fullThreshold) : threshold;

            double sum2 = candProfits[i] + candProfits[j];
            if(sum2 >= reqThreshold)
              {
               int combo[2];
               combo[0] = i;
               combo[1] = j;
               ExecuteMethod6CombinationAction(combo, 2, sum2, candTickets, candTypes, candLots,
                                               candOpenPrices, candTakeProfits, candProfits, isProcessed);
               break;
              }
           }
        }
     }

// 6. ANY REMAINING TRIPLETS (e.g. 3 Wins >= threshold)
   for(int i = 0; i < searchLimit3 - 2; i++)
     {
      if(isProcessed[i])
         continue;
      for(int j = i + 1; j < searchLimit3 - 1; j++)
        {
         if(isProcessed[j])
            continue;
         for(int k = j + 1; k < searchLimit3; k++)
           {
            if(isProcessed[k])
               continue;

            // Same-direction winners use the configured same-type threshold tier.
          /*  bool isSameTypeAllProfit = (candTypes[i] == candTypes[j] && candTypes[j] == candTypes[k] &&
                                        candProfits[i] >= 0.0 && candProfits[j] >= 0.0 && candProfits[k] >= 0.0);
            bool isAligned = isSameTypeAllProfit && ((candTypes[i] == OP_BUY && EMADirection == 1) || (candTypes[i] == OP_SELL && EMADirection == -1));
            double reqThreshold = isSameTypeAllProfit ? (isAligned ? thresholdSameTypeEmaAligned : fullThreshold) : threshold;
*/
// Same direction regardless of individual order profit/loss.
bool isSameTypeAll =
   (candTypes[i] == candTypes[j] &&
    candTypes[j] == candTypes[k]);

bool isAligned = isSameTypeAll &&
   ((candTypes[i] == OP_BUY && EMADirection == 1) ||
    (candTypes[i] == OP_SELL && EMADirection == -1));

double reqThreshold = isSameTypeAll
   ? (isAligned ? thresholdSameTypeEmaAligned : fullThreshold)
   : threshold;
            double sum3 = candProfits[i] + candProfits[j] + candProfits[k];
            if(sum3 >= reqThreshold)
              {
               int combo[3];
               combo[0] = i;
               combo[1] = j;
               combo[2] = k;
               ExecuteMethod6CombinationAction(combo, 3, sum3, candTickets, candTypes, candLots,
                                               candOpenPrices, candTakeProfits, candProfits, isProcessed);
               break;
              }
           }
         if(isProcessed[i])
            break;
        }
     }

// 7. TOTAL BASKET CHECK (All remaining un-processed open orders)
  // int remainingCount = 0;
  // double totalBasketPL = 0.0;
  // int basketIndices[MAX_M6_ORDERS];
   
   int remainingCount = 0;
   double totalBasketPL = 0.0;
   int basketIndices[MAX_M6_ORDERS];

   // Check order direction ONLY, regardless of individual profit/loss.
   bool basketAllSameType = true;
   int firstType = -1;

   for(int b = 0; b < candCount; b++)
     {
      if(!isProcessed[b])
        {
         basketIndices[remainingCount] = b;
         totalBasketPL += candProfits[b];

         if(firstType < 0)
            firstType = candTypes[b];
         else if(candTypes[b] != firstType)
            basketAllSameType = false;

         remainingCount++;
        }
     }

// Select threshold based on actual BUY/SELL combination.
   bool isAlignedBasket = basketAllSameType &&
      ((firstType == OP_BUY && EMADirection == 1) ||
       (firstType == OP_SELL && EMADirection == -1));

   double reqBasketThreshold =
      (remainingCount >= 2 && basketAllSameType)
      ? (isAlignedBasket ? thresholdSameTypeEmaAligned : fullThreshold)
      : threshold;

   if(remainingCount >= minOrders && totalBasketPL >= reqBasketThreshold)
     {
      ExecuteMethod6CombinationAction(basketIndices, remainingCount,
                                       totalBasketPL, candTickets, candTypes,
                                       candLots, candOpenPrices,
                                       candTakeProfits, candProfits,
                                       isProcessed);
     }

   /*
   bool basketAllSameTypeProfit = true;
   int firstType = -1;
   for(int b = 0; b < candCount; b++)
     {
      if(!isProcessed[b])
        {
         basketIndices[remainingCount] = b;
         totalBasketPL += candProfits[b];
         if(candProfits[b] < 0.0)
            basketAllSameTypeProfit = false;
         if(firstType < 0)
            firstType = candTypes[b];
         else
            if(candTypes[b] != firstType)
               basketAllSameTypeProfit = false;
         remainingCount++;
        }
     }

// Same-direction remaining baskets use the configured same-type threshold tier.
   bool isAlignedBasket = basketAllSameTypeProfit && ((firstType == OP_BUY && EMADirection == 1) || (firstType == OP_SELL && EMADirection == -1));
  
  
  */
  /* double reqBasketThreshold = (remainingCount >= 2 && basketAllSameTypeProfit) ? (isAlignedBasket ? thresholdSameTypeEmaAligned : fullThreshold) : threshold;
   if(remainingCount >= minOrders && totalBasketPL >= reqBasketThreshold)
     {
      ExecuteMethod6CombinationAction(basketIndices, remainingCount, totalBasketPL, candTickets, candTypes, candLots,
                                      candOpenPrices, candTakeProfits, candProfits, isProcessed);
     }*/
  }

//+------------------------------------------------------------------+
//| Direct market close with 3-attempt retries for combinations      |
//+------------------------------------------------------------------+
bool CloseMarketOrderDirect(int ticket)
  {
   if(!OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES))
      return true; // Already closed

   int type = OrderType();
   if(type != OP_BUY && type != OP_SELL)
      return false;

   double lots = OrderLots();

   bool closed = false;
   for(int attempt = 0; attempt < 3; attempt++)
     {
      RefreshRates();
      ResetLastError();
      closed = SafeOrderCloseMarket(ticket, lots, Slippage, (type == OP_BUY ? clrRed : clrBlue), "CloseMarketOrderDirect", "Combination profit market close");
      if(closed)
         return true;
      int err = GetLastError();
      Print("CloseMarketOrderDirect attempt ", (attempt + 1), " failed for Ticket #", ticket, " | Error=", err);
      Sleep(100);
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Close any combination of open orders when sum > $1 * multiplier  |
//| Supports 1, 2, 3 orders or entire basket, Buy or Sell or mixed   |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Helper to modify StopLoss with $150 gap or close combination order|
//+------------------------------------------------------------------+
bool ModifyOrCloseCombinationOrder(int ticket)
  {
   if(!InpCombinationModifySLWithGap)
      return CloseMarketOrderDirect(ticket);

   if(!OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES))
      return false;

   int oType = OrderType();
   double oOpen = OrderOpenPrice();
   double curSL = OrderStopLoss();
   double curTP = OrderTakeProfit();
   RefreshRates();
   double minStopDist = GetRequiredStopDistance();
   double curPL = OrderProfit() + OrderSwap() + OrderCommission();
   double gap = (InpCombinationSLGapUSD > 0.0) ? InpCombinationSLGapUSD : 150.0;
   double proposedSL = GetTrendAwareStopLoss(oType, gap, curSL, "Method 4", curPL, oOpen);

   double rawProfitGap = (oType == OP_BUY) ? (Bid - oOpen) : (oOpen - Ask);
   bool isSteepAngle = (InpEnableDoubleSlGapOnSteepAngle && MathAbs(GlobalEmaAngle30) > InpDoubleSlGapAngle);
   bool isProfitGapReached = (rawProfitGap > InpDoubleSlMinProfitGapRaw);

// Clamp proposedSL to openPrice or breathing SL if profit gap reached (USER RULE: VMULTI-1096 & VMULTI-1105)
   double beFloorM4 = GetEmaAngleBreakevenBreathingSL(oType, oOpen, oOpen);
   if(isProfitGapReached)
     {
      if(oType == OP_BUY && proposedSL < beFloorM4)
         proposedSL = beFloorM4;
      else
         if(oType == OP_SELL && proposedSL > beFloorM4)
            proposedSL = beFloorM4;
     }

   bool allowBreathingWidening = (isSteepAngle && isProfitGapReached && (oType == OP_BUY ? proposedSL >= beFloorM4 : proposedSL <= beFloorM4));

   if(oType == OP_BUY)
     {
      if(proposedSL < Bid && (curSL == 0.0 || (proposedSL > curSL && (proposedSL - curSL) >= MinimumSLModifyGapRaw) ||
                              (allowBreathingWidening && MathAbs(proposedSL - curSL) >= MinimumSLModifyGapRaw)))
         return SafeOrderModify(ticket, oOpen, proposedSL, curTP, 0, clrLimeGreen, "Method 4");
     }
   else
      if(oType == OP_SELL)
        {
         if(proposedSL > Ask && (curSL == 0.0 || (proposedSL < curSL && (curSL - proposedSL) >= MinimumSLModifyGapRaw) ||
                                 (allowBreathingWidening && MathAbs(proposedSL - curSL) >= MinimumSLModifyGapRaw)))
            return SafeOrderModify(ticket, oOpen, proposedSL, curTP, 0, clrTomato, "Method 4");
        }
   return true;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CloseProfitableOrderCombinations()
  {
   if(!InpEnableCombinationProfitClose)
      return;

   int mult = (balancelomultipler > 0) ? balancelomultipler : 1;
   double minProfitUSD = (InpCombinationCloseProfitUSD > 0.0 ? InpCombinationCloseProfitUSD : 5.0) * mult;

// 1. Collect all open market orders for current symbol & magic number
#define MAX_COMB_ORDERS 100
   int    candTickets[MAX_COMB_ORDERS];
   int    candTypes[MAX_COMB_ORDERS];
   double candLots[MAX_COMB_ORDERS];
   double candProfits[MAX_COMB_ORDERS];
   bool   isClosed[MAX_COMB_ORDERS];
   ArrayInitialize(candTickets, 0);
   ArrayInitialize(candTypes, 0);
   ArrayInitialize(candLots, 0.0);
   ArrayInitialize(candProfits, 0.0);
   ArrayInitialize(isClosed, false);
   int    candCount = 0;

   for(int i = OrdersTotal() - 1; i >= 0 && candCount < MAX_COMB_ORDERS; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      string cmt = GetEffectiveOrderComment(OrderTicket(), OrderComment());
      int tkt    = OrderTicket();

      // Exclude recovery and isolated Type 3 orders (SPIKE allowed in #1090 Method 4 when InpIsolateSpikeFromStandardExits=false & not shielded)
      if(IsAnyRecoveryOrder(tkt, cmt) || IsRecoveryOrderWithActiveParent(tkt, cmt) || ShouldExcludeType3OrderFromStandardExit(tkt, cmt) || ShouldShieldSpikeOrderFromExit(tkt, cmt, true))
         continue;

      // Exclude FLIPBasketSupport orders unless explicitly enabled
      if(!InpPairCombinationIncludeFlipBasket)
        {
         if(IsFLIPBasketSupportOrder(tkt, cmt) || StringFind(cmt, "FLIPBasketSupport") >= 0)
            continue;
        }

      candTickets[candCount] = tkt;
      candTypes[candCount]   = oType;
      candLots[candCount]    = OrderLots();
      candProfits[candCount] = OrderProfit() + OrderSwap() + OrderCommission();
      isClosed[candCount]    = false;
      candCount++;
     }

   if(candCount <= 0)
      return;

   bool anyOrdersClosed = false;

// 2. TOTAL BASKET CHECK (if all open orders combined sum >= minProfitUSD and count >= 2)
   if(candCount >= 2)
     {
      double totalBasketPL = 0.0;
      for(int b = 0; b < candCount; b++)
         totalBasketPL += candProfits[b];

      if(totalBasketPL >= minProfitUSD)
        {
         int m4bTkts[10];
         double m4bPls[10];
         for(int m4bi = 0; m4bi < candCount && m4bi < 10; m4bi++)
           {
            m4bTkts[m4bi] = candTickets[m4bi];
            m4bPls[m4bi] = candProfits[m4bi];
           }
         RecordMethodActionCluster(4, m4bTkts, m4bPls, candCount, totalBasketPL, "Method 4: Basket Combo Close at market");

         Print(">>> [COMBINATION CLOSE - ALL ORDERS] Total Basket Profit = $", DoubleToString(totalBasketPL, 2),
               " >= $", DoubleToString(minProfitUSD, 2), " | Closing ALL ", candCount, " open orders!");

         for(int b = 0; b < candCount; b++)
           {
            if(ModifyOrCloseCombinationOrder(candTickets[b]))
              {
               isClosed[b] = true;
               RecordMethodModification(candTickets[b], 4, candCount, totalBasketPL);
              }
           }
         if(!InpCombinationModifySLWithGap)
            DrawMultiOrderClosedIcon(candCount, TimeCurrent(), (candTypes[0] == OP_BUY ? Bid : Ask), totalBasketPL, "Method 4: Basket Combo Close", candTickets[0]);
         InvalidateTotalEAOrdersCache();
         return;
        }
     }

// 3. PRIORITY PAIR CHECK (Win + Loss): Pair a winning order with a losing order if sum >= minProfitUSD
   for(int i = 0; i < candCount - 1; i++)
     {
      if(isClosed[i])
         continue;
      for(int j = i + 1; j < candCount; j++)
        {
         if(isClosed[j])
            continue;

         // Check if at least one order is in loss (offsets losing order)
         if(candProfits[i] < 0.0 || candProfits[j] < 0.0)
           {
            double pairSum = candProfits[i] + candProfits[j];
            if(pairSum >= minProfitUSD)
              {
               int m4pTkts[2];
               double m4pPls[2];
               m4pTkts[0] = candTickets[i];
               m4pPls[0] = candProfits[i];
               m4pTkts[1] = candTickets[j];
               m4pPls[1] = candProfits[j];
               RecordMethodActionCluster(4, m4pTkts, m4pPls, 2, pairSum, "Method 4: Pair Combo Close at market");

               Print(">>> [COMBINATION CLOSE - PAIR (WIN+LOSS)] Ticket #", candTickets[i],
                     " (", (candTypes[i] == OP_BUY ? "BUY" : "SELL"), " $", DoubleToString(candProfits[i], 2), ") + Ticket #",
                     candTickets[j], " (", (candTypes[j] == OP_BUY ? "BUY" : "SELL"), " $", DoubleToString(candProfits[j], 2),
                     ") = Total $", DoubleToString(pairSum, 2), " >= $", DoubleToString(minProfitUSD, 2), " | Closing Pair!");

               int firstIdx  = (candProfits[i] >= candProfits[j]) ? i : j;
               int secondIdx = (firstIdx == i) ? j : i;

               if(ModifyOrCloseCombinationOrder(candTickets[firstIdx]))
                 {
                  isClosed[firstIdx] = true;
                  RecordMethodModification(candTickets[firstIdx], 4, 2, pairSum);
                 }
               if(ModifyOrCloseCombinationOrder(candTickets[secondIdx]))
                 {
                  isClosed[secondIdx] = true;
                  RecordMethodModification(candTickets[secondIdx], 4, 2, pairSum);
                 }
               if(!InpCombinationModifySLWithGap)
                  DrawMultiOrderClosedIcon(2, TimeCurrent(), (candTypes[i] == OP_BUY ? Bid : Ask), pairSum, "Method 4: Pair Combo Close", candTickets[i]);
               anyOrdersClosed = true;
               break; // ticket i is consumed, break inner loop
              }
           }
        }
     }

// 4. PRIORITY TRIPLET CHECK (Win + Losses): Check combinations of 3 orders with at least one loss
   int maxTripletSearch = MathMin(candCount, 30);
   for(int i = 0; i < maxTripletSearch - 2; i++)
     {
      if(isClosed[i])
         continue;
      for(int j = i + 1; j < maxTripletSearch - 1; j++)
        {
         if(isClosed[j])
            continue;
         for(int k = j + 1; k < maxTripletSearch; k++)
           {
            if(isClosed[k])
               continue;

            if(candProfits[i] < 0.0 || candProfits[j] < 0.0 || candProfits[k] < 0.0)
              {
               double tripletSum = candProfits[i] + candProfits[j] + candProfits[k];
               if(tripletSum >= minProfitUSD)
                 {
                  int m4tTkts[3];
                  double m4tPls[3];
                  m4tTkts[0] = candTickets[i];
                  m4tPls[0] = candProfits[i];
                  m4tTkts[1] = candTickets[j];
                  m4tPls[1] = candProfits[j];
                  m4tTkts[2] = candTickets[k];
                  m4tPls[2] = candProfits[k];
                  RecordMethodActionCluster(4, m4tTkts, m4tPls, 3, tripletSum, "Method 4: Triplet Combo Close at market");

                  Print(">>> [COMBINATION CLOSE - TRIPLET (WITH LOSS)] Tickets [#", candTickets[i], ", #", candTickets[j], ", #", candTickets[k],
                        "] = Total $", DoubleToString(tripletSum, 2), " >= $", DoubleToString(minProfitUSD, 2), " | Closing Triplet!");

                  int tIdx[3];
                  tIdx[0] = i;
                  tIdx[1] = j;
                  tIdx[2] = k;
                  for(int x = 0; x < 2; x++)
                    {
                     for(int y = x + 1; y < 3; y++)
                       {
                        if(candProfits[tIdx[x]] < candProfits[tIdx[y]])
                          {
                           int tmp = tIdx[x];
                           tIdx[x] = tIdx[y];
                           tIdx[y] = tmp;
                          }
                       }
                    }

                  for(int t = 0; t < 3; t++)
                    {
                     if(ModifyOrCloseCombinationOrder(candTickets[tIdx[t]]))
                       {
                        isClosed[tIdx[t]] = true;
                        RecordMethodModification(candTickets[tIdx[t]], 4, 3, tripletSum);
                       }
                    }
                  if(!InpCombinationModifySLWithGap)
                     DrawMultiOrderClosedIcon(3, TimeCurrent(), (candTypes[i] == OP_BUY ? Bid : Ask), tripletSum, "Method 4: Triplet Combo Close", candTickets[i]);
                  anyOrdersClosed = true;
                  break; // break k loop
                 }
              }
           }
         if(isClosed[i])
            break; // ticket i is consumed, break j loop
        }
     }

// 5. ANY REMAINING PAIR CHECK (e.g. 2 Wins >= minProfitUSD)
   for(int i = 0; i < candCount - 1; i++)
     {
      if(isClosed[i])
         continue;
      for(int j = i + 1; j < candCount; j++)
        {
         if(isClosed[j])
            continue;

         double pairSum = candProfits[i] + candProfits[j];
         if(pairSum >= minProfitUSD)
           {
            Print(">>> [COMBINATION CLOSE - PAIR] Ticket #", candTickets[i],
                  " (", (candTypes[i] == OP_BUY ? "BUY" : "SELL"), " $", DoubleToString(candProfits[i], 2), ") + Ticket #",
                  candTickets[j], " (", (candTypes[j] == OP_BUY ? "BUY" : "SELL"), " $", DoubleToString(candProfits[j], 2),
                  ") = Total $", DoubleToString(pairSum, 2), " >= $", DoubleToString(minProfitUSD, 2), " | Closing Pair!");

            int firstIdx  = (candProfits[i] >= candProfits[j]) ? i : j;
            int secondIdx = (firstIdx == i) ? j : i;

            if(ModifyOrCloseCombinationOrder(candTickets[firstIdx]))
              {
               isClosed[firstIdx] = true;
               RecordMethodModification(candTickets[firstIdx], 4, 2, pairSum);
              }
            if(ModifyOrCloseCombinationOrder(candTickets[secondIdx]))
              {
               isClosed[secondIdx] = true;
               RecordMethodModification(candTickets[secondIdx], 4, 2, pairSum);
              }
            if(!InpCombinationModifySLWithGap)
               DrawMultiOrderClosedIcon(2, TimeCurrent(), (candTypes[i] == OP_BUY ? Bid : Ask), pairSum, "Method 4: Pair Combo Close", candTickets[i]);
            anyOrdersClosed = true;
            break; // ticket i is consumed, break j loop
           }
        }
     }

// 6. ANY REMAINING TRIPLET CHECK (e.g. 3 Wins >= minProfitUSD)
   for(int i = 0; i < maxTripletSearch - 2; i++)
     {
      if(isClosed[i])
         continue;
      for(int j = i + 1; j < maxTripletSearch - 1; j++)
        {
         if(isClosed[j])
            continue;
         for(int k = j + 1; k < maxTripletSearch; k++)
           {
            if(isClosed[k])
               continue;

            double tripletSum = candProfits[i] + candProfits[j] + candProfits[k];
            if(tripletSum >= minProfitUSD)
              {
               Print(">>> [COMBINATION CLOSE - TRIPLET] Tickets [#", candTickets[i], ", #", candTickets[j], ", #", candTickets[k],
                     "] = Total $", DoubleToString(tripletSum, 2), " >= $", DoubleToString(minProfitUSD, 2), " | Closing Triplet!");

               int tIdx[3];
               tIdx[0] = i;
               tIdx[1] = j;
               tIdx[2] = k;
               for(int x = 0; x < 2; x++)
                 {
                  for(int y = x + 1; y < 3; y++)
                    {
                     if(candProfits[tIdx[x]] < candProfits[tIdx[y]])
                       {
                        int tmp = tIdx[x];
                        tIdx[x] = tIdx[y];
                        tIdx[y] = tmp;
                       }
                    }
                 }

               for(int t = 0; t < 3; t++)
                 {
                  if(ModifyOrCloseCombinationOrder(candTickets[tIdx[t]]))
                    {
                     isClosed[tIdx[t]] = true;
                     RecordMethodModification(candTickets[tIdx[t]], 4, 3, tripletSum);
                    }
                 }
               if(!InpCombinationModifySLWithGap)
                  DrawMultiOrderClosedIcon(3, TimeCurrent(), (candTypes[i] == OP_BUY ? Bid : Ask), tripletSum, "Method 4: Triplet Combo Close", candTickets[i]);
               anyOrdersClosed = true;
               break; // break k loop
              }
           }
         if(isClosed[i])
            break; // ticket i is consumed, break j loop
        }
     }

// 7. SINGLE ORDER CHECK (Any individual order with profit >= minProfitUSD, disabled by default to preserve ladder/TP)
   if(InpCombinationIncludeSingleOrders)
     {
      for(int i = 0; i < candCount; i++)
        {
         if(isClosed[i])
            continue;

         if(candProfits[i] >= minProfitUSD)
           {
            Print(">>> [COMBINATION CLOSE - SINGLE ORDER] Ticket #", candTickets[i],
                  " (", (candTypes[i] == OP_BUY ? "BUY" : "SELL"), " ", DoubleToString(candLots[i], 2),
                  " lots) Profit = $", DoubleToString(candProfits[i], 2), " >= $", DoubleToString(minProfitUSD, 2), " | Closing Order!");

            if(ModifyOrCloseCombinationOrder(candTickets[i]))
               isClosed[i] = true;
            anyOrdersClosed = true;
           }
        }
     }

   if(anyOrdersClosed)
      InvalidateTotalEAOrdersCache();
  }

//+------------------------------------------------------------------+
void SecureDistanceProfitLadder()
  {
// The raw price gap increment (e.g., 50.0 represents a $50 price movement in BTC)
   double distanceStep = 104;//50.0*3;

   if(distanceStep <= 0)
      return;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int type = OrderType();
      if(type != OP_BUY && type != OP_SELL)
         continue;

      RefreshRates();

      double currentSL = OrderStopLoss();
      double openPrice = OrderOpenPrice();

      // 1. Calculate safe StopLevel (Fallback to 2x Spread for Crypto brokers with bugged limits)
      double stopLevel = MarketInfo(Symbol(), MODE_STOPLEVEL) * Point;
      double spreadBuf = (Ask - Bid) * 2.0;
      double minSafeDistance = MathMax(stopLevel, spreadBuf);

      double maxLockableDistance = 0.0;

      // 2. Calculate the maximum raw distance we can safely lock right now
      if(type == OP_BUY)
         maxLockableDistance = (Bid - minSafeDistance) - openPrice;
      else
         if(type == OP_SELL)
            maxLockableDistance = openPrice - (Ask + minSafeDistance);

      // If we aren't even in profit, skip
      if(maxLockableDistance <= 0)
         continue;

      // 3. Determine the ladder level (1 = $50, 2 = $100, 3 = $150, etc.)
      int ladderLevel = (int)MathFloor(maxLockableDistance / distanceStep);

      // If price hasn't moved far enough to even lock the first step, skip
      if(ladderLevel < 1)
         continue;

      // 4. Calculate the exact price for this distance ladder rung
      double lockedDistance = ladderLevel * distanceStep;
      double newSL = 0.0;
      bool canModify = false;

      if(type == OP_BUY)
        {
         newSL = NormalizeDouble(openPrice + lockedDistance, Digits);

         // FINAL BROKER CHECK: Ensure live price hasn't suddenly dropped too close to our new SL
         if(Bid - newSL >= minSafeDistance)
           {
            // Ensure we only move the SL forward
            if(currentSL == 0.0 || newSL > currentSL + (Point / 2.0))
               canModify = true;
           }
        }
      else
         if(type == OP_SELL)
           {
            newSL = NormalizeDouble(openPrice - lockedDistance, Digits);

            // FINAL BROKER CHECK: Ensure live price hasn't suddenly spiked too close to our new SL
            if(newSL - Ask >= minSafeDistance)
              {
               // Ensure we only move the SL forward
               if(currentSL == 0.0 || newSL < currentSL - (Point / 2.0))
                  canModify = true;
              }
           }

      // 5. Modify the order with enhanced diagnostic logging
      if(canModify)
        {
         ResetLastError();
         bool modified =SafeOrderModify(OrderTicket(), openPrice, newSL, OrderTakeProfit(), 0, clrDodgerBlue, "SecuredDistanceLadder", StringFormat("Distance ladder %dX (+$%.2f price gap)", ladderLevel, lockedDistance));

         if(modified)
           {
            Print("Secured Distance Ladder: ", ladderLevel, "X (+$", DoubleToString(lockedDistance, 2), " price gap)",
                  " | Ticket=", OrderTicket(),
                  " | Type=", type == OP_BUY ? "BUY" : "SELL",
                  " | New SL=", DoubleToString(newSL, Digits));
           }
         else
           {
            // If it still fails, this print will tell you exactly why
            Print("FAILED MODIFY DISTANCE SL | Ticket=", OrderTicket(),
                  " | Error=", GetLastError(),
                  " | Ask=", DoubleToString(Ask, Digits),
                  " | Bid=", DoubleToString(Bid, Digits),
                  " | Curr SL=", DoubleToString(currentSL, Digits),
                  " | Attempted SL=", DoubleToString(newSL, Digits),
                  " | Min Broker Distance=", DoubleToString(minSafeDistance, Digits));
           }
        }
     }
  }
//+------------------------------------------------------------------+
//| GetLotBasedPriceGap: Dynamic price gap based on lot & multiplier  |
//| Base Lot 0.01 ->  gap                                        |
//| Base Lot 0.02 ->  gap                                         |
//| Base Lot 0.03 ->  gap                                         |
//| Base Lot 0.04 ->  gap                                         |
//| Base Lot 0.05 and above ->  gap                               |
//| Floor strictly at MinimumSLModifyGapRaw (.0)                  |
//+------------------------------------------------------------------+
double GetLotBasedPriceGap(double orderLots, int multiplier)
  {
   if(multiplier < 1)
      multiplier = 1;

// 1. Normalize lot size back to Base Lot
   double baseLot = NormalizeDouble(orderLots / (double)multiplier, 2);

// 2. Apply tiered gap schedule:
   double gap = 50.0;

   if(baseLot <= 0.015)
      gap = 100.0;
   else
      if(baseLot <= 0.025)
         gap = 80.0;
      else
         if(baseLot <= 0.035)
            gap = 70.0;
         else
            if(baseLot <= 0.045)
               gap = 60.0;
            else
               gap = 50.0; // 0.05 and all higher lots

// 3. Absolute safety floor against broker MinimumSLModifyGapRaw ()
   if(gap < MinimumSLModifyGapRaw)
      gap = MinimumSLModifyGapRaw;

   return gap;
  }

//+------------------------------------------------------------------+
//| GetEmaAngleBreakevenBreathingSL                                   |
//| USER RULE (VMULTI-1105):                                         |
//| When MathAbs(EMAangle) is more than 4, allow order to modify     |
//| extra -50 raw gap based on order price when new SL price is equal|
//| to order openprice (Breakeven).                                  |
//|   BUY : openPrice - 50.0 raw price gap                           |
//|   SELL: openPrice + 50.0 raw price gap                           |
//| Prevents orders from being stopped out at 0.00 profit during     |
//| minor 3-5 min pullbacks right before strong trend continuation.  |
//+------------------------------------------------------------------+
double GetEmaAngleBreakevenBreathingSL(int orderType, double openPrice, double proposedSL, double curAngle = 0.0)
  {
   if(!InpEnableEmaAngleBreakevenBreathing)
      return proposedSL;
   if(openPrice <= 0.0 || proposedSL <= 0.0)
      return proposedSL;

// Check if proposed SL is equal to order openPrice (Breakeven)
   if(NormalizeDouble(proposedSL, Digits) != NormalizeDouble(openPrice, Digits))
      return proposedSL;

   if(curAngle == 0.0)
     {
      curAngle = GlobalEmaAngle30;
      if(curAngle == 0.0)
         curAngle = GetEmaAngleDegrees(30);
     }

   if(MathAbs(curAngle) > InpEmaAngleBreakevenBreathingAngle)
     {
      double breathingSL = proposedSL;
      if(orderType == OP_BUY)
         breathingSL = NormalizeDouble(openPrice - InpEmaAngleBreakevenBreathingGapRaw, Digits);
      else
         if(orderType == OP_SELL)
            breathingSL = NormalizeDouble(openPrice + InpEmaAngleBreakevenBreathingGapRaw, Digits);

      Print(">>> [EMA ANGLE BREAKEVEN BREATHING] OrderType=", (orderType == OP_BUY ? "BUY" : "SELL"),
            " | OpenPrice=", DoubleToString(openPrice, Digits),
            " | SL adjusted from openPrice to Breathing SL=", DoubleToString(breathingSL, Digits),
            " (extra -50 raw gap based on order price, MathAbs(EMAangle)=", DoubleToString(MathAbs(curAngle), 2),
            " > ", DoubleToString(InpEmaAngleBreakevenBreathingAngle, 1), " deg)");

      return breathingSL;
     }

   return proposedSL;
  }

//+------------------------------------------------------------------+
//| CalculateProportionalLadderSL:                                   |
//| Common per-order profit ladder. Current rung distances do not    |
//| scale by lot size. Type 1: L1 at $125, locks $50; each next rung  |
//| adds $50 to both the favorable-move threshold and locked profit. |
//| Type 2: L1 at $200, locks $50; each next rung adds $150 to both.  |
//+------------------------------------------------------------------+
//| IsLadderType2AngleRange: Shared angle check for Type 2 vs Type 1 |
//| - TYPE 2 (Table B): 3.0 < |EMA Angle| <= 8.0                     |
//| - TYPE 1 (Table A): |EMA Angle| <= 3.0 OR |EMA Angle| > 8.0      |
//+------------------------------------------------------------------+
bool IsLadderType2AngleRange(double absAngle)
  {
   return (absAngle > InpLadderAngleRangeMin && absAngle <= InpLadderAngleRangeMax);
  }

//+------------------------------------------------------------------+
//| CalculateProportionalLadderSLWithLevel:                          |
//| USER RULE (V-SMALL-1134): Type 1 (Table A) vs Type 2 (Table B):  |
//| - TYPE 1 Table A (|Angle| <= 3.0 or > 8.0):                      |
//|     Level 1 -> $125 (SL +$50), next every $50 -> +$50 SL         |
//| - TYPE 2 Table B (3.0 < |Angle| <= 8.0):                         |
//|     Level 1 -> $200 (SL +$50), next every $150 -> +$150 SL       |
//+------------------------------------------------------------------+
double CalculateProportionalLadderSLWithLevel(int orderType, double openPrice, double orderLots, int &outLadderLevel)
  {
   outLadderLevel = 0;
   if(orderLots <= 0.0 || openPrice <= 0.0)
      return 0.0;

   RefreshRates();
   double stopLevel = GetRequiredStopDistance();
   if(stopLevel < 10.0)
      stopLevel = 10.0;

   double curAngle = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   double absAngle = MathAbs(curAngle);

   bool isType2TableB = IsLadderType2AngleRange(absAngle);

   // Default: TYPE 1 Table A (|Angle| <= 3.0 or > 8.0)
   double level1TriggerMove = 125.0;
   double stepPriceGap      = InpLadderStepIncrementRaw; // 50.0
   double baseLockSL        = InpLadderStepExtraSLRaw;   // Shared Level 1 lock: $50

   if(isType2TableB)
     {
      // TYPE 2 Table B (3.0 < |Angle| <= 8.0)
      level1TriggerMove = InpLadderAngleRangeLevel1MoveRaw;       // 200.0
      stepPriceGap      = InpLadderAngleRangeStepIncrementRaw;    // 150.0
      baseLockSL        = InpLadderStepExtraSLRaw;                // Type 2 Level 1 locks $50
     }

// Calculate maximum distance price has traveled into profit beyond broker buffer
   double maxLockableDistance = 0.0;
   if(orderType == OP_BUY)
      maxLockableDistance = (Bid - stopLevel) - openPrice;
   else
      if(orderType == OP_SELL)
         maxLockableDistance = openPrice - (Ask + stopLevel);

   if(maxLockableDistance + (Point * 0.5) < level1TriggerMove)
      return 0.0;

// ladderLevel: 1 = Level 1, 2 = Level 2, 3 = Level 3, etc.
   int ladderLevel = 1 + (int)MathFloor(((maxLockableDistance - level1TriggerMove) + (Point * 0.5)) / stepPriceGap);
   outLadderLevel = ladderLevel;

// SL locked distance: Type-specific Level 1 lock; each next level adds its schedule's stepPriceGap.
   double lockedDistance = baseLockSL + ((ladderLevel - 1) * stepPriceGap);

   double ladderSL = 0.0;
   if(orderType == OP_BUY)
      ladderSL = NormalizeDouble(openPrice + lockedDistance, Digits);
   else
      if(orderType == OP_SELL)
         ladderSL = NormalizeDouble(openPrice - lockedDistance, Digits);

   return ladderSL;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
double CalculateProportionalLadderSL(int orderType, double openPrice, double orderLots)
  {
   int dummyLevel = 0;
   return CalculateProportionalLadderSLWithLevel(orderType, openPrice, orderLots, dummyLevel);
  }



//+------------------------------------------------------------------+
//| SecureOneDollarProfit: Lot & Multiplier-based Profit Ladder      |
//+------------------------------------------------------------------+
void SecureOneDollarProfit()
  {
   if(SecureOneDollarProfitPerOrder <= 0.0 || GetTotalEAOrders() <= 0)
      return;

   double slGapMin = GetEffectiveMinSLModifyGap();
   RefreshRates();

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int type = OrderType();
      if(type != OP_BUY && type != OP_SELL)
         continue;

      if(IsIndividualProfitLadderPausedForOrder(type))
         continue;

      double orderLots = OrderLots();
      if(orderLots <= 0.0)
         continue;

      if(IsFLIPBasketSupportOrder(OrderTicket(), OrderComment()) || IsAnyRecoveryOrder(OrderTicket(), OrderComment()) || ShouldExcludeType3OrderFromStandardExit(OrderTicket(), OrderComment()))
         continue;

      double currentSL = OrderStopLoss();
      double openPrice = OrderOpenPrice();
      int ticket       = OrderTicket();
      double currentTP = OrderTakeProfit();
      double curPL     = OrderProfit() + OrderSwap() + OrderCommission();

      // Check minimum profit with multiplier ($1.00 * multiplier)
      int mult = (balancelomultipler > 0) ? balancelomultipler : 1;
      double minProfitUSD = 1.0 * mult;
      if(curPL < minProfitUSD)
         continue; // Order must reach at least $1.00 * multiplier before securing profit

      int ladderLevel = 0;
      double ladderSL = CalculateProportionalLadderSLWithLevel(type, openPrice, orderLots, ladderLevel);
      if(ladderSL <= 0.0)
         continue;

      double newSL = ladderSL;
      bool canModify = false;

      if(type == OP_BUY)
        {
         if(newSL >= openPrice && (currentSL == 0.0 || newSL >= currentSL + slGapMin))
            canModify = true;
        }
      else
         if(type == OP_SELL)
           {
            if(newSL <= openPrice && (currentSL == 0.0 || newSL <= currentSL - slGapMin))
               canModify = true;
           }

      // Modify order to lock profit at this ladder rung
      if(canModify)
        {
         ResetLastError();
         bool modified = SafeOrderModify(ticket, openPrice, newSL, currentTP, 0, (type == OP_BUY ? clrGreen : clrTomato), "CommonProfitLadder", StringFormat("Profit ladder Level %d (PL=$%.2f >= $%.2f)", ladderLevel, curPL, minProfitUSD));

         if(modified)
           {
            double actualSL = newSL;
            if(OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES))
               actualSL = OrderStopLoss();
            if(currentSL == 0.0 || MathAbs(actualSL - currentSL) >= Point * 0.5)
              {
               double curAngLog = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
               string angModeStr = IsLadderType2AngleRange(MathAbs(curAngLog)) ?
                                   StringFormat(" [TYPE 2 Table B | Ang:%.1f deg (3<|Ang|<=8: L1=$200, SL=$50, Step=$150)]", curAngLog) :
                                   StringFormat(" [TYPE 1 Table A | Ang:%.1f deg (L1=$125, SL=$50, Step=$50)]", curAngLog);

               Print("Secured Common Profit Ladder | Level=", ladderLevel,
                     " | Ticket=", ticket,
                     " | Lots=", DoubleToString(orderLots, 2),
                     " | Type=", (type == OP_BUY ? "BUY" : "SELL"),
                     " | P/L=$", DoubleToString(curPL, 2), " >= $", DoubleToString(minProfitUSD, 2),
                     " | New SL=", DoubleToString(actualSL, Digits),
                     angModeStr);

               // USER RULE (VMULTI-1241): Half-close order (>0.01L) after every ladder SL modify from Level 1+ (any EMA angle)
               if(InpEnableSteepAngleLadderHalfClose && ladderLevel >= InpSteepAngleLadderHalfCloseStartLevel)
                 {
                  double curAngleLadder = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
                  double minLotL  = MarketInfo(Symbol(), MODE_MINLOT);
                  double lotStepL = MarketInfo(Symbol(), MODE_LOTSTEP);
                  if(minLotL <= 0.0)
                     minLotL = 0.01;
                  if(lotStepL <= 0.0)
                     lotStepL = 0.01;

                  double normLotsL = NormalizeDouble(orderLots, 2);
                  if(normLotsL > minLotL + 0.00001)
                    {
                     double halfCloseLots = MathFloor(((normLotsL * 0.5) + 0.00001) / lotStepL) * lotStepL;
                     halfCloseLots = NormalizeDouble(halfCloseLots, 2);
                     if(halfCloseLots < minLotL)
                        halfCloseLots = minLotL;

                     if(halfCloseLots >= minLotL && (normLotsL - halfCloseLots) >= (minLotL - 0.00001))
                       {
                        if(IsInitProtectedOrderBlockedForClose(ticket, "", "SecureOneDollarProfit_LadderHalf"))
                           continue;
                        bool halfClosed = false;
                        double closePx = 0.0;
                        for(int attempt = 0; attempt < 3; attempt++)
                          {
                           RefreshRates();
                           closePx = (type == OP_BUY) ? Bid : Ask;
                           closePx = NormalizeDouble(closePx, Digits);
                           ResetLastError();
                           halfClosed = OrderClose(ticket, halfCloseLots, closePx, Slippage, (type == OP_BUY ? clrLimeGreen : clrOrangeRed));
                           if(halfClosed)
                              break;
                           int err = GetLastError();
                           Print(">>> [LADDER HALF-CLOSE RETRY] Ticket=#", ticket,
                                 " | Attempt=", (attempt + 1), " | Lots=", DoubleToString(halfCloseLots, 2), " | Error=", err);
                           LogEAError(err, "OrderClose(LadderHalf)", ticket, StringFormat("Attempt=%d Lots=%.2f Px=%s", (attempt + 1), halfCloseLots, DoubleToString(closePx, Digits)));
                           Sleep(100);
                          }

                        if(halfClosed)
                          {
                           string ladHalfReason = StringFormat("Ladder Level %d half-close (PL=$%.2f)", ladderLevel, curPL);
                           double estHalfPL = (normLotsL > 0.0) ? (curPL * (halfCloseLots / normLotsL)) : 0.0;
                           RecordOrderCloseReasonWithCaller(ticket, "CommonProfitLadderHalfClose", ladHalfReason);
                           LogOrderPartialCloseEvent(ticket, halfCloseLots, normLotsL, closePx, estHalfPL, "CommonProfitLadderHalfClose", ladHalfReason);
                           double remLotsL = NormalizeDouble(normLotsL - halfCloseLots, 2);
                           Print(">>> [LADDER HALF-CLOSE] Level=", ladderLevel,
                                 " | Ticket=#", ticket,
                                 " | Type=", (type == OP_BUY ? "BUY" : "SELL"),
                                 " | Closed=", DoubleToString(halfCloseLots, 2), "L of ", DoubleToString(normLotsL, 2), "L",
                                 " | Remaining=", DoubleToString(remLotsL, 2), "L (SL=", DoubleToString(actualSL, Digits), ")",
                                 " | ClosePrice=", DoubleToString(closePx, Digits),
                                 " | EMA Angle=", DoubleToString(curAngleLadder, 1), " deg");
                           InvalidateTotalEAOrdersCache();
                          }
                       }
                    }
                 }
              }
           }
         else
           {
            Print("Failed to secure profit for Ticket: ", ticket, " | Error: ", GetLastError());
           }
        }
     }
  }
//2026.09.22 09:42:18.950   2026.08.02 09:29:21  SSLCHANEL-1 BTCUSDm,M1: 5% EQUITY LADDER TARGET ADJUSTED | Baseline=$124.88 | CurrentEquity=$103.89 | OldTarget=$131.12 | Difference=$27.23 | NewTarget=$108.89
double gbltargetEquity=0;
int gbltargetEquityCounter=0;

//+------------------------------------------------------------------+
//| DrawTargetEquityHitCircle: Draws green circle icon on chart      |
//| when target equity (gbltargetEquity) is hit.                     |
//+------------------------------------------------------------------+
void DrawTargetEquityHitCircle(datetime time, double price, double targetVal, int step)
  {
   static datetime lastHitTime = 0;
   static double   lastHitTarget = 0.0;
// Prevent duplicate drawing on same bar for identical target value
   if(time == lastHitTime && MathAbs(targetVal - lastHitTarget) < 0.01)
      return;

   string objName = PREFIX + "TARGET_EQ_HIT_" + IntegerToString((int)time) + "_" + IntegerToString((int)targetVal);

   if(ObjectFind(0, objName) < 0)
     {
      // 1. Solid Green Circle Icon (Wingdings 159, Max Width 5)
      ObjectCreate(0, objName, OBJ_ARROW, 0, time, price);
      ObjectSetInteger(0, objName, OBJPROP_ARROWCODE, 159); // Wingdings 159: Solid circle / dot
      ObjectSetInteger(0, objName, OBJPROP_COLOR, clrLime); // Vibrant green color
      ObjectSetInteger(0, objName, OBJPROP_WIDTH, 5);       // Thick, highly visible
      ObjectSetInteger(0, objName, OBJPROP_BACK, false);
      ObjectSetInteger(0, objName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, objName, OBJPROP_HIDDEN, false);
      ObjectSetString(0, objName, OBJPROP_TOOLTIP, StringFormat("Target Equity Hit: $%.2f | Step %d | Time: %s", targetVal, step, TimeToString(TimeCurrent(), TIME_SECONDS)));

      // 2. Descriptive Label Underneath Circle
      string lblName = objName + "_LBL";
      if(ObjectFind(0, lblName) < 0)
        {
         double lblPrice = price - MathMax(30 * Point, 15.0);
         ObjectCreate(0, lblName, OBJ_TEXT, 0, time, lblPrice);
         ObjectSetString(0, lblName, OBJPROP_TEXT, StringFormat("EQ Hit #%d ($%.2f)", step, targetVal));
         ObjectSetString(0, lblName, OBJPROP_FONT, "Arial Bold");
         ObjectSetInteger(0, lblName, OBJPROP_FONTSIZE, 8);
         ObjectSetInteger(0, lblName, OBJPROP_COLOR, clrLime);
         ObjectSetInteger(0, lblName, OBJPROP_BACK, false);
         ObjectSetInteger(0, lblName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, lblName, OBJPROP_HIDDEN, false);
        }

      ChartRedraw(0);
      lastHitTime = time;
      lastHitTarget = targetVal;
     }
  }

//+------------------------------------------------------------------+
//| Manage 5% / Step Ladder Target and Baseline                      |
//| Automatically resets target when account balance drops (e.g. SL) |
//| and trails target forward as profits are secured.                |
//+------------------------------------------------------------------+
void Manage5PercentLadderReset()
  {
   if(CloseOrdersAtProfitFromOpeningBalanceEveryStep <= 0.0)
      return;

   double currentBalance = AccountBalance();
   double curEquity      = AccountEquity();

// 1. Initial setup of baseline if uninitialized
   if(Ladder5PercentBaseline <= 0.0)
     {
      Ladder5PercentBaseline = currentBalance;
      gbltargetEquityCounter = 0;
     }

// 2. If no open market orders, keep baseline synchronized with current balance
   int marketOrders = GetTotalBuyOrders() + GetTotalSellOrders();
   if(marketOrders == 0)
     {
      Ladder5PercentBaseline = currentBalance;
      gbltargetEquityCounter = 0;
     }
// 3. Balance fall-down check: If an order hit negative loss SL and balance dropped below baseline
   else
      if(Ladder5PercentBaseline - currentBalance >= 0.01)
        {
         Print(
            "5% EQUITY LADDER RESET (BALANCE DROP) | OldBaseline=$", DoubleToString(Ladder5PercentBaseline, 2),
            " | NewBalance=$", DoubleToString(currentBalance, 2),
            " | DroppedBy=$", DoubleToString(Ladder5PercentBaseline - currentBalance, 2),
            " | Resetting baseline and target."
         );
         Ladder5PercentBaseline = currentBalance;
         gbltargetEquityCounter = 0;
        }
      // 4. Balance increase check: If orders closed in profit and balance increased above baseline
      else
         if(currentBalance - Ladder5PercentBaseline >= 0.01)
           {
            Print(
               "5% EQUITY LADDER BASELINE ADVANCED (PROFIT BANKED) | OldBaseline=$", DoubleToString(Ladder5PercentBaseline, 2),
               " | NewBalance=$", DoubleToString(currentBalance, 2),
               " | Gained=$", DoubleToString(currentBalance - Ladder5PercentBaseline, 2)
            );
            Ladder5PercentBaseline = currentBalance;
            gbltargetEquityCounter = 0;
           }

// 5. Calculate step amount based on multiplier
   double stepVal = (CloseOrdersAtProfitFromOpeningBalanceEveryStep > 0.0) ? CloseOrdersAtProfitFromOpeningBalanceEveryStep : 2.0;
   double stepAmount = stepVal * (balancelomultipler > 0 ? balancelomultipler : 1);

// 6. Calculate target equity based on baseline + current ladder step
   double targetEquity = Ladder5PercentBaseline + (stepAmount * (gbltargetEquityCounter + 1));
   gbltargetEquity = targetEquity;

// 7. Check if target equity reached
   if(curEquity >= targetEquity)
     {
      // USER RULE: If only ONE order is open and moving in positive profit direction,
      // PAUSE the equity profit hit process! Let the single-order profit ladder manage it.
      if(InpPauseEquityProfitHitOnSingleWinningOrder)
        {
         int mktCount = 0;
         int posCount = 0;
         int singleTkt = 0;
         double singlePL = 0.0;
         for(int i = OrdersTotal() - 1; i >= 0; i--)
           {
            if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
               continue;
            if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
               continue;
            if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
               continue;
            int oType = OrderType();
            if(oType == OP_BUY || oType == OP_SELL)
              {
               mktCount++;
               double pl = OrderProfit() + OrderSwap() + OrderCommission();
               if(pl > 0.0)
                 {
                  posCount++;
                  singleTkt = OrderTicket();
                  singlePL = pl;
                 }
              }
           }
         if(mktCount == 1 && posCount == 1)
           {
            static datetime lastLogTime = 0;
            if(TimeCurrent() - lastLogTime >= 10)
              {
               lastLogTime = TimeCurrent();
               Print(">>> [TARGET EQUITY HIT PAUSED] Only 1 order open (#", singleTkt,
                     ") moving in profit direction (+$", DoubleToString(singlePL, 2),
                     "). Pausing target equity hit process to let single-order ladder run!");
              }
            return;
           }
        }

      Print(
         "5% EQUITY LADDER TARGET REACHED (Step ", (gbltargetEquityCounter + 1), ")",
         " | Equity=$", DoubleToString(curEquity, 2),
         " | Target=$", DoubleToString(targetEquity, 2),
         " | Baseline=$", DoubleToString(Ladder5PercentBaseline, 2),
         " | Securing open orders profit."
      );

      // Display circle green color icon on chart
      double iconOffset = MathMax(50 * Point, 25.0);
      DrawTargetEquityHitCircle(Time[0], Low[0] - iconOffset, targetEquity, gbltargetEquityCounter + 1);

      // Modify open orders to secure profit
      ModifyOpenOrdersToSecureProfit();

      // Advance to next ladder step
      gbltargetEquityCounter++;
      gbltargetEquity = Ladder5PercentBaseline + (stepAmount * (gbltargetEquityCounter + 1));

      InitializeDayProfitLadder();
     }
  }
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void Manage5PercentLadderResetOld()
  {
   if(Ladder5PercentBaseline <= 0.0)
     {
      Ladder5PercentBaseline = AccountBalance();
      return;
     }

   double targetEquity = Ladder5PercentBaseline * (1.0 + (CloseOrdersAtProfitFromOpeningBalanceEveryStep*balancelomultipler / 100.0));

   if(AccountEquity() >= targetEquity)
     {
      Print("5% Equity Ladder Target Reached. Closing all orders and resetting.");
      // for(int i = OrdersTotal() - 1; i >= 0; i--)
      //   {
      //    if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
      //      {
      //       if(OrderSymbol() == Symbol() && OrderMagicNumber() == MagicNumber)
      //         {
      //          int type = OrderType();
      //          if(type == OP_BUY || type == OP_SELL)
      //             SafeOrderClose(OrderTicket(), OrderLots(), type, Slippage, (type == OP_BUY ? clrRed : clrBlue));
      //          else
      //             if(type == OP_BUYSTOP || type == OP_SELLSTOP || type == OP_BUYLIMIT || type == OP_SELLLIMIT)
      //                SafeOrderDelete(OrderTicket(), clrRed);
      //         }
      //      }
      //   }
      ModifyOpenOrdersToSecureProfit();


      Ladder5PercentBaseline = AccountBalance();

      InitializeDayProfitLadder();
      // DayProfitLadderTradingStopped = false;
      // OrderCreatedThisCandle = false;
      // LastOrderCandleTime = 0;
      // TradeResetThisTick = true;

      // int currentSignal = GlobalSSLDirection;
      // if(currentSignal == 1)
      //    OpenBuy();
      // else
      //    if(currentSignal == -1)
      //       OpenSell();
     }
  }


//====================================================================
// R2: ManageFlipProfitLadder
//====================================================================
//+------------------------------------------------------------------+
//| Manage Continuous EMA Flip Profit Ladder                         |
//+------------------------------------------------------------------+
void ManageFlipProfitLadder()
  {
   if(TradingHaltedUntilNextFlip || (FlipLadderStepUSD*balancelomultipler) <= 0)
      return;

// 1. Initialize the baseline if it is empty
   if(ActiveEquityBaseline <= 0.0 || OrdersTotal() == 0)
      ActiveEquityBaseline = AccountBalance() * SecurebaselinePercentage;

// === DIRECT SAFETY CHECK: HARD BASELINE FLOOR ===
   if(AccountEquity() <= ActiveEquityBaseline && GetDistanceToEMAPrice(OP_BUY, true) > 100)
     {
      Print("EMA SECURED BASELINE BREACHED | Equity ($", AccountEquity(), ") fell to or below baseline ($", ActiveEquityBaseline, ") | Halting trading.");

      DrawLadderHaltCircle(Time[0], High[0] + (50 * Point));
      TradingHaltedUntilNextFlip = true;
      LadderHaltStartTime = TimeCurrent();
      //CloseAndDeleteAllEAOrdersOnTradingStop();
      ///////////CloseAndDeleteNonEmaMatchingOrders();

      ModifyOpenOrdersToSecureProfit();


      return;
     }

// 2. Calculate continuous profit based on actual Account Equity
   double totalContinuousProfit = AccountEquity() - ActiveEquityBaseline;

// 3. Track the highest watermark profit reached
   if(totalContinuousProfit > HighestCycleProfitUSD)
     {
      HighestCycleProfitUSD = totalContinuousProfit;
     }

// 4. Calculate ladder level
//  if(FlipLadderStepUSD==0) FlipLadderStepUSD=1;

   int ladderLevel = (int)MathFloor(HighestCycleProfitUSD / (FlipLadderStepUSD*balancelomultipler));

// 5. Action taken when a new level is reached
   if(ladderLevel > HighestLadderLevelThisCycle && ladderLevel >= 1)
     {
      HighestLadderLevelThisCycle = ladderLevel;
      DrawLadderBox(Time[0], High[0] + (30 * Point), ladderLevel);

      // RATCHET UPWARD: Shift the secured baseline upward with each new level achieved
      // This locks in a higher baseline floor (e.g., 90% of current equity or stepping up by the ladder step)
      ActiveEquityBaseline = AccountBalance() * SecurebaselinePercentage;

      Print("LEVEL UP: Reached Level ", ladderLevel, " | Secured Baseline Ratcheted to: $", ActiveEquityBaseline);
     }

// 6. Manage locked profit targets for the current tier
   if(ladderLevel >= 1)
     {
      double lockedProfitTarget = (ladderLevel - FlipStepbackLevelCount) * (FlipLadderStepUSD*balancelomultipler);

      if(totalContinuousProfit <= lockedProfitTarget)
        {
         Print("EMA CONTINUOUS LADDER TRIGGERED | Peak was +$", HighestCycleProfitUSD,
               " | Retraced to lock +$", lockedProfitTarget,
               " | Halting trading and updating secured baseline.");

         ActiveEquityBaseline = AccountBalance() * SecurebaselinePercentage;

         DrawLadderHaltCircle(Time[0], High[0] + (50 * Point));
         TradingHaltedUntilNextFlip = true;
         LadderHaltStartTime = TimeCurrent();
         //CloseAndDeleteAllEAOrdersOnTradingStop();
         //////////////////CloseAndDeleteNonEmaMatchingOrders();
         //////////// ModifyOpenOrdersToSecureProfit();

        }
     }
  }


//====================================================================
// R3: CloseOppositeOrdersOnEmaDistance
//====================================================================

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CloseOppositeOrdersOnEmaDistance()
  {
   if(!EnableEmaDistanceClose || EmaCloseDistancePoints <= 0)
      return;
   if(!HasEmaFlippedSinceLoad)
      return;
   if(GetTotalEAOrders() <= 0)
      return;
   double ema = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   if(ema <= 0)
      return;
   RefreshRates();
   double buyCutoff  = ema - EmaCloseDistancePoints;
   double sellCutoff = ema + EmaCloseDistancePoints;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderOpenTime() > EmaFlipTime)
         continue;

      // ADD THIS EXACT LINE TO PROTECT YOUR RECOVERY BASKETS
      if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
         continue;

      int type = OrderType();
      if(type == OP_BUY && Bid < buyCutoff && EMADirection == -1)
        {
         Print("EMA DISTANCE TRIGGER: Closing PRE-FLIP BUY.");
         SafeOrderClose(OrderTicket(), OrderLots(), type, Slippage, clrRed, "CheckPreFlipEmaDistanceClose", "Pre-flip BUY below EMA cutoff");
        }
      if(type == OP_SELL && Ask > sellCutoff && EMADirection == 1)
        {
         Print("EMA DISTANCE TRIGGER: Closing PRE-FLIP SELL.");
         SafeOrderClose(OrderTicket(), OrderLots(), type, Slippage, clrBlue, "CheckPreFlipEmaDistanceClose", "Pre-flip SELL above EMA cutoff");
        }
     }
  }


//====================================================================
// R4: Live Price SL & Close Losing Orders
//====================================================================
//+------------------------------------------------------------------+
//| FallbackCloseOrderOnLiveSLModifyFail: Closes an order at market  |
//| when modifying SL to live price fails (network/broker/exception) |
//+------------------------------------------------------------------+
bool FallbackCloseOrderOnLiveSLModifyFail(int ticket, double netPL, int modErr, string callerTag, string reason)
  {
   if(!SelectOpenOrderByTicket(ticket))
      return true;

   int    fbType   = OrderType();
   if(fbType != OP_BUY && fbType != OP_SELL)
      return false;

   if(IsInitProtectedOrderBlockedForClose(ticket, OrderComment(), callerTag))
      return false;

   // Do not close orders with Err=0 when an active StopLoss is already set (e.g. slGapMin anti-spam skip)
   if(modErr == 0 && OrderStopLoss() > 0.0)
      return false;

   double fbLots   = OrderLots();
   color  fbClr    = (fbType == OP_BUY ? clrLimeGreen : clrTomato);
   string fbReason = StringFormat("%s | LiveSL Modify Fallback Close (Err=%d)", reason, modErr);

   bool prevForceBudget = g_eqDdForceCloseBudget;
   g_eqDdForceCloseBudget = true;
   bool fbClosed = SafeOrderCloseMarket(ticket, fbLots, Slippage, fbClr, callerTag, fbReason);
   if(!fbClosed && SelectOpenOrderByTicket(ticket))
     {
      ResetLastError();
      RefreshRates();
      double fbPx = NormalizeDouble((fbType == OP_BUY) ? MarketInfo(Symbol(), MODE_BID) : MarketInfo(Symbol(), MODE_ASK), Digits);
      fbClosed = OrderClose(ticket, fbLots, fbPx, Slippage, fbClr);
      if(fbClosed)
         RecordOrderCloseReasonWithCaller(ticket, callerTag, fbReason);
     }
   g_eqDdForceCloseBudget = prevForceBudget;

   if(fbClosed)
      PrintFormat("[%s - LIVE SL MODIFY FAILED CLOSE] Ticket #%d | Type=%s | Lots=%.2f | P/L=$%.2f | ModErr=%d -> Order CLOSED at market",
                  reason, ticket, (fbType == OP_BUY ? "BUY" : "SELL"), fbLots, netPL, modErr);
   else
      PrintFormat("[%s - LIVE SL MODIFY FAILED CLOSE ERROR] Ticket #%d | Type=%s | ModErr=%d | CloseErr=%d",
                  reason, ticket, (fbType == OP_BUY ? "BUY" : "SELL"), modErr, GetLastError());
   return fbClosed;
  }

//+------------------------------------------------------------------+
//| ModifyOpenOrdersToCurrentPriceSL                                 |
//| Locks in profit by moving SL of all open market orders to        |
//| current live market price (with minimum stop distance buffer).   |
//| Called on DailyEquityStopUSD target hit and on each +$5 step hit.|
//+------------------------------------------------------------------+
void ModifyOpenOrdersToCurrentPriceSL(string reason = "Daily Equity Target Hit", bool forceAllOrders = false, int orderTypeFilter = -1, string safeModifyCaller = "", double minNetProfitUSD = -999999999.0)
  {
   RefreshRates();
   double minDistance = GetRequiredStopDistance();
   if(minDistance < 20.0)
      minDistance = 20.0;

   double curBid = MarketInfo(Symbol(), MODE_BID);
   double curAsk = MarketInfo(Symbol(), MODE_ASK);
   int modifiedCount = 0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int    tkt   = OrderTicket();
      int    oType = OrderType();

      // Side filter: If orderTypeFilter specified (OP_BUY or OP_SELL), skip non-matching orders
      if(orderTypeFilter >= 0 && oType != orderTypeFilter)
         continue;

      if(!forceAllOrders)
        {
         // Exclude recovery, FLIPBasketSupport, and isolated Type 3 orders (M7_ stays dedicated; SPIKE allowed unless InpIsolateSpikeFromStandardExits=true)
         if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()) ||
            IsFLIPBasketSupportOrder(OrderTicket(), OrderComment()) ||
            ShouldExcludeType3OrderFromStandardExit(OrderTicket(), OrderComment()))
            continue;
        }

      double oOpen = OrderOpenPrice();
      double curSL = OrderStopLoss();
      double curTP = OrderTakeProfit();
      double netPL = OrderProfit() + OrderSwap() + OrderCommission();

      // Circle protection is profit-gated per order. Losing orders remain open
      // and are checked again on later ticks until they reach the threshold.
      if(netPL < minNetProfitUSD)
         continue;

      RefreshRates();
      curBid = MarketInfo(Symbol(), MODE_BID);
      curAsk = MarketInfo(Symbol(), MODE_ASK);

      double proposedSL   = 0.0;
      bool   shouldModify = false;

      if(oType == OP_BUY)
        {
         proposedSL = NormalizeDouble(curBid - minDistance, Digits);
         if((curBid - proposedSL) < minDistance)
            proposedSL = NormalizeDouble(curBid - minDistance, Digits);

         if(proposedSL >= curBid)
            continue;

         // For BUY: Set if no SL (0.0), or move SL forward (higher)
         if(curSL == 0.0 || (proposedSL > curSL && (proposedSL - curSL) >= Point))
           {
            shouldModify = true;
           }
        }
      else
         if(oType == OP_SELL)
           {
            proposedSL = NormalizeDouble(curAsk + minDistance, Digits);
            if((proposedSL - curAsk) < minDistance)
               proposedSL = NormalizeDouble(curAsk + minDistance, Digits);

            if(proposedSL <= curAsk)
               continue;

            // For SELL: Set if no SL (0.0), or move SL forward (lower)
            if(curSL == 0.0 || (proposedSL < curSL && (curSL - proposedSL) >= Point))
              {
               shouldModify = true;
              }
           }

      if(shouldModify && proposedSL > 0.0)
        {
         ResetLastError();
         bool modified = SafeOrderModify(tkt, oOpen, proposedSL, curTP, 0, (oType == OP_BUY ? clrLimeGreen : clrTomato), (safeModifyCaller != "" ? safeModifyCaller : "ModifyOpenOrdersToCurrentPriceSL"), reason);
         if(modified)
           {
            if(SelectOpenOrderByTicket(tkt))
              {
               modifiedCount++;
               Print(StringFormat("[DAILY EQ STEP SL - %s] Ticket #%d | Type=%s | P/L=$%.2f | Old SL=%.2f -> New SL=%.2f",
                                  reason, tkt, (oType == OP_BUY ? "BUY" : "SELL"), netPL, curSL, proposedSL));
              }
            else
               modifiedCount++;
           }
         else
           {
            FallbackCloseOrderOnLiveSLModifyFail(tkt, netPL, GetLastError(), "ModifyOpenOrdersToCurrentPriceSL_ErrClose", reason);
           }
        }
     }
  }

// Keep checking orders covered by a circle pause. An order that was losing
// when the circle appeared is modified once its net profit reaches $0.50 * multiplier.
void MonitorCirclePausedOrdersLiveSL()
  {
   double mult = (balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double minNetProfit = 0.50 * mult;

   if(g_sslBuyBlockedUntilEmaFlip)
      ModifyOpenOrdersToCurrentPriceSL("RED_CIRCLE_PAUSED_BUY_LIVE_SL_MONITOR", true, OP_BUY, "HLineLiveSL_CirclePauseBuy", minNetProfit);

   if(g_sslSellBlockedUntilEmaFlip)
      ModifyOpenOrdersToCurrentPriceSL("GREEN_CIRCLE_PAUSED_SELL_LIVE_SL_MONITOR", true, OP_SELL, "HLineLiveSL_CirclePauseSell", minNetProfit);
  }

//+------------------------------------------------------------------+
//| CloseLosingOrdersAndLiveSLProfitOrders                           |
//| USER RULE (V-SMALL-1022 / VMULTI-1267):                          |
//| When Reversal Protection (> $10 * Multiplier Loss) triggers:     |
//| 1. Closes ALL losing EA orders immediately at market price.      |
//| 2. Modifies ALL profitable EA orders with live stop-loss price.  |
//+------------------------------------------------------------------+
void CloseLosingOrdersAndLiveSLProfitOrders(string reason = "Max Floating Loss Reversal Protection", bool forceAllOrders = false)
  {
   bool prevForceBudget = g_eqDdForceCloseBudget;
   g_eqDdForceCloseBudget = true;

   RefreshRates();
   double minDistance = GetRequiredStopDistance();
   if(minDistance < 20.0)
      minDistance = 20.0;

   int closedLossCount     = 0;
   int modifiedProfCount   = 0;
   int closedFallbackCount = 0;

// Pass 1: Close all losing EA market orders immediately at market price
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;
      if(!forceAllOrders)
        {
         // Preserve isolated Type 3 orders (M7_, or SPIKE when InpIsolateSpikeFromStandardExits=true) on Daily Equity Target ($4) hit
         if(ShouldExcludeType3OrderFromStandardExit(OrderTicket(), OrderComment()) || ShouldShieldSpikeOrderFromExit(OrderTicket(), OrderComment(), false))
            continue;
        }

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL < 0.0)
        {
         int    tkt    = OrderTicket();
         double lots   = OrderLots();
         if(IsInitProtectedOrderBlockedForClose(tkt, OrderComment(), "CloseLosingOrdersAndLiveSLProfitOrders"))
            continue;
         bool   closed = SafeOrderCloseMarket(tkt, lots, Slippage, (oType == OP_BUY ? clrTomato : clrOrangeRed), "CloseLosingOrdersAndLiveSLProfitOrders", reason);
         if(!closed)
           {
            RefreshRates();
            double cPx = (oType == OP_BUY) ? Bid : Ask;
            closed = OrderClose(tkt, lots, cPx, Slippage, clrTomato);
            if(closed)
               RecordOrderCloseReasonWithCaller(tkt, "CloseLosingOrdersAndLiveSLProfitOrders", reason);
           }
         if(closed)
           {
            closedLossCount++;
            PrintFormat("[%s - CLOSE LOSS ORDER] Ticket #%d | Type=%s | Lots=%.2f | Net Loss=$%.2f",
                        reason, tkt, (oType == OP_BUY ? "BUY" : "SELL"), lots, netPL);
           }
        }
     }

// Pass 2: Modify remaining profitable EA market orders with Live Stop Loss price
   RefreshRates();
   double curBid = MarketInfo(Symbol(), MODE_BID);
   double curAsk = MarketInfo(Symbol(), MODE_ASK);

   for(int j = OrdersTotal() - 1; j >= 0; j--)
     {
      if(!OrderSelect(j, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;
      if(!forceAllOrders && ShouldExcludeType3OrderFromStandardExit(OrderTicket(), OrderComment()))
         continue;

      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL >= 0.0)
        {
         int    tkt   = OrderTicket();
         double oOpen = OrderOpenPrice();
         double curSL = OrderStopLoss();
         double curTP = OrderTakeProfit();

         RefreshRates();
         curBid = MarketInfo(Symbol(), MODE_BID);
         curAsk = MarketInfo(Symbol(), MODE_ASK);

         double proposedSL   = 0.0;
         bool   shouldModify = false;

         if(oType == OP_BUY)
           {
            proposedSL = NormalizeDouble(curBid - minDistance, Digits);
            if((curBid - proposedSL) < minDistance)
               proposedSL = NormalizeDouble(curBid - minDistance, Digits);

            if(proposedSL >= curBid || proposedSL <= 0.0)
              {
               if(FallbackCloseOrderOnLiveSLModifyFail(tkt, netPL, 130, "CloseLosingOrdersAndLiveSLProfitOrders_InvalidSLClose", reason))
                  closedFallbackCount++;
               continue;
              }

            if(curSL == 0.0 || (proposedSL > curSL && (proposedSL - curSL) >= Point))
              {
               shouldModify = true;
              }
           }
         else
            if(oType == OP_SELL)
              {
               proposedSL = NormalizeDouble(curAsk + minDistance, Digits);
               if((proposedSL - curAsk) < minDistance)
                  proposedSL = NormalizeDouble(curAsk + minDistance, Digits);

               if(proposedSL <= curAsk || proposedSL <= 0.0)
                 {
                  if(FallbackCloseOrderOnLiveSLModifyFail(tkt, netPL, 130, "CloseLosingOrdersAndLiveSLProfitOrders_InvalidSLClose", reason))
                     closedFallbackCount++;
                  continue;
                 }

               if(curSL == 0.0 || (proposedSL < curSL && (curSL - proposedSL) >= Point))
                 {
                  shouldModify = true;
                 }
              }

         if(shouldModify && proposedSL > 0.0)
           {
            ResetLastError();
            bool modified = SafeOrderModify(tkt, oOpen, proposedSL, curTP, 0, (oType == OP_BUY ? clrLimeGreen : clrTomato), "CloseLosingOrdersAndLiveSLProfitOrders_LiveSL", reason);
            if(modified)
              {
               if(!SelectOpenOrderByTicket(tkt))
                  closedFallbackCount++;
               else
                 {
                  modifiedProfCount++;
                  PrintFormat("[%s - LIVE SL PROFIT ORDER] Ticket #%d | Type=%s | Profit=+$%.2f | Old SL=%.2f -> Live SL=%.2f",
                              reason, tkt, (oType == OP_BUY ? "BUY" : "SELL"), netPL, curSL, proposedSL);
                 }
              }
            else
              {
               if(FallbackCloseOrderOnLiveSLModifyFail(tkt, netPL, GetLastError(), "CloseLosingOrdersAndLiveSLProfitOrders_ModErrClose", reason))
                  closedFallbackCount++;
              }
           }
        }
     }

   g_eqDdForceCloseBudget = prevForceBudget;
   PrintFormat("[%s COMPLETE] Closed %d losing orders | Clamped %d profitable orders to Live SL | Fallback-closed %d orders",
               reason, closedLossCount, modifiedProfCount, closedFallbackCount);
  }


//====================================================================
// R5: ManageOverallBasketProfit
//====================================================================
//+------------------------------------------------------------------+
//| Manage Overall Basket Profit (Requires Both Buy and Sell Orders) |
//+------------------------------------------------------------------+
void ManageOverallBasketProfit()
  {
   if(!InpEnableOverallBasketProfitModify)
      return;

   UpdateOrderCacheIfNeeded();
   if(g_orderCache.buyOrders <= 0 && g_orderCache.sellOrders <= 0)
      return;

   double totalBasketProfit = g_orderCache.buyPL + g_orderCache.sellPL;
   double targetProfit = (InpOverallBasketProfitTargetUSD > 0.0 ? InpOverallBasketProfitTargetUSD : 1.0) * balancelomultipler;

   if(totalBasketProfit > targetProfit)
     {
      RefreshRates();
      double minStopDist = GetRequiredStopDistance();
      double gap = (InpOverallBasketSLGapUSD > 0.0) ? InpOverallBasketSLGapUSD : 150.0;

      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         if(IsFLIPBasketSupportOrder(OrderTicket(), OrderComment()) || IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
            continue;

         int tkt = OrderTicket();
         int oType = OrderType();
         double oOpen = OrderOpenPrice();
         double curSL = OrderStopLoss();
         double curTP = OrderTakeProfit();

         double curPL = OrderProfit() + OrderSwap() + OrderCommission();
         double proposedSL = GetTrendAwareStopLoss(oType, gap, curSL, "Method 5", curPL, oOpen);

         double rawProfitGap = (oType == OP_BUY) ? (Bid - oOpen) : (oOpen - Ask);
         bool isSteepAngle = (InpEnableDoubleSlGapOnSteepAngle && MathAbs(GlobalEmaAngle30) > InpDoubleSlGapAngle);
         bool isProfitGapReached = (rawProfitGap > InpDoubleSlMinProfitGapRaw);

         // Clamp proposedSL to openPrice or breathing SL if profit gap reached (USER RULE: VMULTI-1096 & VMULTI-1105)
         double beFloorM5 = GetEmaAngleBreakevenBreathingSL(oType, oOpen, oOpen);
         if(isProfitGapReached)
           {
            if(oType == OP_BUY && proposedSL < beFloorM5)
               proposedSL = beFloorM5;
            else
               if(oType == OP_SELL && proposedSL > beFloorM5)
                  proposedSL = beFloorM5;
           }

         bool allowBreathingWidening = (isSteepAngle && isProfitGapReached && (oType == OP_BUY ? proposedSL >= beFloorM5 : proposedSL <= beFloorM5));

         if(oType == OP_BUY)
           {
            if(proposedSL < Bid && (curSL == 0.0 || (proposedSL > curSL && (proposedSL - curSL) >= MinimumSLModifyGapRaw) ||
                                    (allowBreathingWidening && MathAbs(proposedSL - curSL) >= MinimumSLModifyGapRaw)))
              {
               if(SafeOrderModify(tkt, oOpen, proposedSL, curTP, 0, clrLimeGreen, "Method 5"))
                 {
                  int totalBasketOrders = g_orderCache.buyOrders + g_orderCache.sellOrders;
                  RecordMethodModification(tkt, 5, totalBasketOrders, totalBasketProfit);
                 }
              }
           }
         else
            if(oType == OP_SELL)
              {
               if(proposedSL > Ask && (curSL == 0.0 || (proposedSL < curSL && (curSL - proposedSL) >= MinimumSLModifyGapRaw) ||
                                       (allowBreathingWidening && MathAbs(proposedSL - curSL) >= MinimumSLModifyGapRaw)))
                 {
                  if(SafeOrderModify(tkt, oOpen, proposedSL, curTP, 0, clrTomato, "Method 5"))
                    {
                     int totalBasketOrders = g_orderCache.buyOrders + g_orderCache.sellOrders;
                     RecordMethodModification(tkt, 5, totalBasketOrders, totalBasketProfit);
                    }
                 }
              }
        }
     }
  }


//====================================================================
// R6: CloseOpposite Orders
//====================================================================
//+------------------------------------------------------------------+
//| Close opposite orders created before signal change with loss > $2 |
//+------------------------------------------------------------------+
void CloseOppositeLosingOrdersBeforeSignal(int newSignalType)
  {
   if(!EAStartupComplete)
      return;

   RefreshRates();

// Loop through all open trades
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(IsFLIPBasketSupportOrder(OrderTicket(), OrderComment()) || IsAnyRecoveryOrder(OrderTicket(), OrderComment()) || ShouldExcludeType3OrderFromStandardExit(OrderTicket(), OrderComment()) || ShouldShieldSpikeOrderFromExit(OrderTicket(), OrderComment(), true))
         continue;

      int orderType = OrderType();
      int ticket = OrderTicket();
      double lots = OrderLots();
      double orderPL = OrderProfit() + OrderSwap() + OrderCommission();

      // 1. Check if the open order is directly opposite to the incoming signal
      bool isOppositeSignal = ((newSignalType == OP_BUY && orderType == OP_SELL) ||
                               (newSignalType == OP_SELL && orderType == OP_BUY));

      // 2. Check if the order was created before the last EMA flip / signal change
      bool isBeforeSignalChange = (EmaFlipTime > 0 && OrderOpenTime() < EmaFlipTime);

      // 3. Calculate loss threshold: $2.00 per 0.01 lot step (scaled by lot size)
      double lossThreshold = -2.0 * (lots / 0.01);
      bool isLossExceeded = (orderPL <= lossThreshold);

      // If all conditions match, close the losing opposite order immediately
      if(isOppositeSignal && isBeforeSignalChange && isLossExceeded)
        {
         Print("OPPOSITE LOSING ORDER CLOSED: Ticket #", ticket,
               " | Type: ", GetOrderTypeText(orderType),
               " | Loss: $", DoubleToString(orderPL, 2),
               " | Threshold: $", DoubleToString(lossThreshold, 2));

         SafeOrderClose(ticket, lots, orderType, Slippage, (orderType == OP_BUY ? clrRed : clrBlue), "CloseOppositeLosingOrdersPreFlip", StringFormat("Pre-flip opposite loss $%.2f <= $%.2f", orderPL, lossThreshold));
        }
     }
  }
//+------------------------------------------------------------------+
//| Standalone: Close profitable opposite orders on SSL signal       |
//+------------------------------------------------------------------+
void CloseOppositeProfitableOrdersIndependent(int newSignalType)
  {
   if(!EAStartupComplete)
      return;

   RefreshRates();

// Loop through all open trades
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(IsFLIPBasketSupportOrder(OrderTicket(), OrderComment()) || IsAnyRecoveryOrder(OrderTicket(), OrderComment()) || ShouldExcludeType3OrderFromStandardExit(OrderTicket(), OrderComment()) || ShouldShieldSpikeOrderFromExit(OrderTicket(), OrderComment(), true))
         continue;

      int orderType = OrderType();
      int ticket = OrderTicket();
      double lots = OrderLots();
      double orderPL = OrderProfit() + OrderSwap() + OrderCommission();

      // Calculate profit threshold: $0.25 per 0.01 lot step
      double profitThreshold = 0.25 * (lots / 0.01);

      // Check if the open order is directly opposite to the incoming signal
      bool isOppositeSignal = ((newSignalType == OP_BUY && orderType == OP_SELL) ||
                               (newSignalType == OP_SELL && orderType == OP_BUY));

      // If it's an opposite signal and has reached or exceeded the profit threshold, close it immediately
      if(isOppositeSignal && orderPL >= profitThreshold)
        {
         Print("INDEPENDENT CLOSE TRIGGERED: Ticket #", ticket,
               " | Type: ", GetOrderTypeText(orderType),
               " | Profit: $", DoubleToString(orderPL, 2),
               " | Threshold: $", DoubleToString(profitThreshold, 2));

         // SafeOrderClose(ticket, lots, orderType, Slippage, (orderType == OP_BUY ? clrRed : clrBlue));

         double targetSL = Bid - (15 * Point); // Example for a Buy order
         ModifyOrderStopLossByTicket(ticket, targetSL);
        }
     }
  }


//====================================================================
// R7: CheckEquityBalanceProfitTarget
//====================================================================

//+------------------------------------------------------------------+
//| Close all orders if Equity exceeds Balance by $1.00 or more     |
//+------------------------------------------------------------------+
void CheckEquityBalanceProfitTarget()
  {
   if(!InpEnableEquityBalanceProfitTarget)
      return; // DISABLED: Manage5PercentLadderReset handles equity targets cleanly

   double accountBalance = AccountBalance();
   double accountEquity  = AccountEquity();
   double targetProfit   = accountBalance + (Ladder1ProfitUSD * 5);

// Check if Equity has reached the protection target
   if(accountEquity >= targetProfit)
     {
      Print("Equity Target Reached! Balance: $", DoubleToString(accountBalance, 2),
            " | Equity: $", DoubleToString(accountEquity, 2), ". Modifying open orders to lock in profit and continuing trading.");

      // Modify open positions to lock in profit instead of closing them
      ModifyOpenOrdersToSecureProfit();
     }
  }


//====================================================================
// R8: CloseAll Buy/Sell/Spike & Spike Ladder & Basket Profit
//====================================================================
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| CloseAllOpenBuyOrders: Closes all open BUY market orders and     |
//| deletes any pending BUY stop/limit orders.                       |
//+------------------------------------------------------------------+
void CloseAllOpenBuyOrders(string reason = "")
  {
   static datetime lastBuyCloseLog = 0;
   if(TimeCurrent() - lastBuyCloseLog >= 5)
     {
      Print(">>> [BASKET CLOSE] Securing/Closing ALL open BUY orders (Reason: ", reason, ")...");
      lastBuyCloseLog = TimeCurrent();
     }
   int buyTickets[100];
   double buyLotsArr[100];
   int buyCount = 0;
   int pendingTickets[100];
   int pendingCount = 0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType == OP_BUY)
        {
         if(buyCount < 100)
           {
            buyTickets[buyCount]   = OrderTicket();
            buyLotsArr[buyCount]   = OrderLots();
            buyCount++;
           }
        }
      else
         if(oType == OP_BUYSTOP || oType == OP_BUYLIMIT)
           {
            if(pendingCount < 100)
              {
               pendingTickets[pendingCount] = OrderTicket();
               pendingCount++;
              }
           }
     }

   for(int m = 0; m < buyCount; m++)
     {
      int tkt = buyTickets[m];
      double lts = buyLotsArr[m];

      if(ServerRecoveryPending || !IsConnected())
        {
         SafeOrderCloseMarket(tkt, lts, Slippage, clrRed, "CloseAllOpenBuyOrders", (reason != "" ? reason : "BASKET_PROFIT_CLOSE"));
         continue;
        }

      // Protect recovery orders: never close recovery orders via regular basket close
      if(IsAnyRecoveryOrder(tkt))
         continue;
      RecordOrderCloseReasonWithCaller(tkt, "CloseAllOpenBuyOrders", (reason != "" ? reason : "BASKET_PROFIT_CLOSE"));
      SafeOrderClose(tkt, lts, OP_BUY, Slippage, clrRed, "CloseAllOpenBuyOrders", (reason != "" ? reason : "BASKET_PROFIT_CLOSE"));
     }

   for(int p = 0; p < pendingCount; p++)
     {
      SafeOrderDelete(pendingTickets[p], clrYellow, "CloseAllOpenBuyOrders", (reason != "" ? reason : "Buy basket profit pending cleanup"));
     }

   InvalidateTotalEAOrdersCache();
   InitializeFLIPBasketSupportTracking();
  }

//+------------------------------------------------------------------+
//| CloseAllOpenSellOrders: Closes all open SELL market orders and    |
//| deletes any pending SELL stop/limit orders.                      |
//+------------------------------------------------------------------+
void CloseAllOpenSellOrders(string reason = "")
  {
   static datetime lastSellCloseLog = 0;
   if(TimeCurrent() - lastSellCloseLog >= 5)
     {
      Print(">>> [BASKET CLOSE] Securing/Closing ALL open SELL orders (Reason: ", reason, ")...");
      lastSellCloseLog = TimeCurrent();
     }
   int sellTickets[100];
   double sellLotsArr[100];
   int sellCount = 0;
   int pendingTickets[100];
   int pendingCount = 0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType == OP_SELL)
        {
         if(sellCount < 100)
           {
            sellTickets[sellCount] = OrderTicket();
            sellLotsArr[sellCount] = OrderLots();
            sellCount++;
           }
        }
      else
         if(oType == OP_SELLSTOP || oType == OP_SELLLIMIT)
           {
            if(pendingCount < 100)
              {
               pendingTickets[pendingCount] = OrderTicket();
               pendingCount++;
              }
           }
     }

   for(int m = 0; m < sellCount; m++)
     {
      int tkt = sellTickets[m];
      double lts = sellLotsArr[m];

      if(ServerRecoveryPending || !IsConnected())
        {
         SafeOrderCloseMarket(tkt, lts, Slippage, clrBlue, "CloseAllOpenSellOrders", (reason != "" ? reason : "BASKET_PROFIT_CLOSE"));
         continue;
        }

      // Protect recovery orders: never close recovery orders via regular basket close
      if(IsAnyRecoveryOrder(tkt))
         continue;
      RecordOrderCloseReasonWithCaller(tkt, "CloseAllOpenSellOrders", (reason != "" ? reason : "BASKET_PROFIT_CLOSE"));
      SafeOrderClose(tkt, lts, OP_SELL, Slippage, clrBlue, "CloseAllOpenSellOrders", (reason != "" ? reason : "BASKET_PROFIT_CLOSE"));
     }

   for(int p = 0; p < pendingCount; p++)
     {
      SafeOrderDelete(pendingTickets[p], clrYellow, "CloseAllOpenSellOrders", (reason != "" ? reason : "Sell basket profit pending cleanup"));
     }

   InvalidateTotalEAOrdersCache();
   InitializeFLIPBasketSupportTracking();
  }

//+------------------------------------------------------------------+
//| CloseAllOpenSpikeOrders: Closes open market Spike orders         |
//+------------------------------------------------------------------+
void CloseAllOpenSpikeOrders(int orderType, string reason = "")
  {
   RefreshRates();
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderType() != orderType)
         continue;

      string cmt = GetEffectiveOrderComment(OrderTicket(), OrderComment());
      if(StringFind(cmt, "SPIKE") < 0)
         continue;

      int spkTkt   = OrderTicket();
      double spkPL = OrderProfit() + OrderSwap() + OrderCommission();
      RecordOrderCloseReason(spkTkt, (reason != "" ? reason : "SPIKE_LADDER_PROFIT_CLOSE"));
      if(SafeOrderCloseMarket(spkTkt, OrderLots(), Slippage, (orderType == OP_BUY ? clrLimeGreen : clrTomato)))
         RecordType3ClosedOrder(spkTkt, spkPL);
     }
   InvalidateTotalEAOrdersCache();
  }

//+------------------------------------------------------------------+
//| Close all orders included in a Spike ladder direction bucket     |
//+------------------------------------------------------------------+
void CloseSpikeLadderBucketOrders(int orderType, const int &tickets[], string reason)
  {
   RefreshRates();
   bool prevForceBudget = g_eqDdForceCloseBudget;
   g_eqDdForceCloseBudget = true;

   for(int i = ArraySize(tickets) - 1; i >= 0; i--)
     {
      if(!OrderSelect(tickets[i], SELECT_BY_TICKET, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber || OrderType() != orderType)
         continue;

      int    ticket     = OrderTicket();
      double lots       = OrderLots();
      string comment    = OrderComment();
      if(IsInitProtectedOrderBlockedForClose(ticket, comment, "CloseSpikeLadderBucketOrders"))
         continue;
      double netPL      = OrderProfit() + OrderSwap() + OrderCommission();
      color  closeColor = (orderType == OP_BUY) ? clrLimeGreen : clrTomato;
      RecordOrderCloseReason(ticket, reason);

      bool closed = SafeOrderCloseMarket(ticket, lots, Slippage, closeColor, "CloseSpikeLadderBucketOrders", reason);
      if(!closed && SelectOpenOrderByTicket(ticket))
        {
         ResetLastError();
         RefreshRates();
         double closePx = NormalizeDouble((orderType == OP_BUY) ? MarketInfo(Symbol(), MODE_BID) : MarketInfo(Symbol(), MODE_ASK), Digits);
         closed = OrderClose(ticket, lots, closePx, Slippage, closeColor);
         if(closed)
            RecordOrderCloseReasonWithCaller(ticket, "CloseSpikeLadderBucketOrders", reason);
        }
      if(closed && IsType3ManagedOrder(ticket, comment))
         RecordType3ClosedOrder(ticket, netPL);
     }

   g_eqDdForceCloseBudget = prevForceBudget;
   InvalidateTotalEAOrdersCache();
  }

//+------------------------------------------------------------------+
//| GetSpikeBucketProtectFloorPL: Configured spike protection tiers  |
//+------------------------------------------------------------------+
double GetSpikeBucketProtectFloorPL(double peakPL, double minToProtect, double mult, double &outUsedPct)
  {
   double basePct  = (InpSpikeLadderProtectPct > 0.0) ? InpSpikeLadderProtectPct : 50.0;
   double stepBase = (InpSpikeLadderStepUSD > 0.0) ? (InpSpikeLadderStepUSD * mult) : (5.0 * mult);
   outUsedPct = basePct;

   if(peakPL < stepBase)
     {
      // Looser 50% breathing room below the first $5*mult step so spikes can reach Lvl 1
      outUsedPct = 50.0;
     }
   else if(InpEnableSpikeTieredProtectPct)
     {
      if(InpSpikeTier4ProfitUSD > 0.0 && peakPL >= (InpSpikeTier4ProfitUSD * mult))
         outUsedPct = InpSpikeTier4ProtectPct;
      else if(InpSpikeTier3ProfitUSD > 0.0 && peakPL >= (InpSpikeTier3ProfitUSD * mult))
         outUsedPct = InpSpikeTier3ProtectPct;
      else if(InpSpikeTier2ProfitUSD > 0.0 && peakPL >= (InpSpikeTier2ProfitUSD * mult))
         outUsedPct = InpSpikeTier2ProtectPct;
     }

   // Preserve the requested minimum 50% protection floor for all configured tiers.
   outUsedPct = MathMax(50.0, MathMin(100.0, outUsedPct));

   double floorPL   = peakPL * (outUsedPct / 100.0);
   double minFloor  = minToProtect * 0.50;
   if(floorPL < minFloor)
      floorPL = minFloor;
   return floorPL;
  }

//+------------------------------------------------------------------+
//| ManageSpikeBucketSide: Shared BUY / SELL Spike Ladder Processor  |
//+------------------------------------------------------------------+
void ManageSpikeBucketSide(int dirType, double bucketPL, double bucketLots,
                           const int &tickets[], const double &openPrices[],
                           const double &curSLs[], const double &curTPs[],
                           double &ioPeakPL, int &ioLadderLevel, int &ioLastPartialLevel,
                           bool hasOppositeHLine, double oppHLinePrice,
                           double minToProtect, double stepUSD, double mult,
                           bool isSpikeEnded = false, bool isPostEndExpired = false)
  {
   int count = ArraySize(tickets);
   if(count <= 0)
     {
      ioPeakPL      = 0.0;
      ioLadderLevel = 0;
      ioLastPartialLevel = 0;
      return;
     }

   if(bucketPL > ioPeakPL)
      ioPeakPL = bucketPL;

   bool   isBuy   = (dirType == OP_BUY);
   string dirName = isBuy ? "BUY" : "SELL";

   // Post-SPIKE_END protection & cleanup so spike orders never sit open 5+ hours bleeding
   if(isSpikeEnded && InpEnableSpikePostEndCleanup)
     {
      double smallPeakMin = (InpSpikePostEndSmallPeakMinUSD > 0.0) ? (InpSpikePostEndSmallPeakMinUSD * mult) : (1.0 * mult);
      double maxPostLoss  = (InpSpikePostEndMaxLossUSD > 0.0) ? (InpSpikePostEndMaxLossUSD * mult) : (2.5 * mult);
      bool   deadZeroPeak = (ioPeakPL < (0.50 * mult) && bucketPL <= -(1.0 * mult));

      // 1. Cut dead spike bucket fast if Peak < $0.50*m & PL <= -$1*m, OR post-end loss hits -$2.50*m, OR 30m post-end timeout
      if(deadZeroPeak || bucketPL <= -maxPostLoss || (isPostEndExpired && ioPeakPL < minToProtect))
        {
         string cutReason = deadZeroPeak
                            ? StringFormat("Spike %s Post-End Dead-Spike Cut: Peak=$%.2f < $%.2f, PL=$%.2f <= -$%.2f", dirName, ioPeakPL, 0.50 * mult, bucketPL, 1.0 * mult)
                            : ((bucketPL <= -maxPostLoss)
                               ? StringFormat("Spike %s Post-End Loss Cut: PL=$%.2f <= -$%.2f (Peak=$%.2f)", dirName, bucketPL, maxPostLoss, ioPeakPL)
                               : StringFormat("Spike %s Post-End Timeout (%dm): Peak=$%.2f < Min=$%.2f, Closed=$%.2f", dirName, InpSpikeLadderPostEndMinutes, ioPeakPL, minToProtect, bucketPL));
         double cutSigPx = isBuy ? Ask : Bid;
         DrawSpikeLifecycleSignal("SPIKE_END", (isBuy ? 1 : -1), cutSigPx, cutReason);
         Print(">>> [SPIKE POST-END CUT - ", dirName, "] ", cutReason);
         CloseSpikeLadderBucketOrders(dirType, tickets, cutReason);
         CleanupStaleSpikePendingOrders((isBuy ? OP_BUYSTOP : OP_SELLSTOP), 0.0);
         ioPeakPL           = 0.0;
         ioLadderLevel      = 0;
         ioLastPartialLevel = 0;
         return;
        }

      // 2. If peak stayed below Tier 1 ($10) but reached >=$1.00, lock 50% (min $0.50) after SPIKE_END
      if(ioPeakPL < minToProtect && ioPeakPL >= smallPeakMin)
        {
         double smallFloor = MathMax(0.50 * mult, ioPeakPL * 0.50);
         if(bucketPL <= smallFloor)
           {
            string smReason = StringFormat("Spike %s Post-End Small Peak 50%% Retrace: Peak=$%.2f, Closed=$%.2f <= Floor=$%.2f",
                                           dirName, ioPeakPL, bucketPL, smallFloor);
            double smSigPx = isBuy ? Ask : Bid;
            DrawSpikeLifecycleSignal("SPIKE_END", (isBuy ? 1 : -1), smSigPx, smReason);
            Print(">>> [SPIKE POST-END SMALL PROFIT - ", dirName, "] ", smReason);
            CloseSpikeLadderBucketOrders(dirType, tickets, smReason);
            CleanupStaleSpikePendingOrders((isBuy ? OP_BUYSTOP : OP_SELLSTOP), 0.0);
            ioPeakPL           = 0.0;
            ioLadderLevel      = 0;
            ioLastPartialLevel = 0;
            return;
           }
        }
     }

   // Server-first Rule 5: close un-locked dead Spike orders past max hold time (DEMO edge is <5m)
   // LIVE 9085/9086: Pause SpikeMaxHoldClose while between prior 24h E-LOW/E-HIGH lines (when InpSpikeMaxHoldPauseRevOnly=false)
   bool spkMhPausedByEHL = false;
   if(InpSpikeEnableMaxHoldClose && InpSpikeMaxHoldMinutes > 0 && InpSpikeMaxHoldPauseUntilEHL && !InpSpikeMaxHoldPauseRevOnly)
     {
      double mhHi = 0.0, mhLo = 0.0;
      if(GetPrior24hHighLowCached(false, mhHi, mhLo) && Bid > mhLo && Ask < mhHi)
         spkMhPausedByEHL = true;
     }
   if(InpSpikeEnableMaxHoldClose && InpSpikeMaxHoldMinutes > 0 && !spkMhPausedByEHL)
     {
      datetime mhNow = TimeCurrent();
      int mhMaxSec   = InpSpikeMaxHoldMinutes * 60;
      bool mhClosedAny = false;
      for(int mh = 0; mh < count; mh++)
        {
         if(!OrderSelect(tickets[mh], SELECT_BY_TICKET, MODE_TRADES))
            continue;
         if((mhNow - OrderOpenTime()) < mhMaxSec)
            continue;
         double mhOpen = OrderOpenPrice();
         double mhSL   = OrderStopLoss();
         double mhPL   = OrderProfit() + OrderSwap() + OrderCommission();
         bool   mhProfitLocked = isBuy ? (mhSL >= mhOpen) : (mhSL > 0.0 && mhSL <= mhOpen);
         if(mhProfitLocked || mhPL >= (0.50 * mult))
            continue;
         string mhReason = StringFormat("Spike %s MaxHold %dm cut (Age=%dm, PL=$%.2f, SL not BE+)",
                                        dirName, InpSpikeMaxHoldMinutes, (int)((mhNow - OrderOpenTime()) / 60), mhPL);
         if(SafeOrderCloseMarket(tickets[mh], OrderLots(), Slippage, (isBuy ? clrRed : clrAqua), "SpikeMaxHoldClose", mhReason))
           {
            PrintFormat(">>> [SPIKE MAX HOLD CLOSE] #%d %s | %s", tickets[mh], dirName, mhReason);
            mhClosedAny = true;
           }
        }
      if(mhClosedAny)
         return; // Re-collect remaining bucket orders next tick
     }

   if(ioPeakPL < minToProtect)
      return;

   color  slClr   = isBuy ? clrLimeGreen : clrTomato;

   double usedPct        = 50.0;
   double protectFloorPL = GetSpikeBucketProtectFloorPL(ioPeakPL, minToProtect, mult, usedPct);

   int curLevel = (stepUSD > 0.0) ? (int)MathFloor(ioPeakPL / stepUSD) : 1;
   if(curLevel > ioLadderLevel)
     {
      ioLadderLevel = curLevel;
      PrintFormat(">>> [SPIKE %s LADDER LEVEL %d] Peak=$%.2f >= Step $%.2f | Floor=$%.2f (%.0f%% Tier) | Floating PL=$%.2f (Lots=%.2fL, Orders=%d, Mult=%.0fX)",
                  dirName, curLevel, ioPeakPL, curLevel * stepUSD, protectFloorPL, usedPct, bucketPL, bucketLots, count, mult);

      // Tighten ALL open spike orders on this side to live-price SL (one-way) and continue running
      if(InpSpikeStepLiveSLOnNewLevel && curLevel >= 1)
        {
         RefreshRates();
         double stepMinStop = GetRequiredStopDistance();
         double stepBuf     = MathMax(stepMinStop, MathMax(0.0, InpSpikeStepLiveSLBufferRaw));
         double stepLiveSL  = isBuy ? NormalizeDouble(Bid - stepBuf, Digits)
                                    : NormalizeDouble(Ask + stepBuf, Digits);
         double stepEps     = MathMax(Point * 5.0, MathMax(0.0, InpSpikeServerMinSLModifyJumpRaw));
         int    stepModCnt  = 0;
         for(int s = 0; s < count; s++)
           {
            double sCurSL = curSLs[s];
            bool sValid   = isBuy ? (stepLiveSL > 0.0 && (Bid - stepLiveSL) >= stepMinStop && (sCurSL <= 0.0 || stepLiveSL > (sCurSL + stepEps)))
                                  : (stepLiveSL > 0.0 && (stepLiveSL - Ask) >= stepMinStop && (sCurSL <= 0.0 || stepLiveSL < (sCurSL - stepEps)));
            if(!sValid)
               continue;
            string sReason = StringFormat("Spike %s Step #%d ($%.0f) Live-Price SL (Peak=$%.2f Flr=$%.2f %.0f%%)",
                                          dirName, curLevel, curLevel * stepUSD, ioPeakPL, protectFloorPL, usedPct);
            if(SafeOrderModify(tickets[s], openPrices[s], stepLiveSL, curTPs[s], 0, slClr, "SpikeLadderStepLiveSL", sReason))
              {
               stepModCnt++;
              }
           }
         if(stepModCnt > 0)
           {
            PrintFormat(">>> [SPIKE %s LIVE-SL STEP #%d] Modified %d/%d spike order(s) to LiveSL=%s (Buf=$%.2f) | Continuing...",
                        dirName, curLevel, stepModCnt, count, DoubleToString(stepLiveSL, Digits), stepBuf);
            return;
           }
        }
     }

   // Bank a portion of the largest profitable order once per new ladder level.
   if(InpEnableSpikePartialProfitBooking &&
      curLevel >= MathMax(1, InpSpikePartialCloseStartLevel) &&
      curLevel > ioLastPartialLevel && InpSpikePartialClosePct > 0.0)
     {
      int largestTicket = -1;
      double largestLots = 0.0;
      double minLot = MarketInfo(Symbol(), MODE_MINLOT);
      double lotStep = MarketInfo(Symbol(), MODE_LOTSTEP);
      if(minLot <= 0.0) minLot = 0.01;
      if(lotStep <= 0.0) lotStep = minLot;

      for(int p = 0; p < count; p++)
        {
         if(!OrderSelect(tickets[p], SELECT_BY_TICKET, MODE_TRADES))
            continue;
         double orderPL = OrderProfit() + OrderSwap() + OrderCommission();
         if(orderPL <= 0.0 || OrderLots() <= largestLots)
            continue;
         largestTicket = OrderTicket();
         largestLots = OrderLots();
        }

      bool partialDone = false;
      double closedLots = 0.0;
      double realizedPartialPL = 0.0;
      if(largestTicket > 0 && OrderSelect(largestTicket, SELECT_BY_TICKET, MODE_TRADES))
        {
         double curOrdLots = OrderLots();
         double curOrdPL   = OrderProfit() + OrderSwap() + OrderCommission();
         double availableLots = NormalizeDouble(curOrdLots - minLot, 3);
         closedLots = MathMin(availableLots, curOrdLots * InpSpikePartialClosePct / 100.0);
         closedLots = NormalizeDouble(MathFloor(closedLots / lotStep + 1e-8) * lotStep, 3);
         if(closedLots >= lotStep && availableLots >= lotStep)
           {
            realizedPartialPL = (curOrdLots > 0.0) ? (curOrdPL * (closedLots / curOrdLots)) : 0.0;
            partialDone = SafeOrderCloseMarket(largestTicket, closedLots, Slippage, clrGold, "ManageSpikeLadderPartial", StringFormat("%s Spike Ladder=%d partial profit", dirName, curLevel));
           }
        }

      if(partialDone)
        {
         ioLastPartialLevel = curLevel;
         if(realizedPartialPL > 0.0)
            ioPeakPL = MathMax(0.0, ioPeakPL - realizedPartialPL);
         PrintFormat(">>> [SPIKE PARTIAL PROFIT] %s Ladder=%d | Closed %.2f lots (EstPL=+$%.2f) -> Adjusted Peak=$%.2f | BucketPL=$%.2f",
                     dirName, curLevel, closedLots, realizedPartialPL, ioPeakPL, bucketPL);
         return; // Re-collect updated bucket/child tickets cleanly on next tick
        }
     }

   double climaxHLineMinPL = MathMax(minToProtect, InpSpikeClimaxHLineCloseMinUSD * mult);
   bool isClimaxHLineTakeProfit = (InpSpikeCloseOnOppositeHLineAt50 && hasOppositeHLine && bucketPL >= climaxHLineMinPL);

   // A. REVERSAL CLOSE: Close spike bucket on 50% profit retrace (without locking ongoing spike creation)
   if(bucketPL <= protectFloorPL || isClimaxHLineTakeProfit)
     {
      string hLineTag = isBuy ? "EQH-R" : "EQL-G";
      string closeReason = isClimaxHLineTakeProfit ?
         StringFormat("Spike %s Climax %s Hit: Peak=$%.2f, Closed=$%.2f >= Min=$%.2f! Profit Booked!", dirName, hLineTag, ioPeakPL, bucketPL, climaxHLineMinPL) :
         StringFormat("Spike %s Ladder %.0f%% Retrace Hit: Peak=$%.2f, Closed=$%.2f <= Floor=$%.2f (Min=$%.2f, Lvl %d)", dirName, usedPct, ioPeakPL, bucketPL, protectFloorPL, minToProtect, curLevel);
      if(isClimaxHLineTakeProfit)
         DrawSpikeLifecycleSignal("SPIKE_END", (isBuy ? 1 : -1), oppHLinePrice, closeReason);
      Print(">>> [SPIKE BUCKET CLOSE - ", dirName, "] ", closeReason);
      CloseSpikeLadderBucketOrders(dirType, tickets, closeReason);
      CleanupStaleSpikePendingOrders((isBuy ? OP_BUYSTOP : OP_SELLSTOP), 0.0);
      ioPeakPL           = 0.0;
      ioLadderLevel      = 0;
      ioLastPartialLevel = 0;
      return;
     }

   // B. LIVE TRAILING SL: Adjust StopLoss dynamically based on tiered profit floor
   double tickVal = MarketInfo(Symbol(), MODE_TICKVALUE);
   double tickSz  = MarketInfo(Symbol(), MODE_TICKSIZE);
   double pointPerDollar = (tickVal > 0.0 && tickSz > 0.0) ? (tickVal / tickSz) : 1.0;
   double dollarPerUnit  = bucketLots * pointPerDollar;
   if(dollarPerUnit <= 0.0)
      return;

   double priceBuffer = (bucketPL - protectFloorPL) / dollarPerUnit;
   double minStop     = GetRequiredStopDistance();
   double targetSL    = 0.0;
   if(isBuy)
     {
      targetSL = NormalizeDouble(Bid - priceBuffer, Digits);
      if(targetSL > Bid - minStop)
         targetSL = NormalizeDouble(Bid - minStop, Digits);
     }
   else
     {
      targetSL = NormalizeDouble(Ask + priceBuffer, Digits);
      if(targetSL < Ask + minStop)
         targetSL = NormalizeDouble(Ask + minStop, Digits);
     }

   double minModGap = MathMax(GetEffectiveMinSLModifyGap(), MathMax(0.0, InpSpikeServerMinSLModifyJumpRaw));
   for(int k = 0; k < count; k++)
     {
      double orderOpen = openPrices[k];
      double liveRawProfit = isBuy ? (Bid - orderOpen) : (orderOpen - Ask);
      if(liveRawProfit < 50.0)
         continue;

      double minSafeProfitSL = isBuy ? NormalizeDouble(orderOpen + 10.0, Digits)
                                     : NormalizeDouble(orderOpen - 10.0, Digits);
      if(isBuy && targetSL < minSafeProfitSL)
         continue;
      if(!isBuy && targetSL > minSafeProfitSL)
         continue;

      double curSL = curSLs[k];
      bool improves = isBuy ? (curSL == 0.0 || targetSL >= curSL + minModGap)
                            : (curSL == 0.0 || targetSL <= curSL - minModGap);
      if(targetSL > 0.0 && improves)
        {
         SafeOrderModify(tickets[k], orderOpen, targetSL, curTPs[k], 0, slClr, "SpikeLadderTieredSL");
        }
     }
  }

//+------------------------------------------------------------------+
//| ManageSpikeProfitLadder: Tiered 50% -> 65% -> 75% Spike Ladder   |
//+------------------------------------------------------------------+
void ManageSpikeProfitLadder()
  {
   if(!InpEnableSpikeProfitLadder)
      return;

   datetime now = TimeCurrent();
   if(s_spikeLifecycleState == 1)
     {
      g_spikeLadderExtendedCoverageActive = true;
      g_spikeLadderPostEndTime            = 0;
     }
   else if(g_spikeLadderLastLifecycleState == 1 && g_spikeLadderPostEndTime <= 0)
     {
      g_spikeLadderExtendedCoverageActive = true;
      g_spikeLadderPostEndTime            = now;
     }

   if(s_lastSpikeEndTime > g_spikeLadderLastSeenEndTime)
     {
      g_spikeLadderExtendedCoverageActive = true;
      g_spikeLadderPostEndTime            = s_lastSpikeEndTime;
      g_spikeLadderLastSeenEndTime        = s_lastSpikeEndTime;
     }
   g_spikeLadderLastLifecycleState = s_spikeLifecycleState;

   RefreshRates();

   double mult = (InpSpikeLadderUseMultiplier && balancelomultipler > 0) ? (double)balancelomultipler : 1.0;

   // Apply the same 5-minute un-locked max-hold cut to SPK_REV_* orders (stops 10h -$10 drags)
   // LIVE 9085: Pause SpikeMaxHoldClose while price is strictly between prior 24h E-LOW and E-HIGH lines
   bool revMhPausedByEHL = false;
   if(InpSpikeEnableMaxHoldClose && InpSpikeMaxHoldMinutes > 0 && InpSpikeMaxHoldPauseUntilEHL)
     {
      double rvHi = 0.0, rvLo = 0.0;
      if(GetPrior24hHighLowCached(false, rvHi, rvLo) && Bid > rvLo && Ask < rvHi)
         revMhPausedByEHL = true;
     }
   if(InpSpikeEnableMaxHoldClose && InpSpikeMaxHoldMinutes > 0 && !revMhPausedByEHL)
     {
      int revMaxSec = InpSpikeMaxHoldMinutes * 60;
      for(int rv = OrdersTotal() - 1; rv >= 0; rv--)
        {
         if(!OrderSelect(rv, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         int rvType = OrderType();
         if(rvType != OP_BUY && rvType != OP_SELL)
            continue;
         if(StringFind(OrderComment(), "SPK_REV_", 0) != 0)
            continue;
         if((now - OrderOpenTime()) < revMaxSec)
            continue;
         double rvOpen = OrderOpenPrice();
         double rvSL   = OrderStopLoss();
         double rvPL   = OrderProfit() + OrderSwap() + OrderCommission();
         bool rvIsBuy  = (rvType == OP_BUY);
         bool rvLocked = rvIsBuy ? (rvSL >= rvOpen) : (rvSL > 0.0 && rvSL <= rvOpen);
         if(rvLocked || rvPL >= (0.50 * mult))
            continue;
         int rvTkt = OrderTicket();
         string rvReason = StringFormat("SPK_REV MaxHold %dm cut (Age=%dm, PL=$%.2f, SL not BE+)",
                                        InpSpikeMaxHoldMinutes, (int)((now - OrderOpenTime()) / 60), rvPL);
         if(SafeOrderCloseMarket(rvTkt, OrderLots(), Slippage, (rvIsBuy ? clrRed : clrAqua), "SpikeMaxHoldClose", rvReason))
            PrintFormat(">>> [SPK_REV MAX HOLD CLOSE] #%d | %s", rvTkt, rvReason);
        }
     }
   double minToProtect = InpSpikeMinProfitToProtectUSD * mult;
   double stepUSD      = InpSpikeLadderStepUSD * mult;
   if(minToProtect <= 0.0)
      minToProtect = 1.0 * mult;

   int postEndMinutes = (InpSpikeLadderPostEndMinutes > 0) ? InpSpikeLadderPostEndMinutes : 0;
   bool isSpikeEndedNow = (s_spikeLifecycleState != 1 && g_spikeLadderPostEndTime > 0 && now >= g_spikeLadderPostEndTime);
   bool isPostEndExpired = (isSpikeEndedNow && postEndMinutes > 0 && (now - g_spikeLadderPostEndTime) >= (postEndMinutes * 60));

   int    spikeBuyCount = 0, spikeSellCount = 0;
   double spikeBuyLots  = 0.0, spikeSellLots = 0.0;
   double spikeBuyPL    = 0.0, spikeSellPL   = 0.0;
   int    spikeBuyTickets[];   double spikeBuyOpenPrices[];   double spikeBuySLs[];   double spikeBuyTPs[];
   int    spikeSellTickets[];  double spikeSellOpenPrices[];  double spikeSellSLs[];  double spikeSellTPs[];

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      string cmt = GetEffectiveOrderComment(OrderTicket(), OrderComment());
      bool isSpikeOrder = (StringFind(cmt, "SPIKE") >= 0);
      bool isExtendedLadderOrder = (!InpSpikeLadderOnlySpikeOrders &&
                                    (IsType3ManagedOrder(OrderTicket(), cmt) ||
                                     StringFind(cmt, "HIKE") >= 0 ||
                                     StringFind(cmt, "SSL Long") >= 0 ||
                                     StringFind(cmt, "SSL Short") >= 0));
      if(!isSpikeOrder && !(g_spikeLadderExtendedCoverageActive && isExtendedLadderOrder))
         continue;

      int oType = OrderType();
      double netPL = OrderProfit() + OrderSwap() + OrderCommission();

      if(oType == OP_BUY)
        {
         ArrayResize(spikeBuyTickets, spikeBuyCount + 1);
         ArrayResize(spikeBuyOpenPrices, spikeBuyCount + 1);
         ArrayResize(spikeBuySLs, spikeBuyCount + 1);
         ArrayResize(spikeBuyTPs, spikeBuyCount + 1);

         spikeBuyTickets[spikeBuyCount]    = OrderTicket();
         spikeBuyOpenPrices[spikeBuyCount] = OrderOpenPrice();
         spikeBuySLs[spikeBuyCount]        = OrderStopLoss();
         spikeBuyTPs[spikeBuyCount]        = OrderTakeProfit();

         spikeBuyCount++;
         spikeBuyLots += OrderLots();
         spikeBuyPL   += netPL;
        }
      else if(oType == OP_SELL)
        {
         ArrayResize(spikeSellTickets, spikeSellCount + 1);
         ArrayResize(spikeSellOpenPrices, spikeSellCount + 1);
         ArrayResize(spikeSellSLs, spikeSellCount + 1);
         ArrayResize(spikeSellTPs, spikeSellCount + 1);

         spikeSellTickets[spikeSellCount]    = OrderTicket();
         spikeSellOpenPrices[spikeSellCount] = OrderOpenPrice();
         spikeSellSLs[spikeSellCount]        = OrderStopLoss();
         spikeSellTPs[spikeSellCount]        = OrderTakeProfit();

         spikeSellCount++;
         spikeSellLots += OrderLots();
         spikeSellPL   += netPL;
        }
     }

   int totalBucketOrders = spikeBuyCount + spikeSellCount;
   if(s_spikeLifecycleState != 1 && totalBucketOrders > 0 && g_spikeLadderPostEndTime <= 0)
     {
      g_spikeLadderPostEndTime = (s_lastSpikeEndTime > 0 && s_lastSpikeEndTime <= now) ? s_lastSpikeEndTime : now;
      isSpikeEndedNow  = true;
      isPostEndExpired = (postEndMinutes > 0 && (now - g_spikeLadderPostEndTime) >= (postEndMinutes * 60));
     }

   bool hasRedHLine   = (g_lastEqHighPrice > 0.0 && g_lastEqHighLineStart > 0);
   bool hasGreenHLine = (g_lastEqLowPrice > 0.0 && g_lastEqLowLineStart > 0);

   ManageSpikeBucketSide(OP_BUY, spikeBuyPL, spikeBuyLots, spikeBuyTickets, spikeBuyOpenPrices, spikeBuySLs, spikeBuyTPs,
                         g_spikeBuyBucketPeakPL, g_spikeBuyBucketLadderLevel, g_spikeBuyLastPartialLevel, hasRedHLine, g_lastEqHighPrice,
                         minToProtect, stepUSD, mult, isSpikeEndedNow, isPostEndExpired);

   ManageSpikeBucketSide(OP_SELL, spikeSellPL, spikeSellLots, spikeSellTickets, spikeSellOpenPrices, spikeSellSLs, spikeSellTPs,
                         g_spikeSellBucketPeakPL, g_spikeSellBucketLadderLevel, g_spikeSellLastPartialLevel, hasGreenHLine, g_lastEqLowPrice,
                         minToProtect, stepUSD, mult, isSpikeEndedNow, isPostEndExpired);

   if(isPostEndExpired && g_spikeBuyBucketPeakPL <= 0.0 && g_spikeSellBucketPeakPL <= 0.0)
     {
      g_spikeLadderExtendedCoverageActive = false;
      g_spikeLadderPostEndTime            = 0;
     }
  }

//+------------------------------------------------------------------+
//| CheckBasketProfitClose:                                          |
//| 1. If Buy basket total profit >  * multiplier (and Flip order  |
//|    is in profit >= 0 if present) -> Close all open BUY orders    |
//| 2. If Sell basket total profit >  * multiplier (and Flip order |
//|    is in profit >= 0 if present) -> Close all open SELL orders   |
//| 3. If Total Net profit (BUY + SELL) >  * multiplier ->         |
//|    Close ALL open orders (BUY and SELL)                          |
//+------------------------------------------------------------------+
void CheckBasketProfitClose()
  {
   if(!InpEnableBasketProfitClose)
      return;
   if(!EAStartupComplete)
      return;

   double targetProfit = GetDynamicBasketProfitTarget() * (balancelomultipler > 0 ? balancelomultipler : 1);

   double buyPL = 0.0;
   double sellPL = 0.0;
   int buyMarketCount = 0;
   int sellMarketCount = 0;
   int buySupportCount = 0;
   int sellSupportCount = 0;
   double buySupportPL = 0.0;
   double sellSupportPL = 0.0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;
      // EXCLUDE RECOVERY & ISOLATED TYPE 3 ORDERS
      if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()) || ShouldExcludeType3OrderFromStandardExit(OrderTicket(), OrderComment()))
         continue;

      double pl = OrderProfit() + OrderSwap() + OrderCommission();
      bool isSupport = IsFLIPBasketSupportOrder(OrderTicket(), OrderComment());

      if(oType == OP_BUY)
        {
         buyMarketCount++;
         buyPL += pl;
         if(isSupport)
           {
            buySupportCount++;
            buySupportPL += pl;
           }
        }
      else
         if(oType == OP_SELL)
           {
            sellMarketCount++;
            sellPL += pl;
            if(isSupport)
              {
               sellSupportCount++;
               sellSupportPL += pl;
              }
           }
     }

// (Peak basket P/L tracking moved to global g_buyBasketPeakPL and g_sellBasketPeakPL for fresh start on OnInit)
   int totalMarketOrders = buyMarketCount + sellMarketCount;
   double netPL = buyPL + sellPL;
   int mult = (balancelomultipler > 0 ? balancelomultipler : 1);

// 1. Overall Total Net Profit Target: If Net Profit across BUY + SELL > targetProfit -> Close ALL open orders
   if(totalMarketOrders > 0 && netPL > targetProfit)
     {
      string netReason = StringFormat("Total Net Profit Hit: $%.2f > Target $%.2f (%.1f * %d)", netPL, targetProfit, InpBasketProfitTargetUSD, mult);
      Print(">>> [BASKET PROFIT CLOSE - ALL] ", netReason);
      CloseAllOpenBuyOrders(netReason);
      CloseAllOpenSellOrders(netReason);
      g_buyBasketPeakPL = 0.0;
      g_sellBasketPeakPL = 0.0;
      return;
     }

// 2. Buy Basket Target & Micro-Trailing ( -  Sweet Spot)
   if(buyMarketCount == 0 || buyPL <= 0.0)
      g_buyBasketPeakPL = 0.0;

   if(buyMarketCount > 0 && buyPL >= targetProfit)
     {
      bool buyFlipConditionMet = (buySupportCount == 0 || buySupportPL >= 0.0);
      if(buyFlipConditionMet)
        {
         if(InpEnableBasketMicroTrailing)
           {
            g_buyBasketPeakPL = MathMax(g_buyBasketPeakPL, buyPL);
            double trailFloor = g_buyBasketPeakPL - (InpBasketTrailStepUSD * mult);
            if(buyPL <= trailFloor || buyPL >= 5.0 * mult)
              {
               string buyReason = StringFormat("BUY Basket Micro-Trail Hit: Peak=$%.2f, Closed=$%.2f >= Floor=$%.2f (Tgt $%.2f)",
                                               g_buyBasketPeakPL, buyPL, trailFloor, targetProfit);
               Print(">>> [BASKET PROFIT CLOSE - BUY] ", buyReason);
               CloseAllOpenBuyOrders(buyReason);
               g_buyBasketPeakPL = 0.0;
              }
           }
         else
           {
            string buyReason = StringFormat("BUY Basket Profit Hit: $%.2f > Target $%.2f (%.1f * %d) | Buy Support PL=$%.2f",
                                            buyPL, targetProfit, InpBasketProfitTargetUSD, mult, buySupportPL);
            Print(">>> [BASKET PROFIT CLOSE - BUY] ", buyReason);
            CloseAllOpenBuyOrders(buyReason);
           }
        }
     }

// 3. Sell Basket Target & Micro-Trailing ( -  Sweet Spot)
   if(sellMarketCount == 0 || sellPL <= 0.0)
      g_sellBasketPeakPL = 0.0;

   if(sellMarketCount > 0 && sellPL >= targetProfit)
     {
      bool sellFlipConditionMet = (sellSupportCount == 0 || sellSupportPL >= 0.0);
      if(sellFlipConditionMet)
        {
         if(InpEnableBasketMicroTrailing)
           {
            g_sellBasketPeakPL = MathMax(g_sellBasketPeakPL, sellPL);
            double trailFloor = g_sellBasketPeakPL - (InpBasketTrailStepUSD * mult);
            if(sellPL <= trailFloor || sellPL >= 5.0 * mult)
              {
               string sellReason = StringFormat("SELL Basket Micro-Trail Hit: Peak=$%.2f, Closed=$%.2f >= Floor=$%.2f (Tgt $%.2f)",
                                                g_sellBasketPeakPL, sellPL, trailFloor, targetProfit);
               Print(">>> [BASKET PROFIT CLOSE - SELL] ", sellReason);
               CloseAllOpenSellOrders(sellReason);
               g_sellBasketPeakPL = 0.0;
              }
           }
         else
           {
            string sellReason = StringFormat("SELL Basket Profit Hit: $%.2f > Target $%.2f (%.1f * %d) | Sell Support PL=$%.2f",
                                             sellPL, targetProfit, InpBasketProfitTargetUSD, mult, sellSupportPL);
            Print(">>> [BASKET PROFIT CLOSE - SELL] ", sellReason);
            CloseAllOpenSellOrders(sellReason);
           }
        }
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void ModifyOpenOrdersToSecureProfitNEW()
  {

   return ;
   RefreshRates();

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      // Current symbol only
      if(OrderSymbol() != Symbol())
         continue;

      // Current EA only
      if(OrderMagicNumber() != MagicNumber)
         continue;

      int ticket = OrderTicket();
      int type   = OrderType();

      // Only BUY / SELL
      if(type != OP_BUY && type != OP_SELL)
         continue;

      RefreshRates();

      double orderProfit = OrderProfit() + OrderSwap() + OrderCommission();

      //==============================================================
      // LOSS ORDER → WIDEN SL BY $50 GAP (1-Min Cooldown)
      //==============================================================
      //==============================================================
      // LOSS ORDER → WIDEN SL BY $50 GAP FROM CURRENT TICK PRICE
      //==============================================================
      if(orderProfit < 0.0)
        {
         double gapPrice =105;// 50.0*5;//ordermodifywith50
         double currentSL = OrderStopLoss();
         double newSL = 0.0;

         // 1. Calculate the distance from the current live price to the existing Stop Loss
         double distanceToSL = 0.0;
         if(type == OP_BUY)
            distanceToSL = Bid - currentSL;
         else
            if(type == OP_SELL)
               distanceToSL = currentSL - Ask;

         // 2. FILTER: If an SL is already set and its distance from the live price is $50 or less, IGNORE IT.
         // This ensures it never modifies an order that has already been adjusted to the $50 gap.
         if(currentSL != 0.0 && distanceToSL <= gapPrice+10)
           {
            continue; // Skip this order
           }

         // 3. Calculate new SL based strictly on the CURRENT LIVE TICK PRICE
         if(type == OP_BUY)
           {
            newSL = Bid - gapPrice;
           }
         else // OP_SELL
           {
            newSL = Ask + gapPrice;
           }

         newSL = NormalizeDouble(newSL, Digits);

         // 4. Modify the order
         if(MathAbs(newSL - currentSL) > Point / 2.0)
           {
            ResetLastError();
            bool modified =SafeOrderModify(ticket, OrderOpenPrice(), newSL, OrderTakeProfit(), 0, clrOrange, "ProtectLossOrderGap50", "Protect losing order with $50 gap SL");

            if(modified)
              {
               Print("LOSS ORDER PROTECTED",
                     " | Ticket=", ticket,
                     " | Type=", type == OP_BUY ? "BUY" : "SELL",
                     " | Old SL=", DoubleToString(currentSL, Digits),
                     " | New SL=", DoubleToString(newSL, Digits),
                     " | Gap Set to $50 from Current Price");
              }
            else
              {
               Print("FAILED TO MODIFY LOSS ORDER SL",
                     " | Ticket=", ticket,
                     " | Error=", GetLastError());
              }
           }

         continue; // Move to the next order
        }

      //==============================================================
      // PROFIT ORDER → MODIFY SL
      //==============================================================
      if(orderProfit > 0.0)
        {

         RefreshRates();

         double openPrice = OrderOpenPrice();
         double currentSL = OrderStopLoss();
         double currentTP = OrderTakeProfit();

         double newSL = 0.0;
         bool modify = false;

         // BUY
         if(type == OP_BUY)
           {
            newSL = Bid - (20 * Point);
            newSL = NormalizeDouble(newSL, Digits);

            // SL must secure profit
            if(newSL > openPrice)
              {
               // Only move SL forward
               if(currentSL == 0.0 || newSL > currentSL)
                  modify = true;
              }
           }

         // SELL
         else
            if(type == OP_SELL)
              {
               newSL = Ask + (20 * Point);
               newSL = NormalizeDouble(newSL, Digits);

               // SL must secure profit
               if(newSL < openPrice)
                 {
                  // Only move SL forward
                  if(currentSL == 0.0 || newSL < currentSL)
                     modify = true;
                 }
              }

         if(modify)
           {
            ResetLastError();

            bool modified =SafeOrderModify(
                              ticket,
                              openPrice,
                              newSL,
                              currentTP,
                              0,
                              type == OP_BUY ? clrGreen : clrRed,
                              "ProtectProfitOrderGap20",
                              StringFormat("Profit lock $20 pts behind price (PL=$%.2f)", orderProfit)
                           );

            if(modified)
              {
               Print(
                  "PROFIT ORDER SL MODIFIED",
                  " | Ticket=", ticket,
                  " | Type=", type == OP_BUY ? "BUY" : "SELL",
                  " | Profit=$", DoubleToString(orderProfit, 2),
                  " | NewSL=", DoubleToString(newSL, Digits)
               );
              }
            else
              {
               Print(
                  "FAILED TO MODIFY PROFIT ORDER",
                  " | Ticket=", ticket,
                  " | Error=", GetLastError()
               );
              }
           }
        }
     }


   ForceDeleteAllPendingOrders();

   CloseAllOrders();

  }
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void ModifyOpenOrdersToSecureProfit()
  {
   RefreshRates();

// USER RULE: If only ONE order is open and moving in positive profit direction,
// PAUSE the equity profit hit process! Let the single-order profit ladder manage it.
   if(InpPauseEquityProfitHitOnSingleWinningOrder)
     {
      int mktCount = 0;
      int posCount = 0;
      int singleTkt = 0;
      double singlePL = 0.0;
      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
            continue;
         int oType = OrderType();
         if(oType == OP_BUY || oType == OP_SELL)
           {
            mktCount++;
            double pl = OrderProfit() + OrderSwap() + OrderCommission();
            if(pl > 0.0)
              {
               posCount++;
               singleTkt = OrderTicket();
               singlePL = pl;
              }
           }
        }
      if(mktCount == 1 && posCount == 1)
        {
         Print(">>> [MODIFY TO SECURE PROFIT PAUSED] Only 1 order open (#", singleTkt,
               ") moving in profit direction (+$", DoubleToString(singlePL, 2),
               "). Skipping target equity SL modification to let single-order ladder run!");
         return;
        }
     }

// USER RULE:
// A. For Profitable Orders (netPL > 0): Keep same logic (Proportional Ladder / Lock Profit)
// B. For Losing Orders (netPL < 0):     Close immediately on Equity Target Hit
   double trailingBufferUSD  = (InpTargetEquityProfitTrailingGapUSD > 0.0) ? InpTargetEquityProfitTrailingGapUSD : 102.0;
   double lossRecoveryGapUSD = (InpTargetEquityLossTighteningGapUSD > 0.0) ? InpTargetEquityLossTighteningGapUSD : 20.0;

   double minStopDist = MarketInfo(Symbol(), MODE_STOPLEVEL) * Point;
   if(minStopDist < 10.0 * Point)
      minStopDist = 10.0 * Point;

   int    losingTickets[];
   double losingLots[];
   double losingPLs[];
   int    losingTypes[];
   ArrayResize(losingTickets, 0);
   ArrayResize(losingLots, 0);
   ArrayResize(losingPLs, 0);
   ArrayResize(losingTypes, 0);

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(IsFLIPBasketSupportOrder(OrderTicket(), OrderComment()) || IsAnyRecoveryOrder(OrderTicket(), OrderComment()) || ShouldExcludeType3OrderFromStandardExit(OrderTicket(), OrderComment()))
         continue;

      int ticket       = OrderTicket();
      int type         = OrderType();
      double openPrice = OrderOpenPrice();
      double currentSL = OrderStopLoss();
      double currentTP = OrderTakeProfit();
      double netPL     = OrderProfit() + OrderSwap() + OrderCommission();

      // ==============================================================
      // 1. PROFITABLE ORDERS: Use Common Proportional Profit Ladder (SAME LOGIC)
      // ==============================================================
      if(netPL > 0.0)
        {
         double ladderSL = CalculateProportionalLadderSL(type, openPrice, OrderLots());
         double newSL = 0.0;
         if(ladderSL > 0.0)
            newSL = ladderSL;
         else
            newSL = GetEmaAngleBreakevenBreathingSL(type, openPrice, openPrice); // Level 1 / Breakeven with breathing room

         double beFloorETH = GetEmaAngleBreakevenBreathingSL(type, openPrice, openPrice);
         double slGapMinETH = GetEffectiveMinSLModifyGap();
         if(type == OP_BUY)
           {
            if(newSL >= beFloorETH && (currentSL == 0.0 || newSL >= currentSL + slGapMinETH))
               SafeOrderModify(ticket, openPrice, NormalizeDouble(newSL, Digits), currentTP, 0, clrGreen, "EquityTargetHit_WinSL", "Daily equity target hit: ladder/BE SL lock");
           }
         else
            if(type == OP_SELL)
              {
               if(newSL <= beFloorETH && (currentSL == 0.0 || newSL <= currentSL - slGapMinETH))
                  SafeOrderModify(ticket, openPrice, NormalizeDouble(newSL, Digits), currentTP, 0, clrRed, "EquityTargetHit_WinSL", "Daily equity target hit: ladder/BE SL lock");
              }
         // Register winning order as secured by Equity Target Hit
         RegisterEquityHitSecuredOrder(ticket);
        }

      // ==============================================================
      // 2. LOSING ORDERS: Queue for immediate close or tighten
      // ==============================================================
      else
         if(netPL < 0.0)
           {
            if(InpCloseLosingOrdersOnEquityTargetHit)
              {
               int lIdx = ArraySize(losingTickets);
               ArrayResize(losingTickets, lIdx + 1);
               ArrayResize(losingLots, lIdx + 1);
               ArrayResize(losingPLs, lIdx + 1);
               ArrayResize(losingTypes, lIdx + 1);
               losingTickets[lIdx] = ticket;
               losingLots[lIdx]    = OrderLots();
               losingPLs[lIdx]     = netPL;
               losingTypes[lIdx]   = type;
              }
            else
              {
               double newSL = 0.0;
               if(type == OP_BUY)
                 {
                  newSL = Bid - lossRecoveryGapUSD;
                  if(Bid - newSL < minStopDist)
                     newSL = Bid - minStopDist;
                 }
               else
                  if(type == OP_SELL)
                    {
                     newSL = Ask + lossRecoveryGapUSD;
                     if(newSL - Ask < minStopDist)
                        newSL = Ask + minStopDist;
                    }

               newSL = NormalizeDouble(newSL, Digits);

               // Tighten losing order SL if current SL is wider than $20 (+5 anti-spam margin)
               double distToSL = (type == OP_BUY) ? (Bid - currentSL) : (currentSL - Ask);
               if(currentSL == 0.0 || distToSL > lossRecoveryGapUSD + 5.0)
                 {
                  SafeOrderModify(ticket, openPrice, newSL, currentTP, 0, clrOrange, "EquityTargetHit_LossTighten");
                 }
               // Register losing order as secured/tightened by Equity Target Hit
               RegisterEquityHitSecuredOrder(ticket);
              }
           }
     }

// ==============================================================
// CLOSE ALL QUEUED LOSING ORDERS ON EQUITY TARGET HIT
// ==============================================================
   if(InpCloseLosingOrdersOnEquityTargetHit && ArraySize(losingTickets) > 0)
     {
      for(int k = 0; k < ArraySize(losingTickets); k++)
        {
         int lTkt = losingTickets[k];
         double lLot = losingLots[k];
         double lPL = losingPLs[k];
         int lType = losingTypes[k];

         PrintFormat(">>> [EQUITY TARGET HIT - CLOSE LOSING ORDER] Closing losing Order #%d (Type=%s, Lots=%.2f, P/L=$-%.2f). Equity target reached!",
                     lTkt, (lType == OP_BUY ? "BUY" : "SELL"), lLot, MathAbs(lPL));

         bool closeOk = SafeOrderCloseMarket(lTkt, lLot, Slippage, clrOrange, "EquityTargetHit_CloseLoss", StringFormat("Daily equity target hit: close loser (PL=$-%.2f)", MathAbs(lPL)));
         if(!closeOk)
           {
            for(int retry = 0; retry < 3; retry++)
              {
               Sleep(100);
               RefreshRates();
               if(SafeOrderCloseMarket(lTkt, lLot, Slippage, clrOrange, "EquityTargetHit_CloseLoss", StringFormat("Daily equity target hit: close loser (PL=$-%.2f)", MathAbs(lPL))))
                  break;
              }
           }
        }
      InvalidateTotalEAOrdersCache();
     }
  }

//+------------------------------------------------------------------+
// Modify open orders to secure profit and keep trading active
//+------------------------------------------------------------------+
void ModifyOpenOrdersToSecureProfitOLD()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
        {
         // Ensure we only modify orders for the current chart symbol
         if(OrderSymbol() == Symbol())
           {
            int    ticket    = OrderTicket();
            int    type      = OrderType();
            double openPrice = OrderOpenPrice();
            double currentSL = OrderStopLoss();
            double currentTP = OrderTakeProfit();

            bool modified = false;
            double newSL  = 0;

            if(type == OP_BUY)
              {
               // Lock in profit by moving SL above the open price (e.g., securing a buffer below current Bid)
               newSL = Bid - (20 * Point);

               // Only update if the new SL is higher than the entry price and better than the current SL
               // if(newSL > openPrice && (currentSL == 0 || newSL > currentSL))
                 {
                  modified =SafeOrderModify(ticket, openPrice, newSL, currentTP, 0, clrGreen, "ModifyOpenOrdersToSecureProfitOLD", "Secure profit BUY SL");
                 }
              }
            else
               if(type == OP_SELL)
                 {
                  // Lock in profit by moving SL below the open price (e.g., securing a buffer above current Ask)
                  newSL = Ask + (20 * Point);

                  // Only update if the new SL is lower than the entry price and better than the current SL
                  // if(newSL < openPrice && (currentSL == 0 || newSL < currentSL))
                    {
                     modified =SafeOrderModify(ticket, openPrice, newSL, currentTP, 0, clrRed, "ModifyOpenOrdersToSecureProfitOLD", "Secure profit SELL SL");
                    }
                 }

            if(!modified && GetLastError() != 0)
              {
               Print("Failed to modify order #", ticket, ". Error: ", GetLastError());
              }
           }
        }
     }
  }


//====================================================================
// R9: Close Non-EMA & Trading Stop & Day Profit Ladder
//====================================================================
//+------------------------------------------------------------------+
//| Close and delete orders whose direction does not match EMADirection|
//+------------------------------------------------------------------+
void CloseAndDeleteNonEmaMatchingOrders()
  {
   int nonMatchingPendingTickets[1000];
   int nonMatchingPendingCount = 0;

   int nonMatchingOpenTickets[1000];
   int nonMatchingOpenCount = 0;

// 1. Scan and filter open and pending orders
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int type = OrderType();
      bool isPending = (type == OP_BUYSTOP || type == OP_SELLSTOP || type == OP_BUYLIMIT || type == OP_SELLLIMIT);
      bool isMarket  = (type == OP_BUY || type == OP_SELL);

      if(isMarket)
        {
         bool isBuy = (type == OP_BUY);
         // Check if market order direction matches EMADirection (Buy needs EMADirection == 1, Sell needs EMADirection == -1)
         bool matchesEma = (isBuy && EMADirection == 1) || (!isBuy && EMADirection == -1);

         if(!matchesEma && nonMatchingOpenCount < 1000)
           {
            nonMatchingOpenTickets[nonMatchingOpenCount++] = OrderTicket();
           }
        }
      else
         if(isPending)
           {
            bool isBuyPending = (type == OP_BUYSTOP || type == OP_BUYLIMIT);
            bool matchesEma = (isBuyPending && EMADirection == 1) || (!isBuyPending && EMADirection == -1);

            if(!matchesEma && nonMatchingPendingCount < 1000)
              {
               nonMatchingPendingTickets[nonMatchingPendingCount++] = OrderTicket();
              }
           }
     }

// 2. Close non-matching open market orders
   for(int k = 0; k < nonMatchingOpenCount; k++)
     {
      int ticket = nonMatchingOpenTickets[k];
      if(!OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int type = OrderType();
      if(type != OP_BUY && type != OP_SELL)
         continue;

      double lots = OrderLots();
      SafeOrderClose(ticket, lots, type, Slippage, (type == OP_BUY ? clrRed : clrBlue), "CloseNonMatchingOrders", "Cleanup non-matching comment order");
     }

// 3. Delete non-matching pending orders
   for(int p = 0; p < nonMatchingPendingCount; p++)
     {
      int pendingTicket = nonMatchingPendingTickets[p];
      if(!OrderSelect(pendingTicket, SELECT_BY_TICKET, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      SafeOrderDelete(pendingTicket, clrRed, "CloseNonMatchingOrders", "Cleanup non-matching pending order");
     }
  }
//+------------------------------------------------------------------+
//| IsOrderProtectedFromDailyRetrace: Shield winning Type 3 buckets  |
//+------------------------------------------------------------------+
bool IsOrderProtectedFromDailyRetrace(int ticket, int ordType, string comment, double buyType3PL, double sellType3PL)
  {
   if(!InpProtectProfitableSpikeOnRetraceStop)
      return false;
   if(!IsType3ManagedOrder(ticket, comment))
      return false;
   if(ordType == OP_BUY && buyType3PL > 0.0)
      return true;
   if(ordType == OP_SELL && sellType3PL > 0.0)
      return true;
   return false;
  }

//+------------------------------------------------------------------+
//| VShapeSameOrderVisitCloseAllOrders                               |
//| Closes EA orders when a lone market order returns to entry after  |
//| moving at least $1000 against its open direction.                 |
//+------------------------------------------------------------------+
bool VShapeSameOrderVisitCloseAllOrders()
  {
   static int    trackedTicket       = -1;
   static int    trackedType         = -1;
   static double trackedOpenPrice    = 0.0;
   static bool   adverseMoveReached  = false;
   static bool   closeRequestLogged = false;
   string gvPrefix      = StringFormat("VSOV_%d_%d_%s_", AccountNumber(), MagicNumber, Symbol());
   string gvTicketKey   = gvPrefix + "TKT";
   string gvArmedKey    = gvPrefix + "ARMED";

   if(!InpEnableVShapeSameOrderVisitCloseAllOrders)
     {
      trackedTicket      = -1;
      trackedType        = -1;
      trackedOpenPrice   = 0.0;
      adverseMoveReached = false;
      closeRequestLogged = false;
      if(GlobalVariableCheck(gvTicketKey)) GlobalVariableDel(gvTicketKey);
      if(GlobalVariableCheck(gvArmedKey))  GlobalVariableDel(gvArmedKey);
      return false;
     }

   int    marketOrderCount = 0;
   int    openTicket       = -1;
   int    openType         = -1;
   double openPrice        = 0.0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderType() != OP_BUY && OrderType() != OP_SELL)
         continue;

      marketOrderCount++;
      openTicket = OrderTicket();
      openType   = OrderType();
      openPrice  = OrderOpenPrice();
     }

   if(marketOrderCount != 1)
     {
      trackedTicket      = -1;
      trackedType        = -1;
      trackedOpenPrice   = 0.0;
      adverseMoveReached = false;
      closeRequestLogged = false;
      if(GlobalVariableCheck(gvTicketKey)) GlobalVariableDel(gvTicketKey);
      if(GlobalVariableCheck(gvArmedKey))  GlobalVariableDel(gvArmedKey);
      return false;
     }

   if(openTicket != trackedTicket || openType != trackedType ||
      MathAbs(openPrice - trackedOpenPrice) > (Point * 0.5))
     {
      trackedTicket      = openTicket;
      trackedType        = openType;
      trackedOpenPrice   = openPrice;
      adverseMoveReached = (GlobalVariableCheck(gvTicketKey) &&
                            (int)GlobalVariableGet(gvTicketKey) == openTicket &&
                            GlobalVariableCheck(gvArmedKey) &&
                            GlobalVariableGet(gvArmedKey) > 0.5);
      closeRequestLogged = false;
     }

   RefreshRates();
   if(Bid <= 0.0 || Ask <= 0.0)
      return false;

   double adverseDistanceRaw = (trackedType == OP_BUY)
                               ? trackedOpenPrice - Bid
                               : Ask - trackedOpenPrice;
   if(!adverseMoveReached && adverseDistanceRaw >= 1000.0)
     {
      adverseMoveReached = true;
      GlobalVariableSet(gvTicketKey, (double)trackedTicket);
      GlobalVariableSet(gvArmedKey, 1.0);
      PrintFormat(">>> [V-SHAPE SAME-ORDER EXIT ARMED] Ticket #%d %s moved $%.2f against entry $%.2f; waiting for return to entry.",
                  trackedTicket, (trackedType == OP_BUY ? "BUY" : "SELL"),
                  adverseDistanceRaw, trackedOpenPrice);
     }

   if(!adverseMoveReached)
      return false;

   bool returnedToEntry = (trackedType == OP_BUY)
                          ? (Bid >= trackedOpenPrice)
                          : (Ask <= trackedOpenPrice);
   if(!returnedToEntry)
      return false;

   string closeReason = StringFormat("Ticket #%d returned to entry $%.2f after $1000 adverse move",
                                     trackedTicket, trackedOpenPrice);
   if(!closeRequestLogged)
     {
      PrintFormat(">>> [V-SHAPE SAME-ORDER EXIT] %s | Closing all EA orders and pending orders.",
                  closeReason);
      closeRequestLogged = true;
     }

   CloseAndDeleteAllEAOrdersOnTradingStop(true,
                                          "VShapeSameOrderVisitCloseAllOrders",
                                          closeReason,
                                          "V-shape same-order visit: delete pending order");
   if(GlobalVariableCheck(gvTicketKey)) GlobalVariableDel(gvTicketKey);
   if(GlobalVariableCheck(gvArmedKey))  GlobalVariableDel(gvArmedKey);
   return true;
  }

//+------------------------------------------------------------------+
//| CloseAndDeleteAllEAOrdersOnTradingStop: Flatten EA orders/pending|
//| forceFlattenAll=false keeps profitable Type 3 Spike/M7 buckets   |
//| alive on normal Daily Equity Retrace Stop so Spike Ladder runs   |
//+------------------------------------------------------------------+
void CloseAndDeleteAllEAOrdersOnTradingStop(bool forceFlattenAll = true, string callerTag = "TradingStopFlatten", string closeReason = "Trading stop flattened market order", string pendingReason = "Trading stop flattened pending order")
  {
   string effCaller = (callerTag != "" ? callerTag : "TradingStopFlatten");
   string effCloseReason = (closeReason != "" ? closeReason : "Trading stop flattened market order");
   string effPendingReason = (pendingReason != "" ? pendingReason : "Trading stop flattened pending order");
   PrintFormat(">>> [TRADING STOP ACTIVATED (%s)] Starting flattening of EA orders & deleting pending orders (ForceAll=%s | Reason=%s)...",
               effCaller, (forceFlattenAll ? "YES" : "NO - Shielding Profitable Type3"), effCloseReason);

   bool prevForceBudget = g_eqDdForceCloseBudget;
   g_eqDdForceCloseBudget = true; // Bypass rate limiting and failure guards for emergency close

   bool shieldType3 = (!forceFlattenAll && InpProtectProfitableSpikeOnRetraceStop);
   int shieldedLogged = 0;

// Multiple passes to ensure complete closure even with high volatility / requotes
   for(int pass = 0; pass < 3; pass++)
     {
      double buyType3PL  = shieldType3 ? GetType3DirectionNetPL(OP_BUY)  : 0.0;
      double sellType3PL = shieldType3 ? GetType3DirectionNetPL(OP_SELL) : 0.0;

      // 1. Delete all pending orders first so they don't trigger while closing market orders
      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         int pType = OrderType();
         if(pType == OP_BUYSTOP || pType == OP_SELLSTOP || pType == OP_BUYLIMIT || pType == OP_SELLLIMIT)
           {
            int pTicket = OrderTicket();
            double pLots = OrderLots(), pPx = OrderOpenPrice(), pSL = OrderStopLoss(), pTP = OrderTakeProfit();
            string pCmt = OrderComment();
            ResetLastError();
            if(!SafeOrderDelete(pTicket, clrRed, effCaller, effPendingReason))
              {
               ResetLastError();
               if(OrderDelete(pTicket, clrRed))
                  LogOrderPendingDeletedEvent(pTicket, effCaller, effPendingReason, pType, pLots, pPx, pSL, pTP, pCmt);
              }
           }
        }

      // Also call ForceDeleteAllPendingOrders as secondary safety net
      ForceDeleteAllPendingOrders();

      // 2. Close all non-shielded open market orders directly at MARKET
      for(int j = OrdersTotal() - 1; j >= 0; j--)
        {
         if(!OrderSelect(j, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         int mType = OrderType();
         if(mType == OP_BUY || mType == OP_SELL)
           {
            int    mTicket = OrderTicket();
            double mLots   = OrderLots();
            string mCmt    = OrderComment();
            if(shieldType3 && IsOrderProtectedFromDailyRetrace(mTicket, mType, mCmt, buyType3PL, sellType3PL))
              {
               if(pass == 0)
                  shieldedLogged++;
               continue;
              }
            color closeClr = (mType == OP_BUY ? clrRed : clrBlue);

            if(IsInitProtectedOrderBlockedForClose(mTicket, OrderComment(), effCaller))
               continue;

            // True market close via SafeOrderCloseMarket
            bool closed = SafeOrderCloseMarket(mTicket, mLots, Slippage, closeClr, effCaller, effCloseReason);
            if(!closed)
              {
               // Fallback direct OrderClose if SafeOrderCloseMarket failed
               ResetLastError();
               RefreshRates();
               double closePrice = (mType == OP_BUY) ? Bid : Ask;
               closePrice = NormalizeDouble(closePrice, Digits);
               if(OrderClose(mTicket, mLots, closePrice, Slippage, closeClr))
                  RecordOrderCloseReasonWithCaller(mTicket, effCaller, effCloseReason);
              }
           }
        }

      // Check remaining non-shielded EA orders
      int remaining = 0;
      for(int k = OrdersTotal() - 1; k >= 0; k--)
        {
         if(!OrderSelect(k, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         int rType = OrderType();
         if(shieldType3 && (rType == OP_BUY || rType == OP_SELL) &&
            IsOrderProtectedFromDailyRetrace(OrderTicket(), rType, OrderComment(), buyType3PL, sellType3PL))
            continue;
         remaining++;
        }
      if(remaining == 0)
         break;
      Sleep(50);
     }

   if(shieldedLogged > 0)
      PrintFormat(">>> [RETRACE STOP SPIKE SHIELD] Preserved %d profitable Type 3 order(s) for Spike Profit Ladder.", shieldedLogged);

   g_eqDdForceCloseBudget = prevForceBudget;
   InvalidateTotalEAOrdersCache();
   InvalidateOrderCache();
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
bool CloseAllEAOrdersForLadderReset()
  {
   bool anyRemaining = false;
   int marketTickets[1000];
   int marketCount = 0;
   int pendingTickets[1000];
   int pendingCount = 0;
   if(DayProfitLadderCleanupStartTime > 0)
     {
      if((int)(TimeCurrent() - DayProfitLadderCleanupStartTime) >= LADDER_CLEANUP_TIMEOUT_SECONDS)
        {
         DayProfitLadderCleanupStartTime = 0;
         return true;
        }
     }
   else
      DayProfitLadderCleanupStartTime = TimeCurrent();

   for(int i=OrdersTotal()-1; i>=0; i--)
     {
      if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES))
         continue;
      if(OrderSymbol()!=Symbol() || OrderMagicNumber()!=MagicNumber)
         continue;
      int type=OrderType();
      if(type==OP_BUY || type==OP_SELL)
        {
         if(marketCount<1000)
            marketTickets[marketCount++]=OrderTicket();
        }
      else
         if(type==OP_BUYSTOP || type==OP_SELLSTOP || type==OP_BUYLIMIT || type==OP_SELLLIMIT)
           {
            if(pendingCount<1000)
               pendingTickets[pendingCount++]=OrderTicket();
           }
     }
   for(int m=0; m<marketCount; m++)
     {
      int ticket=marketTickets[m];
      if(!OrderSelect(ticket,SELECT_BY_TICKET,MODE_TRADES))
         continue;
      if(OrderSymbol()!=Symbol() || OrderMagicNumber()!=MagicNumber)
         continue;
      int type=OrderType();
      if(type!=OP_BUY && type!=OP_SELL)
         continue;
      double lots=OrderLots();
      if(!SafeOrderCloseMarket(ticket,lots,Slippage,(type==OP_BUY ? clrRed : clrBlue),"TradingStopPassCleanup","Trading stop remaining pass close"))
         anyRemaining=true;
     }
   for(int q=0; q<pendingCount; q++)
     {
      int ticket=pendingTickets[q];
      if(!OrderSelect(ticket,SELECT_BY_TICKET,MODE_TRADES))
         continue;
      if(OrderSymbol()!=Symbol() || OrderMagicNumber()!=MagicNumber)
         continue;
      int type=OrderType();
      if(type!=OP_BUYSTOP && type!=OP_SELLSTOP && type!=OP_BUYLIMIT && type!=OP_SELLLIMIT)
         continue;
      if(!SafeOrderDelete(ticket,clrRed,"TradingStopPassCleanup","Trading stop remaining pass pending delete"))
         anyRemaining=true;
     }
   for(int j=OrdersTotal()-1; j>=0; j--)
     {
      if(!OrderSelect(j,SELECT_BY_POS,MODE_TRADES))
         continue;
      if(OrderSymbol()==Symbol() && OrderMagicNumber()==MagicNumber)
        {
         anyRemaining=true;
         break;
        }
     }
   if(anyRemaining)
      return false;
   DayProfitLadderCleanupStartTime = 0;
   return true;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
bool CreateDayProfitLadderPending(int direction)
  {
   if(InpEnableCustomRules && !PassesUserRules(direction == OP_BUY ? OP_BUY : OP_SELL))
      return false;
   if(!EnableTrading || DayProfitLadderTradingStopped)
      return false;
   if(direction!=OP_BUY && direction!=OP_SELL)
      return false;
   if(ServerRecoveryPending || !IsConnected() || GetTotalEAOrders() >= MaxOpenOrders)
      return false;
   RefreshRates();
   int pendingType=(direction==OP_BUY) ? OP_BUYSTOP : OP_SELLSTOP;
   double minimumGap=GetRequiredStopDistance();
   double gap=MathAbs(ProfitReEntryGapRaw);
   if(gap<minimumGap)
      gap=minimumGap;
   double entryPrice=0.0;
   if(direction==OP_BUY)
      entryPrice=Ask+gap;
   else
      entryPrice=Bid-gap;
   entryPrice=NormalizeDouble(entryPrice,Digits);
   reEntryCounter=0;
   SaveReEntryCounter();
   ChangeLots(0.0, direction==OP_BUY ? "Day Ladder Buy Stop" : "Day Ladder Sell Stop", direction, 0);
   Lots=NormalizeLots(Lots);
   if(Lots<=0.0)
      return false;
   string comment=(direction==OP_BUY) ? "Day Ladder Buy Stop" : "Day Ladder Sell Stop";
   double slDistance = GetDynamicStopLossRawPriceGap(comment);
   double tpDistance = (TakeProfitRawPriceGap > 0.0) ? TakeProfitRawPriceGap : 500.0;

   double stopLoss=(direction==OP_BUY) ? (entryPrice-slDistance) : (entryPrice+slDistance);
   stopLoss=NormalizeDouble(stopLoss,Digits);
   double takeProfit = (direction == OP_BUY) ? (entryPrice + tpDistance) : (entryPrice - tpDistance);
   takeProfit = NormalizeDouble(takeProfit, Digits);
   color orderColor=(direction==OP_BUY) ? BuyColor : SellColor;
   int ticket=SafeOrderSend(Symbol(), pendingType, Lots, entryPrice, Slippage, stopLoss, takeProfit, comment, MagicNumber, orderColor);
   if(ticket<0)
      return false;
   InvalidateTotalEAOrdersCache();
   return true;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void ManageDayProfitLadder()
  {
   if(!EnableDayProfitLadder || IsDayProfitPausedBySpike())
      return;

   double equity = AccountEquity();
   double balance = AccountBalance();

   datetime oldestOrderTime = GetOldestOpenOrderTime();
   if(oldestOrderTime > 0)
     {
      int openDurationSeconds = (int)(TimeCurrent() - oldestOrderTime);
      if(openDurationSeconds >= 7200)
        {
         double previousTarget = (DayProfitLadderStage == 0) ? DayProfitLadderStartBalance : GetDayProfitLadderTarget(DayProfitLadderStage);
         double nextTarget = GetDayProfitLadderTarget(DayProfitLadderStage + 1);
         double requiredLegProfit = nextTarget - previousTarget;
         double halfTargetEquity = previousTarget + (requiredLegProfit * 0.5);

         if(equity >= halfTargetEquity)
           {
            Print("TACTICAL EXIT: 2 Hours elapsed & 50% of leg target reached ($", DoubleToString(equity, 2), "). Closing stale orders.");
            // CloseAndDeleteAllEAOrdersOnTradingStop();
            return;
           }
        }
     }

   if(DayProfitLadderStage > 0)
     {
      double targetEquity = GetDayProfitLadderTarget(DayProfitLadderStage);
      double targetProfit = targetEquity - DayProfitLadderStartBalance;

      if(targetProfit > 0)
        {
         double lockedProfitAmount = targetProfit * (PeakProfitLockPercent / 100.0);
         double dynamicEquityFloor = DayProfitLadderStartBalance + lockedProfitAmount;

         if(AccountEquity() <= dynamicEquityFloor)
           {
            Print("Target Profit Lock Hit! Stage: ", DayProfitLadderStage, " | Target: $", targetEquity, " | Equity dropped below $", dynamicEquityFloor, ". Flattening trades.");
            CloseAndDeleteAllEAOrdersOnTradingStop();
            InitializeDayProfitLadder();
            return;
           }
        }
     }

   datetime today = GetDayProfitLadderDate();
   if(!DayProfitLadderInitialized)
     {
      InitializeDayProfitLadder();
      return;
     }

   if(DayProfitLadderDate != today)
     {
      if(GetEAFloatingPL() >= 0.0)
        {
         InitializeDayProfitLadder();
         return;
        }
     }

   if(DayProfitLadderTradingStopped)
     {
      CloseAndDeleteAllEAOrdersOnTradingStop();
      return;
     }

   if(DayProfitLadderStartBalance <= 0.0)
      return;

   int checkStage = DayProfitLadderStage + 1;
   while(equity >= GetDayProfitLadderTarget(checkStage))
     {
      checkStage++;
     }

   int reachedStage = checkStage - 1;
   if(reachedStage > DayProfitLadderStage)
     {
      DayProfitLadderStage = reachedStage;
      DayProfitLadderTargetReachedCandle = Time[0];
      DayProfitLadderResumeDirection = GlobalSSLDirection;
      if(DayProfitLadderResumeDirection == 0)
         DayProfitLadderResumeDirection = LastLiveSSLDirection;
      DayProfitLadderTargetCleanupPending = true;
      DayProfitLadderResumePending = (DayProfitLadderResumeDirection != 0);

      DayProfitLadderProtectionEquity = GetDayProfitLadderProtection(DayProfitLadderStage);
      DayProfitLadderNextTargetEquity = GetDayProfitLadderTarget(DayProfitLadderStage + 1);
      SaveDayProfitLadderState();
     }

   if(equity <= DayProfitLadderProtectionEquity)
     {
      DayProfitLadderTradingStopped = true;
      DayProfitLadderTargetReachedCandle = 0;
      DayProfitLadderResumePending = false;
      DayProfitLadderResumeDirection = 0;
      DayProfitLadderResumeTradeAttempt = false;
      DayProfitLadderTargetCleanupPending = false;
      SaveDayProfitLadderState();
      CloseAndDeleteAllEAOrdersOnTradingStop();
      for(int dpl_i=0; dpl_i<MAX_DEFERRED_ORDERS; dpl_i++)
         DeferredActive[dpl_i]=false;
      EquityResetReEntryPending=false;

      ReEntryRetryPending=false;
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
bool IsDayProfitLadderTradingAllowed()
  {
   if(!EnableDayProfitLadder)
      return true;
   ManageDayProfitLadder();
   if(DayProfitLadderTradingStopped)
      return false;
   return true;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void InitializeDailyProtectionState(DailyProtectionState &state)
  {
   ManageDayProfitLadder();
   state.DayDate = DayProfitLadderDate;
   state.DayStartBalance = DayProfitLadderStartBalance;
   state.DayProtectedBalance = DayProfitLadderProtectionEquity;
   state.ClosedOrdersToday = CountClosedOrdersSinceInitialization();
   state.TradingStopped = DayProfitLadderTradingStopped;
   state.Initialized = true;
   DailyProtectionStartTime = TimeCurrent();
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void StartProtectedEquityWait()
  {
   ProtectedEquityWaitActive = true;
   ProtectedEquityWaitStartTime = TimeCurrent();
   EquityResetReEntryPending = false;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
bool IsProtectedEquityWaiting()
  {
   if(!ProtectedEquityWaitActive)
      return false;
   datetime resumeTime = ProtectedEquityWaitStartTime + ProtectedEquityWaitMinutes * 60;
   if(TimeCurrent() < resumeTime)
      return true;
   ProtectedEquityWaitActive = false;
   return false;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
int GetProtectedEquityWaitSeconds()
  {
   if(!ProtectedEquityWaitActive)
      return 0;
   int remaining = (int)((ProtectedEquityWaitStartTime + ProtectedEquityWaitMinutes * 60) - TimeCurrent());
   if(remaining < 0)
      remaining = 0;
   return remaining;
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
string GetProtectedEquityWaitText()
  {
   int seconds = GetProtectedEquityWaitSeconds();
   return StringFormat("%02d:%02d:%02d", seconds/3600, (seconds%3600)/60, seconds%60);
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void QueueEquityResetReEntry()
  {
   EquityResetReEntryPending = true;
   OrderCreatedThisCandle = false;
   LastOrderCandleTime = 0;
   ResetSslPendingSignalLock();
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void ProcessEquityResetReEntry(DailyProtectionState &state)
  {
   if(!EquityResetReEntryPending || !EnableTrading || IsDailyTradingStopped(state) || Bars < SSLPeriod + 20)
      return;
   if(GetTotalEAOrders() > 0)
     {
      EquityResetReEntryPending = false;
      return;
     }
   if(GetTotalEAOrders() >= MaxOpenOrders)
      return;

   int currentDirection = GlobalSSLDirection;
   if(currentDirection > 0)
     {
      OrderCreatedThisCandle = false;
      LastOrderCandleTime = 0;
      DrawLiveSignal(0, true);
      int beforeOrders = GetTotalEAOrders();
      OpenBuy();
      int afterOrders = GetTotalEAOrders();
      if(afterOrders > beforeOrders)
        {
         EquityResetReEntryPending = false;
         TradeResetThisTick = true;
        }
      return;
     }
   if(currentDirection < 0)
     {
      OrderCreatedThisCandle = false;
      LastOrderCandleTime = 0;
      DrawLiveSignal(0, false);
      int beforeOrders = GetTotalEAOrders();
      OpenSell();
      int afterOrders = GetTotalEAOrders();
      if(afterOrders > beforeOrders)
        {
         EquityResetReEntryPending = false;
         TradeResetThisTick = true;
        }
      return;
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void UpdateDailyLossProtection(DailyProtectionState &state)
  {
   if(!EnableDayProfitLadder)
      return;
   state.DayDate = DayProfitLadderDate;
   state.DayStartBalance = DayProfitLadderStartBalance;
   state.DayProtectedBalance = DayProfitLadderProtectionEquity;
   state.TradingStopped = DayProfitLadderTradingStopped;
   state.ClosedOrdersToday = CountClosedOrdersSinceInitialization();
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
int CountClosedOrdersSinceInitialization()
  {
   int count = 0;
   if(DailyProtectionStartTime <= 0)
      return 0;
   for(int i = OrdersHistoryTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if((OrderType() != OP_BUY && OrderType() != OP_SELL) || OrderCloseTime() <= DailyProtectionStartTime)
         continue;
      count++;
     }
   return count;
  }

bool IsDailyTradingStopped(DailyProtectionState &state) { return EnableDayProfitLadder && DayProfitLadderTradingStopped; }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void DeleteOppositePendingOrders(int newSignalType)
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int orderType = OrderType();

      // When new signal is OP_BUY, delete opposite pending SELL orders
      // When new signal is OP_SELL, delete opposite pending BUY orders
      bool deleteOrder = ((newSignalType == OP_BUY && (orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT)) ||
                          (newSignalType == OP_SELL && (orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT)));

      if(deleteOrder)
         SafeOrderDelete(OrderTicket(), clrYellow, "DeleteOppositePendingOrders", "Opposite new SSL signal deletes pending");
     }
  }
//+------------------------------------------------------------------+
//| Close opposite profitable orders on SSL signal + EMA condition   |
//+------------------------------------------------------------------+
void CloseOppositeProfitableOrdersOnSignal(int newSignalType)
  {
   if(!EAStartupComplete)
      return;

   RefreshRates();

// 1. Calculate current EMA and local direction
   double ema = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   int localEmaDirection = 0;

   if(ema > 0)
     {
      if(Bid > ema)
         localEmaDirection = 1;      // Bullish EMA
      else
         if(Bid < ema)
            localEmaDirection = -1;   // Bearish EMA
     }

// 2. Loop through open orders
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int orderType = OrderType();
      int ticket = OrderTicket();
      double lots = OrderLots();
      double orderPL = OrderProfit() + OrderSwap() + OrderCommission();

      // Calculate profit threshold: $0.25 per 0.01 lot step
      double profitThreshold = 0.25 * (lots / 0.01);

      // Check if the order is opposite to the incoming signal
      bool isOppositeSignal = ((newSignalType == OP_BUY && orderType == OP_SELL) ||
                               (newSignalType == OP_SELL && orderType == OP_BUY));

      if(isOppositeSignal)
        {
         // SCENARIO A: Sell order is open, EMA is Bullish (1), new signal is Buy
         bool isSellOpenBullishEma = (orderType == OP_SELL && localEmaDirection == 1 && newSignalType == OP_BUY);

         // SCENARIO B: Buy order is open, EMA is Bearish (-1), new signal is Sell
         bool isBuyOpenBearishEma  = (orderType == OP_BUY && localEmaDirection == -1 && newSignalType == OP_SELL);

         // If either conflicting condition matches and the order has crossed the profit threshold
         if((isSellOpenBullishEma || isBuyOpenBearishEma) && orderPL >= profitThreshold)
           {
            Print("PROFITABLE OPPOSITE CLOSE: Ticket #", ticket, " | Type: ", GetOrderTypeText(orderType),
                  " | Profit: $", DoubleToString(orderPL, 2), " | Reaching threshold ($", DoubleToString(profitThreshold, 2), ")");

            SafeOrderClose(ticket, lots, orderType, Slippage, (orderType == OP_BUY ? clrRed : clrBlue), "CloseOppositeProfitableOrdersOnSignal", StringFormat("Opposite profitable >= $%.2f on conflicting EMA/SSL", profitThreshold));
           }
        }
     }
  }
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CloseOppositeOrders(int newSignalType)
  {
   if(!EAStartupComplete)
      return;
   RefreshRates();

// 1. Calculate EMA and True Direction instantly on this exact tick
   double ema = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   int localEmaDirection = 0;

   if(ema > 0)
     {
      if(Bid > ema)
         localEmaDirection = 1;
      else
         if(Bid < ema)
            localEmaDirection = -1;
     }

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int orderType = OrderType();
      int ticket = OrderTicket();
      double lots = OrderLots();
      double orderPL = OrderProfit() + OrderSwap() + OrderCommission();
      double profitThreshold = 0.25 * (lots / 0.01);

      bool isOppositeSignal = ((newSignalType == OP_BUY && orderType == OP_SELL) ||
                               (newSignalType == OP_SELL && orderType == OP_BUY));

      if(isOppositeSignal)
        {
         // 2. Use localEmaDirection for absolute precision
         bool emaMatchesOrder = ((orderType == OP_BUY && localEmaDirection == 1) ||
                                 (orderType == OP_SELL && localEmaDirection == -1));

         bool emaMatchesSignal = ((newSignalType == OP_BUY && localEmaDirection == 1) ||
                                  (newSignalType == OP_SELL && localEmaDirection == -1));

         if(emaMatchesOrder)
           {
            // Instead of closing, lock the SL at the profit threshold
            if(orderPL > profitThreshold)
              {
               double tickValue = MarketInfo(Symbol(), MODE_TICKVALUE);
               double tickSize  = MarketInfo(Symbol(), MODE_TICKSIZE);

               if(tickValue > 0 && tickSize > 0)
                 {
                  // Convert USD profit threshold into raw price distance
                  double lockDistance = (profitThreshold / (tickValue * lots)) * tickSize;
                  double newSL = 0.0;

                  if(orderType == OP_BUY)
                    {
                     newSL = NormalizeDouble(OrderOpenPrice() + lockDistance, Digits);
                     // Only modify if the current SL is lower than the new SL or doesn't exist
                     if(OrderStopLoss() == 0 || newSL > OrderStopLoss())
                       {
                        Print("OPPOSITE SIGNAL: Locking Buy profit at threshold SL.");
                        SafeOrderModify(ticket, OrderOpenPrice(), newSL, OrderTakeProfit(), 0, clrLimeGreen, "CloseOppositeOrders", "Opposite signal locking BUY profit threshold SL");
                       }
                    }
                  else
                     if(orderType == OP_SELL)
                       {
                        newSL = NormalizeDouble(OrderOpenPrice() - lockDistance, Digits);
                        // Only modify if the current SL is higher than the new SL or doesn't exist
                        if(OrderStopLoss() == 0 || newSL < OrderStopLoss())
                          {
                           Print("OPPOSITE SIGNAL: Locking Sell profit at threshold SL.");
                           SafeOrderModify(ticket, OrderOpenPrice(), newSL, OrderTakeProfit(), 0, clrTomato, "CloseOppositeOrders", "Opposite signal locking SELL profit threshold SL");
                          }
                       }
                 }
              }
           }
         else
            if(emaMatchesSignal)
              {
               // Close immediately if distance > 100
               double currentPrice = (orderType == OP_BUY) ? Bid : Ask;
               double distanceToEma = MathAbs(currentPrice - ema);

               if(distanceToEma > 100.0)
                 {
                  Print("CLOSE EXECUTED: Fighting EMA & SSL + Distance > 100.");
                  SafeOrderClose(ticket, lots, orderType, Slippage, (orderType==OP_SELL ? clrRed : clrBlue), "CloseOppositeOrders", "Fighting EMA & SSL + distance > 100");
                 }
              }
        }
     }
  }
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
int GetOrderDirection(int orderType)
  {
   if(orderType == OP_BUY || orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT)
      return 1;
   if(orderType == OP_SELL || orderType == OP_SELLSTOP || orderType == OP_SELLLIMIT)
      return -1;
   return 0;
  }
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CloseOppositeOrdersold2(int newSignalType)
  {
   if(!EAStartupComplete)
      return;
   RefreshRates();
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int orderType = OrderType();
      int ticket = OrderTicket();
      double lots = OrderLots();
      double orderPL = OrderProfit() + OrderSwap() + OrderCommission();
      double profitThreshold = 0.25 * (lots / 0.01);

      // 1. Check if the order is opposite to the new SSL signal
      bool isOppositeSignal = ((newSignalType == OP_BUY && orderType == OP_SELL) ||
                               (newSignalType == OP_SELL && orderType == OP_BUY));

      if(isOppositeSignal)
        {
         // 2. ONLY close if it has reached the profit threshold.
         // If it is below the threshold, it is ignored and left running.
         if(orderPL > profitThreshold)
           {
            SafeOrderClose(ticket, lots, orderType, Slippage, (orderType==OP_SELL ? clrRed : clrBlue), "CloseOppositeOrdersold2", StringFormat("Opposite profit > $%.2f", profitThreshold));
           }
        }
     }
  }
//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CloseOppositeOrdersold(int newSignalType)
  {
   if(!EAStartupComplete)
      return;
   RefreshRates();
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int orderType = OrderType();
      int ticket = OrderTicket();
      double lots = OrderLots();
      double orderPL = OrderProfit() + OrderSwap() + OrderCommission();

      // if(orderPL <= closeOppositeLossThreshold)
      //    continue;

      if((newSignalType == OP_BUY && orderType == OP_SELL && EMADirection == 1) || (newSignalType == OP_SELL && orderType == OP_BUY && EMADirection == -1))
        {
         SafeOrderClose(ticket, lots, orderType, Slippage, (orderType==OP_SELL ? clrRed : clrBlue), "CloseOppositeOrdersold", "Opposite order vs EMA/SSL");
        }
     }
  }


//====================================================================
// R10: CloseAll & Dynamic Step Ladder & EquityProfitLadder5
//====================================================================
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| Close all open orders for current symbol and magic number        |
//+------------------------------------------------------------------+
void CloseAllOrders()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      // Match current symbol and magic number
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      // Skip recovery orders if your EA uses them separately
      if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
         continue;

      int orderType = OrderType();
      if(orderType == OP_BUY || orderType == OP_SELL)
        {
         SafeOrderCloseMarket(OrderTicket(), OrderLots(), Slippage, (orderType == OP_BUY ? clrRed : clrBlue), "CloseAllOrders", "CloseAllOrders flatten");
        }
     }
  }



//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void CheckDynamicStepLadder()
  {
   if(!InpEnableDynamicStepLadder)
      return; // DISABLED: Consolidated into master Manage5PercentLadderReset

   double currentOpenProfit = 0.0;
   int openOrdersCount = 0;

// 1. Calculate current open profit
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
         continue;

      int orderType = OrderType();
      if(orderType == OP_BUY || orderType == OP_SELL)
        {
         currentOpenProfit += OrderProfit() + OrderSwap() + OrderCommission();
         openOrdersCount++;
        }
     }

// If no orders are open, reset peak tracking for the next cycle
   if(openOrdersCount == 0)
     {
      g_peakCycleProfit = 0.0;
      return;
     }

// 2. Calculate realized profit from closed history since last reset
   double realizedHistoryProfit = 0.0;
   int historyTotal = HistoryTotal();

   for(int i = 0; i < historyTotal; i++)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      if(OrderCloseTime() > g_lastLadderCloseTime)
        {
         realizedHistoryProfit += OrderProfit() + OrderSwap() + OrderCommission();
        }
     }

// 3. Current active cycle profit
   double cycleProfit = realizedHistoryProfit + currentOpenProfit;

// 4. Update Peak Profit Watermark if we make a new high
   if(cycleProfit > g_peakCycleProfit)
     {
      g_peakCycleProfit = cycleProfit;
     }

// 5. Dynamically calculate the highest $5 step milestone unlocked by the peak
// e.g., if peak is $14, MathFloor(14 / 5) * 5 = $10 floor milestone.
// If peak is $17, MathFloor(17 / 5) * 5 = $15 floor milestone.
   double unlockedStepFloor = MathFloor(g_peakCycleProfit / g_stepSize) * g_stepSize;

// Ensure we have at least crossed the first $5 step before trailing starts
   if(unlockedStepFloor >= g_stepSize)
     {
      // 6. If the current profit drops down to or below the previous step floor, close all orders!
      // (e.g., Peak hit $14 -> Floor is $10. If current profit drops back to $10, trigger close.)
      if(cycleProfit <= unlockedStepFloor)
        {
         Print("Dynamic Step Exit! Peak reached: $", DoubleToString(g_peakCycleProfit, 2),
               " | Market came down to step floor: $", DoubleToString(unlockedStepFloor, 2), ". Closing all open orders.");

         // CloseAllOrders();
         ModifyOpenOrdersToSecureProfit();


         // Save baseline time and reset peak for the next cycle
         g_lastLadderCloseTime = TimeCurrent();
         g_peakCycleProfit = 0.0;
        }
     }
  }

//+------------------------------------------------------------------+
//| EquityProfitLadder5                                              |
//| Continuous Lowest Equity Tracking & $5 * Multiplier Step Ladder  |
//| 1. Stores the lowest equity reached during active trading.       |
//| 2. Every time equity moves UP by $5.00 * balancelomultipler:     |
//|    - Modifies all open market orders with -$100 raw gap SL       |
//|    - Ratchets the baseline to current equity                     |
//|    - Draws visual circle marker on chart                         |
//| 3. If equity falls to a new low, updates LowestEquity baseline.  |
//| 4. When no orders are open, synchronizes state cleanly.          |
//+------------------------------------------------------------------+
// State variables LowestEquity, LowestEquityInitialized, g_equityLadderNextTarget, g_equityLadderStepCounter
// are defined as EA globals in V_EMAMULTIPLE_SMALL_LOTS.mq4
datetime g_lastEquityLadderHitTime  = 0;

//+------------------------------------------------------------------+
//| DrawEquityProfitLadder5HitIcon:                                  |
//| Draws vibrant Aqua marker & text label on chart when an          |
//| EquityProfitLadder5 step is hit.                                 |
//+------------------------------------------------------------------+
void DrawEquityProfitLadder5HitIcon(int step, double curEquity, double lowestEquity, double targetVal, datetime hitTime = 0, double hitPrice = 0.0)
  {
   if(!InpDrawEquityLadder5Icon)
      return;

   if(hitTime <= 0)
      hitTime = TimeCurrent();

   datetime barTime = (Time[0] > 0 ? Time[0] : hitTime);
   string baseName = PREFIX + "EQL5_STEP_" + IntegerToString(step) + "_" + IntegerToString((int)barTime);

// Prevent duplicate icon on same bar for the same step
   if(ObjectFind(0, baseName) >= 0 || ObjectFind(0, baseName + "_TXT") >= 0)
      return;

   double atr = iATR(Symbol(), Period(), 14, 1);
   if(atr <= 0.0)
      atr = 30 * Point;
   if(atr <= 0.0)
      atr = 1.0;

   double markerPrice = 0.0;
   double labelPrice  = 0.0;

   if(hitPrice > 0.0)
     {
      if(hitPrice == Low[0])
        {
         markerPrice = Low[0] - (atr * 0.25);
         labelPrice  = markerPrice - (atr * 0.35);
        }
      else
        {
         markerPrice = High[0] + (atr * 0.25);
         labelPrice  = markerPrice + (atr * 0.35);
        }
     }
   else
     {
      markerPrice = Low[0] - (atr * 0.25);
      labelPrice  = markerPrice - (atr * 0.35);
     }

   color iconColor = InpEquityLadder5IconColor;
   int   iconCode  = (InpEquityLadder5IconCode > 0 ? InpEquityLadder5IconCode : 159);
   int   fontSize  = (InpEquityLadder5FontSize > 0 ? InpEquityLadder5FontSize : 10);

   string txtName = baseName + "_TXT";
   double gainFromLow = curEquity - lowestEquity;
   string labelText = StringFormat("EQL #%d (+$%.0f)", step, gainFromLow);
   string tooltip   = StringFormat("Equity Profit Ladder Step #%d HIT | Current Equity: $%.2f | Low Baseline: $%.2f | Gain from Low: +$%.2f | Target: $%.2f | All Open Orders SL Tightened (-$100 gap) | Time: %s",
                                   step, curEquity, lowestEquity, gainFromLow, targetVal,
                                   TimeToString(hitTime, TIME_DATE|TIME_MINUTES|TIME_SECONDS));

// 1. Solid Marker Icon (Wingdings 159 dot, 171 star, 251 check, etc.)
   ObjectCreate(0, baseName, OBJ_ARROW, 0, barTime, markerPrice);
   ObjectSetInteger(0, baseName, OBJPROP_ARROWCODE, iconCode);
   ObjectSetInteger(0, baseName, OBJPROP_COLOR, iconColor);
   ObjectSetInteger(0, baseName, OBJPROP_WIDTH, 4);
   ObjectSetInteger(0, baseName, OBJPROP_BACK, false);
   ObjectSetInteger(0, baseName, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, baseName, OBJPROP_HIDDEN, false);
   ObjectSetString(0, baseName, OBJPROP_TOOLTIP, tooltip);

// 2. Bold Text Label
   ObjectCreate(0, txtName, OBJ_TEXT, 0, barTime, labelPrice);
   ObjectSetString(0, txtName, OBJPROP_TEXT, labelText);
   ObjectSetString(0, txtName, OBJPROP_FONT, "Arial Black");
   ObjectSetInteger(0, txtName, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, txtName, OBJPROP_COLOR, iconColor);
   ObjectSetInteger(0, txtName, OBJPROP_BACK, false);
   ObjectSetInteger(0, txtName, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, txtName, OBJPROP_HIDDEN, false);
   ObjectSetString(0, txtName, OBJPROP_TOOLTIP, tooltip);

   ChartRedraw(0);

   Print(">>> [EQUITY PROFIT LADDER 5 CHART ICON] Placed '", labelText, "' on chart at bar ",
         TimeToString(barTime, TIME_DATE|TIME_MINUTES), " | Equity: $", DoubleToString(curEquity, 2),
         " | Gain from Low: +$", DoubleToString(gainFromLow, 2));
  }

//+------------------------------------------------------------------+
//| Calculate raw price difference from 2 hours ago                  |
//+------------------------------------------------------------------+
double GetEquityLadder2HourPriceDiff()
  {
   return Get2HourPriceDifferenceRaw();
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void EquityProfitLadder5()
  {
   if(!InpEnableEquityProfitLadder5)
      return;

// 1. Count active symbol & magic market orders (excluding recovery orders)
   int openCount = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
         continue;

      int oType = OrderType();
      if(oType == OP_BUY || oType == OP_SELL)
         openCount++;
     }

// 2. If no open market orders, keep tracking synchronized with current balance/equity
   if(openCount == 0)
     {
      LowestEquity              = AccountEquity();
      g_equityLadderNextTarget  = 0.0;
      g_equityLadderStepCounter = 0;
      // Note: g_lastEquityLadderHitTime is preserved so the 6-hour cooldown strictly applies globally across order cycles!
      LowestEquityInitialized   = false;
      return;
     }

   double curEquity = AccountEquity();
   double mult = (InpEquityLadderUseMultiplier && balancelomultipler > 0) ? balancelomultipler : 1.0;
   double stepUSD = InpEquityProfitLadderStepUSD * mult;
   if(stepUSD <= 0.0)
      stepUSD = 5.0;

// 3. First run / Initialization with open orders
   if(!LowestEquityInitialized || LowestEquity <= 0.0)
     {
      LowestEquity              = curEquity;
      g_equityLadderNextTarget  = curEquity + stepUSD;
      g_equityLadderStepCounter = 0;
      // Note: g_lastEquityLadderHitTime is preserved so the 6-hour cooldown strictly applies globally across order cycles!
      LowestEquityInitialized   = true;

      Print("EQUITY PROFIT LADDER $5 INITIALIZED | Equity=$", DoubleToString(curEquity, 2),
            " | LowestEquity=$", DoubleToString(LowestEquity, 2),
            " | Step=$", DoubleToString(stepUSD, 2),
            " | NextTarget=$", DoubleToString(g_equityLadderNextTarget, 2),
            " | MinGapHours=", DoubleToString(InpEquityLadderMinGapHours, 1));
      return;
     }

// 4. Equity makes a new low (Drawdown tracking downwards)
   if(curEquity < LowestEquity)
     {
      LowestEquity             = curEquity;
      g_equityLadderNextTarget = curEquity + stepUSD; // Reset bounce target to $5 * multiplier above the new low
      return;
     }

// 5. Equity moved UP by step ($5 * multiplier) from the low
   if(curEquity >= g_equityLadderNextTarget)
     {
      // Check minimum time gap between step hits (e.g. 6 hours)
      if(InpEquityLadderMinGapHours > 0.0 && g_lastEquityLadderHitTime > 0)
        {
         datetime minNextAllowedTime = g_lastEquityLadderHitTime + (datetime)(InpEquityLadderMinGapHours * 3600.0);
         if(TimeCurrent() < minNextAllowedTime)
           {
            // Minimum time gap has not elapsed yet; keep waiting
            return;
           }
        }

      // Check minimum EMA angle condition (MathAbs(EMAangle) > 6.0)
      double curEmaAng = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
      if(InpEquityLadderMinEmaAngle > 0.0 && MathAbs(curEmaAng) <= InpEquityLadderMinEmaAngle)
        {
         // EMA angle is too flat (<= 6.0 deg); wait for strong trend momentum
         return;
        }

      // Check EMA strength condition (EMA should be STRONG, not weak / pulling back from peak)
      if(InpEquityLadderRequireStrongEma && IsEmaWEAKDistanceReduced50PercentFromPeak())
        {
         // EMA is WEAK (pulling back >= 50% or $100 from peak); wait for strong trend
         return;
        }

      // Check 2-hour price difference condition (> $2000 raw price)
      double priceDiff2h = 0.0;
      if(InpEquityLadderMinPriceDiff2Hours > 0.0)
        {
         priceDiff2h = GetEquityLadder2HourPriceDiff();
         if(priceDiff2h <= InpEquityLadderMinPriceDiff2Hours)
           {
            // Price difference in last 2 hours is <= $2000; wait for large price movement
            return;
           }
        }

      if(InpPauseEquityProfitHitOnSingleWinningOrder)
        {
         int mktCount = 0;
         int posCount = 0;
         for(int i = OrdersTotal() - 1; i >= 0; i--)
           {
            if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
               continue;
            if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
               continue;
            if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
               continue;
            int oType = OrderType();
            if(oType == OP_BUY || oType == OP_SELL)
              {
               mktCount++;
               if((OrderProfit() + OrderSwap() + OrderCommission()) > 0.0)
                  posCount++;
              }
           }
         if(mktCount == 1 && posCount == 1)
            return; // Pause Equity Profit Ladder $5 when only 1 order open and profitable
        }

      g_equityLadderStepCounter++;
      g_lastEquityLadderHitTime = TimeCurrent();
      double gainFromLow = curEquity - LowestEquity;

      Print("==================================================================");
      Print(">>> EQUITY PROFIT LADDER $5 STEP #", g_equityLadderStepCounter, " HIT!",
            " | Equity=$", DoubleToString(curEquity, 2),
            " >= Target=$", DoubleToString(g_equityLadderNextTarget, 2),
            " | LowestEquity=$", DoubleToString(LowestEquity, 2),
            " | Gain From Low=+$", DoubleToString(gainFromLow, 2),
            " | Time=", TimeToString(g_lastEquityLadderHitTime, TIME_DATE|TIME_SECONDS),
            " | EMA Angle=", DoubleToString(curEmaAng, 2), " deg (MathAbs > ", DoubleToString(InpEquityLadderMinEmaAngle, 1), ")",
            " | EMA Strength=STRONG",
            " | 2H Price Diff=$", DoubleToString(priceDiff2h, 2), " (> $", DoubleToString(InpEquityLadderMinPriceDiff2Hours, 0), ")",
            " | Modifying ALL Open Orders with -$", DoubleToString(InpEquityLadderSLDistanceRaw, 0), " StopLoss gap.");
      Print("==================================================================");

      // Modify all eligible open orders with -$100 raw gap SL
      ModifyAllOrdersWithEquityLadderSL(InpEquityLadderSLDistanceRaw);

      // Draw dedicated chart icon and text label for EquityProfitLadder5 step hit
      DrawEquityProfitLadder5HitIcon(g_equityLadderStepCounter, curEquity, LowestEquity, g_equityLadderNextTarget, TimeCurrent(), ((Close[0] > Open[0]) ? Low[0] : High[0]));

      // Ratchet: Baseline becomes current equity, next target is current equity + stepUSD
      LowestEquity             = curEquity;
      g_equityLadderNextTarget = curEquity + stepUSD;

      Print("EQUITY PROFIT LADDER RATCHETED | New Lowest Baseline=$", DoubleToString(LowestEquity, 2),
            " | Next Step Target=$", DoubleToString(g_equityLadderNextTarget, 2),
            " | Next Hit Earliest=", TimeToString(g_lastEquityLadderHitTime + (datetime)(InpEquityLadderMinGapHours * 3600.0), TIME_DATE|TIME_MINUTES));
     }
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void MonitorLowestEquityRecovery()
  {
   EquityProfitLadder5();
  }

//+------------------------------------------------------------------+
//| ModifyAllOrdersWithEquityLadderSL                                |
//| Modifies all open market orders with StopLoss at -$100 raw gap   |
//| from live market price (Bid - 100 for BUY / Ask + 100 for SELL)  |
//+------------------------------------------------------------------+
void ModifyAllOrdersWithEquityLadderSL(double slGapRaw)
  {
   RefreshRates();
   double minDistance = GetRequiredStopDistance();
   if(minDistance < 20.0)
      minDistance = 20.0;

   if(slGapRaw < minDistance)
      slGapRaw = minDistance;

   double curBid = MarketInfo(Symbol(), MODE_BID);
   double curAsk = MarketInfo(Symbol(), MODE_ASK);

   int modifiedCount = 0;

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;

      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      // Exclude recovery orders: they have their own recovery logic
      if(IsAnyRecoveryOrder(OrderTicket(), OrderComment()))
         continue;

      // Exclude FLIPBasketSupport orders: they have dedicated step-trailing SL
      if(IsFLIPBasketSupportOrder(OrderTicket(), OrderComment()))
         continue;

      int    tkt   = OrderTicket();
      int    oType = OrderType();
      double oOpen = OrderOpenPrice();
      double curSL = OrderStopLoss();
      double curTP = OrderTakeProfit();
      double netPL = OrderProfit() + OrderSwap() + OrderCommission();

      RefreshRates();
      curBid = MarketInfo(Symbol(), MODE_BID);
      curAsk = MarketInfo(Symbol(), MODE_ASK);

      double proposedSL = 0.0;
      bool   shouldModify = false;

      if(oType == OP_BUY)
        {
         proposedSL = NormalizeDouble(curBid - slGapRaw, Digits);
         if((curBid - proposedSL) < minDistance)
            proposedSL = NormalizeDouble(curBid - minDistance, Digits);

         // Ensure SL is strictly valid below Bid
         if(proposedSL >= curBid)
            continue;

         // For BUY: Set if no SL (0.0), or only move SL forward (higher) by at least MinimumSLModifyGapRaw ($25)
         if(curSL == 0.0 || (proposedSL > curSL && (proposedSL - curSL) >= MinimumSLModifyGapRaw))
           {
            shouldModify = true;
           }
        }
      else
         if(oType == OP_SELL)
           {
            proposedSL = NormalizeDouble(curAsk + slGapRaw, Digits);
            if((proposedSL - curAsk) < minDistance)
               proposedSL = NormalizeDouble(curAsk + minDistance, Digits);

            // Ensure SL is strictly valid above Ask
            if(proposedSL <= curAsk)
               continue;

            // For SELL: Set if no SL (0.0), or only move SL forward (lower) by at least MinimumSLModifyGapRaw ($25)
            if(curSL == 0.0 || (proposedSL < curSL && (curSL - proposedSL) >= MinimumSLModifyGapRaw))
              {
               shouldModify = true;
              }
           }

      if(shouldModify && proposedSL > 0.0)
        {
         ResetLastError();
         bool modified = SafeOrderModify(tkt, oOpen, proposedSL, curTP, 0, (oType == OP_BUY ? clrLimeGreen : clrTomato), "EquityLadder5_LiveSL", StringFormat("Equity ladder $5 step SL (Gap=$%.1f)", slGapRaw));
         if(modified)
           {
            if(SelectOpenOrderByTicket(tkt))
              {
               modifiedCount++;
               Print("EQUITY LADDER $5 SL MODIFIED | Ticket #", tkt,
                     " | Type=", (oType == OP_BUY ? "BUY" : "SELL"),
                     " | P/L=$", DoubleToString(netPL, 2),
                     " | Old SL=", DoubleToString(curSL, Digits),
                     " | New SL=", DoubleToString(proposedSL, Digits),
                     " (Gap=$", DoubleToString(slGapRaw, 1), ")");
              }
            else
               modifiedCount++;
           }
         else
           {
            FallbackCloseOrderOnLiveSLModifyFail(tkt, netPL, GetLastError(), "EquityLadder5_ModErrClose", StringFormat("Equity ladder $5 step SL (Gap=$%.1f)", slGapRaw));
           }
        }
     }
  }


//====================================================================
// R11: HLine Profit Live SL & Ended Live SL
//====================================================================

//+------------------------------------------------------------------+
//| ManageHorizontalLineProfitLiveStopLoss:                          |
//| USER RULE:                                                       |
//| - EMAdirection is bearish, SELL order is open with profit >= $0.50|
//|   Horizontal GREENLINE is started -> modify SELL order stoploss  |
//|   with current live price                                        |
//| - EMADIRECTION is bullish, BUY/SELL order is open with profit    |
//|   >= $0.50, Horizontal REDLINE is started -> modify BUY/SELL     |
//|   stoploss with current live price                               |
//+------------------------------------------------------------------+
void ManageHorizontalLineProfitLiveStopLoss()
  {
   if(!InpEnableHLineProfitLiveSLModify)
      return;

   RefreshRates();

   bool isRedLineActive   = (g_lastEqHighPrice > 0.0 && g_lastEqHighLineStart > 0);
   bool isGreenLineActive = (g_lastEqLowPrice  > 0.0 && g_lastEqLowLineStart  > 0);

   bool checkSellInBearish = (EMADirection == -1 && isGreenLineActive);
   bool checkBuyInBullish  = (EMADirection == 1  && isRedLineActive);

   if(!checkSellInBearish && !checkBuyInBullish)
      return;

   double mult = (InpHLineModifyUsesMultiplier && balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double minProfit = InpHLineModifyProfitThresholdUSD * mult;
   if(minProfit <= 0.0)
      minProfit = 0.50 * mult;

   double curBid = MarketInfo(Symbol(), MODE_BID);
   double curAsk = MarketInfo(Symbol(), MODE_ASK);
   double minStopDist = GetRequiredStopDistance();
   if(minStopDist < Point * 10)
      minStopDist = Point * 10;
   double minModGap = GetEffectiveMinSLModifyGap();

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      int tkt = OrderTicket();
      if(ShouldExcludeType3OrderFromStandardExit(tkt, OrderComment()) || ShouldShieldSpikeOrderFromExit(tkt, OrderComment(), false))
         continue; // Keep M7_ isolated; allow mature SPIKE (>=120s) in #1090 HLine $0.50 Live SL when InpIsolateSpikeFromStandardExits=false
      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL < minProfit)
         continue;

      double oOpen = OrderOpenPrice();
      double curSL = OrderStopLoss();
      double curTP = OrderTakeProfit();

      // Case 1: Bearish + Green Line started -> modify SELL order SL to live price
      if(checkSellInBearish && oType == OP_SELL)
        {
         double targetSL = NormalizeDouble(curAsk + minStopDist, Digits);
         if(targetSL > curAsk && (curSL <= 0.0 || (targetSL < curSL - minModGap)))
           {
            bool ok = SafeOrderModify(tkt, oOpen, targetSL, curTP, 0, clrTomato, "HLineLiveSL_Sell");
            if(ok)
              {
               PrintFormat(">>> [HLINE LIVE SL] Bearish EMADir (-1) + Green Line Started: SELL #%d SL modified to Live Price (Ask+StopDist=%.2f) | Profit=+$%.2f >= $%.2f (Base=$%.2f x Mult=%.0f)",
                           tkt, targetSL, netPL, minProfit, InpHLineModifyProfitThresholdUSD, mult);
              }
           }
        }
      // Case 2: Bullish + Red Line started -> modify BUY order SL to live price (and SELL order if open & profitable)
      else if(checkBuyInBullish && oType == OP_BUY)
        {
         double targetSL = NormalizeDouble(curBid - minStopDist, Digits);
         if(targetSL < curBid && (curSL <= 0.0 || (targetSL > curSL + minModGap)))
           {
            bool ok = SafeOrderModify(tkt, oOpen, targetSL, curTP, 0, clrLimeGreen, "HLineLiveSL_Buy");
            if(ok)
              {
               PrintFormat(">>> [HLINE LIVE SL] Bullish EMADir (+1) + Red Line Started: BUY #%d SL modified to Live Price (Bid-StopDist=%.2f) | Profit=+$%.2f >= $%.2f (Base=$%.2f x Mult=%.0f)",
                           tkt, targetSL, netPL, minProfit, InpHLineModifyProfitThresholdUSD, mult);
              }
           }
        }
      else if(checkBuyInBullish && oType == OP_SELL)
        {
         double targetSL = NormalizeDouble(curAsk + minStopDist, Digits);
         if(targetSL > curAsk && (curSL <= 0.0 || (targetSL < curSL - minModGap)))
           {
            bool ok = SafeOrderModify(tkt, oOpen, targetSL, curTP, 0, clrTomato, "HLineLiveSL_Sell");
            if(ok)
              {
               PrintFormat(">>> [HLINE LIVE SL] Bullish EMADir (+1) + Red Line Started: SELL #%d SL modified to Live Price (Ask+StopDist=%.2f) | Profit=+$%.2f >= $%.2f (Base=$%.2f x Mult=%.0f)",
                           tkt, targetSL, netPL, minProfit, InpHLineModifyProfitThresholdUSD, mult);
              }
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| ManageHorizontalLineEndedProfitLiveStopLoss:                     |
//| USER RULE: "GREEN line ends or RED line ends any horizontal ends |
//|  means something is unpredictable so, modify all individual open |
//|  orders stoploss with current live price if any order individual |
//|  profit is more than $0.50"                                      |
//+------------------------------------------------------------------+
void ManageHorizontalLineEndedProfitLiveStopLoss()
  {
   if(!InpEnableHLineEndedProfitLiveSLModify)
      return;

   double mult = (InpHLineEndedModifyUsesMultiplier && balancelomultipler > 0) ? (double)balancelomultipler : 1.0;
   double minProfit = InpHLineEndedProfitThresholdUSD * mult;
   if(minProfit <= 0.0)
      minProfit = 0.50 * mult;

   // 1. Detect state transitions (line active on last tick -> no longer active on current tick)
   static bool     s_prevRedActive   = false;
   static datetime s_prevRedStart    = 0;
   static double   s_prevRedPrice    = 0.0;
   static bool     s_prevGreenActive = false;
   static datetime s_prevGreenStart  = 0;
   static double   s_prevGreenPrice  = 0.0;

   bool curRedActive = (g_lastEqHighPrice > 0.0 && g_lastEqHighLineStart > 0) || IsLsdSweepRedLinePresent() || (GetEQR_R_Price(true) > 0.0);
   datetime curRedStart = (g_lastEqHighLineStart > 0) ? g_lastEqHighLineStart : GetLsdSweepActiveEqhLineStart();
   double curRedPrice = (g_lastEqHighPrice > 0.0) ? g_lastEqHighPrice : GetEQR_R_Price(true);

   bool curGreenActive = (g_lastEqLowPrice > 0.0 && g_lastEqLowLineStart > 0) || IsLsdSweepGreenLinePresent() || (GetEQR_G_Price(true) > 0.0);
   datetime curGreenStart = (g_lastEqLowLineStart > 0) ? g_lastEqLowLineStart : GetLsdSweepActiveEqlLineStart();
   double curGreenPrice = (g_lastEqLowPrice > 0.0) ? g_lastEqLowPrice : GetEQR_G_Price(true);

   // Check if Red line ended on this tick
   if(s_prevRedActive && !curRedActive)
     {
      g_lastHLineEndedTime      = TimeCurrent();
      g_lastHLineEndedType      = "RED";
      g_lastHLineEndedLineStart = s_prevRedStart;
      g_lastHLineEndedPrice     = s_prevRedPrice;
      PrintFormat(">>> [HLINE ENDED TRIGGER] RED Line ended (Start: %s, Price=%.2f). Market unpredictable -> Modifying open orders (profit > $%.2f [Base=$%.2f x Mult=%.0f]) SL to live price!",
                  TimeToString(s_prevRedStart, TIME_DATE|TIME_SECONDS), s_prevRedPrice, minProfit, InpHLineEndedProfitThresholdUSD, mult);
     }

   // Check if Green line ended on this tick
   if(s_prevGreenActive && !curGreenActive)
     {
      g_lastHLineEndedTime      = TimeCurrent();
      g_lastHLineEndedType      = "GREEN";
      g_lastHLineEndedLineStart = s_prevGreenStart;
      g_lastHLineEndedPrice     = s_prevGreenPrice;
      PrintFormat(">>> [HLINE ENDED TRIGGER] GREEN Line ended (Start: %s, Price=%.2f). Market unpredictable -> Modifying open orders (profit > $%.2f [Base=$%.2f x Mult=%.0f]) SL to live price!",
                  TimeToString(s_prevGreenStart, TIME_DATE|TIME_SECONDS), s_prevGreenPrice, minProfit, InpHLineEndedProfitThresholdUSD, mult);
     }

   // Synchronize with ended line tracking from UpdateLiquiditySweepDetectorOnChart
   static datetime s_lastHandledEndedEqHighTime = 0;
   static datetime s_lastHandledEndedEqLowTime  = 0;
   if(g_endedEqHighTime > 0 && g_endedEqHighTime != s_lastHandledEndedEqHighTime)
     {
      s_lastHandledEndedEqHighTime = g_endedEqHighTime;
      g_lastHLineEndedTime         = g_endedEqHighTime;
      g_lastHLineEndedType         = "RED";
      g_lastHLineEndedLineStart    = g_endedEqHighStart;
      g_lastHLineEndedPrice        = g_endedEqHighPrice;
     }
   if(g_endedEqLowTime > 0 && g_endedEqLowTime != s_lastHandledEndedEqLowTime)
     {
      s_lastHandledEndedEqLowTime  = g_endedEqLowTime;
      g_lastHLineEndedTime         = g_endedEqLowTime;
      g_lastHLineEndedType         = "GREEN";
      g_lastHLineEndedLineStart    = g_endedEqLowStart;
      g_lastHLineEndedPrice        = g_endedEqLowPrice;
     }

   // Update previous tracking state
   s_prevRedActive   = curRedActive;
   s_prevRedStart    = curRedStart;
   s_prevRedPrice    = curRedPrice;
   s_prevGreenActive = curGreenActive;
   s_prevGreenStart  = curGreenStart;
   s_prevGreenPrice  = curGreenPrice;

   // If a new horizontal line is active on chart, the ended-line unpredictable phase is superseded by active line logic
   if(curRedActive || curGreenActive)
      return;

   // Check if any horizontal line has ended
   if(g_lastHLineEndedTime <= 0)
      return;

   int elapsedSec = (int)(TimeCurrent() - g_lastHLineEndedTime);
   if(InpHLineEndedActiveWindowSeconds > 0 && elapsedSec > InpHLineEndedActiveWindowSeconds)
      return;

   RefreshRates();

   double curBid = MarketInfo(Symbol(), MODE_BID);
   double curAsk = MarketInfo(Symbol(), MODE_ASK);
   double minStopDist = GetRequiredStopDistance();
   if(minStopDist < Point * 10)
      minStopDist = Point * 10;
   double minModGap = GetEffectiveMinSLModifyGap();

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;

      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      int tkt = OrderTicket();
      if(ShouldExcludeType3OrderFromStandardExit(tkt, OrderComment()) || ShouldShieldSpikeOrderFromExit(tkt, OrderComment(), false))
         continue; // Keep M7_ isolated; allow mature SPIKE (>=120s) in #1090 ended-HLine $0.50 SL when InpIsolateSpikeFromStandardExits=false
      double netPL = OrderProfit() + OrderSwap() + OrderCommission();
      if(netPL <= minProfit)
         continue;

      double oOpen = OrderOpenPrice();
      double curSL = OrderStopLoss();
      double curTP = OrderTakeProfit();

      // Case 1: BUY order with individual profit > $0.50 -> modify SL to Live Price (Bid - minStopDist)
      if(oType == OP_BUY)
        {
         double targetSL = NormalizeDouble(curBid - minStopDist, Digits);
         if(targetSL < curBid && (curSL <= 0.0 || (targetSL > curSL + minModGap)))
           {
            bool ok = SafeOrderModify(tkt, oOpen, targetSL, curTP, 0, clrLimeGreen, "HLineLiveSL_Ended_Buy");
            if(ok && SelectOpenOrderByTicket(tkt))
              {
               PrintFormat(">>> [HLINE ENDED LIVE SL] %s Line Ended (elapsed=%ds): BUY #%d SL modified to Live Price (Bid-StopDist=%.2f) | Profit=+$%.2f > $%.2f",
                           g_lastHLineEndedType, elapsedSec, tkt, targetSL, netPL, minProfit);
              }
           }
        }
      // Case 2: SELL order with individual profit > $0.50 -> modify SL to Live Price (Ask + minStopDist)
      else if(oType == OP_SELL)
        {
         double targetSL = NormalizeDouble(curAsk + minStopDist, Digits);
         if(targetSL > curAsk && (curSL <= 0.0 || (targetSL < curSL - minModGap)))
           {
            bool ok = SafeOrderModify(tkt, oOpen, targetSL, curTP, 0, clrTomato, "HLineLiveSL_Ended_Sell");
            if(ok && SelectOpenOrderByTicket(tkt))
              {
               PrintFormat(">>> [HLINE ENDED LIVE SL] %s Line Ended (elapsed=%ds): SELL #%d SL modified to Live Price (Ask+StopDist=%.2f) | Profit=+$%.2f > $%.2f",
                           g_lastHLineEndedType, elapsedSec, tkt, targetSL, netPL, minProfit);
              }
           }
        }
     }
  }

