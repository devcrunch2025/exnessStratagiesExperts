//+------------------------------------------------------------------+
//| TESTER & LIVE ORDER LOGGER ENGINE                                |
//| High-Performance, Zero-Lag Trade Analysis Engine                |
//| Generates independent Live & Testing logs with loss explanations |
//+------------------------------------------------------------------+

struct OrderCloseReasonRecord
  {
   int    ticket;
   string reason;
   string caller;
  };
OrderCloseReasonRecord g_orderCloseReasonRegistry[4000];
int g_orderCloseReasonCount  = 0;
int g_orderCloseReasonCursor = 0;

struct BasketOutcomeRecord
  {
   int    parentTicket;
   int    recoveryTicket;
   double netProfit;
  };
BasketOutcomeRecord g_basketOutcomeRegistry[1000];
int g_basketOutcomeCount = 0;

struct ActiveOrderLogInfo
  {
   int      ticket;
   double   openEmaDist;
   int      openEmaDir;
   double   openEmaAngle30;
   int      openSslDir;
   string   createCaller;
   string   createReason;
   double   initialSL;
   double   initialTP;
   int      modCount;
   string   lastModCaller;
   string   lastModReason;
   double   lastModSL;
   double   lastModTP;
   datetime lastModTime;
   bool     openEventLogged;
   int      parentTicket;
   string   modTrail;
  };
ActiveOrderLogInfo g_activeOrderLogInfo[4000];
int g_activeOrderLogCount  = 0;
int g_activeOrderLogCursor = 0;
int g_trackedPendingOrderLogTickets[1000];
int g_trackedPendingOrderLogCount = 0;

int g_loggedHistoryTickets[6000];
int g_loggedHistoryTicketsCount  = 0;
int g_loggedHistoryTicketsCursor = 0;

// Cumulative P/L Tracking per Function
double g_cumAccountNetUSD           = 0.0;
double g_cumFuncNet_StepTrailProfit = 0.0;
double g_cumFuncNet_SellBasket      = 0.0;
double g_cumFuncNet_BuyBasket       = 0.0;
double g_cumFuncNet_Combination    = 0.0;
double g_cumFuncNet_RecoveryBasket  = 0.0;
double g_cumFuncNet_BreakevenSL     = 0.0;
double g_cumFuncNet_StopLossHit     = 0.0;
double g_cumFuncNet_LossCloseLogic  = 0.0;
double g_cumFuncNet_RunnerProtect   = 0.0;
double g_cumFuncNet_Other           = 0.0;

// Daily Environment-Separated Logger & Error Tracker State
string   g_loggerActiveDateStamp    = "";
string   g_loggerActiveEnvMode      = "";
string   g_loggerTesterRunSuffix    = "";
int      g_loggerLastCheckedDay     = -1;
int      g_loggerLastKnownHistTotal = -1;
int      g_loggerLastKnownOpenTotal = -1;
int      g_dailyErrorCount          = 0;
int      g_sessionErrorCount        = 0;
int      g_lastLoggedErrorCode      = 0;
string   g_lastLoggedErrorOp        = "";
datetime g_lastLoggedErrorTime      = 0;
string   g_lastDedupErrorKey        = "";
datetime g_lastDedupErrorTime       = 0;
int      g_suppressedErrorRepeats   = 0;
int      g_loggerLastConnState      = -1;
int      g_loggerLastTradeAllowed   = -1;

// LIVE 1035: Real Server Slippage Tracker (requested price vs actual fill price)
int      g_slipCount                = 0;
int      g_slipNegCount             = 0;
int      g_slipPosCount             = 0;
double   g_slipSumRaw               = 0.0;
double   g_slipSumUSD               = 0.0;
double   g_slipLastRaw              = 0.0;
double   g_slipLastUSD              = 0.0;
double   g_slipLastReqPx            = 0.0;
double   g_slipLastFillPx           = 0.0;
double   g_slipLastLots             = 0.0;
int      g_slipLastTicket           = 0;
string   g_slipLastKind             = "";
string   g_slipLastDir              = "";
datetime g_slipLastTime             = 0;
double   g_slipWorstRaw             = 0.0;
double   g_slipWorstUSD             = 0.0;
int      g_slipWorstTicket          = 0;
string   g_slipWorstKind            = "";
double   g_slipRecentRaw[20];
int      g_slipRecentCount          = 0;
int      g_slipRecentIdx            = 0;

// LIVE 1038: Server Execution Quality (OK/FAIL, error code, latency ms, spread pts)
int      g_execOkCount              = 0;
int      g_execFailCount            = 0;
double   g_execLatSumMs             = 0.0;
int      g_execLatCount             = 0;
uint     g_execMaxLatMs             = 0;
int      g_execLastErr              = 0;
uint     g_execLastLatMs            = 0;
int      g_execLastSpreadPts        = 0;

//+------------------------------------------------------------------+
//| GetLoggerEnvMode: Returns "TESTER", "LIVE", or "DEMO"            |
//+------------------------------------------------------------------+
string GetLoggerEnvMode()
  {
   if(IsTesting() || IsOptimization())
      return "TESTER";
   long tradeMode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(tradeMode == ACCOUNT_TRADE_MODE_REAL && !IsDemo())
      return "LIVE";
   return "DEMO";
  }

//+------------------------------------------------------------------+
//| GetLoggerNowDateTime: Current Dubai datetime (broker + offset)   |
//+------------------------------------------------------------------+
datetime GetLoggerNowDateTime()
  {
   datetime srv = TimeCurrent();
   if(srv > 0)
      return srv + (ServerToDubaiOffsetHours * 3600);
   return TimeLocal();
  }

//+------------------------------------------------------------------+
//| GetLoggerDateStamp: Returns YYYY-MM-DD for date-wise daily logs  |
//+------------------------------------------------------------------+
string GetLoggerDateStamp()
  {
   datetime dt = GetLoggerNowDateTime();
   return StringFormat("%04d-%02d-%02d", TimeYear(dt), TimeMonth(dt), TimeDay(dt));
  }

//+------------------------------------------------------------------+
//| GetLoggerFolderRelPath: EA_Logs\LIVE\, EA_Logs\DEMO\, TESTER\   |
//+------------------------------------------------------------------+
string GetLoggerFolderRelPath()
  {
   return "EA_Logs\\" + GetLoggerEnvMode() + "\\";
  }

//+------------------------------------------------------------------+
//| GetLoggerAccountIdStr: Returns 64-bit safe Account Login string  |
//+------------------------------------------------------------------+
string GetLoggerAccountIdStr()
  {
   long login = AccountInfoInteger(ACCOUNT_LOGIN);
   if(login <= 0)
      login = AccountNumber();
   return IntegerToString(login);
  }

//+------------------------------------------------------------------+
//| GetLoggerFileSystemTime: Reads the PC clock from a probe file    |
//+------------------------------------------------------------------+
datetime GetLoggerFileSystemTime()
  {
   string probeFile = "EA_Logger_TimeProbe_" + IntegerToString((long)GetTickCount()) + ".tmp";
   ResetLastError();
   int handle = FileOpen(probeFile, FILE_WRITE | FILE_BIN);
   if(handle == INVALID_HANDLE)
     {
      Print(">>> [LOGGER WARNING] Could not create PC-time probe file. Error=", GetLastError());
      return 0;
     }

   FileClose(handle);
   ResetLastError();
   long fileTime = FileGetInteger(probeFile, FILE_MODIFY_DATE);
   int readError = GetLastError();
   if(!FileDelete(probeFile))
      Print(">>> [LOGGER WARNING] Could not delete PC-time probe file. Error=", GetLastError());
   if(fileTime <= 0)
     {
      Print(">>> [LOGGER WARNING] Could not read PC-time probe timestamp. Error=", readError);
      return 0;
     }
   return (datetime)fileTime;
  }

//+------------------------------------------------------------------+
//| GetLoggerTesterRunSuffix: unique suffix for each tester run     |
//+------------------------------------------------------------------+
string GetLoggerTesterRunSuffix()
  {
   if(!IsTesting() && !IsOptimization())
      return "";

   if(g_loggerTesterRunSuffix == "")
     {
      datetime runStart = TimeCurrent();
      datetime pcStart = GetLoggerFileSystemTime();
      if(pcStart <= 0)
        {
         Print(">>> [LOGGER WARNING] Using simulated time in tester filename because PC time is unavailable.");
         pcStart = TimeLocal();
        }
      if(runStart <= 0)
         runStart = pcStart;

      string tickCount = IntegerToString((long)GetTickCount());
      while(StringLen(tickCount) < 10)
         tickCount = "0" + tickCount;

      g_loggerTesterRunSuffix = StringFormat("_Current%04d%02d%02d_TestStart%04d%02d%02d_At%02d%02d%02d_%s",
                                             TimeYear(pcStart), TimeMonth(pcStart), TimeDay(pcStart),
                                             TimeYear(runStart), TimeMonth(runStart), TimeDay(runStart),
                                             TimeHour(pcStart), TimeMinute(pcStart), TimeSeconds(pcStart),
                                             tickCount);
     }
   return g_loggerTesterRunSuffix;
  }

//+------------------------------------------------------------------+
//| GetLoggerBaseFilePrefix: <MODE>_Acc<Account>_<Date>_M<Mag>[_Run]|
//+------------------------------------------------------------------+
string GetLoggerBaseFilePrefix()
  {
   string mode    = GetLoggerEnvMode();
   string accStr  = GetLoggerAccountIdStr();
   string dateStr = GetLoggerDateStamp();
   return StringFormat("%s_Acc%s_%s_M%d%s", mode, accStr, dateStr, MagicNumber,
                       GetLoggerTesterRunSuffix());
  }

//+------------------------------------------------------------------+
//| Short display filenames (without folder prefix, for Dashboard)   |
//+------------------------------------------------------------------+
string GetActiveErrorLogDisplayName()
  {
   return GetLoggerBaseFilePrefix() + ".log";
  }

string GetActiveOrderCsvDisplayName()
  {
   return GetLoggerBaseFilePrefix() + "_Orders.csv";
  }

string GetActiveSummaryDisplayName()
  {
   return GetLoggerBaseFilePrefix() + "_Summary.txt";
  }

string GetActiveMethodAnalyticsDisplayName()
  {
   return GetLoggerBaseFilePrefix() + "_Methods.txt";
  }

string GetActiveSlippageCsvDisplayName()
  {
   return GetLoggerBaseFilePrefix() + "_Slippage.csv";
  }

string GetActiveExecQualityCsvDisplayName()
  {
   return GetLoggerBaseFilePrefix() + "_ExecQuality.csv";
  }

string GetActiveLiveOrdersCsvDisplayName()
  {
   return StringFormat("%s_Acc%s_M%d_LiveOrders.csv",
                       GetLoggerEnvMode(), GetLoggerAccountIdStr(), MagicNumber);
  }

//+------------------------------------------------------------------+
//| Full relative paths (under MQL4\Files and Common\Files)          |
//+------------------------------------------------------------------+
string GetActiveErrorLogFileName()
  {
   return GetLoggerFolderRelPath() + GetActiveErrorLogDisplayName();
  }

string GetActiveLogFileName()
  {
   return GetLoggerFolderRelPath() + GetActiveOrderCsvDisplayName();
  }

string GetActiveSummaryFileName()
  {
   return GetLoggerFolderRelPath() + GetActiveSummaryDisplayName();
  }

string GetActiveMethodAnalyticsFileName()
  {
   return GetLoggerFolderRelPath() + GetActiveMethodAnalyticsDisplayName();
  }

string GetActiveSlippageCsvFileName()
  {
   return GetLoggerFolderRelPath() + GetActiveSlippageCsvDisplayName();
  }

string GetActiveExecQualityCsvFileName()
  {
   return GetLoggerFolderRelPath() + GetActiveExecQualityCsvDisplayName();
  }

string GetActiveLiveOrdersCsvFileName()
  {
   return GetLoggerFolderRelPath() + GetActiveLiveOrdersCsvDisplayName();
  }

string GetSlippageCsvHeaderLine()
  {
   return "Time,Env,Ticket,Type,Lots,Event,RequestedPrice,FillPrice,SlipRaw,SlipUSD,Comment";
  }

string GetExecQualityCsvHeaderLine()
  {
   return "Time,Env,Action,Status,Ticket,Type,Lots,RequestedPrice,FillPrice,SlipRaw,SlipUSD,ErrCode,ErrText,LatencyMs,SpreadPts,Caller,Comment";
  }

double GetSlippageAvgRecentRaw()
  {
   if(g_slipRecentCount <= 0)
      return 0.0;
   double s = 0.0;
   for(int i = 0; i < g_slipRecentCount; i++)
      s += g_slipRecentRaw[i];
   return s / (double)g_slipRecentCount;
  }

double GetSlippageAvgAllRaw()
  {
   return (g_slipCount > 0) ? (g_slipSumRaw / (double)g_slipCount) : 0.0;
  }

// Signed convention: NEGATIVE = worse fill than requested/SL/TP, POSITIVE = price improvement
void RecordServerSlippage(int ticket, int orderType, double lots, string eventKind, double reqPx, double fillPx, string cmt)
  {
   if(reqPx <= 0.0 || fillPx <= 0.0 || lots <= 0.0)
      return;
   if(orderType != OP_BUY && orderType != OP_SELL)
      return;

   bool isBuy     = (orderType == OP_BUY);
   bool isOpenEvt = (eventKind == "OPEN");
   double slipRaw = isOpenEvt
                    ? (isBuy ? (reqPx - fillPx) : (fillPx - reqPx))
                    : (isBuy ? (fillPx - reqPx) : (reqPx - fillPx));

   double tickVal = MarketInfo(Symbol(), MODE_TICKVALUE);
   double tickSz  = MarketInfo(Symbol(), MODE_TICKSIZE);
   double usdPerPtLot = (tickVal > 0.0 && tickSz > 0.0) ? (tickVal / tickSz) : 1.0;
   double slipUSD = slipRaw * lots * usdPerPtLot;

   g_slipCount++;
   if(slipRaw < -0.01)      g_slipNegCount++;
   else if(slipRaw > 0.01)  g_slipPosCount++;
   g_slipSumRaw    += slipRaw;
   g_slipSumUSD    += slipUSD;
   g_slipLastRaw    = slipRaw;
   g_slipLastUSD    = slipUSD;
   g_slipLastReqPx  = reqPx;
   g_slipLastFillPx = fillPx;
   g_slipLastLots   = lots;
   g_slipLastTicket = ticket;
   g_slipLastKind   = eventKind;
   g_slipLastDir    = isBuy ? "BUY" : "SELL";
   g_slipLastTime   = TimeCurrent();

   if(slipRaw < g_slipWorstRaw)
     {
      g_slipWorstRaw    = slipRaw;
      g_slipWorstUSD    = slipUSD;
      g_slipWorstTicket = ticket;
      g_slipWorstKind   = eventKind;
     }

   g_slipRecentRaw[g_slipRecentIdx] = slipRaw;
   g_slipRecentIdx = (g_slipRecentIdx + 1) % 20;
   if(g_slipRecentCount < 20)
      g_slipRecentCount++;

   if(InpEnableOrderLogger)
     {
      EnsureDailyLogFilesReady(false);
      string slipCsv = GetActiveSlippageCsvFileName();
      EnsureFileHasHeader(slipCsv, GetSlippageCsvHeaderLine(), false);
      string row = StringFormat("%s,%s,%d,%s,%.2f,%s,%s,%s,%.2f,%.2f,%s",
                                TimeToString(g_slipLastTime, TIME_DATE|TIME_SECONDS),
                                GetLoggerEnvMode(),
                                ticket,
                                g_slipLastDir,
                                lots,
                                eventKind,
                                DoubleToString(reqPx, Digits),
                                DoubleToString(fillPx, Digits),
                                slipRaw,
                                slipUSD,
                                SanitizeCsvField(cmt));
      WriteReportLineToFile(slipCsv, row, true);
     }
  }

//+------------------------------------------------------------------+
//| GetMT4ErrorDescription: Plain-English MT4 trade/runtime error    |
//+------------------------------------------------------------------+
string GetMT4ErrorDescription(int err)
  {
   switch(err)
     {
      case 0:    return "No error";
      case 1:    return "No error, but result unknown";
      case 2:    return "Common error";
      case 3:    return "Invalid trade parameters";
      case 4:    return "Trade server is busy";
      case 5:    return "Old version of client terminal";
      case 6:    return "No connection with trade server";
      case 7:    return "Not enough rights";
      case 8:    return "Too frequent requests";
      case 9:    return "Malfunctional trade operation";
      case 64:   return "Account disabled";
      case 65:   return "Invalid account";
      case 128:  return "Trade timeout";
      case 129:  return "Invalid price";
      case 130:  return "Invalid stops (SL/TP too close)";
      case 131:  return "Invalid trade volume (lot size)";
      case 132:  return "Market is closed";
      case 133:  return "Trade is disabled";
      case 134:  return "Not enough money (insufficient margin)";
      case 135:  return "Price changed";
      case 136:  return "Off quotes";
      case 137:  return "Broker is busy";
      case 138:  return "Requote";
      case 139:  return "Order is locked";
      case 140:  return "Long positions only allowed";
      case 141:  return "Too many requests";
      case 145:  return "Modification denied (order too close to market)";
      case 146:  return "Trade context is busy";
      case 147:  return "Expirations are denied by broker";
      case 148:  return "Too many open/pending orders";
      case 149:  return "Hedging is prohibited";
      case 150:  return "Prohibited by FIFO rule";
      case 4051: return "Invalid function parameter value";
      case 4106: return "Unknown symbol";
      case 4107: return "Invalid price parameter for trade function";
      case 4108: return "Invalid ticket";
      case 4109: return "Trade is not allowed (Enable AutoTrading)";
      case 4110: return "Longs are not allowed in EA properties";
      case 4111: return "Shorts are not allowed in EA properties";
      default:   return "MT4 Error #" + IntegerToString(err);
     }
  }

// LIVE 1038: Logs every EA server attempt (OPEN/CLOSE/MODIFY) with OK/FAIL, error code, latency ms, and spread pts
void RecordServerExecAttempt(string action, bool ok, int ticket, int orderType, double lots,
                             double reqPx, double fillPx, int errCode, uint latencyMs,
                             int spreadPts, string caller, string cmt)
  {
   if(ok) g_execOkCount++;
   else   g_execFailCount++;
   g_execLatSumMs      += (double)latencyMs;
   g_execLatCount++;
   if(latencyMs > g_execMaxLatMs) g_execMaxLatMs = latencyMs;
   g_execLastErr        = ok ? 0 : errCode;
   g_execLastLatMs      = latencyMs;
   g_execLastSpreadPts  = spreadPts;

   if(!InpEnableOrderLogger)
      return;

   string typeStr = "ORD";
   bool isBuy = (orderType == OP_BUY || orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT);
   if(orderType == OP_BUY)            typeStr = "BUY";
   else if(orderType == OP_SELL)      typeStr = "SELL";
   else if(orderType == OP_BUYSTOP)   typeStr = "BUY_STOP";
   else if(orderType == OP_SELLSTOP)  typeStr = "SELL_STOP";
   else if(orderType == OP_BUYLIMIT)  typeStr = "BUY_LIMIT";
   else if(orderType == OP_SELLLIMIT) typeStr = "SELL_LIMIT";

   double slipRaw = 0.0, slipUSD = 0.0;
   if(ok && (action == "OPEN" || action == "CLOSE") && (orderType == OP_BUY || orderType == OP_SELL) && reqPx > 0.0 && fillPx > 0.0 && lots > 0.0)
     {
      slipRaw = (action == "OPEN")
                ? (isBuy ? (reqPx - fillPx) : (fillPx - reqPx))
                : (isBuy ? (fillPx - reqPx) : (reqPx - fillPx));
      double tickVal = MarketInfo(Symbol(), MODE_TICKVALUE);
      double tickSz  = MarketInfo(Symbol(), MODE_TICKSIZE);
      double usdPerPtLot = (tickVal > 0.0 && tickSz > 0.0) ? (tickVal / tickSz) : 1.0;
      slipUSD = slipRaw * lots * usdPerPtLot;
     }

   string errText = ok ? "OK" : GetMT4ErrorDescription(errCode);
   EnsureDailyLogFilesReady(false);
   string execCsv = GetActiveExecQualityCsvFileName();
   EnsureFileHasHeader(execCsv, GetExecQualityCsvHeaderLine(), false);
   string row = StringFormat("%s,%s,%s,%s,%d,%s,%.2f,%s,%s,%.2f,%.2f,%d,%s,%u,%d,%s,%s",
                             TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS),
                             GetLoggerEnvMode(),
                             action,
                             (ok ? "OK" : "FAIL"),
                             ticket,
                             typeStr,
                             lots,
                             (reqPx > 0.0 ? DoubleToString(reqPx, Digits) : "0.00"),
                             (fillPx > 0.0 ? DoubleToString(fillPx, Digits) : "0.00"),
                             slipRaw,
                             slipUSD,
                             (ok ? 0 : errCode),
                             SanitizeCsvField(errText),
                             latencyMs,
                             spreadPts,
                             SanitizeCsvField(caller),
                             SanitizeCsvField(cmt));
   WriteReportLineToFile(execCsv, row, true);
  }

//+------------------------------------------------------------------+
//| GetDeinitReasonText: Plain-English OnDeinit reason               |
//+------------------------------------------------------------------+
string GetDeinitReasonText(int reason)
  {
   switch(reason)
     {
      case REASON_PROGRAM:     return "EA terminated by ExpertRemove()";
      case REASON_REMOVE:      return "EA removed from chart";
      case REASON_RECOMPILE:   return "EA recompiled";
      case REASON_CHARTCHANGE: return "Symbol or timeframe changed";
      case REASON_CHARTCLOSE:  return "Chart closed";
      case REASON_PARAMETERS:  return "Input parameters changed";
      case REASON_ACCOUNT:     return "Account changed / reconnected";
      case REASON_TEMPLATE:    return "New template applied";
      case REASON_INITFAILED:  return "OnInit() failed";
      case REASON_CLOSE:       return "Terminal closed";
      default:                 return "Reason #" + IntegerToString(reason);
     }
  }

//+------------------------------------------------------------------+
//| EnsureFileHasHeader: Creates daily file w/ header without wiping |
//| existing LIVE/DEMO logs on mid-day restart                       |
//+------------------------------------------------------------------+
void EnsureFileHasHeader(string fileName, string headerLine, bool forceOverwrite)
  {
   // 1. Local MQL4\Files (or tester\files in Strategy Tester)
   bool needLocalHeader = forceOverwrite;
   if(!needLocalHeader)
     {
      int chk = FileOpen(fileName, FILE_TXT | FILE_READ | FILE_SHARE_READ);
      if(chk == INVALID_HANDLE)
         needLocalHeader = true;
      else
        {
         if(FileSize(chk) == 0)
            needLocalHeader = true;
         FileClose(chk);
        }
     }
   if(needLocalHeader)
     {
      int h = FileOpen(fileName, FILE_TXT | FILE_WRITE | FILE_SHARE_READ);
      if(h != INVALID_HANDLE)
        {
         FileWriteString(h, headerLine + "\r\n");
         FileClose(h);
        }
     }

   // 2. Common\Files (independently checked so LIVE/DEMO history is preserved)
   if(InpLogToCommonFolder)
     {
      bool needCommonHeader = forceOverwrite;
      if(!needCommonHeader)
        {
         int chkC = FileOpen(fileName, FILE_TXT | FILE_READ | FILE_SHARE_READ | FILE_COMMON);
         if(chkC == INVALID_HANDLE)
            needCommonHeader = true;
         else
           {
            if(FileSize(chkC) == 0)
               needCommonHeader = true;
            FileClose(chkC);
           }
        }
      if(needCommonHeader)
        {
         int hc = FileOpen(fileName, FILE_TXT | FILE_WRITE | FILE_SHARE_READ | FILE_COMMON);
         if(hc != INVALID_HANDLE)
           {
            FileWriteString(hc, headerLine + "\r\n");
            FileClose(hc);
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| GetOrderCsvHeaderLine: Shared CSV header definition              |
//+------------------------------------------------------------------+
string GetOrderCsvHeaderLine()
  {
   return "Ticket,ParentTicket,Symbol,Type,Lots,OpenTime,OpenPrice,CloseTime,ClosePrice,DurationMin,NetProfitUSD,CumulativeAccountNetUSD,ClosingFunction,FunctionCumulativeNetUSD,Outcome,MethodName,ExitReason,LossReasonWithinTick,WasLossInBasketNetWin,StopLoss,TakeProfit,OpenEmaDist,CloseEmaDist,EmaDirClose,EmaFlipElapsedMin,OrderComment,OscillationRangeUSD,OscillationRegime,CreateCaller,CreateReason,InitialSL,InitialTP,ModCount,LastModifyCaller,LastModifyReason,LifecycleNote";
  }

//+------------------------------------------------------------------+
//| FormatLoggerTimestamp: "[YYYY-MM-DD HH:MM:SS GST | Srv HH:MM:SS]"|
//+------------------------------------------------------------------+
string FormatLoggerTimestamp()
  {
   datetime dubaiDt = GetLoggerNowDateTime();
   datetime srvDt   = TimeCurrent();
   string dubaiStr  = StringFormat("%04d-%02d-%02d %02d:%02d:%02d GST",
                                   TimeYear(dubaiDt), TimeMonth(dubaiDt), TimeDay(dubaiDt),
                                   TimeHour(dubaiDt), TimeMinute(dubaiDt), TimeSeconds(dubaiDt));
   if(srvDt > 0)
     {
      string srvStr = StringFormat("%02d:%02d:%02d", TimeHour(srvDt), TimeMinute(srvDt), TimeSeconds(srvDt));
      return "[" + dubaiStr + " | Srv " + srvStr + "]";
     }
   return "[" + dubaiStr + "]";
  }

//+------------------------------------------------------------------+
//| EnsureDailyLogFilesReady: Creates/rolls over date-wise files     |
//+------------------------------------------------------------------+
void EnsureDailyLogFilesReady(bool isInitCall = false)
  {
   if(!InpEnableOrderLogger)
      return;

   string curDate = GetLoggerDateStamp();
   string curMode = GetLoggerEnvMode();
   if(!isInitCall && curDate == g_loggerActiveDateStamp && curMode == g_loggerActiveEnvMode)
      return;

   bool isRollover = (!isInitCall && g_loggerActiveDateStamp != "" && curDate != g_loggerActiveDateStamp);
   if(isRollover)
     {
      string prevLogFile = "EA_Logs\\" + g_loggerActiveEnvMode + "\\" +
                           StringFormat("%s_Acc%s_%s_M%d%s.log", g_loggerActiveEnvMode, GetLoggerAccountIdStr(),
                                        g_loggerActiveDateStamp, MagicNumber, GetLoggerTesterRunSuffix());
      WriteReportLineToFile(prevLogFile,
                            FormatLoggerTimestamp() + " [" + g_loggerActiveEnvMode + "] [INFO] [DAILY_ROLLOVER] Day ended (" +
                            g_loggerActiveDateStamp + " -> " + curDate + ") | Errors Today=" + IntegerToString(g_dailyErrorCount) +
                            " | Bal=$" + DoubleToString(AccountBalance(), 2) + " Eq=$" + DoubleToString(AccountEquity(), 2),
                            true);

      g_dailyErrorCount        = 0;
      g_lastLoggedErrorCode    = 0;
      g_lastLoggedErrorOp      = "";
      g_lastLoggedErrorTime    = 0;
      g_lastDedupErrorKey      = "";
      g_lastDedupErrorTime     = 0;
      g_suppressedErrorRepeats = 0;
     }

   g_loggerActiveDateStamp = curDate;
   g_loggerActiveEnvMode   = curMode;
   g_loggerLastCheckedDay  = TimeDay(GetLoggerNowDateTime());

   bool isTesterRun = (IsTesting() || IsOptimization());
   string csvFile = GetActiveLogFileName();
   string logFile = GetActiveErrorLogFileName();

   // Ensure daily Orders CSV & Slippage CSV have headers (reset only in Strategy Tester; never wipe LIVE/DEMO)
   EnsureFileHasHeader(csvFile, GetOrderCsvHeaderLine(), isTesterRun);
   EnsureFileHasHeader(GetActiveSlippageCsvFileName(), GetSlippageCsvHeaderLine(), isTesterRun);
   EnsureFileHasHeader(GetActiveExecQualityCsvFileName(), GetExecQualityCsvHeaderLine(), isTesterRun);

   // Ensure daily Error/Event log file exists and append session/day banner
   string bannerSep = "====================================================================================================";
   EnsureFileHasHeader(logFile, bannerSep, isTesterRun);

   string eventTag = isRollover ? "DAILY_ROLLOVER" : "SESSION_START";
   string header1 = StringFormat("%s [%s] [INFO] [%s] Date=%s | Version=%s | Symbol=%s | Period=M%d | Magic=%d",
                                 FormatLoggerTimestamp(), curMode, eventTag, curDate, glbVersion, Symbol(), Period(), MagicNumber);
   string header2 = StringFormat("%s [%s] [INFO] [ACCOUNT] Acc=#%d | Broker=%s | Server=%s | Currency=%s | Lev=1:%d | Bal=$%.2f | Eq=$%.2f | FreeMgn=$%.2f",
                                 FormatLoggerTimestamp(), curMode, AccountNumber(), AccountCompany(), AccountServer(), AccountCurrency(),
                                 AccountLeverage(), AccountBalance(), AccountEquity(), AccountFreeMargin());
   string header3 = StringFormat("%s [%s] [INFO] [SYMBOL_SPECS] MinLot=%.2f | LotStep=%.2f | MaxLot=%.2f | StopLvl=%d pts | Spread=%d pts | TradeAllowed=%s | Connected=%s",
                                 FormatLoggerTimestamp(), curMode,
                                 MarketInfo(Symbol(), MODE_MINLOT), MarketInfo(Symbol(), MODE_LOTSTEP), MarketInfo(Symbol(), MODE_MAXLOT),
                                 (int)MarketInfo(Symbol(), MODE_STOPLEVEL), (int)MarketInfo(Symbol(), MODE_SPREAD),
                                 (IsTradeAllowed() ? "YES" : "NO"), (IsConnected() ? "YES" : "NO"));
   string header4 = StringFormat("%s [%s] [INFO] [FILES] ErrorLog=%s | OrdersCSV=%s | Summary=%s",
                                 FormatLoggerTimestamp(), curMode, logFile, csvFile, GetActiveSummaryFileName());

   WriteReportLineToFile(logFile, header1, true);
   WriteReportLineToFile(logFile, header2, true);
   WriteReportLineToFile(logFile, header3, true);
   WriteReportLineToFile(logFile, header4, true);

   Print(">>> [DAILY LOGGER] [", curMode, "] Active Date=", curDate,
         " | ErrorLog=", logFile, " | OrdersCSV=", csvFile);
  }

//+------------------------------------------------------------------+
//| LogEAEvent: Writes structured INFO/WARN/CRITICAL event to .log   |
//+------------------------------------------------------------------+
void LogEAEvent(string level, string category, string message)
  {
   if(!InpEnableOrderLogger)
      return;

   EnsureDailyLogFilesReady(false);
   string mode = GetLoggerEnvMode();
   string line = StringFormat("%s [%s] [%s] [%s] %s",
                              FormatLoggerTimestamp(), mode, level, category, message);
   WriteReportLineToFile(GetActiveErrorLogFileName(), line, true);
  }

//+------------------------------------------------------------------+
//| LogEAError: Logs trade/server/runtime error with full context    |
//+------------------------------------------------------------------+
void LogEAError(int errCode, string operation, int ticket = -1, string details = "")
  {
   if(!InpEnableOrderLogger)
      return;

   EnsureDailyLogFilesReady(false);

   datetime nowDt = GetLoggerNowDateTime();
   string dedupKey = IntegerToString(errCode) + "|" + operation + "|" + IntegerToString(ticket);
   if(errCode != 0 && dedupKey == g_lastDedupErrorKey && g_lastDedupErrorTime > 0 && (nowDt - g_lastDedupErrorTime) < 5)
     {
      g_suppressedErrorRepeats++;
      return;
     }

   string repeatNote = "";
   if(g_suppressedErrorRepeats > 0)
     {
      repeatNote = StringFormat(" (suppressed %d identical repeats)", g_suppressedErrorRepeats);
      g_suppressedErrorRepeats = 0;
     }

   g_lastDedupErrorKey   = dedupKey;
   g_lastDedupErrorTime  = nowDt;
   g_dailyErrorCount++;
   g_sessionErrorCount++;
   g_lastLoggedErrorCode = errCode;
   g_lastLoggedErrorOp   = operation;
   g_lastLoggedErrorTime = nowDt;

   string mode    = GetLoggerEnvMode();
   string errDesc = GetMT4ErrorDescription(errCode);
   string tktStr  = (ticket > 0) ? ("#" + IntegerToString(ticket)) : "N/A";
   string detStr  = (details != "") ? (" | Details=" + details) : "";

   string line = StringFormat("%s [%s] [ERROR] [Err=%d: %s] Op=%s | Ticket=%s | Bid=%s Ask=%s Spr=%d | Bal=$%.2f Eq=$%.2f FreeMgn=$%.2f OpenOrds=%d | Conn=%s TradeOK=%s%s%s",
                              FormatLoggerTimestamp(), mode, errCode, errDesc, operation, tktStr,
                              DoubleToString(Bid, Digits), DoubleToString(Ask, Digits), (int)MarketInfo(Symbol(), MODE_SPREAD),
                              AccountBalance(), AccountEquity(), AccountFreeMargin(), OrdersTotal(),
                              (IsConnected() ? "Y" : "N"), (IsTradeAllowed() ? "Y" : "N"),
                              detStr, repeatNote);

   WriteReportLineToFile(GetActiveErrorLogFileName(), line, true);
   Print(">>> [", mode, " ERROR LOGGED #", g_dailyErrorCount, "] Err=", errCode, " (", errDesc, ") Op=", operation, " Ticket=", tktStr, detStr);
  }

//+------------------------------------------------------------------+
//| LogLoggerDeinit: Logs clean EA shutdown / reload metadata        |
//+------------------------------------------------------------------+
void LogLoggerDeinit(int reason)
  {
   if(!InpEnableOrderLogger)
      return;

   string msg = StringFormat("Reason=%d (%s) | DailyErrors=%d | SessionErrors=%d | Bal=$%.2f | Eq=$%.2f | OpenOrds=%d",
                             reason, GetDeinitReasonText(reason), g_dailyErrorCount, g_sessionErrorCount,
                             AccountBalance(), AccountEquity(), OrdersTotal());
   LogEAEvent("INFO", "SESSION_END", msg);
  }

//+------------------------------------------------------------------+
//| SanitizeCsvField: Replaces delimiters to preserve CSV formatting |
//+------------------------------------------------------------------+
string SanitizeCsvField(string text)
  {
   string res = text;
   int len = StringLen(res);
   for(int i = 0; i < len; i++)
     {
      ushort ch = StringGetChar(res, i);
      if(ch == ',' || ch == '\r' || ch == '\n' || ch == '"')
         StringSetCharacter(res, i, ';');
     }
   return res;
  }

//+------------------------------------------------------------------+
//| WriteReportLineToFile: Writes line to local Files & Common\Files |
//+------------------------------------------------------------------+
void WriteReportLineToFile(string fileName, string lineText, bool appendMode)
  {
   // 1. Write to local MT4 files (MQL4\Files in live, tester\files in Strategy Tester)
   int flags = FILE_TXT | FILE_SHARE_READ;
   if(appendMode)
      flags |= (FILE_READ | FILE_WRITE);
   else
      flags |= FILE_WRITE;

   int handle = FileOpen(fileName, flags);
   if(handle == INVALID_HANDLE && appendMode)
      handle = FileOpen(fileName, FILE_TXT | FILE_WRITE | FILE_SHARE_READ);

   if(handle != INVALID_HANDLE)
     {
      if(appendMode)
         FileSeek(handle, 0, SEEK_END);
      FileWriteString(handle, lineText + "\r\n");
      FileClose(handle);
     }

   // 2. Also write to Common\Files (accessible globally outside tester sandbox)
   if(InpLogToCommonFolder)
     {
      int commonFlags = FILE_TXT | FILE_SHARE_READ | FILE_COMMON;
      if(appendMode)
         commonFlags |= (FILE_READ | FILE_WRITE);
      else
         commonFlags |= FILE_WRITE;

      int commonHandle = FileOpen(fileName, commonFlags);
      if(commonHandle == INVALID_HANDLE && appendMode)
         commonHandle = FileOpen(fileName, FILE_TXT | FILE_WRITE | FILE_SHARE_READ | FILE_COMMON);

      if(commonHandle != INVALID_HANDLE)
        {
         if(appendMode)
            FileSeek(commonHandle, 0, SEEK_END);
         FileWriteString(commonHandle, lineText + "\r\n");
         FileClose(commonHandle);
        }
     }
  }

string NormalizeLogField(string text)
  {
   string res = text;
   int len = StringLen(res);
   for(int i = 0; i < len; i++)
     {
      ushort ch = StringGetChar(res, i);
      if(ch == '|' || ch == '\r' || ch == '\n')
         StringSetCharacter(res, i, ';');
     }
   return res;
  }

string AppendTrailStep(string trail, string stepText)
  {
   if(stepText == "")
      return trail;
   string combined = (trail == "") ? stepText : (trail + " -> " + stepText);
   int maxLen = 220;
   if(StringLen(combined) > maxLen)
      combined = "..." + StringSubstr(combined, StringLen(combined) - (maxLen - 3));
   return combined;
  }

int ExtractParentTicketFromComment(string comment)
  {
   int pos = StringFind(comment, "from #");
   if(pos < 0)
      pos = StringFind(comment, "to #");
   if(pos < 0)
      return 0;
   int start = StringFind(comment, "#", pos);
   if(start < 0)
      return 0;
   start++;
   string digits = "";
   int len = StringLen(comment);
   for(int i = start; i < len; i++)
     {
      ushort ch = StringGetChar(comment, i);
      if(ch >= '0' && ch <= '9')
         digits += ShortToString(ch);
      else
         break;
     }
   return (digits != "") ? (int)StringToInteger(digits) : 0;
  }

void DeriveOrderCreateContextFromComment(string comment, int orderType, string &outCaller, string &outReason)
  {
   string cmt = comment;
   if(StringFind(cmt, "from #") >= 0)
     {
      if(outCaller == "") outCaller = "PartialCloseSplit";
      if(outReason == "") outReason = "Partial-close remainder split (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "SSL Profit ReEntry") >= 0)
     {
      if(outCaller == "") outCaller = "CheckSslProfitReEntry";
      if(outReason == "") outReason = cmt;
      return;
     }
   if(StringFind(cmt, "_LSD") >= 0)
     {
      if(outCaller == "") outCaller = "CheckLsdStructuralRecoveryOrders";
      if(outReason == "") outReason = "LSD horizontal-line recovery (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "1h Pending") >= 0)
     {
      if(outCaller == "") outCaller = "Check1HourHorizontalLinePendingOrders";
      if(outReason == "") outReason = "1H horizontal-line pending (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "EQH-R Short") >= 0 || StringFind(cmt, "EQH-G Long") >= 0)
     {
      if(outCaller == "") outCaller = "CheckLiquiditySweepDirectOrder";
      if(outReason == "") outReason = "Horizontal-line immediate entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "HorizRec") >= 0 || StringFind(cmt, "HLINE_") >= 0)
     {
      if(outCaller == "") outCaller = "HorizontalLineRecovery";
      if(outReason == "") outReason = "Horizontal-line recovery (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "_TYPE3") >= 0)
     {
      if(outCaller == "") outCaller = "CheckType3WeakEmaRecoveryOrders";
      if(outReason == "") outReason = "Type3 weak-EMA recovery (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "_HEDGE") >= 0)
     {
      if(outCaller == "") outCaller = "CheckTrendShiftHedgeRecoveryOrders";
      if(outReason == "") outReason = "Trend-shift hedge recovery (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "_REV") >= 0)
     {
      if(outCaller == "") outCaller = "CheckReverse100OppositeOrders";
      if(outReason == "") outReason = "Reverse-100 opposite recovery (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "RECOVERY_") == 0)
     {
      if(outCaller == "") outCaller = "CheckRecoveryOrders";
      if(outReason == "") outReason = "Type1 recovery order (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "V_BUY_") == 0 || StringFind(cmt, "V_SELL_") == 0)
     {
      if(outCaller == "") outCaller = "CreateVShapeReverseOrder";
      if(outReason == "") outReason = "V-Shape reversal entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "RSB_BUY_") == 0 || StringFind(cmt, "RSB_SELL_") == 0)
     {
      if(outCaller == "") outCaller = "CreateRecoveringStrengthOrder";
      if(outReason == "") outReason = "Recovering strength RSB entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "PAT_") == 0)
     {
      if(outCaller == "") outCaller = "CreateNamedPatternOrder";
      if(outReason == "") outReason = "Chart pattern entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "SFP_BUY_") == 0 || StringFind(cmt, "SFP_SELL_") == 0)
     {
      if(outCaller == "") outCaller = "CreateSfpOrder";
      if(outReason == "") outReason = "Swing Failure Pattern liquidity sweep entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "TRAP_BUY_") == 0 || StringFind(cmt, "TRAP_SELL_") == 0)
     {
      if(outCaller == "") outCaller = "CreateTrapOrder";
      if(outReason == "") outReason = "Failed FLAG/PENNANT breakout trap entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "SPK_REV_BUY_") == 0 || StringFind(cmt, "SPK_REV_SELL_") == 0)
     {
      if(outCaller == "") outCaller = "CreateSpikeEndReverseOrder";
      if(outReason == "") outReason = "Reverse entry on SPIKE_END signal (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "T3_TREND_EXHAUSTION_") == 0)
     {
      if(outCaller == "") outCaller = (orderType == OP_BUY || orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT) ? "OpenBuy" : "OpenSell";
      if(outReason == "") outReason = "T3 trend exhaustion entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "T3_REVERSAL_") == 0)
     {
      if(outCaller == "") outCaller = (orderType == OP_BUY || orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT) ? "OpenBuy" : "OpenSell";
      if(outReason == "") outReason = "T3 climax reversal entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "T1_STALL") == 0)
     {
      if(outCaller == "") outCaller = "CreateType1StallBreakoutPendingOrder";
      if(outReason == "") outReason = "Type 1 stall breakout (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "M7_") == 0)
     {
      if(outCaller == "") outCaller = "CheckStrategy2CandleRiseFall";
      if(outReason == "") outReason = "Two-Way engine entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "FLIP") >= 0)
     {
      if(outCaller == "") outCaller = "CheckFLIPBasketSupport";
      if(outReason == "") outReason = "FLIP basket support (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "Method 6") >= 0 || StringFind(cmt, "M6") == 0)
     {
      if(outCaller == "") outCaller = "CreateMethod6PendingOrderAfterClose";
      if(outReason == "") outReason = "Method 6 post-win pending (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "MOM_BUY") >= 0 || StringFind(cmt, "MOM_SELL") >= 0)
     {
      if(outCaller == "") outCaller = (orderType == OP_BUY || orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT) ? "OpenBuy" : "OpenSell";
      if(outReason == "") outReason = "Momentum breakout entry (" + cmt + ")";
      return;
     }
   if(StringFind(cmt, "SSL Long") >= 0 || StringFind(cmt, "SSL Short") >= 0)
     {
      if(outCaller == "") outCaller = (orderType == OP_BUY || orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT) ? "OpenBuy" : "OpenSell";
      if(outReason == "") outReason = "Main SSL entry (" + cmt + ")";
      return;
     }
   if(outCaller == "") outCaller = "EA_OrderSend";
   if(outReason == "") outReason = (cmt != "" ? cmt : GetLoggerOrderTypeName(orderType));
  }

int FindActiveOrderLogIndex(int ticket)
  {
   for(int i = 0; i < g_activeOrderLogCount; i++)
     {
      if(g_activeOrderLogInfo[i].ticket == ticket)
         return i;
     }
   return -1;
  }

void ResetActiveOrderLogSlot(int idx, int ticket)
  {
   g_activeOrderLogInfo[idx].ticket          = ticket;
   g_activeOrderLogInfo[idx].openEmaDist     = 0.0;
   g_activeOrderLogInfo[idx].openEmaDir      = 0;
   g_activeOrderLogInfo[idx].openEmaAngle30  = 0.0;
   g_activeOrderLogInfo[idx].openSslDir      = 0;
   g_activeOrderLogInfo[idx].createCaller    = "";
   g_activeOrderLogInfo[idx].createReason    = "";
   g_activeOrderLogInfo[idx].initialSL       = 0.0;
   g_activeOrderLogInfo[idx].initialTP       = 0.0;
   g_activeOrderLogInfo[idx].modCount        = 0;
   g_activeOrderLogInfo[idx].lastModCaller   = "";
   g_activeOrderLogInfo[idx].lastModReason   = "";
   g_activeOrderLogInfo[idx].lastModSL       = 0.0;
   g_activeOrderLogInfo[idx].lastModTP       = 0.0;
   g_activeOrderLogInfo[idx].lastModTime     = 0;
   g_activeOrderLogInfo[idx].openEventLogged = false;
   g_activeOrderLogInfo[idx].parentTicket    = 0;
   g_activeOrderLogInfo[idx].modTrail        = "";
  }

int AllocateActiveOrderLogIndex(int ticket)
  {
   int existing = FindActiveOrderLogIndex(ticket);
   if(existing >= 0)
      return existing;
   if(g_activeOrderLogCount < 4000)
     {
      int idx = g_activeOrderLogCount;
      g_activeOrderLogCount++;
      ResetActiveOrderLogSlot(idx, ticket);
      return idx;
     }
   // Registry full: prefer evicting an already-logged history slot so open trades stay intact
   for(int scan = 0; scan < 4000; scan++)
     {
      int probe = (g_activeOrderLogCursor + scan) % 4000;
      int tkt = g_activeOrderLogInfo[probe].ticket;
      if(tkt <= 0 || !OrderSelect(tkt, SELECT_BY_TICKET, MODE_TRADES) || OrderCloseTime() > 0)
        {
         g_activeOrderLogCursor = (probe + 1) % 4000;
         ResetActiveOrderLogSlot(probe, ticket);
         return probe;
        }
     }
   int fallback = g_activeOrderLogCursor % 4000;
   g_activeOrderLogCursor = (fallback + 1) % 4000;
   ResetActiveOrderLogSlot(fallback, ticket);
   return fallback;
  }

//+------------------------------------------------------------------+
//| RecordOrderCloseReason: Registers explicit close reason          |
//+------------------------------------------------------------------+
void RecordOrderCloseReason(int ticket, string reason)
  {
   if(ticket <= 0) return;
   for(int i = 0; i < g_orderCloseReasonCount; i++)
     {
      if(g_orderCloseReasonRegistry[i].ticket == ticket)
        {
         g_orderCloseReasonRegistry[i].reason = reason;
         return;
        }
     }
   int slot = -1;
   if(g_orderCloseReasonCount < 4000)
     {
      slot = g_orderCloseReasonCount;
      g_orderCloseReasonCount++;
     }
   else
     {
      slot = g_orderCloseReasonCursor % 4000;
      g_orderCloseReasonCursor = (slot + 1) % 4000;
     }
   g_orderCloseReasonRegistry[slot].ticket = ticket;
   g_orderCloseReasonRegistry[slot].reason = reason;
   g_orderCloseReasonRegistry[slot].caller = "";
  }

void RecordOrderCloseReasonWithCaller(int ticket, string caller, string reason)
  {
   if(ticket <= 0) return;
   string combined = reason;
   if(caller != "" && reason != "" && StringFind(reason, "[By:") < 0)
      combined = reason + " [By:" + caller + "]";
   else if(caller != "" && reason == "")
      combined = caller;
   RecordOrderCloseReason(ticket, combined);
   for(int i = 0; i < g_orderCloseReasonCount; i++)
     {
      if(g_orderCloseReasonRegistry[i].ticket == ticket)
        {
         g_orderCloseReasonRegistry[i].caller = caller;
         break;
        }
     }
  }

//+------------------------------------------------------------------+
//| GetOrderCloseReason: Retrieves registered explicit close reason  |
//+------------------------------------------------------------------+
string GetOrderCloseReason(int ticket)
  {
   for(int i = 0; i < g_orderCloseReasonCount; i++)
     {
      if(g_orderCloseReasonRegistry[i].ticket == ticket)
         return g_orderCloseReasonRegistry[i].reason;
     }
   return "";
  }

string GetOrderCloseCaller(int ticket)
  {
   for(int i = 0; i < g_orderCloseReasonCount; i++)
     {
      if(g_orderCloseReasonRegistry[i].ticket == ticket)
         return g_orderCloseReasonRegistry[i].caller;
     }
   return "";
  }

//+------------------------------------------------------------------+
//| RecordBasketOutcome: Records parent/child basket net result      |
//+------------------------------------------------------------------+
void RecordBasketOutcome(int parentTicket, int recoveryTicket, double netProfit)
  {
   if(parentTicket <= 0 || recoveryTicket <= 0) return;
   if(g_basketOutcomeCount < 1000)
     {
      g_basketOutcomeRegistry[g_basketOutcomeCount].parentTicket   = parentTicket;
      g_basketOutcomeRegistry[g_basketOutcomeCount].recoveryTicket = recoveryTicket;
      g_basketOutcomeRegistry[g_basketOutcomeCount].netProfit      = netProfit;
      g_basketOutcomeCount++;
     }
  }

//+------------------------------------------------------------------+
//| IsTicketRescuedInProfitableBasket: Checks if order was in basket |
//+------------------------------------------------------------------+
bool IsTicketRescuedInProfitableBasket(int ticket, double &outBasketNetProfit, int &outRecoveryTicket)
  {
   for(int i = 0; i < g_basketOutcomeCount; i++)
     {
      if(g_basketOutcomeRegistry[i].parentTicket == ticket)
        {
         outBasketNetProfit = g_basketOutcomeRegistry[i].netProfit;
         outRecoveryTicket  = g_basketOutcomeRegistry[i].recoveryTicket;
         return true;
        }
     }
   return false;
  }

bool IsLoggerPendingOrderType(int orderType)
  {
   return (orderType == OP_BUYSTOP || orderType == OP_SELLSTOP ||
           orderType == OP_BUYLIMIT || orderType == OP_SELLLIMIT);
  }

string GetLoggerOrderTypeName(int orderType)
  {
   if(orderType == OP_BUY)      return "BUY";
   if(orderType == OP_SELL)     return "SELL";
   if(orderType == OP_BUYSTOP)  return "BUY STOP";
   if(orderType == OP_SELLSTOP) return "SELL STOP";
   if(orderType == OP_BUYLIMIT) return "BUY LIMIT";
   if(orderType == OP_SELLLIMIT)return "SELL LIMIT";
   return "UNKNOWN";
  }

void TrackPendingTicketForActivation(int ticket)
  {
   for(int i = 0; i < g_trackedPendingOrderLogCount; i++)
     {
      if(g_trackedPendingOrderLogTickets[i] == ticket)
         return;
     }
   if(g_trackedPendingOrderLogCount < 1000)
     {
      g_trackedPendingOrderLogTickets[g_trackedPendingOrderLogCount] = ticket;
      g_trackedPendingOrderLogCount++;
     }
  }

void LogOrderOpenedDiagnostic(int ticket, int orderType, bool pendingActivated)
  {
   if(!OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES) || OrderCloseTime() > 0)
      return;

   string typeName = GetLoggerOrderTypeName(orderType);
   string side = (orderType == OP_BUY || orderType == OP_BUYSTOP || orderType == OP_BUYLIMIT) ? "BUY" : "SELL";
   string method = OrderComment();
   if(method == "")
      method = "UNSPECIFIED";

   int idx = FindActiveOrderLogIndex(ticket);
   string createCaller = (idx >= 0) ? g_activeOrderLogInfo[idx].createCaller : "";
   string createReason = (idx >= 0) ? g_activeOrderLogInfo[idx].createReason : "";
   if(createCaller == "" || createReason == "")
      DeriveOrderCreateContextFromComment(method, orderType, createCaller, createReason);

   int parentTkt = (idx >= 0 && g_activeOrderLogInfo[idx].parentTicket > 0)
                   ? g_activeOrderLogInfo[idx].parentTicket
                   : ExtractParentTicketFromComment(method);

   double emaDist = (idx >= 0) ? g_activeOrderLogInfo[idx].openEmaDist : 0.0;
   int    emaDir  = (idx >= 0) ? g_activeOrderLogInfo[idx].openEmaDir  : EMADirection;
   double angle30 = (idx >= 0) ? g_activeOrderLogInfo[idx].openEmaAngle30 : ((GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30));
   int    sslDir  = (idx >= 0) ? g_activeOrderLogInfo[idx].openSslDir  : GetCurrentSSLDirection();
   if(idx >= 0 && emaDist <= 0.0)
     {
      double emaNow = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
      emaDist = (emaNow > 0.0) ? MathAbs(Close[0] - emaNow) : 0.0;
     }

   bool isPending = IsLoggerPendingOrderType(orderType);
   string eventCode = isPending ? "ORDER_PLACED" : "ORDER_OPENED";
   string eventLabel = isPending ? "PENDING ORDER PLACED" : "ORDER OPENED";
   string activationNote = "";
   if(pendingActivated)
      activationNote = " | Trigger=Pending order activated";
   else if(parentTkt > 0)
      activationNote = StringFormat(" | Trigger=Partial-close split from #%d", parentTkt);

   LogEAEvent("INFO", eventCode,
              StringFormat("%s #%d %s %.2fL | Type=%s | Method=%s | Reason=%s | Caller=%s | Why=%s | Price=%s | SL=%s | TP=%s%s | EMADir=%+d | EMADist=$%.1f | Angle30=%.1f | SSLDir=%+d | Bal=$%.2f | Eq=$%.2f | Source=ORDER_LOGGER",
                           eventLabel, ticket, side, OrderLots(), typeName,
                           NormalizeLogField(method), NormalizeLogField(createReason),
                           NormalizeLogField(createCaller), NormalizeLogField(createReason),
                           DoubleToString(OrderOpenPrice(), Digits),
                           DoubleToString(OrderStopLoss(), Digits),
                           DoubleToString(OrderTakeProfit(), Digits), activationNote,
                           emaDir, emaDist, angle30, sslDir, AccountBalance(), AccountEquity()));
  }

void RegisterCreatedOrderLifecycle(int ticket, string createCaller = "", string createReason = "", string slNote = "")
  {
   if(ticket <= 0)
      return;
   bool inTrades = OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES);
   if(!inTrades && !OrderSelect(ticket, SELECT_BY_TICKET, MODE_HISTORY))
      return;

   int currentType = OrderType();
   string cmt = OrderComment();
   int idx = AllocateActiveOrderLogIndex(ticket);
   double ema = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   g_activeOrderLogInfo[idx].openEmaDist    = (ema > 0.0) ? MathAbs(Close[0] - ema) : 0.0;
   g_activeOrderLogInfo[idx].openEmaDir     = EMADirection;
   g_activeOrderLogInfo[idx].openEmaAngle30 = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   g_activeOrderLogInfo[idx].openSslDir     = GetCurrentSSLDirection();
   g_activeOrderLogInfo[idx].initialSL      = OrderStopLoss();
   g_activeOrderLogInfo[idx].initialTP      = OrderTakeProfit();

   string caller = createCaller;
   string reason = createReason;
   DeriveOrderCreateContextFromComment(cmt, currentType, caller, reason);

   int parentTkt = ExtractParentTicketFromComment(cmt);
   if(parentTkt > 0)
     {
      g_activeOrderLogInfo[idx].parentTicket = parentTkt;
      int pIdx = FindActiveOrderLogIndex(parentTkt);
      if(pIdx >= 0)
        {
         if(createCaller == "" && g_activeOrderLogInfo[pIdx].createCaller != "")
            caller = g_activeOrderLogInfo[pIdx].createCaller;
         if(createReason == "" && g_activeOrderLogInfo[pIdx].createReason != "")
            reason = "Split from #" + IntegerToString(parentTkt) + " (" + g_activeOrderLogInfo[pIdx].createReason + ")";
         g_activeOrderLogInfo[idx].lastModCaller = g_activeOrderLogInfo[pIdx].lastModCaller;
         g_activeOrderLogInfo[idx].lastModReason = g_activeOrderLogInfo[pIdx].lastModReason;
         g_activeOrderLogInfo[idx].modCount      = g_activeOrderLogInfo[pIdx].modCount;
         g_activeOrderLogInfo[idx].modTrail      = AppendTrailStep(g_activeOrderLogInfo[pIdx].modTrail, "SplitChild#" + IntegerToString(ticket));
        }
     }
   if(slNote != "" && StringFind(reason, slNote) < 0)
      reason = reason + " [" + slNote + "]";

   g_activeOrderLogInfo[idx].createCaller = caller;
   g_activeOrderLogInfo[idx].createReason = reason;
   if(g_activeOrderLogInfo[idx].modTrail == "")
      g_activeOrderLogInfo[idx].modTrail = "Created:" + caller;

   if(IsLoggerPendingOrderType(currentType) && inTrades)
      TrackPendingTicketForActivation(ticket);

   if(inTrades && OrderCloseTime() == 0 && !g_activeOrderLogInfo[idx].openEventLogged)
     {
      LogOrderOpenedDiagnostic(ticket, currentType, false);
      g_activeOrderLogInfo[idx].openEventLogged = true;
     }
  }

void LogOrderModifiedEvent(int ticket, string callerName, string modReason,
                           double oldOpen, double newOpen,
                           double oldSL, double newSL,
                           double oldTP, double newTP)
  {
   if(!InpEnableOrderLogger || ticket <= 0)
      return;
   if(!OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES))
      return;

   int oType = OrderType();
   string typeStr = GetLoggerOrderTypeName(oType);
   double lots = OrderLots();
   double netPL = OrderProfit() + OrderSwap() + OrderCommission();
   string cmt = OrderComment();
   double livePx = (oType == OP_BUY || oType == OP_BUYSTOP || oType == OP_BUYLIMIT) ? Bid : Ask;

   int idx = AllocateActiveOrderLogIndex(ticket);
   if(g_activeOrderLogInfo[idx].createCaller == "")
      DeriveOrderCreateContextFromComment(cmt, oType, g_activeOrderLogInfo[idx].createCaller, g_activeOrderLogInfo[idx].createReason);
   if(g_activeOrderLogInfo[idx].initialSL == 0.0 && oldSL > 0.0)
      g_activeOrderLogInfo[idx].initialSL = oldSL;
   if(g_activeOrderLogInfo[idx].initialTP == 0.0 && oldTP > 0.0)
      g_activeOrderLogInfo[idx].initialTP = oldTP;

   string effCaller = (callerName != "") ? callerName : "UnspecifiedModify";
   string effReason = (modReason != "") ? modReason : effCaller;

   g_activeOrderLogInfo[idx].modCount++;
   g_activeOrderLogInfo[idx].lastModCaller = effCaller;
   g_activeOrderLogInfo[idx].lastModReason = effReason;
   g_activeOrderLogInfo[idx].lastModSL     = newSL;
   g_activeOrderLogInfo[idx].lastModTP     = newTP;
   g_activeOrderLogInfo[idx].lastModTime   = TimeCurrent();
   g_activeOrderLogInfo[idx].modTrail      = AppendTrailStep(
      g_activeOrderLogInfo[idx].modTrail,
      StringFormat("Mod#%d:%s(SL=%s,TP=%s)", g_activeOrderLogInfo[idx].modCount, effCaller,
                   DoubleToString(newSL, Digits), DoubleToString(newTP, Digits)));

   double ema = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   double emaDist = (ema > 0.0) ? MathAbs(livePx - ema) : 0.0;
   double angle30 = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);

   LogEAEvent("INFO", "ORDER_MODIFIED",
              StringFormat("ORDER MODIFIED #%d %s %.2fL | Type=%s | Step=#%d | Caller=%s | Why=%s | OldSL=%s -> NewSL=%s | OldTP=%s -> NewTP=%s | OldOpen=%s -> NewOpen=%s | LivePx=%s | FloatPL=%s$%.2f | EMADir=%+d | EMADist=$%.1f | Angle30=%.1f | Cmt=%s",
                           ticket, ((oType == OP_BUY || oType == OP_BUYSTOP || oType == OP_BUYLIMIT) ? "BUY" : "SELL"),
                           lots, typeStr, g_activeOrderLogInfo[idx].modCount,
                           NormalizeLogField(effCaller), NormalizeLogField(effReason),
                           DoubleToString(oldSL, Digits), DoubleToString(newSL, Digits),
                           DoubleToString(oldTP, Digits), DoubleToString(newTP, Digits),
                           DoubleToString(oldOpen, Digits), DoubleToString(newOpen, Digits),
                           DoubleToString(livePx, Digits),
                           (netPL >= 0.0 ? "+" : "-"), MathAbs(netPL),
                           EMADirection, emaDist, angle30, NormalizeLogField(cmt)));
  }

void LogOrderPartialCloseEvent(int origTicket, double closedLots, double remLotsBeforeSplit,
                               double closePrice, double estRealizedPL,
                               string callerName, string closeReason)
  {
   if(!InpEnableOrderLogger || origTicket <= 0)
      return;

   string effCaller = (callerName != "") ? callerName : "PartialClose";
   string effReason = (closeReason != "") ? closeReason : effCaller;

   int childTicket = 0;
   double childLots = 0.0;
   int ordType = -1;
   string cmt = "";

   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int t = OrderTicket();
      string oc = OrderComment();
      if(t != origTicket && StringFind(oc, "from #" + IntegerToString(origTicket)) >= 0)
        {
         childTicket = t;
         childLots = OrderLots();
         ordType = OrderType();
         cmt = oc;
         break;
        }
     }

   if(childTicket > 0)
     {
      RegisterCreatedOrderLifecycle(childTicket, effCaller,
                                    "Partial-close child remainder from #" + IntegerToString(origTicket) + " (" + effReason + ")");
     }
   else if(OrderSelect(origTicket, SELECT_BY_TICKET, MODE_HISTORY))
     {
      ordType = OrderType();
      cmt = OrderComment();
     }

   double ema = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   double emaDist = (ema > 0.0 && closePrice > 0.0) ? MathAbs(closePrice - ema) : 0.0;
   double angle30 = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   string sideStr = (ordType == OP_BUY) ? "BUY" : ((ordType == OP_SELL) ? "SELL" : "ORDER");

   LogEAEvent("INFO", "ORDER_PARTIAL_CLOSE",
              StringFormat("PARTIAL CLOSE #%d %s Closed=%.2fL Orig=%.2fL Child=%s RemLots=%.2fL @ %s | EstPL=%s$%.2f | Caller=%s | Why=%s | EMADir=%+d | EMADist=$%.1f | Angle30=%.1f | Cmt=%s",
                           origTicket, sideStr, closedLots, remLotsBeforeSplit,
                           (childTicket > 0 ? ("#" + IntegerToString(childTicket)) : "NONE"),
                           childLots, DoubleToString(closePrice, Digits),
                           (estRealizedPL >= 0.0 ? "+" : "-"), MathAbs(estRealizedPL),
                           NormalizeLogField(effCaller), NormalizeLogField(effReason),
                           EMADirection, emaDist, angle30, NormalizeLogField(cmt)));
  }

void LogOrderPendingDeletedEvent(int ticket, string deleteCaller, string deleteReason,
                                 int snapType = -1, double snapLots = 0.0, double snapPrice = 0.0,
                                 double snapSL = 0.0, double snapTP = 0.0, string snapComment = "")
  {
   if(!InpEnableOrderLogger || ticket <= 0)
      return;
   if(IsOrderAlreadyLogged(ticket))
      return;

   int oType = snapType;
   double lots = snapLots;
   double openPx = snapPrice;
   double sl = snapSL;
   double tp = snapTP;
   string cmt = snapComment;

   if(oType < 0)
     {
      if(OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES) || OrderSelect(ticket, SELECT_BY_TICKET, MODE_HISTORY))
        {
         oType = OrderType();
         lots = OrderLots();
         openPx = OrderOpenPrice();
         sl = OrderStopLoss();
         tp = OrderTakeProfit();
         cmt = OrderComment();
        }
     }

   if(!IsLoggerPendingOrderType(oType))
      return;

   MarkOrderAsLogged(ticket);
   int idx = FindActiveOrderLogIndex(ticket);
   string createCaller = (idx >= 0 && g_activeOrderLogInfo[idx].createCaller != "") ? g_activeOrderLogInfo[idx].createCaller : "";
   string createReason = (idx >= 0 && g_activeOrderLogInfo[idx].createReason != "") ? g_activeOrderLogInfo[idx].createReason : "";
   if(createCaller == "" || createReason == "")
      DeriveOrderCreateContextFromComment(cmt, oType, createCaller, createReason);

   string effCaller = (deleteCaller != "") ? deleteCaller : "SafeOrderDelete";
   string effReason = (deleteReason != "") ? deleteReason : effCaller;
   double ema = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   double emaDist = (ema > 0.0) ? MathAbs(Close[0] - ema) : 0.0;
   string sideStr = (oType == OP_BUYSTOP || oType == OP_BUYLIMIT) ? "BUY" : "SELL";

   LogEAEvent("INFO", "ORDER_DELETED",
              StringFormat("PENDING DELETED #%d %s %.2fL | Type=%s | Price=%s | SL=%s | TP=%s | CreateCaller=%s | CreateWhy=%s | Caller=%s | Why=%s | EMADir=%+d | EMADist=$%.1f | Bal=$%.2f | Eq=$%.2f | Cmt=%s",
                           ticket, sideStr, lots, GetLoggerOrderTypeName(oType),
                           DoubleToString(openPx, Digits), DoubleToString(sl, Digits), DoubleToString(tp, Digits),
                           NormalizeLogField(createCaller), NormalizeLogField(createReason),
                           NormalizeLogField(effCaller), NormalizeLogField(effReason),
                           EMADirection, emaDist, AccountBalance(), AccountEquity(), NormalizeLogField(cmt)));
  }

//+------------------------------------------------------------------+
//| RegisterActiveOrderForLog: Captures indicator state at open time |
//+------------------------------------------------------------------+
void RegisterActiveOrderForLog(int ticket, bool logOpenEvent = true)
  {
   if(ticket <= 0 || !OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES) || OrderCloseTime() > 0)
      return;

   int currentType = OrderType();
   int existingIdx = FindActiveOrderLogIndex(ticket);
   if(existingIdx >= 0)
     {
      if(logOpenEvent && !g_activeOrderLogInfo[existingIdx].openEventLogged)
        {
         LogOrderOpenedDiagnostic(ticket, currentType, false);
         g_activeOrderLogInfo[existingIdx].openEventLogged = true;
        }
      return;
     }

   int idx = AllocateActiveOrderLogIndex(ticket);
   double ema = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   g_activeOrderLogInfo[idx].openEmaDist    = (ema > 0.0) ? MathAbs(Close[0] - ema) : 0.0;
   g_activeOrderLogInfo[idx].openEmaDir     = EMADirection;
   g_activeOrderLogInfo[idx].openEmaAngle30 = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   g_activeOrderLogInfo[idx].openSslDir     = GetCurrentSSLDirection();
   g_activeOrderLogInfo[idx].initialSL      = OrderStopLoss();
   g_activeOrderLogInfo[idx].initialTP      = OrderTakeProfit();

   string cmt = OrderComment();
   string caller = "";
   string reason = "";
   DeriveOrderCreateContextFromComment(cmt, currentType, caller, reason);

   int parentTkt = ExtractParentTicketFromComment(cmt);
   if(parentTkt > 0)
     {
      g_activeOrderLogInfo[idx].parentTicket = parentTkt;
      int pIdx = FindActiveOrderLogIndex(parentTkt);
      if(pIdx >= 0)
        {
         if(g_activeOrderLogInfo[pIdx].createCaller != "")
            caller = g_activeOrderLogInfo[pIdx].createCaller;
         if(g_activeOrderLogInfo[pIdx].createReason != "")
            reason = "Partial split from #" + IntegerToString(parentTkt) + " (" + g_activeOrderLogInfo[pIdx].createReason + ")";
         g_activeOrderLogInfo[idx].lastModCaller = g_activeOrderLogInfo[pIdx].lastModCaller;
         g_activeOrderLogInfo[idx].lastModReason = g_activeOrderLogInfo[pIdx].lastModReason;
         g_activeOrderLogInfo[idx].modCount      = g_activeOrderLogInfo[pIdx].modCount;
         g_activeOrderLogInfo[idx].modTrail      = AppendTrailStep(g_activeOrderLogInfo[pIdx].modTrail, "SplitChild#" + IntegerToString(ticket));
        }
     }
   g_activeOrderLogInfo[idx].createCaller = caller;
   g_activeOrderLogInfo[idx].createReason = reason;
   if(g_activeOrderLogInfo[idx].modTrail == "")
      g_activeOrderLogInfo[idx].modTrail = "Created:" + caller;

   if(IsLoggerPendingOrderType(currentType))
      TrackPendingTicketForActivation(ticket);
   if(logOpenEvent)
     {
      LogOrderOpenedDiagnostic(ticket, currentType, false);
      g_activeOrderLogInfo[idx].openEventLogged = true;
     }
  }

void RemoveTrackedPendingOrderLogTicket(int index)
  {
   if(index < 0 || index >= g_trackedPendingOrderLogCount)
      return;
   for(int i = index; i < g_trackedPendingOrderLogCount - 1; i++)
      g_trackedPendingOrderLogTickets[i] = g_trackedPendingOrderLogTickets[i + 1];
   g_trackedPendingOrderLogCount--;
  }

bool LogPendingOrderActivations()
  {
   bool activationLogged = false;
   int index = 0;
   while(index < g_trackedPendingOrderLogCount)
     {
      int ticket = g_trackedPendingOrderLogTickets[index];
      if(!OrderSelect(ticket, SELECT_BY_TICKET, MODE_TRADES) || OrderCloseTime() > 0)
        {
         if(!IsOrderAlreadyLogged(ticket) && OrderSelect(ticket, SELECT_BY_TICKET, MODE_HISTORY))
           {
            int histType = OrderType();
            if(IsLoggerPendingOrderType(histType))
               LogOrderPendingDeletedEvent(ticket, "PendingRemovedOrExpired", "Pending order cancelled/expired before fill",
                                           histType, OrderLots(), OrderOpenPrice(), OrderStopLoss(), OrderTakeProfit(), OrderComment());
           }
         RemoveTrackedPendingOrderLogTicket(index);
         continue;
        }

      int currentType = OrderType();
      if(IsLoggerPendingOrderType(currentType))
        {
         index++;
         continue;
        }

      if(currentType == OP_BUY || currentType == OP_SELL)
        {
         LogOrderOpenedDiagnostic(ticket, currentType, true);
         int idx = FindActiveOrderLogIndex(ticket);
         if(idx >= 0)
            g_activeOrderLogInfo[idx].openEventLogged = true;
         activationLogged = true;
        }
      RemoveTrackedPendingOrderLogTicket(index);
     }
   return activationLogged;
  }

//+------------------------------------------------------------------+
//| IsOrderAlreadyLogged: Prevents duplicate logging of same ticket  |
//+------------------------------------------------------------------+
bool IsOrderAlreadyLogged(int ticket)
  {
   for(int i = 0; i < g_loggedHistoryTicketsCount; i++)
     {
      if(g_loggedHistoryTickets[i] == ticket)
         return true;
     }
   return false;
  }

void MarkOrderAsLogged(int ticket)
  {
   if(IsOrderAlreadyLogged(ticket))
      return;
   if(g_loggedHistoryTicketsCount < 6000)
     {
      g_loggedHistoryTickets[g_loggedHistoryTicketsCount] = ticket;
      g_loggedHistoryTicketsCount++;
     }
   else
     {
      int slot = g_loggedHistoryTicketsCursor % 6000;
      g_loggedHistoryTickets[slot] = ticket;
      g_loggedHistoryTicketsCursor = (slot + 1) % 6000;
     }
  }

//+------------------------------------------------------------------+
//| CategorizeOrderStrategy: Identifies strategy from comment/ticket |
//+------------------------------------------------------------------+
string CategorizeOrderStrategy(int ticket, string comment)
  {
   string effComment = GetRootOrderComment(ticket, comment);
   if(StringFind(effComment, "_REV") >= 0)
      return "RECOVERY_REVERSE100";
   if(StringFind(effComment, "_HEDGE") >= 0)
      return "RECOVERY_HEDGE";
   if(StringFind(effComment, "_TYPE3") >= 0)
      return "RECOVERY_TYPE3";
   if(StringFind(effComment, "_LSD") >= 0)
      return "RECOVERY_TYPE2_LSD";
   if(StringFind(effComment, "RECOVERY_") == 0)
      return "RECOVERY_TYPE1";
   if(StringFind(effComment, "V_BUY_") == 0 || StringFind(effComment, "V_SELL_") == 0)
      return "V_REVERSE";
   if(StringFind(effComment, "RSB_BUY_") == 0 || StringFind(effComment, "RSB_SELL_") == 0)
      return "RECOVERING_STRENGTH";
   if(StringFind(effComment, "PAT_") == 0)
      return "CHART_PATTERN";
   if(StringFind(effComment, "SFP_BUY_") == 0 || StringFind(effComment, "SFP_SELL_") == 0)
      return "SFP_SWEEP";
   if(StringFind(effComment, "TRAP_BUY_") == 0 || StringFind(effComment, "TRAP_SELL_") == 0)
      return "TRAP_FAKEOUT";
   if(StringFind(effComment, "SPK_REV_BUY_") == 0 || StringFind(effComment, "SPK_REV_SELL_") == 0)
      return "SPIKE_REVERSE";
   if(StringFind(effComment, "SPIKE") >= 0)
      return "SSL_SPIKE";
   if(StringFind(effComment, "T3_TREND_EXHAUSTION_") == 0)
      return "T3_EXHAUSTION";
   if(StringFind(effComment, "T3_REVERSAL_") == 0)
      return "T3_REVERSAL";
   if(StringFind(effComment, "M7_") == 0)
      return "M7_TWO_WAY";
   if(StringFind(effComment, "EQH-") >= 0 || StringFind(effComment, "EQL-") >= 0 ||
      StringFind(effComment, "1h Pending") >= 0 || StringFind(effComment, "HLINE_") >= 0)
      return "HLINE_SWEEP";
   if(StringFind(effComment, "T1_STALL") == 0)
      return "T1_STALL";
   if(IsFLIPBasketSupportOrder(ticket, effComment))
      return "FLIP_SUPPORT";
   if(StringFind(effComment, "ReEntry") >= 0)
      return "REENTRY";
   if(StringFind(effComment, "MOM_BUY") >= 0 || StringFind(effComment, "MOM_SELL") >= 0)
      return "MOM_BREAKOUT";
   if(StringFind(effComment, "SSL Long") >= 0)
      return "SSL_LONG";
   if(StringFind(effComment, "SSL Short") >= 0)
      return "SSL_SHORT";
   if(StringFind(comment, "from #") >= 0 || StringFind(comment, "to #") >= 0)
      return "PARTIAL_CLOSE_RUNNER";
   return "OTHER";
  }

//+------------------------------------------------------------------+
//| GetClosingFunctionName: Identifies primary closing function      |
//+------------------------------------------------------------------+
string GetClosingFunctionName(string reason, string strategy)
  {
   if(StringFind(reason, "VShapeSameOrderVisitCloseAllOrders") >= 0 ||
      StringFind(reason, "returned to entry after $1000 adverse move") >= 0)
      return "VShapeSameOrderVisitCloseAllOrders";
   if(StringFind(reason, "DailyEquityMaxLossStop") >= 0 || StringFind(reason, "Daily Equity MaxLoss") >= 0)
      return "DailyEquityMaxLossStop";
   if(StringFind(reason, "DailyEquityTargetHit") >= 0 || StringFind(reason, "Daily Equity Target Hit") >= 0)
      return "DailyEquityTargetHit";
   if(StringFind(reason, "DailyEquityStepHit") >= 0 || StringFind(reason, "Daily Equity +") >= 0)
      return "DailyEquityStepHit";
   if(StringFind(reason, "ManageProfitLadderWithRawPriceGap") >= 0)
      return "ManageProfitLadderWithRawPriceGap";
   if(StringFind(reason, "ManageSpikeLadderPartial") >= 0 || (StringFind(reason, "Spike") >= 0 && StringFind(reason, "Retrace") >= 0))
      return "ManageSpikeLadderPartial";
   if(StringFind(reason, "MANUAL_PAUSE_CLOSE") >= 0)
      return "MANUAL_PAUSE";
   if(StringFind(reason, "STEP_TRAILING_SL_PROFIT") >= 0)
      return "STEP_TRAILING_PROFIT";
   if(StringFind(reason, "STEP_TRAILING_SL_BE") >= 0)
      return "BREAKEVEN_TRAILING_STOP";
   if(StringFind(reason, "SELL Basket Profit Hit") >= 0 || StringFind(reason, "SELL Basket Micro-Trail Hit") >= 0)
      return "SELL_BASKET_CLOSE";
   if(StringFind(reason, "BUY Basket Profit Hit") >= 0 || StringFind(reason, "BUY Basket Micro-Trail Hit") >= 0)
      return "BUY_BASKET_CLOSE";
   if(StringFind(reason, "Total Net Profit Hit") >= 0)
      return "COMBINATION_PROFIT_CLOSE";
   if(StringFind(reason, "RECOVERY_BASKET") >= 0)
      return "RECOVERY_BASKET_CLOSE";
   if(StringFind(reason, "STOP_LOSS_HIT") >= 0 || StringFind(reason, "[sl]") >= 0)
      return "STOP_LOSS_HIT";
   if(StringFind(reason, "TAKE_PROFIT_HIT") >= 0 || StringFind(reason, "[tp]") >= 0)
      return "TAKE_PROFIT_HIT";
   if(StringFind(reason, "LOSS_CLOSE_LOGIC") >= 0)
      return "LOSS_CLOSE_LOGIC";
   if(StringFind(reason, "PROFIT_CLOSE_LOGIC") >= 0)
      return "PROFIT_CLOSE_LOGIC";
   if(StringFind(reason, "[By:") >= 0)
     {
      int byPos = StringFind(reason, "[By:");
      int endPos = StringFind(reason, "]", byPos);
      if(endPos > byPos + 4)
         return StringSubstr(reason, byPos + 4, endPos - (byPos + 4));
     }
   if(strategy == "PARTIAL_CLOSE_RUNNER")
      return "PARTIAL_CLOSE_RUNNER";
   return "OTHER_LOGIC_CLOSE";
  }

//+------------------------------------------------------------------+
//| DetermineOrderCloseReason: Classifies exact exit trigger         |
//+------------------------------------------------------------------+
string DetermineOrderCloseReason(int ticket, string comment, double openPrice, double closePrice, double sl, double tp, double netProfit, string strategy)
  {
   int idx = FindActiveOrderLogIndex(ticket);
   string modAttr = "";
   if(idx >= 0 && g_activeOrderLogInfo[idx].lastModCaller != "")
      modAttr = " [SetBy:" + g_activeOrderLogInfo[idx].lastModCaller + " - " + g_activeOrderLogInfo[idx].lastModReason + "]";
   else if(idx >= 0 && g_activeOrderLogInfo[idx].createCaller != "")
      modAttr = " [InitialBy:" + g_activeOrderLogInfo[idx].createCaller + "]";

   // 1. Explicit registered reason
   string explicitReason = GetOrderCloseReason(ticket);
   if(explicitReason != "")
      return explicitReason;

   // 2. MT4 broker comments [sl] / [tp]
   bool hasSlComment = (StringFind(comment, "[sl]") >= 0 || StringFind(comment, "[sl ") >= 0);
   bool hasTpComment = (StringFind(comment, "[tp]") >= 0 || StringFind(comment, "[tp ") >= 0);

   if(hasTpComment || (tp > 0.0 && MathAbs(closePrice - tp) <= Point * 10))
      return "TAKE_PROFIT_HIT" + modAttr;

   if(hasSlComment || (sl > 0.0 && MathAbs(closePrice - sl) <= Point * 10))
     {
      if(netProfit > 0.05)
         return "STEP_TRAILING_SL_PROFIT" + modAttr;
      if(MathAbs(netProfit) <= 0.05)
         return "STEP_TRAILING_SL_BE" + modAttr;
      return "STOP_LOSS_HIT" + modAttr;
     }

   // 3. Fallback based on outcome
   if(netProfit > 0.05)
      return "PROFIT_CLOSE_LOGIC" + modAttr;
   if(netProfit < -0.05)
      return "LOSS_CLOSE_LOGIC" + modAttr;
   return "BREAKEVEN_CLOSE" + modAttr;
  }

//+------------------------------------------------------------------+
//| ExplainLossReasonWithinTick: Clear human explanation of loss     |
//+------------------------------------------------------------------+
string ExplainLossReasonWithinTick(int ticket, double netProfit, string exitReason, double openPrice, double closePrice, double sl, double tp, string strategy, string comment)
  {
   if(netProfit >= -0.05)
      return "None - Trade was profitable (+$" + DoubleToString(netProfit, 2) + ")";

   // 1. Check if this losing trade was rescued by a profitable recovery basket
   double basketNet = 0.0;
   int recTicket = 0;
   if(IsTicketRescuedInProfitableBasket(ticket, basketNet, recTicket))
     {
      return "Rescued in Recovery Basket with #" + IntegerToString(recTicket) + " (Basket Net Profit: +$" + DoubleToString(basketNet, 2) + " WIN)";
     }

   // 2. Initial StopLoss hit
   if(StringFind(exitReason, "STOP_LOSS_HIT") == 0 || (sl > 0.0 && MathAbs(closePrice - sl) <= Point * 10))
     {
      double rawLossGap = MathAbs(closePrice - openPrice);
      return "SL ($" + DoubleToString(rawLossGap, 1) + " raw gap) hit: " + exitReason;
     }

   // 3. Trailing StopLoss Breakeven / Pullback
   if(StringFind(exitReason, "STEP_TRAILING_SL_BE") == 0)
     {
      return "Price reversed and hit breakeven trailing stop: " + exitReason;
     }

   // 4. Trend Flip / Signal change
   if(exitReason == "OPPOSITE_FLIP_CLOSE" || StringFind(exitReason, "FLIP") >= 0)
     {
      return "Closed on EMA/SSL trend flip to prevent deeper drawdown";
     }

   // 5. Daily profit ladder reset
   if(StringFind(exitReason, "LADDER") >= 0)
     {
      return "Closed during Daily Profit Ladder target cleanup";
     }

   return "Adverse market move closed by logic (-$" + DoubleToString(MathAbs(netProfit), 2) + ")";
  }

//+------------------------------------------------------------------+
//| InitTesterOrderLogger: Initializes report files and registry     |
//+------------------------------------------------------------------+
void InitTesterOrderLogger()
  {
   if(!InpEnableOrderLogger)
      return;

   g_orderCloseReasonCount       = 0;
   g_orderCloseReasonCursor      = 0;
   g_basketOutcomeCount          = 0;
   g_activeOrderLogCount         = 0;
   g_activeOrderLogCursor        = 0;
   g_trackedPendingOrderLogCount = 0;
   g_loggedHistoryTicketsCount   = 0;
   g_loggedHistoryTicketsCursor  = 0;

   g_cumAccountNetUSD           = 0.0;
   g_cumFuncNet_StepTrailProfit = 0.0;
   g_cumFuncNet_SellBasket      = 0.0;
   g_cumFuncNet_BuyBasket       = 0.0;
   g_cumFuncNet_Combination    = 0.0;
   g_cumFuncNet_RecoveryBasket  = 0.0;
   g_cumFuncNet_BreakevenSL     = 0.0;
   g_cumFuncNet_StopLossHit     = 0.0;
   g_cumFuncNet_LossCloseLogic  = 0.0;
   g_cumFuncNet_RunnerProtect   = 0.0;
   g_cumFuncNet_Other           = 0.0;

   g_loggerActiveDateStamp    = "";
   g_loggerActiveEnvMode      = "";
   g_loggerTesterRunSuffix    = "";
   g_loggerLastCheckedDay     = -1;
   g_loggerLastKnownHistTotal = -1;
   g_loggerLastKnownOpenTotal = OrdersTotal();
   g_dailyErrorCount          = 0;
   g_sessionErrorCount        = 0;
   g_lastLoggedErrorCode      = 0;
   g_lastLoggedErrorOp        = "";
   g_lastLoggedErrorTime      = 0;
   g_lastDedupErrorKey        = "";
   g_lastDedupErrorTime       = 0;
   g_suppressedErrorRepeats   = 0;
   g_loggerLastConnState      = IsConnected() ? 1 : 0;
   g_loggerLastTradeAllowed   = IsTradeAllowed() ? 1 : 0;

   for(int openIndex = OrdersTotal() - 1; openIndex >= 0; openIndex--)
     {
      if(!OrderSelect(openIndex, SELECT_BY_POS, MODE_TRADES))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      RegisterActiveOrderForLog(OrderTicket(), false);
     }

   EnsureDailyLogFilesReady(true);

   string mode            = GetLoggerEnvMode();
   string csvFileName     = GetActiveLogFileName();
   string summaryFileName = GetActiveSummaryFileName();
   string errorFileName   = GetActiveErrorLogFileName();

   if(IsTesting() || IsOptimization())
     {
      string initialSummary = "=== MetaTrader 4 Strategy Tester Log Started: " + TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS) + " ===";
      WriteReportLineToFile(summaryFileName, initialSummary, false);
      Print(">>> [ORDER LOGGER] [", mode, "] Initialized: ErrorLog=", errorFileName, " | OrdersCSV=", csvFileName, " | Summary=", summaryFileName);
     }
   else
     {
      // Mark existing history orders so only trades from THIS session are appended to today's CSV
      int totalHist = OrdersHistoryTotal();
      for(int i = 0; i < totalHist; i++)
        {
         if(OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
            MarkOrderAsLogged(OrderTicket());
        }
      g_loggerLastKnownHistTotal = totalHist;
      LogEAEvent("INFO", "INIT_COMPLETE",
                 StringFormat("Logger ready (%s) | Existing history skipped=%d | OpenOrders=%d", mode, totalHist, OrdersTotal()));
      if(!IsTradeAllowed())
         LogEAError(4109, "InitCheck", -1, "AutoTrading / TradeAllowed is DISABLED at EA startup!");
      Print(">>> [ORDER LOGGER] [", mode, "] Initialized: ErrorLog=", errorFileName, " | OrdersCSV=", csvFileName, " | Existing history marked: ", totalHist);
     }
  }

//+------------------------------------------------------------------+
//| ProcessOrderLoggerTick: Decoupled Zero-Lag tick processor        |
//+------------------------------------------------------------------+
void ProcessOrderLoggerTick()
  {
   if(!InpEnableOrderLogger)
      return;

   // 0. Ultra-fast daily date rollover check (rotates date-wise files automatically at midnight)
   int curDay = TimeDay(GetLoggerNowDateTime());
   if(curDay != g_loggerLastCheckedDay || g_loggerActiveDateStamp == "")
      EnsureDailyLogFilesReady(false);

   // 0b. LIVE/DEMO runtime health transitions (Connection & AutoTrading)
   if(!IsTesting() && !IsOptimization())
     {
      int connNow = IsConnected() ? 1 : 0;
      if(g_loggerLastConnState != -1 && connNow != g_loggerLastConnState)
        {
         if(connNow == 0)
            LogEAError(6, "ConnectionMonitor", -1, "Lost connection to broker trade server (" + AccountServer() + ")");
         else
            LogEAEvent("INFO", "CONNECTION", "Connection RESTORED to broker server (" + AccountServer() + ")");
        }
      g_loggerLastConnState = connNow;

      int tradeNow = IsTradeAllowed() ? 1 : 0;
      if(g_loggerLastTradeAllowed != -1 && tradeNow != g_loggerLastTradeAllowed)
        {
         if(tradeNow == 0)
            LogEAError(4109, "AutoTradingMonitor", -1, "AutoTrading / IsTradeAllowed turned OFF while EA is running!");
         else
            LogEAEvent("INFO", "AUTOTRADING", "AutoTrading / IsTradeAllowed turned ON");
        }
      g_loggerLastTradeAllowed = tradeNow;
     }

   // ULTRA-FAST GUARD: If order counts have not changed, return in 0.00 ms
   int curHistTotal = OrdersHistoryTotal();
   int curOpenTotal = OrdersTotal();

   bool pendingActivationLogged = LogPendingOrderActivations();
   if(curHistTotal == g_loggerLastKnownHistTotal &&
      curOpenTotal == g_loggerLastKnownOpenTotal &&
      !pendingActivationLogged)
      return;

   // 1. If open orders changed, register any newly opened active orders
   if(curOpenTotal != g_loggerLastKnownOpenTotal)
     {
      for(int i = curOpenTotal - 1; i >= 0; i--)
        {
         if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
            continue;
         RegisterActiveOrderForLog(OrderTicket());
        }
      g_loggerLastKnownOpenTotal = curOpenTotal;
     }

   // 2. If history orders changed, log newly closed orders
   if(curHistTotal != g_loggerLastKnownHistTotal)
     {
      int startIdx = (g_loggerLastKnownHistTotal > 0) ? g_loggerLastKnownHistTotal : 0;
      for(int h = startIdx; h < curHistTotal; h++)
        {
         if(!OrderSelect(h, SELECT_BY_POS, MODE_HISTORY))
            continue;
         if(OrderSymbol() != Symbol())
            continue;
         int hMagic = OrderMagicNumber();
         if(hMagic != MagicNumber && (IsTesting() || IsOptimization() || hMagic != 0))
            continue;
         int oType = OrderType();
         if(oType != OP_BUY && oType != OP_SELL)
            continue;

         int ticket = OrderTicket();
         if(IsOrderAlreadyLogged(ticket))
            continue;

         LogClosedOrderRecord(ticket);
         MarkOrderAsLogged(ticket);
        }
      g_loggerLastKnownHistTotal = curHistTotal;
     }
  }

//+------------------------------------------------------------------+
//| LogClosedOrderRecord: Formats and writes closed order to CSV     |
//+------------------------------------------------------------------+
void LogClosedOrderRecord(int ticket)
  {
   if(!OrderSelect(ticket, SELECT_BY_TICKET, MODE_HISTORY))
      return;

   string symbol     = OrderSymbol();
   int    oType      = OrderType();
   string typeStr    = (oType == OP_BUY ? "BUY" : "SELL");
   double lots       = OrderLots();
   datetime openTime = OrderOpenTime();
   double openPrice  = OrderOpenPrice();
   datetime closeTime= OrderCloseTime();
   double closePrice = OrderClosePrice();
   double sl         = OrderStopLoss();
   double tp         = OrderTakeProfit();
   double grossProfit= OrderProfit();
   double swap       = OrderSwap();
   double comm       = OrderCommission();
   double netProfit  = grossProfit + swap + comm;
   double durMin     = (closeTime > openTime) ? ((closeTime - openTime) / 60.0) : 0.0;
   string rawComment = OrderComment();
   bool   isManualTrade = (OrderMagicNumber() == 0);

   string strategy = isManualTrade ? "MANUAL" : CategorizeOrderStrategy(ticket, rawComment);
   string reason   = isManualTrade
                     ? (((StringFind(rawComment, "[sl]") >= 0) ? "MANUAL_SL" : ((StringFind(rawComment, "[tp]") >= 0) ? "MANUAL_TP" : "MANUAL_CLOSE")) + " [Manual Magic=0]")
                     : DetermineOrderCloseReason(ticket, rawComment, openPrice, closePrice, sl, tp, netProfit, strategy);

   int parentTicket = 0;
   if(!isManualTrade && StringFind(strategy, "RECOVERY") >= 0)
      parentTicket = GetRecoveryOrderParentTicket(ticket, rawComment);

   double basketNet = 0.0;
   int recTicket = 0;
   bool wasRescuedInBasket = isManualTrade ? false : IsTicketRescuedInProfitableBasket(ticket, basketNet, recTicket);

   string outcome = "BREAKEVEN";
   if(wasRescuedInBasket)
      outcome = "BASKET_NET_WIN";
   else if(netProfit > 0.05)
      outcome = "PROFIT_WIN";
   else if(netProfit < -0.05)
      outcome = "LOSS";

   string lossExplanation = isManualTrade
                            ? StringFormat("Manual trade (Magic=0, %s)", (netProfit >= 0 ? "Profit/BE" : "Loss"))
                            : ExplainLossReasonWithinTick(ticket, netProfit, reason, openPrice, closePrice, sl, tp, strategy, rawComment);

   double openEmaDist = 0.0;
   int    openEmaDir  = 0;
   string createCaller = "";
   string createReason = "";
   double initialSL    = 0.0;
   double initialTP    = 0.0;
   int    modCount     = 0;
   string lastModCaller = "";
   string lastModReason = "";
   string modTrail      = "";

   int aIdx = isManualTrade ? -1 : FindActiveOrderLogIndex(ticket);
   if(aIdx >= 0)
     {
      openEmaDist   = g_activeOrderLogInfo[aIdx].openEmaDist;
      openEmaDir    = g_activeOrderLogInfo[aIdx].openEmaDir;
      createCaller  = g_activeOrderLogInfo[aIdx].createCaller;
      createReason  = g_activeOrderLogInfo[aIdx].createReason;
      initialSL     = g_activeOrderLogInfo[aIdx].initialSL;
      initialTP     = g_activeOrderLogInfo[aIdx].initialTP;
      modCount      = g_activeOrderLogInfo[aIdx].modCount;
      lastModCaller = g_activeOrderLogInfo[aIdx].lastModCaller;
      lastModReason = g_activeOrderLogInfo[aIdx].lastModReason;
      modTrail      = g_activeOrderLogInfo[aIdx].modTrail;
     }
   if(isManualTrade)
     {
      createCaller = "MANUAL";
      createReason = (rawComment != "" ? rawComment : "Manual trade (Magic=0)");
     }
   else
     {
      if(createCaller == "" || createReason == "")
         DeriveOrderCreateContextFromComment(rawComment, oType, createCaller, createReason);
      if(parentTicket <= 0)
         parentTicket = ExtractParentTicketFromComment(rawComment);
     }

   double closeEma = iMA(Symbol(), Period(), InpEMA200Period, InpEMAPriceShift, MODE_EMA, PRICE_CLOSE, 0);
   double closeEmaDist = (closeEma > 0.0) ? MathAbs(closePrice - closeEma) : 0.0;
   int closeEmaDir = EMADirection;

   datetime flipTime = EmaFlipTime;
   if(flipTime == 0) flipTime = GetActualEmaFlipTime(EMADirection);
   int flipElapsedMin = (flipTime > 0 && closeTime >= flipTime) ? (int)((closeTime - flipTime) / 60) : 0;

   string closingFunction = isManualTrade
                            ? ((StringFind(rawComment, "[sl]") >= 0) ? "MANUAL_SL" : ((StringFind(rawComment, "[tp]") >= 0) ? "MANUAL_TP" : "MANUAL_CLOSE"))
                            : GetClosingFunctionName(reason, strategy);
   string closeCaller = isManualTrade ? "MANUAL" : GetOrderCloseCaller(ticket);
   if(!isManualTrade && closeCaller == "" && lastModCaller != "" &&
      (StringFind(reason, "STEP_TRAILING_SL") == 0 || StringFind(reason, "STOP_LOSS_HIT") == 0 || StringFind(reason, "TAKE_PROFIT_HIT") == 0))
      closeCaller = lastModCaller;
   if(closeCaller == "" && StringFind(reason, "[By:") < 0)
      closeCaller = closingFunction;

   string lifecycleNote = AppendTrailStep(modTrail, "Closed:" + closeCaller + "(" + closingFunction + ")");
   string loggedComment = isManualTrade ? (rawComment == "" ? "MANUAL" : ("MANUAL " + rawComment)) : rawComment;

   double funcCumNet = 0.0;
   if(!isManualTrade)
     {
      g_cumAccountNetUSD += netProfit;
      if(closingFunction == "STEP_TRAILING_PROFIT")
        {
         g_cumFuncNet_StepTrailProfit += netProfit;
         funcCumNet = g_cumFuncNet_StepTrailProfit;
        }
      else if(closingFunction == "SELL_BASKET_CLOSE")
        {
         g_cumFuncNet_SellBasket += netProfit;
         funcCumNet = g_cumFuncNet_SellBasket;
        }
      else if(closingFunction == "BUY_BASKET_CLOSE")
        {
         g_cumFuncNet_BuyBasket += netProfit;
         funcCumNet = g_cumFuncNet_BuyBasket;
        }
      else if(closingFunction == "COMBINATION_PROFIT_CLOSE")
        {
         g_cumFuncNet_Combination += netProfit;
         funcCumNet = g_cumFuncNet_Combination;
        }
      else if(closingFunction == "RECOVERY_BASKET_CLOSE")
        {
         g_cumFuncNet_RecoveryBasket += netProfit;
         funcCumNet = g_cumFuncNet_RecoveryBasket;
        }
      else if(closingFunction == "BREAKEVEN_TRAILING_STOP")
        {
         g_cumFuncNet_BreakevenSL += netProfit;
         funcCumNet = g_cumFuncNet_BreakevenSL;
        }
      else if(closingFunction == "STOP_LOSS_HIT")
        {
         g_cumFuncNet_StopLossHit += netProfit;
         funcCumNet = g_cumFuncNet_StopLossHit;
        }
      else if(closingFunction == "LOSS_CLOSE_LOGIC")
        {
         g_cumFuncNet_LossCloseLogic += netProfit;
         funcCumNet = g_cumFuncNet_LossCloseLogic;
        }
      else if(closingFunction == "PARTIAL_CLOSE_RUNNER")
        {
         g_cumFuncNet_RunnerProtect += netProfit;
         funcCumNet = g_cumFuncNet_RunnerProtect;
        }
      else
        {
         g_cumFuncNet_Other += netProfit;
         funcCumNet = g_cumFuncNet_Other;
        }
     }

   // CSV Columns: Ticket..OscillationRegime,CreateCaller,CreateReason,InitialSL,InitialTP,ModCount,LastModifyCaller,LastModifyReason,LifecycleNote
   double rH = 0.0, rL = 0.0, rPos = 50.0;
   double rWidth = GetCurrentOscillationRange(rH, rL, rPos);
   string regimeStr = GetOscillationRegimeName(rWidth);

   string csvLine = StringFormat("%d,%d,%s,%s,%.2f,%s,%.2f,%s,%.2f,%.1f,%.2f,%.2f,%s,%.2f,%s,%s,%s,%s,%s,%.2f,%.2f,%.1f,%.1f,%d,%d,%s,%.2f,%s,%s,%s,%.2f,%.2f,%d,%s,%s,%s",
                                 ticket, parentTicket, symbol, typeStr, lots,
                                 TimeToString(openTime, TIME_DATE|TIME_SECONDS), openPrice,
                                 TimeToString(closeTime, TIME_DATE|TIME_SECONDS), closePrice,
                                 durMin, netProfit, g_cumAccountNetUSD,
                                 closingFunction, funcCumNet,
                                 outcome, strategy,
                                 SanitizeCsvField(reason), SanitizeCsvField(lossExplanation),
                                 (wasRescuedInBasket ? "YES" : "NO"),
                                 sl, tp, openEmaDist, closeEmaDist, closeEmaDir, flipElapsedMin,
                                 SanitizeCsvField(loggedComment), rWidth, regimeStr,
                                 SanitizeCsvField(createCaller), SanitizeCsvField(createReason),
                                 initialSL, initialTP, modCount,
                                 SanitizeCsvField(lastModCaller), SanitizeCsvField(lastModReason),
                                 SanitizeCsvField(lifecycleNote));

   EnsureDailyLogFilesReady(false);
   WriteReportLineToFile(GetActiveLogFileName(), csvLine, true);

   // LIVE 1035: Record broker [sl] / [tp] server execution slippage
   if(StringFind(rawComment, "[sl]") >= 0 && sl > 0.0 && closePrice > 0.0)
      RecordServerSlippage(ticket, oType, lots, "SL", sl, closePrice, rawComment);
   else if(StringFind(rawComment, "[tp]") >= 0 && tp > 0.0 && closePrice > 0.0)
      RecordServerSlippage(ticket, oType, lots, "TP", tp, closePrice, rawComment);

   double openEmaAngle30 = (aIdx >= 0) ? g_activeOrderLogInfo[aIdx].openEmaAngle30 : 0.0;
   double closeAngle30   = (GlobalEmaAngle30 != 0.0) ? GlobalEmaAngle30 : GetEmaAngleDegrees(30);
   LogEAEvent("INFO", "ORDER_CLOSED",
              StringFormat("#%d %s %.2fL | Open=%s Close=%s | Net=%s$%.2f [%s] | Strat=%s | Method=%s | ClosingFunction=%s | Caller=%s | Reason=%s | Mods=%d | LastMod=%s | CreateBy=%s | OpenEMADir=%+d OpenAngle30=%.1f | CloseEMADir=%+d CloseAngle30=%.1f | Bal=$%.2f Eq=$%.2f",
                           ticket, typeStr, lots, DoubleToString(openPrice, Digits), DoubleToString(closePrice, Digits),
                           (netProfit >= 0 ? "+" : "-"), MathAbs(netProfit), outcome, strategy, strategy, closingFunction,
                           NormalizeLogField(closeCaller), NormalizeLogField(reason), modCount,
                           NormalizeLogField(lastModCaller != "" ? lastModCaller : "NONE"),
                           NormalizeLogField(createCaller),
                           openEmaDir, openEmaAngle30, closeEmaDir, closeAngle30,
                           AccountBalance(), AccountEquity()));

   Print(">>> [ORDER LOGGED] #", ticket, " Method=", strategy, " ", typeStr, " Lots=", DoubleToString(lots, 2),
         " Net=$", DoubleToString(netProfit, 2), " [", outcome, "] Reason: ", reason,
         " | Explanation: ", lossExplanation);
  }

//+------------------------------------------------------------------+
//| GenerateTesterSummaryReport: Generates detailed summary table    |
//+------------------------------------------------------------------+
void GenerateTesterSummaryReport()
  {
   if(!InpEnableOrderLogger)
      return;

   // Flush any remaining closed orders
   ProcessOrderLoggerTick();

   int totalOrders = 0;
   int winCount    = 0;
   int lossCount   = 0;
   int beCount     = 0;
   int basketWins  = 0;
   double grossProfit = 0.0;
   double grossLoss   = 0.0;
   double netTotal    = 0.0;

   // Strategy counters
   int stratTotal[18];
   int stratWins[18];
   int stratLosses[18];
   double stratNet[18];
   ArrayInitialize(stratTotal, 0);
   ArrayInitialize(stratWins, 0);
   ArrayInitialize(stratLosses, 0);
   ArrayInitialize(stratNet, 0.0);

   // Exit reason counters: [0]=SL_HIT, [1]=TRAILING_SL, [2]=TP_HIT, [3]=RECOVERY_BASKET, [4]=SCALP_PROFIT, [5]=BASKET_PROFIT, [6]=OTHER
   int reasonCount[7];
   double reasonNet[7];
   ArrayInitialize(reasonCount, 0);
   ArrayInitialize(reasonNet, 0.0);

   int histTotal = OrdersHistoryTotal();
   for(int h = 0; h < histTotal; h++)
     {
      if(!OrderSelect(h, SELECT_BY_POS, MODE_HISTORY))
         continue;
      if(OrderSymbol() != Symbol() || OrderMagicNumber() != MagicNumber)
         continue;
      int oType = OrderType();
      if(oType != OP_BUY && oType != OP_SELL)
         continue;

      int ticket     = OrderTicket();
      double profit  = OrderProfit() + OrderSwap() + OrderCommission();
      string comment = OrderComment();
      string strat   = CategorizeOrderStrategy(ticket, comment);
      string reason  = DetermineOrderCloseReason(ticket, comment, OrderOpenPrice(), OrderClosePrice(), OrderStopLoss(), OrderTakeProfit(), profit, strat);

      double bNet = 0.0;
      int rTkt = 0;
      bool inBasket = IsTicketRescuedInProfitableBasket(ticket, bNet, rTkt);

      totalOrders++;
      netTotal += profit;
      if(inBasket)
         basketWins++;
      else if(profit > 0.05)
        {
         winCount++;
         grossProfit += profit;
        }
      else if(profit < -0.05)
        {
         lossCount++;
         grossLoss += profit;
        }
      else
         beCount++;

      // Strat index
      int sIdx = 17;
      if(strat == "SSL_LONG" || strat == "SSL_SHORT" || strat == "MOM_BREAKOUT") sIdx = 0;
      else if(strat == "REENTRY")                     sIdx = 1;
      else if(strat == "RECOVERY_TYPE1")              sIdx = 2;
      else if(strat == "RECOVERY_TYPE2_LSD")          sIdx = 3;
      else if(strat == "RECOVERY_TYPE3")              sIdx = 4;
      else if(strat == "RECOVERY_HEDGE" || strat == "RECOVERY_REVERSE100") sIdx = 5;
      else if(strat == "FLIP_SUPPORT")                sIdx = 6;
      else if(strat == "V_REVERSE")                   sIdx = 7;
      else if(strat == "CHART_PATTERN")               sIdx = 8;
      else if(strat == "SSL_SPIKE")                   sIdx = 9;
      else if(strat == "T3_EXHAUSTION" || strat == "T3_REVERSAL") sIdx = 10;
      else if(strat == "M7_TWO_WAY")                  sIdx = 11;
      else if(strat == "HLINE_SWEEP" || strat == "T1_STALL") sIdx = 12;
      else if(strat == "RECOVERING_STRENGTH")         sIdx = 13;
      else if(strat == "SFP_SWEEP")                   sIdx = 14;
      else if(strat == "TRAP_FAKEOUT")                sIdx = 15;
      else if(strat == "SPIKE_REVERSE")               sIdx = 16;

      stratTotal[sIdx]++;
      stratNet[sIdx] += profit;
      if(profit > 0.05 || inBasket) stratWins[sIdx]++;
      else if(profit < -0.05) stratLosses[sIdx]++;

      // Reason index
      int rIdx = 6;
      if(StringFind(reason, "STOP_LOSS_HIT") >= 0)           rIdx = 0;
      else if(StringFind(reason, "STEP_TRAILING_SL") >= 0)   rIdx = 1;
      else if(StringFind(reason, "TAKE_PROFIT_HIT") >= 0)    rIdx = 2;
      else if(StringFind(reason, "RECOVERY_BASKET") >= 0)    rIdx = 3;
      else if(StringFind(reason, "SCALP_SECURE_1") >= 0)     rIdx = 4;
      else if(StringFind(reason, "BASKET_PROFIT") >= 0)      rIdx = 5;

      reasonCount[rIdx]++;
      reasonNet[rIdx] += profit;
     }

   int effectiveWins = winCount + basketWins;
   double winRate = (totalOrders > 0) ? ((double)effectiveWins / totalOrders * 100.0) : 0.0;
   double profitFactor = (MathAbs(grossLoss) > 0.0) ? (grossProfit / MathAbs(grossLoss)) : (grossProfit > 0.0 ? 999.0 : 0.0);

   string sep = "========================================================================================";
   string subSep = "----------------------------------------------------------------------------------------";
   EnsureDailyLogFilesReady(false);
   string envMode         = GetLoggerEnvMode();
   string summaryFileName = GetActiveSummaryFileName();
   string reportTitle     = (envMode == "TESTER")
                            ? "                STRATEGY TESTER ORDER & LOSS ANALYSIS REPORT"
                            : ((envMode == "LIVE")
                               ? "                LIVE ACCOUNT ORDER & LOSS ANALYSIS REPORT"
                               : "                DEMO ACCOUNT ORDER & LOSS ANALYSIS REPORT");

   WriteReportLineToFile(summaryFileName, sep, false);
   WriteReportLineToFile(summaryFileName, reportTitle, true);
   WriteReportLineToFile(summaryFileName, sep, true);
   WriteReportLineToFile(summaryFileName, "Mode: " + envMode + " | Date: " + GetLoggerDateStamp() + " | Generated: " + TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS) + " | Symbol: " + Symbol() + " | Period: M" + IntegerToString(Period()) + " | Version: " + glbVersion, true);
   WriteReportLineToFile(summaryFileName, "Account: #" + IntegerToString(AccountNumber()) + " (" + AccountServer() + ") | Magic: " + IntegerToString(MagicNumber) + " | Balance: $" + DoubleToString(AccountBalance(), 2) + " | Equity: $" + DoubleToString(AccountEquity(), 2), true);
   WriteReportLineToFile(summaryFileName, "Daily Errors: " + IntegerToString(g_dailyErrorCount) + " | Session Errors: " + IntegerToString(g_sessionErrorCount) + " | ErrorLog: " + GetActiveErrorLogFileName(), true);
   WriteReportLineToFile(summaryFileName, subSep, true);

   WriteReportLineToFile(summaryFileName, ">>> OVERALL PERFORMANCE METRICS:", true);
   WriteReportLineToFile(summaryFileName, StringFormat("Total Trades Closed : %d", totalOrders), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Effective Winners   : %d (%.2f%%) [Direct Wins=%d, Rescued Basket Wins=%d]", effectiveWins, winRate, winCount, basketWins), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Pure Losing Trades   : %d (%.2f%%)", lossCount, (totalOrders > 0 ? (double)lossCount/totalOrders*100.0 : 0.0)), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Breakeven Trades     : %d", beCount), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Gross Profit         : +$%.2f USD", grossProfit), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Gross Loss           : -$%.2f USD", MathAbs(grossLoss)), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Net Profit           : %s$%.2f USD", (netTotal >= 0 ? "+" : "-"), MathAbs(netTotal)), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Profit Factor        : %.2f", profitFactor), true);
   WriteReportLineToFile(summaryFileName, subSep, true);

   WriteReportLineToFile(summaryFileName, ">>> WHICH METHOD BOOKED PROFITS (METHOD PROFITABILITY ANALYSIS):", true);
   string stratNames[18] = {"1.  SSL / MOM Regular      ",
                            "2.  ReEntry Orders         ",
                            "3.  Recovery Type 1 Classic",
                            "4.  Recovery Type 2 (LSD)  ",
                            "5.  Recovery Type 3 WeakEMA",
                            "6.  Recovery Rev100 / Hedge",
                            "7.  FLIP Basket Support    ",
                            "8.  V-Shape Reversal (V_)  ",
                            "9.  Chart Patterns (PAT_)  ",
                            "10. Type 3 Spike Orders    ",
                            "11. T3 Exhaustion / Rev    ",
                            "12. Two-Way M7 Rise/Fall   ",
                            "13. H-Line / T1 Stall      ",
                            "14. Recovering Str (RSB_)  ",
                            "15. SFP Sweep (SFP_)       ",
                            "16. Failed Breakout (TRAP_)",
                            "17. Spike End Rev (SPK_REV)",
                            "18. Other / Partial Split  "};
   for(int s = 0; s < 18; s++)
     {
      double sWinRate = (stratTotal[s] > 0) ? ((double)stratWins[s] / stratTotal[s] * 100.0) : 0.0;
      WriteReportLineToFile(summaryFileName,
                            StringFormat("%s : Total=%3d | Wins=%3d (%.1f%%) | Losses=%3d | Net=%s$%.2f USD",
                                         stratNames[s], stratTotal[s], stratWins[s], sWinRate, stratLosses[s],
                                         (stratNet[s] >= 0 ? "+" : "-"), MathAbs(stratNet[s])), true);
     }
   WriteReportLineToFile(summaryFileName, subSep, true);

      WriteReportLineToFile(summaryFileName, ">>> OSCILLATION ENGINE & BOUNDARY ASYMMETRY METRICS:", true);
   double rCurH = 0.0, rCurL = 0.0, rCurPos = 50.0;
   double curRange = GetCurrentOscillationRange(rCurH, rCurL, rCurPos);
   string curRegime = GetOscillationRegimeName(curRange);
   WriteReportLineToFile(summaryFileName, StringFormat("Final Oscillation Range : $%.2f USD [%s] (RelPos: %.1f%%)", curRange, curRegime, rCurPos), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Blocked Counter BUYs    : %d (Upper Ceiling / Bearish Breakout Gate)", g_oscillationBlockedBuys), true);
   WriteReportLineToFile(summaryFileName, StringFormat("Blocked Counter SELLs   : %d (Lower Floor / Bullish Breakout Gate)", g_oscillationBlockedSells), true);
   WriteReportLineToFile(summaryFileName, subSep, true);

   WriteReportLineToFile(summaryFileName, ">>> WHY ORDERS LOST / EXITED (LOSS & EXIT TRIGGER ANALYSIS):", true);
   string reasonNames[7] = {"- Stop Loss (SL) Hits       ",
                            "- Step-Trailing SL Profit   ",
                            "- Take Profit (TP) Hits     ",
                            "- Recovery Basket Closes    ",
                            "- Scalp / Secure $1 Closes  ",
                            "- Basket Profit (Net $1)    ",
                            "- Other / Logic Closes      "};
   for(int r = 0; r < 7; r++)
     {
      WriteReportLineToFile(summaryFileName,
                            StringFormat("%s : Count=%3d | Total Net=%s$%.2f USD",
                                         reasonNames[r], reasonCount[r],
                                         (reasonNet[r] >= 0 ? "+" : "-"), MathAbs(reasonNet[r])), true);
     }
   WriteReportLineToFile(summaryFileName, sep, true);
    WriteReportLineToFile(summaryFileName, subSep, true);
    WriteReportLineToFile(summaryFileName, ">>> FUNCTION-WISE CLOSING & CUMULATIVE P/L BREAKDOWN:", true);
    WriteReportLineToFile(summaryFileName, StringFormat("1. Individual Step-Trailing Profit : Net=%s$%.2f USD", (g_cumFuncNet_StepTrailProfit >= 0 ? "+" : "-"), MathAbs(g_cumFuncNet_StepTrailProfit)), true);
    WriteReportLineToFile(summaryFileName, StringFormat("2. SELL Basket Profit Closes       : Net=%s$%.2f USD", (g_cumFuncNet_SellBasket >= 0 ? "+" : "-"), MathAbs(g_cumFuncNet_SellBasket)), true);
    WriteReportLineToFile(summaryFileName, StringFormat("3. BUY Basket Profit Closes        : Net=%s$%.2f USD", (g_cumFuncNet_BuyBasket >= 0 ? "+" : "-"), MathAbs(g_cumFuncNet_BuyBasket)), true);
    WriteReportLineToFile(summaryFileName, StringFormat("4. $1 / Combination Profit Closes  : Net=%s$%.2f USD", (g_cumFuncNet_Combination >= 0 ? "+" : "-"), MathAbs(g_cumFuncNet_Combination)), true);
    WriteReportLineToFile(summaryFileName, StringFormat("5. Recovery Baskets (LSD & Rev100)  : Net=%s$%.2f USD", (g_cumFuncNet_RecoveryBasket >= 0 ? "+" : "-"), MathAbs(g_cumFuncNet_RecoveryBasket)), true);
    WriteReportLineToFile(summaryFileName, StringFormat("6. Breakeven Step Trailing Stop    : Net=%s$%.2f USD (Protected Trades)", (g_cumFuncNet_BreakevenSL >= 0 ? "+" : "-"), MathAbs(g_cumFuncNet_BreakevenSL)), true);
    WriteReportLineToFile(summaryFileName, StringFormat("7. Stop Loss Hits (Adverse Moves)  : Net=-$%.2f USD", MathAbs(g_cumFuncNet_StopLossHit)), true);
    WriteReportLineToFile(summaryFileName, StringFormat("8. Loss Close Logic (Safety Stops) : Net=-$%.2f USD", MathAbs(g_cumFuncNet_LossCloseLogic)), true);
    WriteReportLineToFile(summaryFileName, StringFormat("9. Partial Close Runners           : Net=%s$%.2f USD", (g_cumFuncNet_RunnerProtect >= 0 ? "+" : "-"), MathAbs(g_cumFuncNet_RunnerProtect)), true);

   Print(">>> =================== ORDER & LOSS PERFORMANCE SUMMARY ===================");
   Print(">>> Mode: ", envMode, " | Trades: ", totalOrders,
         " | Effective WinRate: ", DoubleToString(winRate, 1), "% | Net Profit: $", DoubleToString(netTotal, 2),
         " | Profit Factor: ", DoubleToString(profitFactor, 2), " | DailyErrors: ", g_dailyErrorCount);
   Print(">>> Recorders: T1=$", DoubleToString(stratNet[2], 2), " | T2(LSD)=$", DoubleToString(stratNet[3], 2), " | T3(WeakEMA)=$", DoubleToString(stratNet[4], 2), " | Rev100/Hedge=$", DoubleToString(stratNet[5], 2));
   Print(">>> Error Log: ", GetActiveErrorLogFileName(), " | Detailed CSV: ", GetActiveLogFileName(), " | Summary: ", GetActiveSummaryFileName());
   Print(">>> ========================================================================");
  }

//+------------------------------------------------------------------+
//| LiveOrdersCsvEscape: Safely quote CSV string field               |
//+------------------------------------------------------------------+
string LiveOrdersCsvEscape(string s)
  {
   StringReplace(s, "\r", " ");
   StringReplace(s, "\n", " ");
   StringReplace(s, "\"", "\"\"");
   return "\"" + s + "\"";
  }

//+------------------------------------------------------------------+
//| LiveOrderTypeLabel: MT4 Trade-tab lowercase order type label     |
//+------------------------------------------------------------------+
string LiveOrderTypeLabel(int oType)
  {
   switch(oType)
     {
      case OP_BUY:       return "buy";
      case OP_SELL:      return "sell";
      case OP_BUYLIMIT:  return "buy limit";
      case OP_SELLLIMIT: return "sell limit";
      case OP_BUYSTOP:   return "buy stop";
      case OP_SELLSTOP:  return "sell stop";
      default:           return "other";
     }
  }

//+------------------------------------------------------------------+
//| WriteLiveOrdersSnapshot: Writes MT4-style Open/Pending snapshot  |
//| atomically every 5s (LIVE/DEMO only; zero Tester overhead)       |
//+------------------------------------------------------------------+
void WriteLiveOrdersSnapshot(bool force = false)
  {
   if(IsTesting() || IsOptimization())
      return;

   static uint s_lastSnapMs = 0;
   uint nowMs = GetTickCount();
   if(!force && s_lastSnapMs != 0 && (uint)(nowMs - s_lastSnapMs) < 5000)
      return;
   s_lastSnapMs = nowMs;

   string openRows = "";
   string pendRows = "";
   double floatingPL = 0.0;

   int total = OrdersTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
         continue;
      int oType = OrderType();
      string sym = OrderSymbol();
      int dig = (int)MarketInfo(sym, MODE_DIGITS);
      if(dig < 0 || dig > 8) dig = Digits;
      double bidPx = MarketInfo(sym, MODE_BID);
      double askPx = MarketInfo(sym, MODE_ASK);
      bool isMarket = (oType == OP_BUY || oType == OP_SELL);
      double curPx = (oType == OP_BUY || oType == OP_SELLLIMIT || oType == OP_SELLSTOP) ? bidPx : askPx;
      double prof = isMarket ? OrderProfit() : 0.0;
      double swp  = isMarket ? OrderSwap() : 0.0;
      double comm = isMarket ? OrderCommission() : 0.0;
      if(isMarket)
         floatingPL += (prof + swp + comm);

      string line = StringFormat("%s,%d,%s,%s,%.2f,%s,%s,%s,%s,%s,%.2f,%.2f,%.2f,%d,%s\r\n",
                                 isMarket ? "OPEN" : "PENDING",
                                 OrderTicket(),
                                 TimeToString(OrderOpenTime(), TIME_DATE | TIME_SECONDS),
                                 LiveOrderTypeLabel(oType),
                                 OrderLots(),
                                 sym,
                                 DoubleToString(OrderOpenPrice(), dig),
                                 DoubleToString(OrderStopLoss(), dig),
                                 DoubleToString(OrderTakeProfit(), dig),
                                 DoubleToString(curPx, dig),
                                 comm,
                                 swp,
                                 prof,
                                 OrderMagicNumber(),
                                 LiveOrdersCsvEscape(OrderComment()));
      if(isMarket)
         openRows += line;
      else
         pendRows += line;
     }

   datetime gstNow = GetLoggerNowDateTime();
   datetime srvNow = TimeCurrent();
   double bal = AccountBalance();
   double eq  = AccountEquity();
   double mgn = AccountMargin();
   double fre = AccountFreeMargin();
   double lvl = (mgn > 0.0) ? (eq / mgn * 100.0) : 0.0;
   double spr = MarketInfo(Symbol(), MODE_SPREAD);
   double dayBase = (g_dayOpeningBalance > 0.0) ? g_dayOpeningBalance : bal;
   int    dayHrsD = 0;
   double dayDecU = 0.0;
   double dayTgt  = GetEffectiveDailyTargetEquity(dayHrsD, dayDecU);
   double dayGap  = dayTgt - dayBase;

   string header = StringFormat(
      "#META|TimeGST=%04d-%02d-%02d %02d:%02d:%02d GST|TimeSrv=%s|Account=%s|Server=%s|Symbol=%s|Balance=%.2f|Equity=%.2f|Margin=%.2f|FreeMargin=%.2f|MarginLevel=%.2f|FloatingPL=%.2f|Bid=%s|Ask=%s|SpreadPts=%.0f|Magic=%d|DayBase=%.2f|DayTarget=%.2f|DayTargetGap=%.2f\r\n",
      TimeYear(gstNow), TimeMonth(gstNow), TimeDay(gstNow),
      TimeHour(gstNow), TimeMinute(gstNow), TimeSeconds(gstNow),
      TimeToString(srvNow, TIME_DATE | TIME_SECONDS),
      GetLoggerAccountIdStr(),
      AccountServer(),
      Symbol(),
      bal, eq, mgn, fre, lvl, floatingPL,
      DoubleToString(Bid, Digits),
      DoubleToString(Ask, Digits),
      spr,
      MagicNumber,
      dayBase, dayTgt, dayGap
   );
   string payload = header +
                    "RowType,Ticket,OpenTime,Type,Lots,Symbol,OpenPrice,SL,TP,CurrentPrice,Commission,Swap,Profit,Magic,Comment\r\n" +
                    openRows + pendRows;

   string fileName = GetActiveLiveOrdersCsvFileName();
   int h = FileOpen(fileName, FILE_TXT | FILE_WRITE | FILE_SHARE_READ);
   if(h != INVALID_HANDLE)
     {
      FileWriteString(h, payload);
      FileClose(h);
     }
   if(InpLogToCommonFolder)
     {
      int hc = FileOpen(fileName, FILE_TXT | FILE_WRITE | FILE_SHARE_READ | FILE_COMMON);
      if(hc != INVALID_HANDLE)
        {
         FileWriteString(hc, payload);
         FileClose(hc);
        }
     }
  }
