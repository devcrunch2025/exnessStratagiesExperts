//+------------------------------------------------------------------+
//| V_Small_InitOrderProtect.mqh                                     |
//| OnInit Reload Shield: Remembers open EA market order IDs/roots   |
//| on EA reload and prevents closing (or loss-side SL tightening)   |
//| of those orders until target balance or equity target is hit.    |
//+------------------------------------------------------------------+
#ifndef __V_SMALL_INIT_ORDER_PROTECT_MQH__
#define __V_SMALL_INIT_ORDER_PROTECT_MQH__

bool     g_initProtActive         = false;
int      g_initProtTickets[];
int      g_initProtRoots[];
double   g_initProtInitBal        = 0.0;
double   g_initProtInitEq         = 0.0;
bool     g_initProtWasDayHitInit  = false;
datetime g_initProtLastBlkLogT    = 0;
datetime g_initProtLastSlBlkLogT  = 0;

string InitProtGvKey(string suffix)
  {
   return StringFormat("IOP_%s_%d_%d", suffix, AccountNumber(), MagicNumber);
  }

void InitProtClearPersistent()
  {
   if(IsTesting())
      return;
   int oldCnt = GlobalVariableCheck(InitProtGvKey("CNT")) ? (int)GlobalVariableGet(InitProtGvKey("CNT")) : 0;
   for(int i = 0; i < oldCnt && i < 500; i++)
     {
      string tk = InitProtGvKey("T_" + IntegerToString(i));
      string rk = InitProtGvKey("R_" + IntegerToString(i));
      if(GlobalVariableCheck(tk)) GlobalVariableDel(tk);
      if(GlobalVariableCheck(rk)) GlobalVariableDel(rk);
     }
   if(GlobalVariableCheck(InitProtGvKey("CNT")))  GlobalVariableDel(InitProtGvKey("CNT"));
   if(GlobalVariableCheck(InitProtGvKey("BAL")))  GlobalVariableDel(InitProtGvKey("BAL"));
   if(GlobalVariableCheck(InitProtGvKey("EQ")))   GlobalVariableDel(InitProtGvKey("EQ"));
   if(GlobalVariableCheck(InitProtGvKey("HIT")))  GlobalVariableDel(InitProtGvKey("HIT"));
  }

void InitProtSavePersistent()
  {
   if(IsTesting())
      return;
   int oldCnt = GlobalVariableCheck(InitProtGvKey("CNT")) ? (int)GlobalVariableGet(InitProtGvKey("CNT")) : 0;
   int cnt    = ArraySize(g_initProtTickets);
   if(cnt <= 0)
     {
      InitProtClearPersistent();
      return;
     }
   GlobalVariableSet(InitProtGvKey("CNT"), (double)cnt);
   GlobalVariableSet(InitProtGvKey("BAL"), g_initProtInitBal);
   GlobalVariableSet(InitProtGvKey("EQ"),  g_initProtInitEq);
   GlobalVariableSet(InitProtGvKey("HIT"), (g_initProtWasDayHitInit ? 1.0 : 0.0));
   for(int i = 0; i < cnt; i++)
     {
      GlobalVariableSet(InitProtGvKey("T_" + IntegerToString(i)), (double)g_initProtTickets[i]);
      GlobalVariableSet(InitProtGvKey("R_" + IntegerToString(i)), (double)g_initProtRoots[i]);
     }
   for(int j = cnt; j < oldCnt && j < 500; j++)
     {
      string tk = InitProtGvKey("T_" + IntegerToString(j));
      string rk = InitProtGvKey("R_" + IntegerToString(j));
      if(GlobalVariableCheck(tk)) GlobalVariableDel(tk);
      if(GlobalVariableCheck(rk)) GlobalVariableDel(rk);
     }
  }

int InitProtResolveRoot(int ticket, string cmt)
  {
   int rootTkt = ResolveRootTicketFromPartialChain(ticket, cmt);
   if(rootTkt <= 0)
      rootTkt = GetOriginalTicket(ticket, cmt);
   if(rootTkt <= 0)
      rootTkt = ticket;
   return rootTkt;
  }

bool InitProtContains(int ticket, int rootTkt)
  {
   int n = ArraySize(g_initProtTickets);
   for(int i = 0; i < n; i++)
     {
      if(g_initProtTickets[i] == ticket && ticket > 0)
         return true;
      if(rootTkt > 0 && g_initProtRoots[i] == rootTkt)
         return true;
     }
   return false;
  }

void InitProtAddPair(int ticket, int rootTkt)
  {
   if(ticket <= 0)
      return;
   if(rootTkt <= 0)
      rootTkt = ticket;
   int n = ArraySize(g_initProtTickets);
   for(int i = 0; i < n; i++)
     {
      if(g_initProtTickets[i] == ticket)
        {
         if(g_initProtRoots[i] <= 0)
            g_initProtRoots[i] = rootTkt;
         return;
        }
     }
   ArrayResize(g_initProtTickets, n + 1);
   ArrayResize(g_initProtRoots,   n + 1);
   g_initProtTickets[n] = ticket;
   g_initProtRoots[n]   = rootTkt;
  }

void InitOrderProtectGetTargets(double &outTargetBal, double &outTargetEq)
  {
   double mult     = GetDailyEquityAmountMultiplier();
   double curBal   = AccountBalance();
   double baseRef  = (g_initProtInitBal > 0.0) ? g_initProtInitBal : curBal;
   double openBase = (g_dayOpeningBalance > 0.0) ? g_dayOpeningBalance : baseRef;
   double stepUSD  = MathMax(0.0, DailyEquityStopUSD * mult);
   double dayTgt   = openBase + stepUSD;
   if(g_dailyEquityFixedTargetEquity > 0.0 && g_dailyEquityTargetHitToday)
      dayTgt = MathMax(g_dailyEquityFixedTargetEquity, dayTgt);

   outTargetEq = dayTgt;
   // Prevent instant tick-1 unlock when Balance was already >= dayTgt at EA reload
   double minStep = (stepUSD > 0.0) ? stepUSD : 0.01;
   outTargetBal = MathMax(dayTgt, baseRef + minStep);
  }

void InitOrderProtectUnlockAll(string reason)
  {
   int cnt = ArraySize(g_initProtTickets);
   ArrayResize(g_initProtTickets, 0);
   ArrayResize(g_initProtRoots,   0);
   g_initProtActive        = false;
   g_initProtInitBal       = 0.0;
   g_initProtInitEq        = 0.0;
   g_initProtWasDayHitInit = false;
   InitProtClearPersistent();

   double tgtBal = 0.0, tgtEq = 0.0;
   InitOrderProtectGetTargets(tgtBal, tgtEq);
   string msg = StringFormat("UNLOCKED %d order(s) | Reason=%s | Bal=$%.2f Eq=$%.2f | TgtBal=$%.2f TgtEq=$%.2f",
                             cnt, reason, AccountBalance(), AccountEquity(), tgtBal, tgtEq);
   Print(">>> [INIT_ORDER_PROTECT] ", msg);
   LogEAEvent("INFO", "INIT_ORDER_PROTECT_UNLOCK", msg);
  }

void InitOrderProtectCheckUnlock()
  {
   if(!g_initProtActive || ArraySize(g_initProtTickets) <= 0)
     {
      g_initProtActive = false;
      return;
     }

   if(!InpEnableInitOrderProtect)
     {
      InitOrderProtectUnlockAll("FEATURE_DISABLED");
      return;
     }

   double curBal = AccountBalance();
   double curEq  = AccountEquity();
   if(g_initProtInitBal <= 0.0 && curBal > 0.0)
     {
      g_initProtInitBal = curBal;
      g_initProtInitEq  = curEq;
      InitProtSavePersistent();
     }

   double tgtBal = 0.0, tgtEq = 0.0;
   InitOrderProtectGetTargets(tgtBal, tgtEq);

   if(InpInitProtectUnlockOnEquityHit)
     {
      if(!g_initProtWasDayHitInit && g_dailyEquityTargetHitToday)
        {
         InitOrderProtectUnlockAll("DAILY_EQUITY_TARGET_HIT");
         return;
        }
      if(tgtEq > 0.0 && curEq >= tgtEq)
        {
         InitOrderProtectUnlockAll(StringFormat("EQUITY_REACHED_TARGET (%.2f >= %.2f)", curEq, tgtEq));
         return;
        }
     }

   if(InpInitProtectUnlockOnBalTarget && tgtBal > 0.0 && curBal >= tgtBal)
     {
      InitOrderProtectUnlockAll(StringFormat("BALANCE_REACHED_TARGET (%.2f >= %.2f)", curBal, tgtBal));
      return;
     }
  }

void InitOrderProtectOnInit()
  {
   ArrayResize(g_initProtTickets, 0);
   ArrayResize(g_initProtRoots,   0);
   g_initProtActive        = false;
   g_initProtInitBal       = 0.0;
   g_initProtInitEq        = 0.0;
   g_initProtWasDayHitInit = false;
   g_initProtLastBlkLogT   = 0;
   g_initProtLastSlBlkLogT = 0;

   if(!InpEnableInitOrderProtect)
     {
      InitProtClearPersistent();
      return;
     }

   // Restore still-open persisted tickets in Live/Demo so repeated reloads keep protection intact
   int savedTkts[];
   int savedRoots[];
   double savedBal = 0.0;
   double savedEq  = 0.0;
   bool   savedHit = false;

   if(!IsTesting() && GlobalVariableCheck(InitProtGvKey("CNT")))
     {
      int sc = (int)GlobalVariableGet(InitProtGvKey("CNT"));
      if(sc > 0 && sc <= 500)
        {
         savedBal = GlobalVariableCheck(InitProtGvKey("BAL")) ? GlobalVariableGet(InitProtGvKey("BAL")) : 0.0;
         savedEq  = GlobalVariableCheck(InitProtGvKey("EQ"))  ? GlobalVariableGet(InitProtGvKey("EQ"))  : 0.0;
         savedHit = (GlobalVariableCheck(InitProtGvKey("HIT")) && GlobalVariableGet(InitProtGvKey("HIT")) > 0.5);
         for(int i = 0; i < sc; i++)
           {
            int st = GlobalVariableCheck(InitProtGvKey("T_" + IntegerToString(i))) ? (int)GlobalVariableGet(InitProtGvKey("T_" + IntegerToString(i))) : 0;
            int sr = GlobalVariableCheck(InitProtGvKey("R_" + IntegerToString(i))) ? (int)GlobalVariableGet(InitProtGvKey("R_" + IntegerToString(i))) : 0;
            if(st > 0)
              {
               int idx = ArraySize(savedTkts);
               ArrayResize(savedTkts,  idx + 1);
               ArrayResize(savedRoots, idx + 1);
               savedTkts[idx]  = st;
               savedRoots[idx] = (sr > 0 ? sr : st);
              }
           }
        }
     }

   // Capture ALL currently open EA market orders on reload
   string listStr = "";
   int total = OrdersTotal();
   for(int k = 0; k < total; k++)
     {
      if(!OrderSelect(k, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      int    tkt     = OrderTicket();
      string cmt     = OrderComment();
      int    rootTkt = InitProtResolveRoot(tkt, cmt);
      InitProtAddPair(tkt, rootTkt);

      if(listStr != "")
         listStr += ",";
      listStr += "#" + IntegerToString(tkt);
     }

   // Retain any persisted roots whose matching ticket may still be referenced
   for(int p = 0; p < ArraySize(savedTkts); p++)
     {
      if(OrderSelect(savedTkts[p], SELECT_BY_TICKET, MODE_TRADES) && OrderCloseTime() == 0)
        {
         int oT = OrderType();
         if(OrderSymbol() == Symbol() && OrderMagicNumber() == MagicNumber && (oT == OP_BUY || oT == OP_SELL))
            InitProtAddPair(savedTkts[p], savedRoots[p]);
        }
     }

   int cnt = ArraySize(g_initProtTickets);
   if(cnt <= 0)
     {
      InitProtClearPersistent();
      Print(">>> [INIT_ORDER_PROTECT] No open EA market orders at reload — inactive.");
      return;
     }

   g_initProtActive        = true;
   g_initProtInitBal       = (savedBal > 0.0) ? savedBal : AccountBalance();
   g_initProtInitEq        = (savedEq  > 0.0) ? savedEq  : AccountEquity();
   g_initProtWasDayHitInit = (ArraySize(savedTkts) > 0) ? savedHit : g_dailyEquityTargetHitToday;
   InitProtSavePersistent();

   double tgtBal = 0.0, tgtEq = 0.0;
   InitOrderProtectGetTargets(tgtBal, tgtEq);
   string msg = StringFormat("ARMED %d order(s) [%s] | Bal=$%.2f Eq=$%.2f | UnlockBal>=$%.2f OR UnlockEq>=$%.2f",
                             cnt, listStr, AccountBalance(), AccountEquity(), tgtBal, tgtEq);
   Print(">>> [INIT_ORDER_PROTECT] ", msg);
   LogEAEvent("INFO", "INIT_ORDER_PROTECT_ARMED", msg);
  }

int GetInitProtectedOrderCount()
  {
   return g_initProtActive ? ArraySize(g_initProtTickets) : 0;
  }

bool IsInitProtectedOrderBlockedForClose(int ticket, string comment, string callerTag)
  {
   if(!g_initProtActive || ticket <= 0)
      return false;

   InitOrderProtectCheckUnlock();
   if(!g_initProtActive)
      return false;

   int rootTkt = InitProtResolveRoot(ticket, comment);
   if(!InitProtContains(ticket, rootTkt))
      return false;

   datetime nowT = TimeCurrent();
   if(g_initProtLastBlkLogT == 0 || (nowT - g_initProtLastBlkLogT) >= 60 || nowT < g_initProtLastBlkLogT)
     {
      g_initProtLastBlkLogT = nowT;
      double tgtBal = 0.0, tgtEq = 0.0;
      InitOrderProtectGetTargets(tgtBal, tgtEq);
      LogEAEvent("INFO", "INIT_ORDER_PROTECT_CLOSE_BLK",
                 StringFormat("#%d (root #%d) close blocked from '%s' | Bal=$%.2f/$%.2f Eq=$%.2f/$%.2f",
                              ticket, rootTkt, callerTag, AccountBalance(), tgtBal, AccountEquity(), tgtEq));
     }
   return true;
  }

bool IsInitProtectedOrderBlockedForLossSL(int ticket, int orderType, double openPrice, double existingSL, double requestedSL, string comment, string callerTag)
  {
   if(!g_initProtActive || !InpInitProtectBlockLossSLMod || ticket <= 0 || requestedSL <= 0.0)
      return false;

   InitOrderProtectCheckUnlock();
   if(!g_initProtActive)
      return false;

   int rootTkt = InitProtResolveRoot(ticket, comment);
   if(!InitProtContains(ticket, rootTkt))
      return false;

   // Only block tightening SL on the LOSS side of OrderOpenPrice(); allow BE/profit SL locks.
   bool isLossSideTighten = false;
   if(orderType == OP_BUY && requestedSL < openPrice)
     {
      if(existingSL <= 0.0 || requestedSL > existingSL)
         isLossSideTighten = true;
     }
   else if(orderType == OP_SELL && requestedSL > openPrice)
     {
      if(existingSL <= 0.0 || requestedSL < existingSL)
         isLossSideTighten = true;
     }

   if(!isLossSideTighten)
      return false;

   datetime nowT = TimeCurrent();
   if(g_initProtLastSlBlkLogT == 0 || (nowT - g_initProtLastSlBlkLogT) >= 60 || nowT < g_initProtLastSlBlkLogT)
     {
      g_initProtLastSlBlkLogT = nowT;
      double tgtBal = 0.0, tgtEq = 0.0;
      InitOrderProtectGetTargets(tgtBal, tgtEq);
      LogEAEvent("INFO", "INIT_ORDER_PROTECT_SL_BLK",
                 StringFormat("#%d loss-side SL %.2f->%.2f blocked from '%s' | Bal=$%.2f/$%.2f Eq=$%.2f/$%.2f",
                              ticket, existingSL, requestedSL, callerTag, AccountBalance(), tgtBal, AccountEquity(), tgtEq));
     }
   return true;
  }

#endif
//+------------------------------------------------------------------+
