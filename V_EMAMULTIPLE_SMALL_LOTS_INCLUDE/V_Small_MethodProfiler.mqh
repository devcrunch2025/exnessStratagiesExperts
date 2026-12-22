//+------------------------------------------------------------------+
//| V_Small_MethodProfiler.mqh                                       |
//| Lightweight GetMicrosecondCount() per-method profiler for        |
//| DEMO / LIVE / TESTER. Outputs CSV + standalone HTML report into  |
//| EA_Logs\<MODE>\<MODE>_MethodTimePerf_Acc<acct>_M<magic>.{csv,html}|
//+------------------------------------------------------------------+
#ifndef __V_SMALL_METHOD_PROFILER_MQH__
#define __V_SMALL_METHOD_PROFILER_MQH__

#ifndef MP_MAX_METHODS
#define MP_MAX_METHODS 48

// Fixed slot IDs
#define MP_ONTICK_TOTAL            0
#define MP_HIST_SCANS              1
#define MP_RNGREV_MANAGE           2
#define MP_RNGREV_ICONS            3
#define MP_SSL30MIN                4
#define MP_VSHAPE_VISIT_CLOSE      5
#define MP_M1_BREAKOUT             6
#define MP_EMA_SSL_ANGLE_LABELS    7
#define MP_MONITOR_OPP_EMA         8
#define MP_CANCEL_PEND_REENTRY     9
#define MP_CHECK_NEW_DAY          10
#define MP_ORDER_COMMENT_HTML     11
#define MP_DAY_RESUME_SHIELDS     12
#define MP_IS_DAILY_EQ_STOP       13
#define MP_SPIKE_LADDER_TOP       14
#define MP_EQ_ABOVE_BAL           15
#define MP_HLINE_PROFIT_SL_TOP    16
#define MP_PAUSED_VISUALS_SWEEP   17
#define MP_M6_COMBINATIONS        18
#define MP_SECURE_ONE_DOLLAR      19
#define MP_LOSS_CUTS_RELIEF       20
#define MP_SPIKE_LADDER_MID       21
#define MP_COMBO_BASKET_MGRS      22
#define MP_MOM_AND_DUBAI_DASH     23
#define MP_LIQ_SWEEP_DETECTOR     24
#define MP_HLINE_SYNC_GATES       25
#define MP_HLINE_END_1HR_PEND     26
#define MP_CLEANUP_STALL_RSB_T2   27
#define MP_REGIME_DISPATCHER      28
#define MP_ONTICK_CORE_TOTAL      29
#define MP_CORE_IND_CACHE         30
#define MP_CORE_RECOVERY_PROT     31
#define MP_CORE_SSL_EMA_REDRAW    32
#define MP_CORE_PROFIT_LADDER_RAW 33
#define MP_CORE_PARTIAL_LOSS_CUTS 34
#define MP_CORE_DASH_THROTTLED    35
#define MP_CORE_SPIKE_AND_SIGNALS 36
#define MP_CORE_CHECK_PROFIT_CLS  37
#define MP_MULTI_ICONS_ANALYTICS  38
#define MP_NEWBAR_VSHAPE_PATTERNS 39
#define MP_DRAW_MOM_MARKERS       40
#define MP_ORDER_LOGGER_TICK      41
#define MP_EMA_GATE_DISPLAY_END   42
#define MP_REFRESH_PEND_SNAPSHOT  43
#define MP_METHOD_COUNT           44
#endif

string g_mpNames[MP_MAX_METHODS];
long   g_mpCalls[MP_MAX_METHODS];
ulong  g_mpTotalUs[MP_MAX_METHODS];
ulong  g_mpMaxUs[MP_MAX_METHODS];
ulong  g_mpLastUs[MP_MAX_METHODS];
long   g_mpOver1ms[MP_MAX_METHODS];
long   g_mpOver10ms[MP_MAX_METHODS];
long   g_mpOver50ms[MP_MAX_METHODS];

bool   g_mpInitialized      = false;
uint   g_mpSessionStartMs   = 0;
uint   g_mpLastFlushMs      = 0;
long   g_mpLastFlushTicks   = 0;
long   g_mpTotalTicks       = 0;

void MP_Init()
{
   if(g_mpInitialized)
      return;
   ArrayInitialize(g_mpCalls, 0);
   ArrayInitialize(g_mpTotalUs, 0);
   ArrayInitialize(g_mpMaxUs, 0);
   ArrayInitialize(g_mpLastUs, 0);
   ArrayInitialize(g_mpOver1ms, 0);
   ArrayInitialize(g_mpOver10ms, 0);
   ArrayInitialize(g_mpOver50ms, 0);

   g_mpNames[MP_ONTICK_TOTAL]            = "OnTick_TOTAL";
   g_mpNames[MP_HIST_SCANS]              = "HistoricalScans_Startup";
   g_mpNames[MP_RNGREV_MANAGE]           = "ManageRangeRevisitReversalOrders";
   g_mpNames[MP_RNGREV_ICONS]            = "UpdateRangeRevisitIcons";
   g_mpNames[MP_SSL30MIN]                = "ProcessSSL30MinBothSides";
   g_mpNames[MP_VSHAPE_VISIT_CLOSE]      = "VShapeSameOrderVisitCloseAllOrders";
   g_mpNames[MP_M1_BREAKOUT]             = "M1BreakoutSignal_And_Icon";
   g_mpNames[MP_EMA_SSL_ANGLE_LABELS]    = "EmaSslAngleAndLabels";
   g_mpNames[MP_MONITOR_OPP_EMA]         = "MonitorOppositeEmaOrders";
   g_mpNames[MP_CANCEL_PEND_REENTRY]     = "CancelPendingAndSameOpen";
   g_mpNames[MP_CHECK_NEW_DAY]           = "CheckForNewDay";
   g_mpNames[MP_ORDER_COMMENT_HTML]      = "GenerateOrderCommentPerfHtml";
   g_mpNames[MP_DAY_RESUME_SHIELDS]      = "DayResumeChecks_And_Shields";
   g_mpNames[MP_IS_DAILY_EQ_STOP]        = "IsDailyEquityStopReached";
   g_mpNames[MP_SPIKE_LADDER_TOP]        = "ManageSpikeProfitLadder (Top)";
   g_mpNames[MP_EQ_ABOVE_BAL]            = "ManageEqAboveBalProfitCollector";
   g_mpNames[MP_HLINE_PROFIT_SL_TOP]     = "HLineProfitLiveSL (Top)";
   g_mpNames[MP_PAUSED_VISUALS_SWEEP]    = "PausedTick_Visuals_And_Sweep";
   g_mpNames[MP_M6_COMBINATIONS]         = "ModifyMethod6Combinations";
   g_mpNames[MP_SECURE_ONE_DOLLAR]       = "SecureOneDollarProfit";
   g_mpNames[MP_LOSS_CUTS_RELIEF]        = "LossCuts_And_DrawdownRelief";
   g_mpNames[MP_SPIKE_LADDER_MID]        = "ManageSpikeProfitLadder (Mid)";
   g_mpNames[MP_COMBO_BASKET_MGRS]       = "ComboAndBasketManagers";
   g_mpNames[MP_MOM_AND_DUBAI_DASH]      = "MomentumAndDubaiDash";
   g_mpNames[MP_LIQ_SWEEP_DETECTOR]      = "UpdateLiquiditySweepDetector";
   g_mpNames[MP_HLINE_SYNC_GATES]        = "HLineSyncAndGateEntries";
   g_mpNames[MP_HLINE_END_1HR_PEND]      = "HLineEndAnd1HrPending";
   g_mpNames[MP_CLEANUP_STALL_RSB_T2]    = "CleanupStall_Mismatch_RSB_T2";
   g_mpNames[MP_REGIME_DISPATCHER]       = "RegimeDispatcher_T1_T2_T3";
   g_mpNames[MP_ONTICK_CORE_TOTAL]       = "OnTickCore_TOTAL";
   g_mpNames[MP_CORE_IND_CACHE]          = "Core: IndicatorAndCacheUpdate";
   g_mpNames[MP_CORE_RECOVERY_PROT]      = "Core: RecoveryAndProtection";
   g_mpNames[MP_CORE_SSL_EMA_REDRAW]     = "Core: SSL_EMA_Redraw";
   g_mpNames[MP_CORE_PROFIT_LADDER_RAW]  = "Core: ManageProfitLadderRawGap";
   g_mpNames[MP_CORE_PARTIAL_LOSS_CUTS]  = "Core: PartialLossCuts";
   g_mpNames[MP_CORE_DASH_THROTTLED]     = "Core: UpdateDashboardsThrottled";
   g_mpNames[MP_CORE_SPIKE_AND_SIGNALS]  = "Core: SpikeEngineAndSignals";
   g_mpNames[MP_CORE_CHECK_PROFIT_CLS]   = "Core: CheckForProfitableClosedOrder";
   g_mpNames[MP_MULTI_ICONS_ANALYTICS]   = "MultiIconsAndMethodAnalytics";
   g_mpNames[MP_NEWBAR_VSHAPE_PATTERNS]  = "NewBar_VShapeAndPatterns";
   g_mpNames[MP_DRAW_MOM_MARKERS]        = "DrawMomentumMarkers";
   g_mpNames[MP_ORDER_LOGGER_TICK]       = "ProcessOrderLoggerTick";
   g_mpNames[MP_EMA_GATE_DISPLAY_END]    = "UpdateEmaAlignedSslGateDisplay(End)";
   g_mpNames[MP_REFRESH_PEND_SNAPSHOT]   = "RefreshTrackedPendingSnapshot";

   g_mpSessionStartMs = GetTickCount();
   g_mpLastFlushMs    = g_mpSessionStartMs;
   g_mpLastFlushTicks = 0;
   g_mpTotalTicks     = 0;
   g_mpInitialized    = true;
}

ulong MP_Begin()
{
   if(!InpEnableMethodTimeProfiler)
      return 0;
   if(!g_mpInitialized)
      MP_Init();
   return GetMicrosecondCount();
}

void MP_End(int slotId, ulong startUs)
{
   if(!InpEnableMethodTimeProfiler || startUs == 0)
      return;
   if(slotId < 0 || slotId >= MP_METHOD_COUNT)
      return;
   ulong endUs = GetMicrosecondCount();
   ulong elapsedUs = (endUs >= startUs) ? (endUs - startUs) : 0;
   g_mpCalls[slotId]++;
   g_mpTotalUs[slotId] += elapsedUs;
   g_mpLastUs[slotId]   = elapsedUs;
   if(elapsedUs > g_mpMaxUs[slotId])
      g_mpMaxUs[slotId] = elapsedUs;
   if(elapsedUs >= 1000)
      g_mpOver1ms[slotId]++;
   if(elapsedUs >= 10000)
      g_mpOver10ms[slotId]++;
   if(elapsedUs >= 50000)
      g_mpOver50ms[slotId]++;
}

string MP_EscapeHtml(string s)
{
   StringReplace(s, "&", "&amp;");
   StringReplace(s, "<", "&lt;");
   StringReplace(s, ">", "&gt;");
   StringReplace(s, "\"", "&quot;");
   return s;
}

string MP_EscapeCsv(string s)
{
   if(StringFind(s, ",") >= 0 || StringFind(s, "\"") >= 0)
   {
      StringReplace(s, "\"", "\"\"");
      return "\"" + s + "\"";
   }
   return s;
}

void MP_FlushReport(bool force)
{
   if(!InpEnableMethodTimeProfiler || !g_mpInitialized || g_mpTotalTicks <= 0)
      return;
   if(IsOptimization())
      return;

   uint nowMs = GetTickCount();
   uint minIntervalMs = (uint)(MathMax(5, InpMethodProfReportIntervalSec) * 1000);
   bool dueTime  = ((uint)(nowMs - g_mpLastFlushMs) >= minIntervalMs);
   bool dueTicks = (IsTesting() && (g_mpTotalTicks - g_mpLastFlushTicks >= 50000));
   if(!force && !dueTime && !dueTicks)
      return;

   g_mpLastFlushMs    = nowMs;
   g_mpLastFlushTicks = g_mpTotalTicks;

   string mode = GetLoggerEnvMode();
   string folder = GetLoggerFolderRelPath();
   FolderCreate("EA_Logs");
   FolderCreate("EA_Logs\\" + mode);

   string acctStr = GetLoggerAccountIdStr();
   string baseName = StringFormat("%s%s_MethodTimePerf_Acc%s_M%d", folder, mode, acctStr, MagicNumber);
   string csvPath  = baseName + ".csv";
   string htmlPath = baseName + ".html";

   double wallSec = (double)((uint)(nowMs - g_mpSessionStartMs)) / 1000.0;
   if(wallSec < 0.001)
      wallSec = 0.001;
   double totalTickUs = (double)g_mpTotalUs[MP_ONTICK_TOTAL];
   double totalTickMs = totalTickUs / 1000.0;

   // Sum all non-container methods (exclude OnTick_TOTAL and OnTickCore_TOTAL so % of measured isn't double counted)
   double measuredSumUs = 0.0;
   for(int m = 1; m < MP_METHOD_COUNT; m++)
   {
      if(m == MP_ONTICK_CORE_TOTAL)
         continue;
      measuredSumUs += (double)g_mpTotalUs[m];
   }

   // Build sorted index descending by totalUs (skip OnTick_TOTAL from body or keep it highlighted at top)
   int order[MP_METHOD_COUNT];
   ArrayInitialize(order, 0);
   int n = 0;
   for(int i = 0; i < MP_METHOD_COUNT; i++)
   {
      if(g_mpCalls[i] <= 0)
         continue;
      order[n++] = i;
   }
   for(int a = 0; a < n - 1; a++)
   {
      for(int b = a + 1; b < n; b++)
      {
         if(g_mpTotalUs[order[b]] > g_mpTotalUs[order[a]])
         {
            int tmp = order[a];
            order[a] = order[b];
            order[b] = tmp;
         }
      }
   }

   string updatedAt = TimeToString(GetLoggerNowDateTime(), TIME_DATE | TIME_SECONDS) + " GST";

   // 1. Write CSV
   int fh = FileOpen(csvPath, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh != INVALID_HANDLE)
   {
      FileWriteString(fh, "Mode,Version,Symbol,Period,Account,Magic,UpdatedAt,Ticks,ElapsedWallSec,TotalTickMs,SlotId,MethodName,Calls,TotalMs,AvgUs,MaxMs,LastUs,PctOfOnTick,PctOfMeasured,CallsPerTick,Over1ms,Over10ms,Over50ms\r\n");
      for(int k = 0; k < n; k++)
      {
         int id = order[k];
         long c = g_mpCalls[id];
         double tMs = (double)g_mpTotalUs[id] / 1000.0;
         double avgUs = (c > 0) ? ((double)g_mpTotalUs[id] / (double)c) : 0.0;
         double maxMs = (double)g_mpMaxUs[id] / 1000.0;
         double lastUs = (double)g_mpLastUs[id];
         double pctTick = (totalTickUs > 0.0) ? (100.0 * (double)g_mpTotalUs[id] / totalTickUs) : 0.0;
         double pctMeas = (measuredSumUs > 0.0 && id != MP_ONTICK_TOTAL && id != MP_ONTICK_CORE_TOTAL)
                          ? (100.0 * (double)g_mpTotalUs[id] / measuredSumUs) : 0.0;
         double cpt = (g_mpTotalTicks > 0) ? ((double)c / (double)g_mpTotalTicks) : 0.0;
         string row = StringFormat("%s,%s,%s,M%d,%s,%d,%s,%I64d,%.2f,%.3f,%d,%s,%I64d,%.3f,%.1f,%.3f,%.1f,%.2f,%.2f,%.2f,%I64d,%I64d,%I64d\r\n",
                                   mode, MP_EscapeCsv(glbVersionShort), Symbol(), Period(), acctStr, MagicNumber,
                                   MP_EscapeCsv(updatedAt), g_mpTotalTicks, wallSec, totalTickMs,
                                   id, MP_EscapeCsv(g_mpNames[id]), c, tMs, avgUs, maxMs, lastUs,
                                   pctTick, pctMeas, cpt, g_mpOver1ms[id], g_mpOver10ms[id], g_mpOver50ms[id]);
         FileWriteString(fh, row);
      }
      FileClose(fh);
   }

   // 2. Write standalone HTML report
   int hh = FileOpen(htmlPath, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(hh != INVALID_HANDLE)
   {
      double avgTickUs = (g_mpTotalTicks > 0) ? (totalTickUs / (double)g_mpTotalTicks) : 0.0;
      double maxTickMs = (double)g_mpMaxUs[MP_ONTICK_TOTAL] / 1000.0;
      string topMethod = "N/A";
      double topMethodPct = 0.0;
      for(int k = 0; k < n; k++)
      {
         int id = order[k];
         if(id == MP_ONTICK_TOTAL || id == MP_ONTICK_CORE_TOTAL)
            continue;
         topMethod = g_mpNames[id];
         topMethodPct = (totalTickUs > 0.0) ? (100.0 * (double)g_mpTotalUs[id] / totalTickUs) : 0.0;
         break;
      }

      FileWriteString(hh, "<!doctype html><html lang='en'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>");
      FileWriteString(hh, "<title>Method Time Performance - " + mode + "</title>");
      FileWriteString(hh, "<style>body{font-family:Segoe UI,Arial,sans-serif;background:#0b1120;color:#e2e8f0;margin:0;padding:24px;line-height:1.45}h1{margin:0 0 6px;font-size:22px}.sub{color:#94a3b8;font-size:13px;margin-bottom:18px}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:12px;margin-bottom:20px}.card{background:#111827;border:1px solid #1e293b;border-radius:10px;padding:14px}.kl{color:#94a3b8;font-size:11px;text-transform:uppercase;letter-spacing:.06em}.kv{font-size:20px;font-weight:700;margin-top:4px;color:#f8fafc}.ks{font-size:11px;color:#64748b;margin-top:2px}table{width:100%;border-collapse:collapse;background:#111827;border:1px solid #1e293b;border-radius:10px;overflow:hidden;font-size:12.5px}th,td{padding:8px 10px;border-bottom:1px solid #1e293b;text-align:left}th{background:#0f172a;color:#94a3b8;font-size:11px;text-transform:uppercase;position:sticky;top:0}.num{text-align:right;font-variant-numeric:tabular-nums}.barwrap{background:#1e293b;border-radius:4px;height:10px;width:130px;overflow:hidden;display:inline-block;vertical-align:middle}.bar{background:linear-gradient(90deg,#38bdf8,#f97316);height:100%}.tot{background:#172554;font-weight:600}.warn{color:#fbbf24}.hot{color:#f87171}.good{color:#4ade80}</style></head><body>");
      FileWriteString(hh, StringFormat("<h1>EA Method Time Performance &mdash; %s</h1><div class='sub'>%s &middot; %s M%d &middot; Acc %s &middot; Magic %d &middot; Updated %s &middot; Wall %.1fs</div>",
                                       mode, MP_EscapeHtml(glbVersionShort), Symbol(), Period(), acctStr, MagicNumber, MP_EscapeHtml(updatedAt), wallSec));
      FileWriteString(hh, StringFormat("<div class='grid'><div class='card'><div class='kl'>Total Ticks</div><div class='kv'>%I64d</div><div class='ks'>%.1f ticks/sec</div></div><div class='card'><div class='kl'>Avg OnTick</div><div class='kv'>%.1f &micro;s</div><div class='ks'>%.3f ms / tick</div></div><div class='card'><div class='kl'>Max OnTick</div><div class='kv'>%.2f ms</div><div class='ks'>&gt;10ms: %I64d | &gt;50ms: %I64d</div></div><div class='card'><div class='kl'>Top Method</div><div class='kv' style='font-size:14px'>%s</div><div class='ks'>%.1f%% of OnTick time</div></div><div class='card'><div class='kl'>Measured Total</div><div class='kv'>%.1f ms</div><div class='ks'>CSV: %s</div></div></div>",
                                       g_mpTotalTicks, (double)g_mpTotalTicks / wallSec,
                                       avgTickUs, avgTickUs / 1000.0,
                                       maxTickMs, g_mpOver10ms[MP_ONTICK_TOTAL], g_mpOver50ms[MP_ONTICK_TOTAL],
                                       MP_EscapeHtml(topMethod), topMethodPct,
                                       totalTickMs, MP_EscapeHtml(csvPath)));
      FileWriteString(hh, "<table><thead><tr><th>#</th><th>Method / Block</th><th class='num'>Calls</th><th class='num'>Total (ms)</th><th class='num'>Avg (&micro;s)</th><th class='num'>Max (ms)</th><th class='num'>% OnTick</th><th>Share</th><th class='num'>&gt;1ms</th><th class='num'>&gt;10ms</th><th class='num'>&gt;50ms</th></tr></thead><tbody>");

      for(int k = 0; k < n; k++)
      {
         int id = order[k];
         long c = g_mpCalls[id];
         double tMs = (double)g_mpTotalUs[id] / 1000.0;
         double avgUs = (c > 0) ? ((double)g_mpTotalUs[id] / (double)c) : 0.0;
         double maxMs = (double)g_mpMaxUs[id] / 1000.0;
         double pctTick = (totalTickUs > 0.0) ? (100.0 * (double)g_mpTotalUs[id] / totalTickUs) : 0.0;
         double barW = MathMin(100.0, MathMax(0.0, pctTick));
         string rowCls = (id == MP_ONTICK_TOTAL || id == MP_ONTICK_CORE_TOTAL) ? " class='tot'" : "";
         string pctCls = (pctTick >= 20.0 && id != MP_ONTICK_TOTAL && id != MP_ONTICK_CORE_TOTAL) ? "hot" : ((pctTick >= 8.0 && id != MP_ONTICK_TOTAL) ? "warn" : "");
         FileWriteString(hh, StringFormat("<tr%s><td class='num'>%d</td><td><code>%s</code></td><td class='num'>%I64d</td><td class='num'>%.2f</td><td class='num'>%.1f</td><td class='num'>%.2f</td><td class='num %s'>%.1f%%</td><td><span class='barwrap'><span class='bar' style='width:%.1f%%'></span></span></td><td class='num'>%I64d</td><td class='num'>%I64d</td><td class='num'>%I64d</td></tr>",
                                          rowCls, k + 1, MP_EscapeHtml(g_mpNames[id]), c, tMs, avgUs, maxMs,
                                          pctCls, pctTick, barW,
                                          g_mpOver1ms[id], g_mpOver10ms[id], g_mpOver50ms[id]));
      }
      FileWriteString(hh, "</tbody></table><p class='sub' style='margin-top:14px'>Note: <code>OnTick_TOTAL</code> and <code>OnTickCore_TOTAL</code> are parent containers and overlap child rows. <code>Core:*</code> rows are children of <code>OnTickCore_TOTAL</code>.</p></body></html>");
      FileClose(hh);
   }
}

void MP_EndTick(ulong tickStartUs)
{
   if(!InpEnableMethodTimeProfiler || tickStartUs == 0)
      return;
   g_mpTotalTicks++;
   MP_End(MP_ONTICK_TOTAL, tickStartUs);
   MP_FlushReport(false);
}

#endif
