"use strict";

const fs = require("node:fs/promises");
const path = require("node:path");

const GST_OFFSET_MS = 4 * 60 * 60 * 1000;
const LOG_EXTENSIONS = new Set([".log", ".txt", ".csv"]);

function extractShortVersion(rawVer) {
  const s = String(rawVer || "").replace(/\s+/g, " ").trim();
  if (!s) return "";
  const m = s.match(/(V-SMALL\s*-?\s*\d+(?:\.\d+)?)/i);
  if (m) return m[1].replace(/\s*-\s*/g, "-").replace(/\s+/g, "-").toUpperCase();
  const mLive = s.match(/\b(LIVE|DEMO|TESTER)\s*-?\s*(\d{3,6}(?:\.\d+)?)\b/i);
  if (mLive) return `${mLive[1].toUpperCase()}-${mLive[2]}`;
  const m2 = s.match(/\b(V\d+(?:\.\d+)*)\b/i);
  if (m2) return m2[1].toUpperCase();
  if (s.length <= 36) return s;
  const cut = s.slice(0, 36);
  const sp = cut.lastIndexOf(" ");
  return (sp > 16 ? cut.slice(0, sp) : cut).trim();
}

async function peekLogVersionHeader(realPath) {
  let fh;
  try {
    fh = await fs.open(realPath, "r");
    const buf = Buffer.alloc(4096);
    const { bytesRead } = await fh.read(buf, 0, 4096, 0);
    if (!bytesRead) return "";
    const txt = buf.toString("utf8", 0, bytesRead);
    const vm = txt.match(/Version=([^|\r\n]+)/);
    return vm ? vm[1].trim() : "";
  } catch {
    return "";
  } finally {
    if (fh) await fh.close();
  }
}

function isWithinDirectory(parent, candidate) {
  const relative = path.relative(parent, candidate);
  return relative === "" || (!relative.startsWith(`..${path.sep}`) && relative !== ".." && !path.isAbsolute(relative));
}

function getCommonEaLogsRoot(terminalRoot) {
  return path.resolve(terminalRoot, "..", "Common", "Files", "EA_Logs");
}

async function getAvailableRoots(terminalRoot, localRoots) {
  const roots = [];
  const seen = new Set();
  const pushRoot = (entry) => {
    const key = path.resolve(entry.realPath).toLowerCase();
    if (seen.has(key)) return;
    seen.add(key);
    roots.push(entry);
  };
  for (const relativeRoot of localRoots) {
    try {
      const real = await fs.realpath(path.resolve(terminalRoot, relativeRoot));
      if (!isWithinDirectory(terminalRoot, real)) continue;
      const stat = await fs.stat(real);
      if (stat.isDirectory()) pushRoot({ realPath: real, isCommon: false, basePath: terminalRoot });
    } catch (error) {
      if (error.code !== "ENOENT" && error.code !== "ENOTDIR") throw error;
    }
  }
  const commonEaLogs = getCommonEaLogsRoot(terminalRoot);
  try {
    const realCommon = await fs.realpath(commonEaLogs);
    const stat = await fs.stat(realCommon);
    if (stat.isDirectory()) {
      pushRoot({
        realPath: realCommon,
        isCommon: true,
        basePath: path.resolve(realCommon, "..", "..")
      });
    }
  } catch (error) {
    if (error.code !== "ENOENT" && error.code !== "ENOTDIR") throw error;
  }
  return roots;
}

function parseFileDescriptor(name, relPath, source) {
  const lower = name.toLowerCase();
  const isCsv = lower.endsWith("_orders.csv");
  const isSummary = lower.endsWith("_summary.txt");
  const isMethods = lower.endsWith("_methods.txt");
  const isLog = lower.endsWith(".log");

  let env = "OTHER";
  const upperPath = relPath.toUpperCase();
  if (upperPath.includes("/TESTER/") || name.startsWith("TESTER_")) env = "TESTER";
  else if (upperPath.includes("/DEMO/") || name.startsWith("DEMO_")) env = "DEMO";
  else if (upperPath.includes("/LIVE/") || name.startsWith("LIVE_")) env = "LIVE";
  else if (upperPath.startsWith("LOGS/") || upperPath.startsWith("MQL4/LOGS/") || upperPath.startsWith("TESTER/LOGS/")) env = "TERMINAL_LOG";

  let kind = "other";
  if (isCsv) kind = "orders_csv";
  else if (isSummary) kind = "summary_txt";
  else if (isMethods) kind = "methods_txt";
  else if (env === "TERMINAL_LOG" && isLog) kind = "terminal_log";
  else if (isLog) kind = "ea_log";

  let account = "";
  let fileDate = "";
  let magic = "";
  let runId = "";
  let runLabel = "";
  let testStartDate = "";
  let currentRunDate = "";
  let runTime = "";

  const m = name.match(/^(TESTER|DEMO|LIVE)_Acc(\d+)_(\d{4}-\d{2}-\d{2})_M(\d+)(?:_(Current(\d{8})_TestStart(\d{8})_At(\d{6})(?:_(\d+))?))?/i);
  if (m) {
    env = m[1].toUpperCase();
    account = m[2];
    fileDate = m[3];
    magic = m[4];
    if (env === "TESTER") {
      if (m[5]) {
        runId = m[5];
        currentRunDate = `${m[6].slice(0, 4)}-${m[6].slice(4, 6)}-${m[6].slice(6, 8)}`;
        testStartDate = `${m[7].slice(0, 4)}-${m[7].slice(4, 6)}-${m[7].slice(6, 8)}`;
        runTime = `${m[8].slice(0, 2)}:${m[8].slice(2, 4)}:${m[8].slice(4, 6)}`;
        const seq = m[9] ? ` #${m[9]}` : "";
        runLabel = `Start ${testStartDate} | Ran ${currentRunDate} ${runTime}${seq}`;
      } else {
        runId = `LEGACY_${fileDate}_Acc${account}_M${magic}`;
        testStartDate = fileDate;
        runLabel = `Legacy ${fileDate} | Acc #${account}`;
      }
    } else {
      runId = `${env}_Acc${account}_M${magic}`;
      runLabel = `${env} Acc #${account} (M${magic})`;
    }
  } else {
    const dm = name.match(/(\d{4})-?(\d{2})-?(\d{2})/);
    if (dm) fileDate = `${dm[1]}-${dm[2]}-${dm[3]}`;
    runId = `${env}_DEFAULT`;
    runLabel = env;
  }

  let canonicalKey = relPath;
  const eaIdx = relPath.toUpperCase().indexOf("EA_LOGS/");
  if (eaIdx >= 0) canonicalKey = relPath.slice(eaIdx);

  return {
    path: relPath,
    canonicalKey,
    source,
    name,
    env,
    kind,
    account,
    magic,
    fileDate,
    runId,
    runLabel,
    testStartDate,
    currentRunDate,
    runTime
  };
}

async function mapWithConcurrency(items, concurrency, fn) {
  const limit = Math.max(1, Math.min(concurrency, items.length || 1));
  const results = new Array(items.length);
  let nextIdx = 0;
  const worker = async () => {
    while (true) {
      const i = nextIdx++;
      if (i >= items.length) return;
      results[i] = await fn(items[i], i);
    }
  };
  const workers = [];
  for (let w = 0; w < limit; w++) workers.push(worker());
  await Promise.all(workers);
  return results;
}

async function scanDirectoryRecursive(directory, allowedRoot, basePath, isCommon, entriesMap) {
  let entries;
  try {
    entries = await fs.readdir(directory, { withFileTypes: true });
  } catch (error) {
    if (error.code === "ENOENT" || error.code === "ENOTDIR") return;
    throw error;
  }
  const subDirs = [];
  const fileCandidates = [];
  for (const entry of entries) {
    if (entry.isSymbolicLink()) continue;
    const fullPath = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      subDirs.push(fullPath);
      continue;
    }
    if (!entry.isFile() || !LOG_EXTENSIONS.has(path.extname(entry.name).toLowerCase())) continue;
    if (!isWithinDirectory(allowedRoot, fullPath)) continue;
    fileCandidates.push({ fullPath, name: entry.name });
  }

  // Batch fs.stat calls and skip redundant per-file fs.realpath inside already-verified non-symlink dirs
  const stats = await mapWithConcurrency(fileCandidates, 32, async item => {
    try {
      return await fs.stat(item.fullPath);
    } catch {
      return null;
    }
  });

  for (let i = 0; i < fileCandidates.length; i++) {
    const stat = stats[i];
    if (!stat || !stat.isFile()) continue;
    const { fullPath, name } = fileCandidates[i];
    let relPath;
    if (isCommon) {
      const relWithinEaLogs = path.relative(allowedRoot, fullPath).split(path.sep).join("/");
      relPath = `COMMON/EA_Logs/${relWithinEaLogs}`;
    } else {
      relPath = path.relative(basePath, fullPath).split(path.sep).join("/");
    }

    const desc = parseFileDescriptor(name, relPath, isCommon ? "common" : "terminal");
    desc.size = stat.size;
    desc.lastModified = stat.mtimeMs;
    desc.realPath = fullPath;

    const existing = entriesMap.get(desc.canonicalKey);
    if (!existing) {
      entriesMap.set(desc.canonicalKey, desc);
    } else {
      const preferNew =
        desc.size > existing.size ||
        (desc.size === existing.size && (desc.lastModified > existing.lastModified + 500 || (isCommon && existing.source !== "common")));
      if (preferNew) entriesMap.set(desc.canonicalKey, desc);
    }
  }

  for (const subDir of subDirs) {
    await scanDirectoryRecursive(subDir, allowedRoot, basePath, isCommon, entriesMap);
  }
}

async function listCanonicalFiles(terminalRoot, localRoots) {
  const roots = await getAvailableRoots(terminalRoot, localRoots);
  const map = new Map();
  for (const r of roots) {
    await scanDirectoryRecursive(r.realPath, r.realPath, r.basePath, r.isCommon, map);
  }
  const list = Array.from(map.values());
  list.sort((a, b) => b.lastModified - a.lastModified || a.path.localeCompare(b.path));
  return list;
}

async function listEnvFiles(terminalRoot, localRoots, env) {
  const targetEnv = String(env || "").toUpperCase();
  if (targetEnv !== "LIVE" && targetEnv !== "DEMO") {
    return listCanonicalFiles(terminalRoot, localRoots);
  }
  const roots = await getAvailableRoots(terminalRoot, localRoots);
  const map = new Map();
  for (const r of roots) {
    // LIVE/DEMO EA logs only live under EA_Logs/<ENV>; skip scanning 22k+ TESTER files & journal roots
    if (path.basename(r.realPath).toUpperCase() !== "EA_LOGS") continue;
    const envDir = path.join(r.realPath, targetEnv);
    if (!isWithinDirectory(r.realPath, envDir)) continue;
    await scanDirectoryRecursive(envDir, r.realPath, r.basePath, r.isCommon, map);
  }
  const list = Array.from(map.values());
  list.sort((a, b) => b.lastModified - a.lastModified || a.path.localeCompare(b.path));
  return list;
}

async function resolveSafeFile(terminalRoot, localRoots, relativePath) {
  if (typeof relativePath !== "string" || !relativePath.trim()) {
    throw Object.assign(new Error("A log file path is required."), { statusCode: 400 });
  }
  const norm = relativePath.replace(/\\/g, "/").replace(/^\/+/, "");
  if (norm.startsWith("COMMON/EA_Logs/")) {
    const commonRoot = await fs.realpath(getCommonEaLogsRoot(terminalRoot));
    const sub = norm.slice("COMMON/EA_Logs/".length);
    const candidate = path.resolve(commonRoot, sub);
    if (!isWithinDirectory(commonRoot, candidate) || !LOG_EXTENSIONS.has(path.extname(candidate).toLowerCase())) {
      throw Object.assign(new Error("That path is not an allowed log file."), { statusCode: 403 });
    }
    const realPath = await fs.realpath(candidate);
    if (!isWithinDirectory(commonRoot, realPath)) {
      throw Object.assign(new Error("That file is outside Common EA_Logs."), { statusCode: 403 });
    }
    const stat = await fs.stat(realPath);
    if (!stat.isFile()) throw Object.assign(new Error("The requested path is not a file."), { statusCode: 400 });
    return { realPath, stat };
  }

  const candidate = path.resolve(terminalRoot, relativePath);
  if (!isWithinDirectory(terminalRoot, candidate) || !LOG_EXTENSIONS.has(path.extname(candidate).toLowerCase())) {
    throw Object.assign(new Error("That path is not an allowed log file."), { statusCode: 403 });
  }
  const realPath = await fs.realpath(candidate);
  const roots = await getAvailableRoots(terminalRoot, localRoots);
  if (!roots.some(root => !root.isCommon && isWithinDirectory(root.realPath, realPath))) {
    throw Object.assign(new Error("That file is outside the configured MT4 log folders."), { statusCode: 403 });
  }
  const stat = await fs.stat(realPath);
  if (!stat.isFile()) throw Object.assign(new Error("The requested path is not a file."), { statusCode: 400 });
  return { realPath, stat };
}

function parseCsvLine(line) {
  const out = [];
  let cur = "";
  let inQuotes = false;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (ch === '"') {
      if (inQuotes && line[i + 1] === '"') {
        cur += '"';
        i++;
      } else {
        inQuotes = !inQuotes;
      }
    } else if (ch === "," && !inQuotes) {
      out.push(cur);
      cur = "";
    } else {
      cur += ch;
    }
  }
  out.push(cur);
  return out;
}

function parseMt4TimestampMs(ts) {
  if (!ts) return NaN;
  const m = String(ts).trim().match(/^(\d{4})[.\-](\d{2})[.\-](\d{2})[ T](\d{2}):(\d{2}):(\d{2})/);
  if (!m) return NaN;
  return Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]));
}

function formatUtcDate(ms) {
  const d = new Date(ms);
  const y = d.getUTCFullYear();
  const mo = String(d.getUTCMonth() + 1).padStart(2, "0");
  const da = String(d.getUTCDate()).padStart(2, "0");
  return `${y}-${mo}-${da}`;
}

function formatUtcTime(ms) {
  const d = new Date(ms);
  const y = d.getUTCFullYear();
  const mo = String(d.getUTCMonth() + 1).padStart(2, "0");
  const da = String(d.getUTCDate()).padStart(2, "0");
  const hh = String(d.getUTCHours()).padStart(2, "0");
  const mm = String(d.getUTCMinutes()).padStart(2, "0");
  const ss = String(d.getUTCSeconds()).padStart(2, "0");
  return `${y}-${mo}-${da} ${hh}:${mm}:${ss}`;
}

function getHourFromMs(ms) {
  return String(new Date(ms).getUTCHours()).padStart(2, "0");
}

function stripBrokerCommentSuffix(raw) {
  if (!raw) return "";
  return String(raw).replace(/\[(sl|tp)(?:[^\]]*)\]$/i, "").trim();
}

function normalizeCommentLabel(raw) {
  const base = stripBrokerCommentSuffix(raw);
  if (!base) return "(No Comment)";
  if (/^RECOVERY_\d+_LSD$/i.test(base)) return "RECOVERY_LSD";
  if (/^to #\d+$/i.test(base)) return "PARTIAL_SLICE (to #)";
  if (/^from #\d+$/i.test(base)) return "PARTIAL_RUNNER (from #)";
  const grouped = base.replace(/^(RNGREV_(?:BUY|SELL)|V_(?:BUY|SELL)|RSB_(?:BUY|SELL)|SFP_(?:BUY|SELL)|TRAP_(?:BUY|SELL)|SPK_REV_(?:BUY|SELL)|PAT_[A-Z0-9]+_(?:BUY|SELL))_\d+$/i, "$1");
  return grouped;
}

function extractPartialRef(raw) {
  const base = stripBrokerCommentSuffix(raw);
  const toM = base.match(/^to #(\d+)$/i);
  if (toM) return { kind: "to", ticket: Number(toM[1]) };
  const fromM = base.match(/^from #(\d+)$/i);
  if (fromM) return { kind: "from", ticket: Number(fromM[1]) };
  return null;
}

function classifyCommentFamily(comment) {
  const c = String(comment || "").toUpperCase();
  if (!c || c === "(NO COMMENT)") return "UNSPECIFIED";
  if (/^V_(?:BUY|SELL)(?:_|$)/.test(c)) return "V_REVERSE";
  if (/^RSB_(?:BUY|SELL)(?:_|$)/.test(c)) return "RECOVERING_STRENGTH";
  if (/^RNGREV_(?:BUY|SELL)(?:_|$)/.test(c)) return "RANGE_REVISIT";
  if (/^PAT_/.test(c)) return "CHART_PATTERN";
  if (/^SFP_(?:BUY|SELL)(?:_|$)/.test(c)) return "SFP_SWEEP";
  if (/^TRAP_(?:BUY|SELL)(?:_|$)/.test(c)) return "TRAP_FAKEOUT";
  if (/^SPK_REV_(?:BUY|SELL)(?:_|$)/.test(c)) return "SPIKE_REVERSE";
  if (c.includes("T3_TREND_EXHAUSTION") || c.includes("T3_REVERSAL")) return "T3_EXHAUSTION_REV";
  if (c.includes("M7_RISE") || c.includes("M7_FALL")) return "M7_RISE_FALL";
  if (c.includes("REENTRY")) return "PROFIT_REENTRY";
  if (c.includes("SPIKE")) return "SSL_SPIKE";
  if (c.includes("MOM")) return "SSL_MOM";
  if (c.includes("SWEEP")) return "SSL_SWEEP";
  if (c.includes("CEMA")) return "SSL_CEMA";
  if (c.includes("FLIPBASKETSUPPORT")) return "FLIP_BASKET_SUPPORT";
  if (c.includes("LOSS_RECOVERY") || c.includes("RECOVERY_") || c.includes("HORIZREC")) return "RECOVERY_BASKET";
  if (c.includes("EQH") || c.includes("EQL")) return "EQH_EQL";
  if (c.includes("HLINE")) return "HLINE";
  if (c.includes("VMON")) return "V_MONITOR";
  if (c.includes("T1_STALL")) return "T1_STALL";
  if (c.includes("SSL LONG") || c.includes("SSL SHORT")) return "SSL_REGULAR";
  if (c.includes("PARTIAL")) return "PARTIAL_CLOSE";
  return "OTHER";
}

function parseLogDollarValue(raw) {
  if (raw === null || raw === undefined || raw === "") return null;
  const cleaned = String(raw).replace(/[$,\s]/g, "");
  if (!cleaned) return null;
  const num = Number(cleaned);
  return Number.isFinite(num) ? num : null;
}

function parseLogBalEq(rawBody) {
  const txt = String(rawBody || "");
  const bM = txt.match(/\bBal=([+-]?\$?[+-]?[\d.,]+)/i);
  const eM = txt.match(/\bEq=([+-]?\$?[+-]?[\d.,]+)/i);
  return {
    balNum: bM ? parseLogDollarValue(bM[1]) : null,
    eqNum: eM ? parseLogDollarValue(eM[1]) : null
  };
}

/**
 * Maps an order close record into a unified equity-driver category
 * combining Function, Caller, and ExitReason triggers.
 */
function classifyCloseCategory(o) {
  const fn = String(o.closingFunction || "");
  const caller = String(o.closeCaller || "");
  const modCaller = String(o.lastModifyCaller || "");
  const reason = String(o.exitReason || o.logCloseReason || "");
  const combined = `${fn} ${caller} ${modCaller} ${reason}`;
  if (fn === "DailyEquityMaxLossStop" || caller === "DailyEquityMaxLossStop" || /Daily Equity MaxLoss/i.test(reason)) {
    return "Daily Equity Max Loss Stop";
  }
  if (/Daily Equity .*Step\s*#?\d*\s*Hit/i.test(reason) || /DayStepLadder|EquityLadder|DailyEquityStepHit/i.test(combined)) {
    return "Daily Step Hit";
  }
  if (/Daily Equity Target Hit/i.test(reason) || /ManageDayProfit|DayProfit|DailyEquityTargetHit/i.test(combined)) {
    return "Day Profit Target Hit";
  }
  if (fn === "VShapeSameOrderVisitCloseAllOrders" || caller === "VShapeSameOrderVisitCloseAllOrders" || /returned to entry after \$1000 adverse move/i.test(reason)) {
    return "V-Shape $1000 Revisit Close";
  }
  if (/EQ-?SEP\b.*Protect/i.test(reason)) return "EQ-SEP Drawdown Protect";
  if (fn === "EqAboveBalProfitCollect" || /Eq>Bal Profit Collect/i.test(reason)) {
    return "Equity > Balance Profit Collect";
  }
  if (/Equity is more than Balance/i.test(reason) || caller === "ModifyOpenOrdersToCurrentPriceSL") {
    return "Equity > Balance Trail SL";
  }
  if (fn === "CloseLosingOrdersAndLiveSLProfitOrders") return "Daily Equity / LiveSL Cut";
  if (fn === "TradingStopFlatten" || /Trading stop flattened/i.test(reason)) {
    return "Daily Floor / Trading Stop Flatten";
  }
  if (fn === "Emergency90PercentSLCut" || /90pct SL adverse partial cut/i.test(reason)) {
    return "90% SL Partial Cut";
  }
  if (fn === "ManagePartialClosesLoss" || fn === "ManageAdversePriceStepLossCut" || fn === "ManageHourlySideLoss20PctCut" || fn === "ManageEquityDrawdownTieredLotReduction") {
    return "Partial Loss Reduction";
  }
  if (/Spike .* Post-End Loss Cut/i.test(reason)) return "Spike Post-End Loss Cut";
  if (/Spike .* Post-End Timeout/i.test(reason)) return "Spike Post-End Timeout";
  if (fn === "ManageSpikeLadderPartial" || /Spike .* (?:Retrace|Ladder)/i.test(reason)) {
    return "Spike Ladder / Retrace";
  }
  if (fn === "ManageProfitLadderWithRawPriceGap" || modCaller === "ManageProfitLadderWithRawPriceGap" || /RawGap/i.test(combined)) {
    return "Raw Price Gap Profit Ladder";
  }
  if (fn === "CloseOppositeOrdersOnEmaDirectionChange" || caller === "CloseOppositeOrdersOnEmaDirectionChange") {
    return "EMA Direction Change Close";
  }
  if (fn === "STOP_LOSS_HIT") return "Stop Loss Hit (Full SL)";
  if (fn === "CloseMarketOrderDirect" || /Combination profit market close/i.test(reason) || /Method\s*6/i.test(combined)) {
    return "Combo Profit Close (Method 6)";
  }
  if (fn === "STEP_TRAILING_PROFIT" || /STEP_TRAILING_SL_PROFIT/i.test(reason)) {
    return "Step Trailing SL Profit";
  }
  if (fn === "ManagePartialCloses" || /PartialClose/i.test(reason)) return "Partial Profit Close";
  if (fn === "PARTIAL_CLOSE_RUNNER") return "Partial Close Runner";
  if (fn === "RECOVERY_BASKET_CLOSE" || /RECOVERY_BASKET_/i.test(reason)) return "Recovery Basket Close";
  if (fn === "LOSS_CLOSE_LOGIC") return "Loss Close Logic";
  if (/PROFIT_CLOSE_LOGIC/i.test(reason)) return "Profit Close Logic";
  if (fn === "CloseFLIPBasketSupportOrders" || /FLIP basket support/i.test(reason)) return "FLIP Support Cleanup";
  if (fn === "TAKE_PROFIT_HIT") return "Take Profit Hit";
  if (fn === "BREAKEVEN_TRAILING_STOP" || /STEP_TRAILING_SL_BE/i.test(reason)) return "Breakeven Trailing Stop";
  if (fn === "Type1StallCollectClose" || /Sideways stall close/i.test(reason)) return "Sideways Stall Close";
  if (fn === "CheckPriceGapClose" || /PriceGap/i.test(reason)) return "Price Gap Close";
  if (fn === "MonitorOppositeEmaOrders" || /opposite EMA loss/i.test(reason)) return "Opposite EMA Small Loss";
  return fn || "Other Logic Close";
}

function summarizeProtectionEvent(p) {
  if (!p) return "";
  const msg = String(p.message || "");
  if (p.tag === "TRADING_PAUSED") {
    const rM = msg.match(/Reason=([^|]+)/i);
    const bal = p.balanceUSD != null ? `$${p.balanceUSD.toFixed(2)}` : "";
    const eq = p.equityUSD != null ? `$${p.equityUSD.toFixed(2)}` : "";
    return `TRADING_PAUSED (${rM ? rM[1].trim() : "PAUSED"}${bal || eq ? ` · Bal ${bal} / Eq ${eq}` : ""})`;
  }
  if (p.tag === "TRADING_RESUMED") {
    const bM = msg.match(/TrailStep Base=\$?([\d.]+)/i);
    const fM = msg.match(/Floor=\$?([\d.]+)/i);
    return `TRADING_RESUMED${bM ? ` (Base $${bM[1]}${fM ? `, Floor $${fM[1]}` : ""})` : ""}`;
  }
  if (p.tag === "EQ_SEP_PROTECT") {
    const gM = msg.match(/Gap=\$?([\d.]+)/i);
    return `EQ_SEP_PROTECT Lock${gM ? ` (Gap $${gM[1]})` : ""}`;
  }
  if (p.tag === "DAY_PROFIT_SPIKE_PAUSE" || p.tag === "DAY_PROFIT_SPIKE_RESUME") {
    return `${p.tag}${p.equityUSD != null ? ` (Eq $${p.equityUSD.toFixed(2)})` : ""}`;
  }
  if (p.tag === "DEEP_DD_SHIELD") return `DEEP_DD_SHIELD (${msg.slice(0, 80)})`;
  return `${p.tag}: ${msg.slice(0, 70)}`;
}

/**
 * Builds combined close-reason stats and chronological step-by-step
 * Balance/Equity movement ledger from all matching close groups.
 */
function buildCloseEquityAnalysis(filteredGroups, filteredOrders, filteredProtections, tz) {
  const allowedSet = new Set(filteredOrders.map(o => `${o.runId}|${o.ticket}`));
  const protsSorted = [...(filteredProtections || [])]
    .filter(p => Number.isFinite(p.msSrv) || Number.isFinite(p.msGst))
    .sort((a, b) => (Number.isFinite(a.msSrv) ? a.msSrv : a.msGst) - (Number.isFinite(b.msSrv) ? b.msSrv : b.msGst));

  const catMap = new Map();
  const steps = [];
  let runningCum = 0;
  let prevBal = null;
  let prevEq = null;
  let upSteps = 0;
  let downSteps = 0;
  let flatSteps = 0;
  let majorUpSteps = 0;
  let majorDownSteps = 0;
  let maxEq = -Infinity;
  let minEq = Infinity;
  let startBal = null;
  let endBal = null;
  let startEq = null;
  let endEq = null;
  let biggestStepUp = null;
  let biggestStepDown = null;

  for (const g of filteredGroups) {
    const members = g.members.filter(m => allowedSet.has(`${m.runId}|${m.ticket}`));
    if (!members.length) continue;

    let batchNet = 0;
    let buyCount = 0;
    let sellCount = 0;
    let totalLots = 0;
    let balAfter = null;
    let eqAfter = null;
    const batchCats = new Map();

    for (const m of members) {
      const cat = m.closeCategory || classifyCloseCategory(m);
      const np = Number(m.netProfit) || 0;
      batchNet += np;
      if (m.type === "BUY") buyCount++;
      else sellCount++;
      totalLots += Number(m.lots) || 0;
      if (Number.isFinite(m.closeBalUSD)) balAfter = m.closeBalUSD;
      if (Number.isFinite(m.closeEqUSD)) eqAfter = m.closeEqUSD;

      if (!batchCats.has(cat)) {
        batchCats.set(cat, { cat, net: 0, gp: 0, gl: 0, count: 0, wins: 0, losses: 0, reasons: new Set(), comments: new Map() });
      }
      const bc = batchCats.get(cat);
      bc.net += np;
      bc.count++;
      if (np > 0.05 || m.rescuedInBasket) bc.wins++;
      else if (np < -0.05) bc.losses++;
      if (np > 0) bc.gp += np;
      else bc.gl += Math.abs(np);
      const rawR = String(m.exitReason || m.closingFunction || "").replace(/\[By:[^\]]+\]/g, "").trim();
      if (rawR && bc.reasons.size < 3) bc.reasons.add(rawR);
      const cLbl = m.normalizedComment || m.methodName || "OTHER";
      bc.comments.set(cLbl, (bc.comments.get(cLbl) || 0) + np);
    }

    batchNet = Number(batchNet.toFixed(2));
    runningCum = Number((runningCum + batchNet).toFixed(2));

    const catBreakdown = Array.from(batchCats.values()).sort((a, b) => Math.abs(b.net) - Math.abs(a.net));
    const primaryCategory = catBreakdown[0]?.cat || "Other Logic Close";
    const combinedCategories = catBreakdown.map(c => c.cat).join(" + ");
    const isMixed = catBreakdown.length > 1;

    for (const bc of catBreakdown) {
      if (!catMap.has(bc.cat)) {
        catMap.set(bc.cat, {
          category: bc.cat,
          events: 0,
          winEvents: 0,
          lossEvents: 0,
          orders: 0,
          buyCount: 0,
          sellCount: 0,
          wins: 0,
          losses: 0,
          grossProfit: 0,
          grossLoss: 0,
          netProfit: 0,
          maxStepUp: 0,
          maxStepDown: 0,
          comments: new Map(),
          sampleReasons: new Set()
        });
      }
      const cr = catMap.get(bc.cat);
      cr.events++;
      if (bc.net > 0.05) cr.winEvents++;
      else if (bc.net < -0.05) cr.lossEvents++;
      cr.orders += bc.count;
      const bMembers = members.filter(x => (x.closeCategory || classifyCloseCategory(x)) === bc.cat);
      cr.buyCount += bMembers.filter(x => x.type === "BUY").length;
      cr.sellCount += bMembers.filter(x => x.type === "SELL").length;
      cr.wins += bc.wins;
      cr.losses += bc.losses;
      cr.grossProfit += bc.gp;
      cr.grossLoss += bc.gl;
      cr.netProfit += bc.net;
      if (bc.net > cr.maxStepUp) cr.maxStepUp = bc.net;
      if (bc.net < cr.maxStepDown) cr.maxStepDown = bc.net;
      for (const [ck, cv] of bc.comments.entries()) cr.comments.set(ck, (cr.comments.get(ck) || 0) + cv);
      for (const sr of bc.reasons) if (cr.sampleReasons.size < 4) cr.sampleReasons.add(sr);
    }

    const balDelta = (balAfter != null && prevBal != null) ? Number((balAfter - prevBal).toFixed(2)) : batchNet;
    const eqDelta = (eqAfter != null && prevEq != null) ? Number((eqAfter - prevEq).toFixed(2)) : null;
    const floatPL = (eqAfter != null && balAfter != null) ? Number((eqAfter - balAfter).toFixed(2)) : null;

    if (balAfter != null) {
      if (startBal == null) startBal = balAfter;
      endBal = balAfter;
      prevBal = balAfter;
    }
    if (eqAfter != null) {
      if (startEq == null) startEq = eqAfter;
      endEq = eqAfter;
      if (eqAfter > maxEq) maxEq = eqAfter;
      if (eqAfter < minEq) minEq = eqAfter;
      prevEq = eqAfter;
    }

    // Track directional step counters using Equity delta when available, else batchNet
    const primaryStepMove = eqDelta != null ? eqDelta : batchNet;
    const eqDir = primaryStepMove > 0.05 ? "UP" : primaryStepMove < -0.05 ? "DOWN" : "FLAT";
    const balDir = batchNet > 0.05 ? "UP" : batchNet < -0.05 ? "DOWN" : "FLAT";
    if (eqDir === "UP") upSteps++;
    else if (eqDir === "DOWN") downSteps++;
    else flatSteps++;

    const isMajor = Math.abs(batchNet) >= 5 || (eqDelta != null && Math.abs(eqDelta) >= 5);
    if (isMajor && (batchNet >= 5 || (eqDelta != null && eqDelta >= 5))) majorUpSteps++;
    if (isMajor && (batchNet <= -5 || (eqDelta != null && eqDelta <= -5))) majorDownSteps++;

    if (!biggestStepUp || batchNet > biggestStepUp.batchNet) {
      biggestStepUp = { step: steps.length + 1, time: tz === "server" ? g.closeTimeSrv : g.closeTimeGst, batchNet, primaryCategory };
    }
    if (!biggestStepDown || batchNet < biggestStepDown.batchNet) {
      biggestStepDown = { step: steps.length + 1, time: tz === "server" ? g.closeTimeSrv : g.closeTimeGst, batchNet, primaryCategory };
    }

    // Attach nearby protection/pause context around close time
    const refMs = g.lastCloseMsSrv;
    const nearProtMap = new Map();
    if (Number.isFinite(refMs) && protsSorted.length) {
      const lookbackMs = primaryCategory === "Daily Floor / Trading Stop Flatten" ? 15 * 60 * 1000 : 90 * 1000;
      for (const p of protsSorted) {
        const pMs = Number.isFinite(p.msSrv) ? p.msSrv : p.msGst;
        const diff = pMs - refMs;
        if (diff >= -lookbackMs && diff <= 15000) {
          nearProtMap.set(p.tag, summarizeProtectionEvent(p));
        }
      }
    }
    const protContext = Array.from(nearProtMap.values()).join(" | ");

    // Human-readable reason explaining why Balance & Equity moved at this step
    const catDetail = catBreakdown.map(c => `${c.count} ${c.cat} (${c.net >= 0 ? "+" : ""}$${c.net.toFixed(2)})`).join(", ");
    let divergeNote = "";
    if (balDir === "UP" && eqDelta != null && eqDelta < -0.5) {
      divergeNote = ` · Balance rose +$${batchNet.toFixed(2)} on close, but open drawdown sank Equity by -$${Math.abs(eqDelta).toFixed(2)}`;
    } else if (balDir === "DOWN" && eqDelta != null && eqDelta > 0.5) {
      divergeNote = ` · Realized -$${Math.abs(batchNet).toFixed(2)} loss cut on Balance while remaining open orders lifted Equity +$${eqDelta.toFixed(2)}`;
    }
    const reasonText = (members.length > 1
      ? `${members.length} orders closed together (${batchNet >= 0 ? "+" : ""}$${batchNet.toFixed(2)}): ${catDetail}`
      : `${members[0].exitReason || primaryCategory}`) + divergeNote;

    const moveBadge = balDir === "UP" && eqDir === "DOWN"
      ? "MIXED (Bal▲ / Eq▼)"
      : balDir === "DOWN" && eqDir === "UP"
        ? "MIXED (Bal▼ / Eq▲)"
        : (eqDir === "UP" || (eqDir === "FLAT" && balDir === "UP"))
          ? "STEP UP"
          : (eqDir === "DOWN" || (eqDir === "FLAT" && balDir === "DOWN"))
            ? "STEP DOWN"
            : "FLAT";

    steps.push({
      step: steps.length + 1,
      id: g.id,
      time: tz === "server" ? g.closeTimeSrv : g.closeTimeGst,
      closeTimeSrv: g.closeTimeSrv,
      closeTimeGst: g.closeTimeGst,
      date: tz === "server" ? g.closeDateSrv : g.closeDateGst,
      orderCount: members.length,
      buyCount,
      sellCount,
      lots: Number(totalLots.toFixed(2)),
      primaryCategory,
      combinedCategories,
      isMixed,
      batchNet,
      cumNet: runningCum,
      balAfter,
      eqAfter,
      floatPL,
      balDelta,
      eqDelta,
      eqDir,
      balDir,
      moveBadge,
      isMajor,
      protContext,
      reasonExplanation: reasonText,
      members: members.map(m => ({
        ticket: m.ticket,
        type: m.type,
        lots: m.lots,
        netProfit: m.netProfit,
        closeCategory: m.closeCategory || classifyCloseCategory(m),
        closingFunction: m.closingFunction,
        exitReason: m.exitReason,
        comment: m.normalizedComment || m.orderComment,
        rootComment: m.rootComment
      }))
    });
  }

  const closeCategoryStats = Array.from(catMap.values())
    .map(c => {
      const topCmt = Array.from(c.comments.entries()).sort((a, b) => Math.abs(b[1]) - Math.abs(a[1]))[0];
      return {
        category: c.category,
        sentiment: c.netProfit > 0.05 ? "UP" : c.netProfit < -0.05 ? "DOWN" : "FLAT",
        events: c.events,
        winEvents: c.winEvents,
        lossEvents: c.lossEvents,
        orders: c.orders,
        buyCount: c.buyCount,
        sellCount: c.sellCount,
        wins: c.wins,
        losses: c.losses,
        winRate: c.events ? Number(((c.winEvents / c.events) * 100).toFixed(1)) : 0,
        grossProfit: Number(c.grossProfit.toFixed(2)),
        grossLoss: Number(c.grossLoss.toFixed(2)),
        netProfit: Number(c.netProfit.toFixed(2)),
        absNet: Number(Math.abs(c.netProfit).toFixed(2)),
        avgEventNet: c.events ? Number((c.netProfit / c.events).toFixed(2)) : 0,
        avgOrderNet: c.orders ? Number((c.netProfit / c.orders).toFixed(2)) : 0,
        maxStepUp: Number(c.maxStepUp.toFixed(2)),
        maxStepDown: Number(c.maxStepDown.toFixed(2)),
        topComment: topCmt ? `${topCmt[0]} (${topCmt[1] >= 0 ? "+" : ""}$${topCmt[1].toFixed(2)})` : "-",
        sampleReasons: Array.from(c.sampleReasons).join(" | ")
      };
    })
    .sort((a, b) => Math.abs(b.netProfit) - Math.abs(a.netProfit));

  return {
    closeCategoryStats,
    equityStepLedger: steps.slice(-2500),
    equityStepSummary: {
      totalSteps: steps.length,
      upSteps,
      downSteps,
      flatSteps,
      majorUpSteps,
      majorDownSteps,
      startBal,
      endBal,
      startEq,
      endEq,
      maxEq: Number.isFinite(maxEq) && maxEq !== -Infinity ? maxEq : null,
      minEq: Number.isFinite(minEq) && minEq !== Infinity ? minEq : null,
      biggestStepUp,
      biggestStepDown
    }
  };
}

function parseOrderCsvText(text, desc) {
  const lines = text.split(/\r?\n/);
  if (lines.length < 2) return [];
  const header = parseCsvLine(lines[0]).map(h => h.trim());
  const idx = Object.create(null);
  for (let i = 0; i < header.length; i++) idx[header[i]] = i;

  const orders = [];
  for (let i = 1; i < lines.length; i++) {
    const line = lines[i].trim();
    if (!line) continue;
    const cols = parseCsvLine(line);
    const get = name => {
      const p = idx[name];
      return p !== undefined && p < cols.length ? cols[p].trim() : "";
    };
    const ticket = Number(get("Ticket"));
    if (!Number.isFinite(ticket) || ticket <= 0) continue;
    const parentTicket = Number(get("ParentTicket")) || 0;
    const openTime = get("OpenTime");
    const closeTime = get("CloseTime");
    const openMsSrv = parseMt4TimestampMs(openTime);
    const closeMsSrv = parseMt4TimestampMs(closeTime);
    const openMsGst = Number.isFinite(openMsSrv) ? openMsSrv + GST_OFFSET_MS : NaN;
    const closeMsGst = Number.isFinite(closeMsSrv) ? closeMsSrv + GST_OFFSET_MS : NaN;
    const openPrice = Number(get("OpenPrice")) || 0;
    const closePrice = Number(get("ClosePrice")) || 0;
    const sl = Number(get("StopLoss")) || 0;
    const tp = Number(get("TakeProfit")) || 0;
    const netProfit = Number(get("NetProfitUSD")) || 0;
    const lots = Number(get("Lots")) || 0;
    const orderComment = get("OrderComment");
    const normalizedComment = normalizeCommentLabel(orderComment);
    const partialRef = extractPartialRef(orderComment);
    const outcome = get("Outcome");
    const rescuedFlag = get("WasLossInBasketNetWin").toUpperCase() === "YES" || outcome === "BASKET_NET_WIN";
    const createCaller = get("CreateCaller");
    const createReason = get("CreateReason");
    const initialSL = Number(get("InitialSL")) || 0;
    const initialTP = Number(get("InitialTP")) || 0;
    const modCount = Number(get("ModCount")) || 0;
    const lastModifyCaller = get("LastModifyCaller");
    const lastModifyReason = get("LastModifyReason");
    const lifecycleNote = get("LifecycleNote");

    orders.push({
      ticket,
      parentTicket,
      env: desc.env,
      runId: desc.runId,
      account: desc.account,
      magic: desc.magic,
      sourceFile: desc.path,
      fileDate: desc.fileDate,
      symbol: get("Symbol"),
      type: get("Type").toUpperCase(),
      lots,
      openTimeSrv: Number.isFinite(openMsSrv) ? formatUtcTime(openMsSrv) : openTime,
      closeTimeSrv: Number.isFinite(closeMsSrv) ? formatUtcTime(closeMsSrv) : closeTime,
      openTimeGst: Number.isFinite(openMsGst) ? formatUtcTime(openMsGst) : "",
      closeTimeGst: Number.isFinite(closeMsGst) ? formatUtcTime(closeMsGst) : "",
      openDateSrv: Number.isFinite(openMsSrv) ? formatUtcDate(openMsSrv) : "",
      closeDateSrv: Number.isFinite(closeMsSrv) ? formatUtcDate(closeMsSrv) : "",
      openDateGst: Number.isFinite(openMsGst) ? formatUtcDate(openMsGst) : "",
      closeDateGst: Number.isFinite(closeMsGst) ? formatUtcDate(closeMsGst) : "",
      openHourSrv: Number.isFinite(openMsSrv) ? getHourFromMs(openMsSrv) : "00",
      closeHourSrv: Number.isFinite(closeMsSrv) ? getHourFromMs(closeMsSrv) : "00",
      openHourGst: Number.isFinite(openMsGst) ? getHourFromMs(openMsGst) : "00",
      closeHourGst: Number.isFinite(closeMsGst) ? getHourFromMs(closeMsGst) : "00",
      openMsSrv,
      closeMsSrv,
      openMsGst,
      closeMsGst,
      openPrice,
      closePrice,
      durationMin: Number(get("DurationMin")) || 0,
      netProfit,
      accountCumNet: Number(get("CumulativeAccountNetUSD")) || 0,
      closingFunction: get("ClosingFunction") || "OTHER_LOGIC_CLOSE",
      functionCumNet: Number(get("FunctionCumulativeNetUSD")) || 0,
      outcome: outcome || (netProfit > 0.05 ? "PROFIT_WIN" : netProfit < -0.05 ? "LOSS" : "BREAKEVEN"),
      methodName: get("MethodName") || "OTHER",
      exitReason: get("ExitReason") || "",
      lossReason: get("LossReasonWithinTick") || "",
      rescuedInBasket: rescuedFlag,
      sl,
      tp,
      slGapPrice: sl > 0 && openPrice > 0 ? Math.abs(openPrice - sl) : 0,
      tpGapPrice: tp > 0 && openPrice > 0 ? Math.abs(tp - openPrice) : 0,
      openEmaDist: Number(get("OpenEmaDist")) || 0,
      closeEmaDist: Number(get("CloseEmaDist")) || 0,
      emaDirClose: Number(get("EmaDirClose")) || 0,
      emaFlipElapsedMin: Number(get("EmaFlipElapsedMin")) || 0,
      orderComment,
      cleanComment: stripBrokerCommentSuffix(orderComment),
      normalizedComment,
      commentFamily: classifyCommentFamily(normalizedComment),
      partialRef,
      oscRangeUSD: Number(get("OscillationRangeUSD")) || 0,
      oscRegime: get("OscillationRegime") || "",
      createCaller,
      createReason,
      initialSL,
      initialTP,
      modCount,
      lastModifyCaller,
      lastModifyReason,
      lifecycleNote
    });
  }
  return orders;
}

function parseKvSegments(text) {
  const kv = Object.create(null);
  const parts = String(text || "").split(" | ");
  for (const part of parts) {
    const eq = part.indexOf("=");
    if (eq > 0) {
      const k = part.slice(0, eq).trim();
      const v = part.slice(eq + 1).trim();
      if (!(k in kv)) kv[k] = v;
    }
  }
  return kv;
}

function parseEaLogText(text, desc) {
  const lines = text.split(/\r?\n/);
  const sessions = [];
  const placements = [];
  const openings = [];
  const modifications = [];
  const partialCloses = [];
  const deletions = [];
  const closedLogs = [];
  const blockedEvents = [];
  const errorEvents = [];
  const protectionEvents = [];

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (!line || line[0] !== "[") continue;
    const hm = line.match(/^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}) GST \| Srv (\d{2}:\d{2}:\d{2})\]\s+\[([^\]]+)\]\s+\[([^\]]+)\]\s+\[([^\]]+)\]\s*(.*)$/);
    if (!hm) continue;

    const timeGstStr = hm[1];
    const srvClock = hm[2];
    const envTag = hm[3];
    const level = hm[4];
    const tag = hm[5];
    const body = hm[6] || "";

    const gstMs = parseMt4TimestampMs(timeGstStr);
    const srvMs = Number.isFinite(gstMs) ? gstMs - GST_OFFSET_MS : NaN;
    const dateGst = timeGstStr.slice(0, 10);
    const hourGst = timeGstStr.slice(11, 13);
    const dateSrv = Number.isFinite(srvMs) ? formatUtcDate(srvMs) : dateGst;
    const hourSrv = srvClock.slice(0, 2);
    const timeSrvStr = `${dateSrv} ${srvClock}`;

    if (tag === "SESSION_START" || tag === "DAILY_ROLLOVER" || tag === "SESSION_END") {
      const kv = parseKvSegments(body);
      sessions.push({
        type: tag,
        env: envTag,
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        msGst: gstMs,
        version: kv.Version || "",
        symbol: kv.Symbol || "",
        period: kv.Period || "",
        magic: kv.Magic || "",
        balance: kv.Bal || "",
        equity: kv.Eq || "",
        reason: kv.Reason || "",
        openOrds: kv.OpenOrds || "",
        raw: body
      });
      continue;
    }

    if (tag === "ACCOUNT") {
      const kv = parseKvSegments(body);
      sessions.push({
        type: "ACCOUNT",
        env: envTag,
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        msGst: gstMs,
        account: (kv.Acc || "").replace("#", ""),
        broker: kv.Broker || "",
        server: kv.Server || "",
        balance: kv.Bal || "",
        equity: kv.Eq || "",
        raw: body
      });
      continue;
    }

    if (tag === "ORDER_PLACED" || tag === "ORDER_OPENED") {
      const kv = parseKvSegments(body);
      const tm = body.match(/#(\d+)\s+(BUY|SELL)\s+([\d.]+)L/i);
      const ticket = tm ? Number(tm[1]) : 0;
      const item = {
        tag,
        runId: desc.runId,
        ticket,
        dir: tm ? tm[2].toUpperCase() : "",
        lots: tm ? Number(tm[3]) : 0,
        orderType: kv.Type || "",
        method: kv.Method || "",
        reason: kv.Reason || "",
        caller: kv.Caller || "",
        why: kv.Why || kv.Reason || "",
        price: Number(kv.Price) || 0,
        sl: Number(kv.SL) || 0,
        tp: Number(kv.TP) || 0,
        trigger: kv.Trigger || "",
        emaDir: kv.EMADir || "",
        emaDist: kv.EMADist || "",
        angle30: kv.Angle30 || "",
        sslDir: kv.SSLDir || "",
        bal: kv.Bal || "",
        eq: kv.Eq || "",
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        hourGst,
        hourSrv,
        msGst: gstMs,
        msSrv: srvMs,
        sourceFile: desc.path,
        raw: body
      };
      if (tag === "ORDER_PLACED") placements.push(item);
      else openings.push(item);
      continue;
    }

    if (tag === "ORDER_MODIFIED") {
      const kv = parseKvSegments(body);
      const tm = body.match(/#(\d+)\s+(BUY|SELL)\s+([\d.]+)L/i);
      const ticket = tm ? Number(tm[1]) : 0;
      const splitArrow = raw => {
        if (!raw) return ["", ""];
        const pts = String(raw).split("->").map(s => s.trim());
        const right = pts[1] !== undefined ? pts[1].replace(/^New(?:SL|TP|Open)=/i, "").trim() : "";
        return [pts[0] || "", right];
      };
      const [oldSL, newSL] = splitArrow(kv.OldSL);
      const [oldTP, newTP] = splitArrow(kv.OldTP);
      const [oldOpen, newOpen] = splitArrow(kv.OldOpen);
      modifications.push({
        runId: desc.runId,
        ticket,
        dir: tm ? tm[2].toUpperCase() : "",
        lots: tm ? Number(tm[3]) : 0,
        orderType: kv.Type || "",
        step: Number((kv.Step || "").replace("#", "")) || 0,
        caller: kv.Caller || "",
        why: kv.Why || "",
        oldSL: Number(oldSL) || 0,
        newSL: Number(newSL) || 0,
        oldTP: Number(oldTP) || 0,
        newTP: Number(newTP) || 0,
        oldOpen: Number(oldOpen) || 0,
        newOpen: Number(newOpen) || 0,
        livePx: Number(kv.LivePx) || 0,
        floatPL: kv.FloatPL || "",
        emaDir: kv.EMADir || "",
        emaDist: kv.EMADist || "",
        angle30: kv.Angle30 || "",
        comment: kv.Cmt || "",
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        hourGst,
        hourSrv,
        msGst: gstMs,
        msSrv: srvMs,
        sourceFile: desc.path,
        raw: body
      });
      continue;
    }

    if (tag === "ORDER_PARTIAL_CLOSE") {
      const kv = parseKvSegments(body);
      const tm = body.match(/#(\d+)\s+(BUY|SELL|ORDER)\s+/i);
      const ticket = tm ? Number(tm[1]) : 0;
      const closedM = body.match(/\bClosed=([\d.]+)L?/i);
      const origM = body.match(/\bOrig=([\d.]+)L?/i);
      const childM = body.match(/\bChild=#(\d+)/i);
      const remM = body.match(/\bRemLots=([\d.]+)L?/i);
      const atM = body.match(/@\s*([\d.]+)/);
      partialCloses.push({
        runId: desc.runId,
        ticket,
        dir: tm ? tm[2].toUpperCase() : "",
        closedLots: closedM ? Number(closedM[1]) : 0,
        origLots: origM ? Number(origM[1]) : 0,
        childTicket: childM ? Number(childM[1]) : 0,
        remLots: remM ? Number(remM[1]) : 0,
        closePrice: atM ? Number(atM[1]) : 0,
        estPL: kv.EstPL || "",
        caller: kv.Caller || "",
        why: kv.Why || "",
        emaDir: kv.EMADir || "",
        emaDist: kv.EMADist || "",
        angle30: kv.Angle30 || "",
        comment: kv.Cmt || "",
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        hourGst,
        hourSrv,
        msGst: gstMs,
        msSrv: srvMs,
        sourceFile: desc.path,
        raw: body
      });
      continue;
    }

    if (tag === "ORDER_DELETED") {
      const kv = parseKvSegments(body);
      const tm = body.match(/#(\d+)\s+(BUY|SELL)\s+([\d.]+)L/i);
      const ticket = tm ? Number(tm[1]) : 0;
      deletions.push({
        runId: desc.runId,
        ticket,
        dir: tm ? tm[2].toUpperCase() : "",
        lots: tm ? Number(tm[3]) : 0,
        orderType: kv.Type || "",
        price: Number(kv.Price) || 0,
        sl: Number(kv.SL) || 0,
        tp: Number(kv.TP) || 0,
        createCaller: kv.CreateCaller || "",
        createWhy: kv.CreateWhy || "",
        caller: kv.Caller || "",
        why: kv.Why || "",
        emaDir: kv.EMADir || "",
        emaDist: kv.EMADist || "",
        bal: kv.Bal || "",
        eq: kv.Eq || "",
        comment: kv.Cmt || "",
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        hourGst,
        hourSrv,
        msGst: gstMs,
        msSrv: srvMs,
        sourceFile: desc.path,
        raw: body
      });
      continue;
    }

    if (tag === "ORDER_CLOSED") {
      const kv = parseKvSegments(body);
      const { balNum, eqNum } = parseLogBalEq(body);
      const tm = body.match(/#(\d+)\s+(BUY|SELL)\s+([\d.]+)L/i);
      const netM = (kv.Net || "").match(/([+-]?\$?[\d.]+)/);
      const outM = body.match(/\[([A-Z_]+)\]/);
      const ticket = tm ? Number(tm[1]) : 0;
      closedLogs.push({
        runId: desc.runId,
        ticket,
        dir: tm ? tm[2].toUpperCase() : "",
        lots: tm ? Number(tm[3]) : 0,
        open: Number(kv.Open) || 0,
        close: Number(kv.Close) || 0,
        netRaw: netM ? netM[1] : "",
        outcome: outM ? outM[1] : "",
        strat: kv.Strat || "",
        method: kv.Method || kv.Strat || "",
        closingFunction: kv.ClosingFunction || "",
        caller: kv.Caller || "",
        reason: kv.Reason || "",
        mods: Number(kv.Mods) || 0,
        lastMod: kv.LastMod || "",
        createBy: kv.CreateBy || "",
        bal: balNum != null ? `$${balNum.toFixed(2)}` : (kv.Bal || ""),
        eq: eqNum != null ? `$${eqNum.toFixed(2)}` : (kv.Eq || ""),
        balNum,
        eqNum,
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        hourGst,
        hourSrv,
        msGst: gstMs,
        msSrv: srvMs,
        sourceFile: desc.path,
        raw: body
      });
      continue;
    }

    if (tag === "ORDER_BLOCKED") {
      const parts = body.split(" | ");
      const headline = parts[0] ? parts[0].trim() : "ORDER_BLOCKED";
      const typeM = body.match(/\|\s*Type=([^|]+)/);
      const methodM = body.match(/\|\s*Method=([^|]+)/);
      const gateM = body.match(/\|\s*Gate=(.+?)(?:\s*\|\s*Reason=|$)/);
      const reasonM = body.match(/\|\s*Reason=(.+)$/);
      const dir = body.match(/\bType=(BUY|SELL)/i)?.[1]?.toUpperCase() || (headline.includes("BUY") ? "BUY" : headline.includes("SELL") ? "SELL" : "UNKNOWN");
      const gate = gateM ? gateM[1].trim() : headline;
      const reason = reasonM ? reasonM[1].trim() : body;
      const angleM = reason.match(/Angle=([+-]?[\d.]+)/i);
      const emaDistM = reason.match(/EMA distance=([\d.]+)/i);

      blockedEvents.push({
        runId: desc.runId,
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        hourGst,
        hourSrv,
        msGst: gstMs,
        msSrv: srvMs,
        headline,
        direction: dir,
        orderType: typeM ? typeM[1].trim() : "",
        method: methodM ? methodM[1].trim() : "",
        gate,
        reason,
        angle: angleM ? Number(angleM[1]) : null,
        emaDist: emaDistM ? Number(emaDistM[1]) : null,
        sourceFile: desc.path
      });
      continue;
    }

    if (level === "ERROR" || tag.startsWith("Err=")) {
      const errM = tag.match(/^Err=(-?\d+):\s*(.*)$/);
      const kv = parseKvSegments(body);
      const tktM = (kv.Ticket || "").match(/#?(\d+)/);
      const callerM = body.match(/Caller=([^|]+)/);
      errorEvents.push({
        runId: desc.runId,
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        hourGst,
        hourSrv,
        msGst: gstMs,
        msSrv: srvMs,
        errCode: errM ? Number(errM[1]) : -1,
        errDesc: errM ? errM[2].trim() : tag,
        op: kv.Op || body.split(" | ")[0] || "",
        ticket: tktM ? Number(tktM[1]) : 0,
        bid: kv.Bid || "",
        ask: kv.Ask || "",
        bal: kv.Bal || "",
        eq: kv.Eq || "",
        caller: callerM ? callerM[1].trim() : "",
        details: kv.Details || body,
        sourceFile: desc.path
      });
      continue;
    }

    if (
      tag === "DAILY_EQUITY_TARGET_HIT" ||
      tag === "DAILY_EQUITY_STEP_HIT" ||
      tag === "DAILY_EQUITY_RESUMED_STEP_HIT" ||
      tag === "DAILY_EQUITY_RETRACE_STOP" ||
      tag === "DAILY_EQUITY_RESUMED_RETRACE_STOP" ||
      tag === "DAILY_EQUITY_MAX_LOSS_CUT" ||
      tag === "EQ_ABOVE_BAL_PROFIT_COLLECT" ||
      tag === "DAY_PROFIT_SPIKE_PAUSE" ||
      tag === "DAY_PROFIT_SPIKE_RESUME" ||
      tag === "DAY_PROFIT_SPIKE_OPP_LOSS" ||
      tag === "DEEP_DD_SHIELD" ||
      tag === "EQ_SEP_PROTECT" ||
      tag === "RESUME_DAY_TRADING" ||
      tag === "MANUAL_PAUSE" ||
      tag === "TRADING_PAUSED" ||
      tag === "TRADING_RESUMED" ||
      tag === "ORDER_SEND_FAILED"
    ) {
      const multM = body.match(/Mult=(\d+)/i);
      const baseM = body.match(/Base=\$?([\d.]+)/i);
      const targetM = body.match(/NewTarget=\$?([\d.]+)/i);
      const deltaM = body.match(/SpikeDelta=([+-]?[\d.]+)/i);
      const curEqM = body.match(/(?:CurEq|Eq|Equity)=\$?([\d.]+)/i);
      const balM = body.match(/(?:Bal|Balance)=\$?([\d.]+)/i);
      protectionEvents.push({
        tag,
        level,
        timeGst: timeGstStr,
        timeSrv: timeSrvStr,
        dateGst,
        dateSrv,
        hourGst,
        hourSrv,
        msGst: gstMs,
        msSrv: srvMs,
        multiplier: multM ? Number(multM[1]) : null,
        baseUSD: baseM ? Number(baseM[1]) : null,
        targetUSD: targetM ? Number(targetM[1]) : null,
        spikeDeltaUSD: deltaM ? Number(deltaM[1]) : null,
        equityUSD: curEqM ? Number(curEqM[1]) : null,
        balanceUSD: balM ? Number(balM[1]) : null,
        message: body,
        sourceFile: desc.path
      });
    }
  }

  return {
    sessions,
    placements,
    openings,
    modifications,
    partialCloses,
    deletions,
    closedLogs,
    blockedEvents,
    errorEvents,
    protectionEvents
  };
}

class ReportEngine {
  constructor(terminalRoot, localRoots) {
    this.terminalRoot = terminalRoot;
    this.localRoots = localRoots;
    this.envParsedCache = new Map();
    this.testerParsedCache = new Map();
    this.filesCache = { ts: 0, files: [] };
    this.filesScanPromise = null;
    this.envFilesCache = new Map();
    this.metaCache = { ts: 0, data: null };
    this.metaPromise = null;
    this.compareRowCache = new Map();
    this.versionPeekCache = new Map();
    this.FILES_CACHE_TTL_MS = 30000;
    this.ENV_FILES_CACHE_TTL_MS = 5000;
    this.META_CACHE_TTL_MS = 30000;
  }

  invalidateEnv(env) {
    const targetEnv = String(env || "").toUpperCase();
    if (!targetEnv || targetEnv === "ALL") {
      this.envFilesCache.clear();
      this.filesCache = { ts: 0, files: [] };
      this.metaCache = { ts: 0, data: null };
      this.compareRowCache.clear();
      return;
    }
    this.envFilesCache.delete(targetEnv);
    for (const k of Array.from(this.compareRowCache.keys())) {
      if (k.startsWith(`${targetEnv}|`)) this.compareRowCache.delete(k);
    }
    if (targetEnv === "TESTER") {
      this.filesCache = { ts: 0, files: [] };
      this.metaCache = { ts: 0, data: null };
    }
  }

  async getEnvFiles(env, force = false) {
    const targetEnv = String(env || "").toUpperCase();
    if (targetEnv !== "LIVE" && targetEnv !== "DEMO") {
      return this.getFiles(force);
    }
    const now = Date.now();
    const cached = this.envFilesCache.get(targetEnv);
    if (!force && cached && cached.files && (now - cached.ts) < this.ENV_FILES_CACHE_TTL_MS) {
      return cached.files;
    }
    if (cached && cached.promise) return cached.promise;
    const promise = listEnvFiles(this.terminalRoot, this.localRoots, targetEnv)
      .then(files => {
        this.envFilesCache.set(targetEnv, { ts: Date.now(), files, promise: null });
        return files;
      })
      .catch(err => {
        const prev = this.envFilesCache.get(targetEnv);
        if (prev && prev.promise === promise) this.envFilesCache.delete(targetEnv);
        throw err;
      });
    this.envFilesCache.set(targetEnv, { ts: cached ? cached.ts : 0, files: cached ? cached.files : null, promise });
    return promise;
  }

  async getFiles(force = false) {
    const now = Date.now();
    if (!force && this.filesCache.files.length > 0 && (now - this.filesCache.ts) < this.FILES_CACHE_TTL_MS) {
      return this.filesCache.files;
    }
    if (this.filesScanPromise) return this.filesScanPromise;
    this.filesScanPromise = listCanonicalFiles(this.terminalRoot, this.localRoots)
      .then(files => {
        this.filesCache = { ts: Date.now(), files };
        this.filesScanPromise = null;
        return files;
      })
      .catch(err => {
        this.filesScanPromise = null;
        throw err;
      });
    return this.filesScanPromise;
  }

  async readParsedFile(desc) {
    const isTester = desc.env === "TESTER";
    const cache = isTester ? this.testerParsedCache : this.envParsedCache;
    const cached = cache.get(desc.realPath);
    if (cached && cached.mtimeMs === desc.lastModified && cached.size === desc.size) {
      return cached.data;
    }
    const text = await fs.readFile(desc.realPath, "utf8");
    let data;
    if (desc.kind === "orders_csv") data = parseOrderCsvText(text, desc);
    else if (desc.kind === "ea_log") data = parseEaLogText(text, desc);
    else data = text;

    const maxEntries = isTester ? 2000 : 1200;
    if (cache.size > maxEntries) {
      const oldestKey = cache.keys().next().value;
      cache.delete(oldestKey);
    }
    cache.set(desc.realPath, { mtimeMs: desc.lastModified, size: desc.size, data });
    return data;
  }

  async getReportMeta(force = false) {
    const now = Date.now();
    if (!force && this.metaCache.data && (now - this.metaCache.ts) < this.META_CACHE_TTL_MS) {
      return this.metaCache.data;
    }
    if (!force && this.metaPromise) return this.metaPromise;
    const promise = this._computeReportMeta(force)
      .then(meta => {
        this.metaCache = { ts: Date.now(), data: meta };
        if (this.metaPromise === promise) this.metaPromise = null;
        return meta;
      })
      .catch(err => {
        if (this.metaPromise === promise) this.metaPromise = null;
        throw err;
      });
    this.metaPromise = promise;
    return promise;
  }

  async _computeReportMeta(force = false) {
    const files = await this.getFiles(force);
    const envCounts = { TESTER: 0, DEMO: 0, LIVE: 0, TERMINAL_LOG: 0 };
    const testerRunsMap = new Map();
    const accounts = { TESTER: new Set(), DEMO: new Set(), LIVE: new Set() };
    const magics = { TESTER: new Set(), DEMO: new Set(), LIVE: new Set() };
    const dateBounds = {
      TESTER: { min: "", max: "" },
      DEMO: { min: "", max: "" },
      LIVE: { min: "", max: "" }
    };

    for (const f of files) {
      if (f.env in envCounts) envCounts[f.env]++;
      if (f.env === "TESTER" || f.env === "DEMO" || f.env === "LIVE") {
        if (f.account) accounts[f.env].add(f.account);
        if (f.magic) magics[f.env].add(f.magic);
        if (f.fileDate) {
          const b = dateBounds[f.env];
          if (!b.min || f.fileDate < b.min) b.min = f.fileDate;
          if (!b.max || f.fileDate > b.max) b.max = f.fileDate;
        }
      }
      if (f.env === "TESTER" && (f.kind === "orders_csv" || f.kind === "ea_log")) {
        if (!testerRunsMap.has(f.runId)) {
          const seqM = f.runId.match(/_(\d+)$/);
          testerRunsMap.set(f.runId, {
            runId: f.runId,
            shortId: seqM ? seqM[1] : f.runId,
            label: f.runLabel || f.runId,
            account: f.account,
            magic: f.magic,
            testStartDate: f.testStartDate || f.fileDate,
            currentRunDate: f.currentRunDate || "",
            runTime: f.runTime || "",
            minDate: f.fileDate,
            maxDate: f.fileDate,
            lastModified: f.lastModified,
            csvBytes: 0,
            logBytes: 0,
            fileCount: 0,
            hasOrders: false,
            firstLogPath: "",
            firstLogDate: "",
            firstLogMtime: 0,
            version: "",
            shortVersion: ""
          });
        }
        const run = testerRunsMap.get(f.runId);
        run.fileCount++;
        if (f.lastModified > run.lastModified) run.lastModified = f.lastModified;
        if (f.fileDate && (!run.minDate || f.fileDate < run.minDate)) run.minDate = f.fileDate;
        if (f.fileDate && (!run.maxDate || f.fileDate > run.maxDate)) run.maxDate = f.fileDate;
        if (f.kind === "orders_csv") {
          run.csvBytes += f.size;
          if (f.size > 380) run.hasOrders = true;
        }
        if (f.kind === "ea_log") {
          run.logBytes += f.size;
          if (!run.firstLogPath || (f.fileDate && f.fileDate < run.firstLogDate)) {
            run.firstLogPath = f.realPath;
            run.firstLogDate = f.fileDate || "9999-99-99";
            run.firstLogMtime = f.lastModified || 0;
          }
        }
      }
    }

    if (!this.versionPeekCache) this.versionPeekCache = new Map();
    const runsArr = Array.from(testerRunsMap.values());
    await mapWithConcurrency(runsArr, 16, async run => {
      if (run.firstLogPath) {
        const cacheKey = `${run.firstLogPath}|${run.firstLogMtime}`;
        let ver = this.versionPeekCache.get(cacheKey);
        if (ver === undefined) {
          ver = await peekLogVersionHeader(run.firstLogPath);
          this.versionPeekCache.set(cacheKey, ver);
        }
        run.version = ver;
        run.shortVersion = extractShortVersion(ver);
      }
      delete run.firstLogPath;
      delete run.firstLogDate;
      delete run.firstLogMtime;
    });

    const testerRuns = Array.from(testerRunsMap.values()).sort((a, b) => {
      const da = `${a.currentRunDate || "0000-00-00"} ${a.runTime || "00:00:00"}`;
      const db = `${b.currentRunDate || "0000-00-00"} ${b.runTime || "00:00:00"}`;
      if (db !== da) return db.localeCompare(da);
      return (b.lastModified || 0) - (a.lastModified || 0);
    });
    const latestRealRun = testerRuns.find(r => r.csvBytes > 0 || r.logBytes > 0) || testerRuns[0];
    const defaultTesterRun = latestRealRun?.runId || "__ALL__";
    const testerExecDates = Array.from(new Set(testerRuns.map(r => r.currentRunDate).filter(Boolean))).sort((a, b) => b.localeCompare(a));
    const testerStartDates = Array.from(new Set(testerRuns.map(r => r.testStartDate).filter(Boolean))).sort((a, b) => b.localeCompare(a));

    return {
      envCounts,
      testerRuns,
      defaultTesterRun,
      testerExecDates,
      testerStartDates,
      accounts: {
        TESTER: Array.from(accounts.TESTER),
        DEMO: Array.from(accounts.DEMO),
        LIVE: Array.from(accounts.LIVE)
      },
      magics: {
        TESTER: Array.from(magics.TESTER),
        DEMO: Array.from(magics.DEMO),
        LIVE: Array.from(magics.LIVE)
      },
      dateBounds
    };
  }

  async loadEnvironmentBundle(env, runId) {
    const targetEnv = String(env || "").toUpperCase();
    const envFiles = (targetEnv === "LIVE" || targetEnv === "DEMO")
      ? await this.getEnvFiles(targetEnv)
      : (await this.getFiles()).filter(f => f.env === targetEnv);
    let selectedFiles = envFiles;

    if (targetEnv === "TESTER" && runId && runId !== "__ALL__") {
      selectedFiles = envFiles.filter(f => f.runId === runId);
    }

    const csvFiles = selectedFiles.filter(f => f.kind === "orders_csv");
    const logFiles = selectedFiles.filter(f => f.kind === "ea_log");

    const parsedCsvs = await Promise.all(csvFiles.map(f => this.readParsedFile(f)));
    const parsedLogs = await Promise.all(logFiles.map(f => this.readParsedFile(f)));

    const placementByTicket = new Map();
    const openingByTicket = new Map();
    const modificationsByTicket = new Map();
    const partialClosesByTicket = new Map();
    const deletionByTicket = new Map();
    const closeLogByTicket = new Map();
    const errorsByTicket = new Map();
    const allBlocked = [];
    const allErrors = [];
    const allProtections = [];
    const allSessions = [];
    const allModifications = [];
    const allPartialCloses = [];
    const allDeletions = [];

    for (const log of parsedLogs) {
      for (const s of log.sessions) allSessions.push(s);
      for (const p of log.placements) if (p.ticket > 0) placementByTicket.set(`${p.runId}|${p.ticket}`, p);
      for (const o of log.openings) if (o.ticket > 0) openingByTicket.set(`${o.runId}|${o.ticket}`, o);
      for (const m of (log.modifications || [])) {
        allModifications.push(m);
        if (m.ticket > 0) {
          const mk = `${m.runId}|${m.ticket}`;
          if (!modificationsByTicket.has(mk)) modificationsByTicket.set(mk, []);
          modificationsByTicket.get(mk).push(m);
        }
      }
      for (const pc of (log.partialCloses || [])) {
        allPartialCloses.push(pc);
        if (pc.ticket > 0) {
          const pk1 = `${pc.runId}|${pc.ticket}`;
          if (!partialClosesByTicket.has(pk1)) partialClosesByTicket.set(pk1, []);
          partialClosesByTicket.get(pk1).push(pc);
        }
        if (pc.childTicket > 0) {
          const pk2 = `${pc.runId}|${pc.childTicket}`;
          if (!partialClosesByTicket.has(pk2)) partialClosesByTicket.set(pk2, []);
          partialClosesByTicket.get(pk2).push(pc);
        }
      }
      for (const d of (log.deletions || [])) {
        allDeletions.push(d);
        if (d.ticket > 0) deletionByTicket.set(`${d.runId}|${d.ticket}`, d);
      }
      for (const c of log.closedLogs) if (c.ticket > 0) closeLogByTicket.set(`${c.runId}|${c.ticket}`, c);
      for (const b of log.blockedEvents) allBlocked.push(b);
      for (const e of log.errorEvents) {
        allErrors.push(e);
        if (e.ticket > 0) {
          const ek = `${e.runId}|${e.ticket}`;
          if (!errorsByTicket.has(ek)) errorsByTicket.set(ek, []);
          errorsByTicket.get(ek).push(e);
        }
      }
      for (const pr of log.protectionEvents) allProtections.push(pr);
    }

    // Deduplicate identical ticket rows if spanning rollover files within same runId
    const orderByTicket = new Map();
    for (const rows of parsedCsvs) {
      for (const r of rows) {
        const rk = `${r.runId}|${r.ticket}`;
        const prev = orderByTicket.get(rk);
        if (!prev || r.closeMsSrv >= prev.closeMsSrv) {
          orderByTicket.set(rk, r);
        }
      }
    }

    const orders = Array.from(orderByTicket.values());
    orders.sort((a, b) => (a.closeMsSrv - b.closeMsSrv) || (a.ticket - b.ticket));

    const resolveRoot = (order) => {
      let cur = order;
      const seen = new Set([`${cur.runId}|${cur.ticket}`]);
      while (cur) {
        let nextParentId = 0;
        if (cur.parentTicket > 0 && cur.parentTicket !== cur.ticket) nextParentId = cur.parentTicket;
        else if (cur.partialRef && cur.partialRef.kind === "from") nextParentId = cur.partialRef.ticket;
        if (!nextParentId) break;
        const pk = `${cur.runId}|${nextParentId}`;
        if (seen.has(pk)) break;
        seen.add(pk);
        const parentOrd = orderByTicket.get(pk);
        if (parentOrd) {
          cur = parentOrd;
        } else {
          const pOpen = openingByTicket.get(pk) || placementByTicket.get(pk);
          return {
            rootTicket: nextParentId,
            rootComment: pOpen && pOpen.method ? normalizeCommentLabel(pOpen.method) : cur.normalizedComment
          };
        }
      }
      if (cur.partialRef) {
        const ck = `${cur.runId}|${cur.ticket}`;
        const oOpen = openingByTicket.get(ck) || placementByTicket.get(ck);
        if (oOpen && oOpen.method && !/^to |^from /i.test(oOpen.method)) {
          return { rootTicket: cur.ticket, rootComment: normalizeCommentLabel(oOpen.method) };
        }
      }
      return { rootTicket: cur.ticket, rootComment: cur.normalizedComment };
    };

    for (const o of orders) {
      const ok = `${o.runId}|${o.ticket}`;
      const rootInfo = resolveRoot(o);
      const pl = placementByTicket.get(ok);
      const op = openingByTicket.get(ok);
      const mods = modificationsByTicket.get(ok) || [];
      const pcs = partialClosesByTicket.get(ok) || [];
      const cl = closeLogByTicket.get(ok);
      const tErrs = errorsByTicket.get(ok) || [];

      o.rootTicket = rootInfo.rootTicket;
      o.rootComment = rootInfo.rootComment;
      o.placementTimeGst = pl ? pl.timeGst : "";
      o.placementTimeSrv = pl ? pl.timeSrv : "";
      o.placementType = pl ? pl.orderType : (op ? op.orderType : o.type);
      o.placementMethod = (op && op.method) || (pl && pl.method) || o.cleanComment || o.methodName;
      o.placementReason = (pl && (pl.why || pl.reason)) || (op && (op.why || op.reason)) || o.createReason || o.cleanComment || o.methodName;
      o.createCaller = o.createCaller || (op && op.caller) || (pl && pl.caller) || (cl && cl.createBy) || "";
      o.createReason = o.createReason || (op && (op.why || op.reason)) || (pl && (pl.why || pl.reason)) || o.cleanComment || o.methodName;
      o.initialSL = o.initialSL || (pl ? pl.sl : (op ? op.sl : 0));
      o.initialTP = o.initialTP || (pl ? pl.tp : (op ? op.tp : 0));
      o.placementPrice = pl ? pl.price : (op ? op.price : o.openPrice);
      o.placementSL = o.initialSL;
      o.placementTP = o.initialTP;
      o.openTrigger = (op && op.trigger) || (pl ? "Pending order activated" : "Direct / logged open");
      o.openEmaDirLog = (op && op.emaDir) || (pl && pl.emaDir) || "";
      o.openEmaAngleLog = (op && op.angle30) || (pl && pl.angle30) || "";
      o.openSslDirLog = (op && op.sslDir) || (pl && pl.sslDir) || "";
      o.modifications = mods;
      o.modCount = Math.max(o.modCount || 0, mods.length);
      o.lastModifyCaller = o.lastModifyCaller || (mods.length ? mods[mods.length - 1].caller : (cl ? cl.lastMod : "")) || "";
      o.lastModifyReason = o.lastModifyReason || (mods.length ? mods[mods.length - 1].why : "") || "";
      o.partialCloses = pcs;
      o.closeCaller = (cl && cl.caller) || "";
      o.logCloseReason = cl ? cl.reason : "";
      const _openSrc = (op && op.bal) ? op : ((pl && pl.bal) ? pl : null);
      const _openBal = _openSrc && _openSrc.bal ? parseLogDollarValue(_openSrc.bal) : null;
      const _openEq  = _openSrc && _openSrc.eq  ? parseLogDollarValue(_openSrc.eq)  : null;
      o.openBalUSD = Number.isFinite(_openBal) ? _openBal : null;
      o.openEqUSD  = Number.isFinite(_openEq)  ? _openEq  : null;
      o.closeBalUSD = (cl && Number.isFinite(cl.balNum)) ? cl.balNum : null;
      o.closeEqUSD = (cl && Number.isFinite(cl.eqNum)) ? cl.eqNum : null;
      o.closeCategory = classifyCloseCategory(o);
      o.errorCount = tErrs.length;
      o.errors = tErrs;
    }

    return {
      env,
      runId: runId || "__ALL__",
      fileCount: selectedFiles.length,
      csvCount: csvFiles.length,
      logCount: logFiles.length,
      orders,
      allBlocked,
      allErrors,
      allProtections,
      allSessions,
      allPlacements: Array.from(placementByTicket.values()),
      allOpenings: Array.from(openingByTicket.values()),
      allModifications,
      allPartialCloses,
      allDeletions,
      allClosedLogs: Array.from(closeLogByTicket.values())
    };
  }

  assignComboGroups(orders, comboWindowSec = 2) {
    // Group within same runId & close window (default <= 2 seconds across adjacent closes)
    const windowMs = Math.max(0, Number(comboWindowSec) || 0) * 1000;
    const sorted = [...orders].sort((a, b) => (a.closeMsSrv - b.closeMsSrv) || (a.ticket - b.ticket));
    const exactCounts = new Map();
    for (const o of sorted) {
      const ek = `${o.runId}|${o.closeTimeSrv}`;
      exactCounts.set(ek, (exactCounts.get(ek) || 0) + 1);
    }

    const groups = [];
    let curGroup = null;
    for (const o of sorted) {
      const canMerge =
        curGroup &&
        curGroup.runId === o.runId &&
        Number.isFinite(o.closeMsSrv) &&
        Number.isFinite(curGroup.lastCloseMsSrv) &&
        o.closeMsSrv - curGroup.lastCloseMsSrv <= windowMs;

      if (!canMerge) {
        curGroup = {
          id: `G${groups.length + 1}`,
          runId: o.runId,
          firstCloseMsSrv: o.closeMsSrv,
          lastCloseMsSrv: o.closeMsSrv,
          firstCloseMsGst: o.closeMsGst,
          closeTimeSrv: o.closeTimeSrv,
          closeTimeGst: o.closeTimeGst,
          closeDateGst: o.closeDateGst,
          closeDateSrv: o.closeDateSrv,
          closeHourGst: o.closeHourGst,
          closeHourSrv: o.closeHourSrv,
          members: [o]
        };
        groups.push(curGroup);
      } else {
        curGroup.lastCloseMsSrv = o.closeMsSrv;
        curGroup.members.push(o);
      }
    }

    let runningComboCumAll = 0;
    let runningMultiComboCum = 0;
    for (const g of groups) {
      const size = g.members.length;
      const buyCount = g.members.filter(m => m.type === "BUY").length;
      const sellCount = g.members.filter(m => m.type === "SELL").length;
      const comboNet = g.members.reduce((sum, m) => sum + m.netProfit, 0);
      const outcome = comboNet > 0.05 ? "PROFIT" : comboNet < -0.05 ? "LOSS" : "BREAKEVEN";
      runningComboCumAll += comboNet;
      if (size >= 2) runningMultiComboCum += comboNet;

      const fnCounts = new Map();
      const reasonCounts = new Map();
      for (const m of g.members) {
        fnCounts.set(m.closingFunction, (fnCounts.get(m.closingFunction) || 0) + 1);
        const rShort = (m.exitReason || m.closingFunction).slice(0, 72);
        reasonCounts.set(rShort, (reasonCounts.get(rShort) || 0) + 1);
      }
      g.size = size;
      g.buyCount = buyCount;
      g.sellCount = sellCount;
      g.comboNet = Number(comboNet.toFixed(2));
      g.outcome = outcome;
      g.runningComboCumAll = Number(runningComboCumAll.toFixed(2));
      g.runningMultiComboCum = size >= 2 ? Number(runningMultiComboCum.toFixed(2)) : null;
      g.primaryClosingFn = Array.from(fnCounts.entries()).sort((a, b) => b[1] - a[1])[0]?.[0] || "";
      g.primaryExitReason = Array.from(reasonCounts.entries()).sort((a, b) => b[1] - a[1])[0]?.[0] || "";
      g.closingFns = Array.from(fnCounts.keys());

      for (const m of g.members) {
        m.comboGroupId = g.id;
        m.comboSize = size;
        m.exactSameSecCount = exactCounts.get(`${m.runId}|${m.closeTimeSrv}`) || 1;
        m.comboNet = g.comboNet;
        m.comboOutcome = outcome;
        m.comboCumAll = g.runningComboCumAll;
        m.comboMembersSummary = g.members.map(x => `#${x.ticket} ${x.type} ${x.lots.toFixed(2)} (${x.netProfit >= 0 ? "+" : ""}$${x.netProfit.toFixed(2)})`).join(", ");
      }
    }
    return groups;
  }

  async buildReport(params = {}) {
    const env = (params.env || "DEMO").toUpperCase();
    const tz = params.tz === "server" ? "server" : "gst";
    const dateBasis = params.dateBasis === "open" ? "open" : "close";
    const hourBasis = params.hourBasis === "close" ? "close" : "open";
    const comboWindowSec = params.comboWindowSec !== undefined ? Number(params.comboWindowSec) : 2;
    const groupByRootComment = params.groupByRootComment === "1" || params.groupByRootComment === "true";
    const isLite = params.lite === "1" || params.lite === "true";

    let runId = params.runId || "";
    if (env === "TESTER" && !runId) {
      const meta = await this.getReportMeta();
      runId = meta.defaultTesterRun;
    }

    const bundle = await this.loadEnvironmentBundle(env, env === "TESTER" ? runId : "");
    const allGroups = this.assignComboGroups(bundle.orders, comboWindowSec);

    const dateFrom = (params.dateFrom || "").trim();
    const dateTo = (params.dateTo || "").trim();
    const direction = (params.direction || "ALL").toUpperCase();
    const symbol = (params.symbol || "ALL").trim();
    const account = (params.account || "ALL").trim();
    const magic = (params.magic || "ALL").trim();
    const commentFilter = (params.comment || "ALL").trim();
    const methodFilter = (params.method || "ALL").trim();
    const closingFnFilter = (params.closingFn || "ALL").trim();
    const outcomeFilter = (params.outcome || "ALL").toUpperCase();
    const comboSizeFilter = (params.comboSize || "ALL").trim();
    const query = (params.search || "").trim().toLowerCase();

    const getOrderDate = o => {
      if (dateBasis === "open") return tz === "server" ? o.openDateSrv : o.openDateGst;
      return tz === "server" ? o.closeDateSrv : o.closeDateGst;
    };
    const getOrderHour = o => {
      if (hourBasis === "open") return tz === "server" ? o.openHourSrv : o.openHourGst;
      return tz === "server" ? o.closeHourSrv : o.closeHourGst;
    };
    const getEventDate = e => (tz === "server" ? e.dateSrv : e.dateGst);
    const getEventHour = e => (tz === "server" ? e.hourSrv : e.hourGst);

    const inDateWindow = d => {
      if (!d) return !dateFrom && !dateTo;
      if (dateFrom && d < dateFrom) return false;
      if (dateTo && d > dateTo) return false;
      return true;
    };

    const effectiveComment = o => (groupByRootComment ? o.rootComment : o.normalizedComment);

    const filterOrder = o => {
      const od = getOrderDate(o);
      if (!inDateWindow(od)) return false;
      if (direction !== "ALL" && o.type !== direction) return false;
      if (symbol !== "ALL" && symbol && o.symbol !== symbol) return false;
      if (account !== "ALL" && account && o.account !== account) return false;
      if (magic !== "ALL" && magic && o.magic !== magic) return false;
      if (commentFilter !== "ALL" && commentFilter && effectiveComment(o) !== commentFilter && o.normalizedComment !== commentFilter && o.orderComment !== commentFilter) return false;
      if (methodFilter !== "ALL" && methodFilter && o.methodName !== methodFilter) return false;
      if (closingFnFilter !== "ALL" && closingFnFilter && o.closingFunction !== closingFnFilter) return false;
      if (outcomeFilter !== "ALL") {
        if (outcomeFilter === "RESCUED" && !o.rescuedInBasket) return false;
        else if (outcomeFilter === "WIN" && o.netProfit <= 0.05 && !o.rescuedInBasket) return false;
        else if (outcomeFilter === "LOSS" && o.netProfit >= -0.05) return false;
        else if (outcomeFilter === "PURE_LOSS" && (o.netProfit >= -0.05 || o.rescuedInBasket)) return false;
        else if (outcomeFilter === "BREAKEVEN" && Math.abs(o.netProfit) > 0.05) return false;
      }
      if (comboSizeFilter !== "ALL") {
        if (comboSizeFilter === "1" && o.comboSize !== 1) return false;
        else if (comboSizeFilter === "2" && o.comboSize !== 2) return false;
        else if (comboSizeFilter === "3" && o.comboSize !== 3) return false;
        else if (comboSizeFilter === "4+" && o.comboSize < 4) return false;
        else if (comboSizeFilter === "MULTI" && o.comboSize < 2) return false;
      }
      if (query) {
        const hay = `${o.ticket} ${o.parentTicket} ${o.rootTicket} ${o.orderComment} ${o.rootComment} ${o.methodName} ${o.closingFunction} ${o.exitReason} ${o.lossReason} ${o.placementReason} ${o.createCaller} ${o.createReason} ${o.lastModifyCaller} ${o.lastModifyReason} ${o.closeCaller} ${o.lifecycleNote} ${o.openTimeGst} ${o.closeTimeGst}`.toLowerCase();
        if (!hay.includes(query)) return false;
      }
      return true;
    };

    const filteredOrders = bundle.orders.filter(filterOrder);

    // Filtered blocked / error / protection events
    const filteredBlocked = bundle.allBlocked.filter(b => {
      if (!inDateWindow(getEventDate(b))) return false;
      if (direction !== "ALL" && b.direction !== direction) return false;
      if (query) {
        const hay = `${b.headline} ${b.gate} ${b.reason} ${b.method} ${b.direction} ${b.timeGst}`.toLowerCase();
        if (!hay.includes(query)) return false;
      }
      return true;
    });

    const filteredErrors = bundle.allErrors.filter(e => {
      if (!inDateWindow(getEventDate(e))) return false;
      if (query) {
        const hay = `${e.errCode} ${e.errDesc} ${e.op} ${e.ticket} ${e.caller} ${e.details}`.toLowerCase();
        if (!hay.includes(query)) return false;
      }
      return true;
    });

    const filteredProtections = bundle.allProtections.filter(p => {
      if (!inDateWindow(getEventDate(p))) return false;
      if (query && !`${p.tag} ${p.message}`.toLowerCase().includes(query)) return false;
      return true;
    });

    const filteredSessions = bundle.allSessions.filter(s => inDateWindow(tz === "server" ? s.dateSrv : s.dateGst));

    // KPIs & Cumulative Series + Drawdown
    let grossProfit = 0;
    let grossLoss = 0;
    let netProfit = 0;
    let wins = 0;
    let directWins = 0;
    let rescuedWins = 0;
    let pureLosses = 0;
    let rawLosses = 0;
    let breakeven = 0;
    let totalDuration = 0;
    let totalLots = 0;
    let cum = 0;
    let peak = 0;
    let maxDrawdown = 0;

    const equitySeries = [];
    const dailyMap = new Map();
    const hourlyArr = Array.from({ length: 24 }, (_, h) => ({
      hour: String(h).padStart(2, "0"),
      trades: 0,
      wins: 0,
      losses: 0,
      be: 0,
      buyCount: 0,
      buyNet: 0,
      sellCount: 0,
      sellNet: 0,
      grossProfit: 0,
      grossLoss: 0,
      netProfit: 0,
      cumNet: 0,
      blockedCount: 0,
      durationSum: 0
    }));
    const commentMap = new Map();
    const holdBuckets = [
      { key: "lt1", label: "< 1 hour", min: 0, max: 60, trades: 0, wins: 0, losses: 0, grossLoss: 0, netProfit: 0, bigLoss25: 0, bigLoss10: 0 },
      { key: "b1_6", label: "1 - 6 hours", min: 60, max: 360, trades: 0, wins: 0, losses: 0, grossLoss: 0, netProfit: 0, bigLoss25: 0, bigLoss10: 0 },
      { key: "b6_24", label: "6 - 24 hours", min: 360, max: 1440, trades: 0, wins: 0, losses: 0, grossLoss: 0, netProfit: 0, bigLoss25: 0, bigLoss10: 0 },
      { key: "b24_48", label: "24 - 48 hours", min: 1440, max: 2880, trades: 0, wins: 0, losses: 0, grossLoss: 0, netProfit: 0, bigLoss25: 0, bigLoss10: 0 },
      { key: "gt48", label: "> 48 hours", min: 2880, max: Infinity, trades: 0, wins: 0, losses: 0, grossLoss: 0, netProfit: 0, bigLoss25: 0, bigLoss10: 0 }
    ];
    const methodMap = new Map();
    const closingFnMap = new Map();
    const exitReasonMap = new Map();
    const regimeMap = new Map();
    const emaDistBuckets = [
      { key: "< 50", min: -1, max: 50, trades: 0, wins: 0, net: 0 },
      { key: "50 - 150", min: 50, max: 150, trades: 0, wins: 0, net: 0 },
      { key: "150 - 300", min: 150, max: 300, trades: 0, wins: 0, net: 0 },
      { key: "300 - 600", min: 300, max: 600, trades: 0, wins: 0, net: 0 },
      { key: "600+", min: 600, max: Infinity, trades: 0, wins: 0, net: 0 }
    ];
    const durationBuckets = [
      { key: "< 2 min", max: 2, trades: 0, wins: 0, net: 0 },
      { key: "2 - 10 min", max: 10, trades: 0, wins: 0, net: 0 },
      { key: "10 - 30 min", max: 30, trades: 0, wins: 0, net: 0 },
      { key: "30 - 120 min", max: 120, trades: 0, wins: 0, net: 0 },
      { key: "120+ min", max: Infinity, trades: 0, wins: 0, net: 0 }
    ];
    const dateHourMap = new Map();
    const slHits = [];

    const chronologicalOrders = [...filteredOrders].sort((a, b) =>
      (a.runId || "").localeCompare(b.runId || "") ||
      (Number.isFinite(a.openMsSrv) ? a.openMsSrv : Number.MAX_SAFE_INTEGER) -
      (Number.isFinite(b.openMsSrv) ? b.openMsSrv : Number.MAX_SAFE_INTEGER) ||
      a.ticket - b.ticket
    );
    const previousByRunAndType = new Map();
    for (const o of chronologicalOrders) {
      const previousKey = `${o.runId}|${o.type}`;
      const previous = previousByRunAndType.get(previousKey);
      o.previousOrderTicket = previous ? previous.ticket : 0;
      o.previousOpenTimeGapMin = previous && Number.isFinite(previous.openMsSrv) && Number.isFinite(o.openMsSrv)
        ? Number(((o.openMsSrv - previous.openMsSrv) / 60000).toFixed(1))
        : null;
      o.previousOpenPriceGap = previous && previous.openPrice > 0 && o.openPrice > 0
        ? Number(Math.abs(o.openPrice - previous.openPrice).toFixed(2))
        : null;
      previousByRunAndType.set(previousKey, o);
    }

    for (let i = 0; i < filteredOrders.length; i++) {
      const o = filteredOrders[i];
      const np = o.netProfit;
      netProfit += np;
      cum += np;
      o.filteredCumNet = Number(cum.toFixed(2));
      if (cum > peak) peak = cum;
      const dd = peak - cum;
      if (dd > maxDrawdown) maxDrawdown = dd;

      totalDuration += o.durationMin;
      totalLots += o.lots;

      const isDirectWin = np > 0.05;
      const isRawLoss = np < -0.05;
      const isBe = !isDirectWin && !isRawLoss;
      const isEffectiveWin = isDirectWin || o.rescuedInBasket;

      if (np > 0) grossProfit += np;
      else if (np < 0) grossLoss += Math.abs(np);

      if (isEffectiveWin) wins++;
      if (isDirectWin) directWins++;
      if (o.rescuedInBasket && isRawLoss) rescuedWins++;
      if (isRawLoss) rawLosses++;
      if (isRawLoss && !o.rescuedInBasket) pureLosses++;
      if (isBe) breakeven++;

      equitySeries.push({
        i: i + 1,
        ticket: o.ticket,
        time: tz === "server" ? o.closeTimeSrv : o.closeTimeGst,
        net: Number(np.toFixed(2)),
        cum: Number(cum.toFixed(2)),
        type: o.type,
        comment: effectiveComment(o)
      });

      const dKey = getOrderDate(o) || "Unknown";
      const hKey = getOrderHour(o) || "00";
      const hIdx = Number(hKey) || 0;

      // Daily
      if (!dailyMap.has(dKey)) {
        dailyMap.set(dKey, {
          date: dKey,
          trades: 0,
          wins: 0,
          losses: 0,
          be: 0,
          buyNet: 0,
          sellNet: 0,
          grossProfit: 0,
          grossLoss: 0,
          netProfit: 0,
          cumNet: 0,
          blockedCount: 0,
          errorCount: 0,
          lots: 0,
          hourNets: Object.create(null)
        });
      }
      const dRec = dailyMap.get(dKey);
      dRec.trades++;
      if (isEffectiveWin) dRec.wins++;
      if (isRawLoss && !o.rescuedInBasket) dRec.losses++;
      if (isBe) dRec.be++;
      if (o.type === "BUY") dRec.buyNet += np;
      else dRec.sellNet += np;
      if (np > 0) dRec.grossProfit += np;
      else dRec.grossLoss += Math.abs(np);
      dRec.netProfit += np;
      dRec.lots += o.lots;
      dRec.hourNets[hKey] = (dRec.hourNets[hKey] || 0) + np;

      // Hourly
      const hr = hourlyArr[hIdx];
      hr.trades++;
      if (isEffectiveWin) hr.wins++;
      if (isRawLoss) hr.losses++;
      if (isBe) hr.be++;
      if (o.type === "BUY") {
        hr.buyCount++;
        hr.buyNet += np;
      } else {
        hr.sellCount++;
        hr.sellNet += np;
      }
      if (np > 0) hr.grossProfit += np;
      else hr.grossLoss += Math.abs(np);
      hr.netProfit += np;
      hr.durationSum += o.durationMin;

      // Date x Hour Matrix
      if (!dateHourMap.has(dKey)) {
        dateHourMap.set(dKey, { date: dKey, hours: Object.create(null), totalNet: 0, totalTrades: 0 });
      }
      const dh = dateHourMap.get(dKey);
      if (!dh.hours[hKey]) dh.hours[hKey] = { net: 0, trades: 0, wins: 0 };
      dh.hours[hKey].net += np;
      dh.hours[hKey].trades++;
      if (isEffectiveWin) dh.hours[hKey].wins++;
      dh.totalNet += np;
      dh.totalTrades++;

      // Order Comments
      const cKey = effectiveComment(o);
      if (!commentMap.has(cKey)) {
        commentMap.set(cKey, {
          comment: cKey,
          family: classifyCommentFamily(cKey),
          trades: 0,
          wins: 0,
          directWins: 0,
          rescuedWins: 0,
          losses: 0,
          be: 0,
          buyCount: 0,
          buyNet: 0,
          sellCount: 0,
          sellNet: 0,
          lots: 0,
          grossProfit: 0,
          grossLoss: 0,
          netProfit: 0,
          maxWin: 0,
          maxLoss: 0,
          durationSum: 0,
          durationWinCount: 0,
          durationWinSum: 0,
          durationLossCount: 0,
          durationLossSum: 0,
          maxDurationMin: 0,
          maxWinDurationMin: 0,
          maxLossDurationMin: 0,
          holdLt1Count: 0,
          holdLt1Net: 0,
          hold1to6Count: 0,
          hold1to6Net: 0,
          hold6to24Count: 0,
          hold6to24Net: 0,
          hold24to48Count: 0,
          hold24to48Net: 0,
          holdGt48Count: 0,
          holdGt48Net: 0,
          closingFns: new Map(),
          sampleRaw: new Set()
        });
      }
      const cRec = commentMap.get(cKey);
      cRec.trades++;
      if (isEffectiveWin) cRec.wins++;
      if (isDirectWin) cRec.directWins++;
      if (o.rescuedInBasket && isRawLoss) cRec.rescuedWins++;
      if (isRawLoss && !o.rescuedInBasket) cRec.losses++;
      if (isBe) cRec.be++;
      if (o.type === "BUY") {
        cRec.buyCount++;
        cRec.buyNet += np;
      } else {
        cRec.sellCount++;
        cRec.sellNet += np;
      }
      cRec.lots += o.lots;
      if (np > 0) cRec.grossProfit += np;
      else if (np < 0) cRec.grossLoss += Math.abs(np);
      cRec.netProfit += np;
      if (np > cRec.maxWin) cRec.maxWin = np;
      if (np < cRec.maxLoss) cRec.maxLoss = np;
      cRec.durationSum += o.durationMin;
      const oDur = Number(o.durationMin) || 0;
      if (oDur > cRec.maxDurationMin) cRec.maxDurationMin = oDur;
      if (np >= 0) {
        cRec.durationWinCount++;
        cRec.durationWinSum += oDur;
        if (oDur > cRec.maxWinDurationMin) cRec.maxWinDurationMin = oDur;
      } else {
        cRec.durationLossCount++;
        cRec.durationLossSum += oDur;
        if (oDur > cRec.maxLossDurationMin) cRec.maxLossDurationMin = oDur;
      }
      if (oDur < 60) { cRec.holdLt1Count++; cRec.holdLt1Net += np; }
      else if (oDur < 360) { cRec.hold1to6Count++; cRec.hold1to6Net += np; }
      else if (oDur < 1440) { cRec.hold6to24Count++; cRec.hold6to24Net += np; }
      else if (oDur < 2880) { cRec.hold24to48Count++; cRec.hold24to48Net += np; }
      else { cRec.holdGt48Count++; cRec.holdGt48Net += np; }
      const hb = oDur < 60 ? holdBuckets[0] : oDur < 360 ? holdBuckets[1] : oDur < 1440 ? holdBuckets[2] : oDur < 2880 ? holdBuckets[3] : holdBuckets[4];
      hb.trades++;
      if (isEffectiveWin) hb.wins++;
      else if (isRawLoss && !o.rescuedInBasket) hb.losses++;
      if (np < 0) hb.grossLoss += Math.abs(np);
      hb.netProfit += np;
      if (np <= -10) hb.bigLoss10++;
      if (np <= -25) hb.bigLoss25++;
      cRec.closingFns.set(o.closingFunction, (cRec.closingFns.get(o.closingFunction) || 0) + 1);
      if (cRec.sampleRaw.size < 4) cRec.sampleRaw.add(o.orderComment);

      // MethodName
      if (!methodMap.has(o.methodName)) {
        methodMap.set(o.methodName, { method: o.methodName, trades: 0, wins: 0, losses: 0, lots: 0, grossProfit: 0, grossLoss: 0, netProfit: 0 });
      }
      const mRec = methodMap.get(o.methodName);
      mRec.trades++;
      if (isEffectiveWin) mRec.wins++;
      if (isRawLoss && !o.rescuedInBasket) mRec.losses++;
      mRec.lots += o.lots;
      if (np > 0) mRec.grossProfit += np;
      else mRec.grossLoss += Math.abs(np);
      mRec.netProfit += np;

      // ClosingFunction & ExitReason
      if (!closingFnMap.has(o.closingFunction)) {
        closingFnMap.set(o.closingFunction, { closingFunction: o.closingFunction, trades: 0, wins: 0, losses: 0, soloCount: 0, comboCount: 0, grossProfit: 0, grossLoss: 0, netProfit: 0 });
      }
      const cfRec = closingFnMap.get(o.closingFunction);
      cfRec.trades++;
      if (isEffectiveWin) cfRec.wins++;
      if (isRawLoss) cfRec.losses++;
      if (o.comboSize === 1) cfRec.soloCount++;
      else cfRec.comboCount++;
      if (np > 0) cfRec.grossProfit += np;
      else cfRec.grossLoss += Math.abs(np);
      cfRec.netProfit += np;

      const exKey = o.exitReason || o.closingFunction;
      const exNorm = exKey.startsWith("Spike ") && exKey.includes("Retrace Hit")
        ? exKey.replace(/: Peak=.*$/, ": Retrace Floor Hit")
        : exKey;
      if (!exitReasonMap.has(exNorm)) {
        exitReasonMap.set(exNorm, { exitReason: exNorm, closingFunction: o.closingFunction, trades: 0, wins: 0, losses: 0, netProfit: 0 });
      }
      const exRec = exitReasonMap.get(exNorm);
      exRec.trades++;
      if (isEffectiveWin) exRec.wins++;
      if (isRawLoss) exRec.losses++;
      exRec.netProfit += np;

      // Regimes & Distances & Durations
      const reg = o.oscRegime || "UNRECORDED";
      if (!regimeMap.has(reg)) regimeMap.set(reg, { regime: reg, trades: 0, wins: 0, losses: 0, netProfit: 0 });
      const rr = regimeMap.get(reg);
      rr.trades++;
      if (isEffectiveWin) rr.wins++;
      if (isRawLoss) rr.losses++;
      rr.netProfit += np;

      for (const b of emaDistBuckets) {
        if (o.openEmaDist >= b.min && o.openEmaDist < b.max) {
          b.trades++;
          if (isEffectiveWin) b.wins++;
          b.net += np;
          break;
        }
      }
      for (const db of durationBuckets) {
        if (o.durationMin < db.max) {
          db.trades++;
          if (isEffectiveWin) db.wins++;
          db.net += np;
          break;
        }
      }

      if (o.closingFunction === "STOP_LOSS_HIT") {
        slHits.push({
          ticket: o.ticket,
          type: o.type,
          lots: o.lots,
          time: tz === "server" ? o.closeTimeSrv : o.closeTimeGst,
          openPrice: o.openPrice,
          sl: o.sl,
          closePrice: o.closePrice,
          slGapPrice: Number(o.slGapPrice.toFixed(2)),
          durationMin: o.durationMin,
          openEmaDist: o.openEmaDist,
          comment: o.normalizedComment || o.orderComment,
          netProfit: o.netProfit,
          lossReason: o.lossReason
        });
      }
    }

    // Add blocked / error counts into daily & hourly stats
    for (const b of filteredBlocked) {
      const dKey = getEventDate(b);
      const hIdx = Number(getEventHour(b)) || 0;
      hourlyArr[hIdx].blockedCount++;
      if (dKey) {
        if (!dailyMap.has(dKey)) {
          dailyMap.set(dKey, { date: dKey, trades: 0, wins: 0, losses: 0, be: 0, buyNet: 0, sellNet: 0, grossProfit: 0, grossLoss: 0, netProfit: 0, cumNet: 0, blockedCount: 0, errorCount: 0, lots: 0, hourNets: {} });
        }
        dailyMap.get(dKey).blockedCount++;
      }
    }
    for (const e of filteredErrors) {
      const dKey = getEventDate(e);
      if (dKey && dailyMap.has(dKey)) dailyMap.get(dKey).errorCount++;
    }

    let dailyCum = 0;
    const dailyStats = Array.from(dailyMap.values())
      .sort((a, b) => a.date.localeCompare(b.date))
      .map(d => {
        dailyCum += d.netProfit;
        const hrEntries = Object.entries(d.hourNets);
        hrEntries.sort((a, b) => b[1] - a[1]);
        const bestHr = hrEntries[0] ? `${hrEntries[0][0]}:00 (${hrEntries[0][1] >= 0 ? "+" : ""}$${hrEntries[0][1].toFixed(2)})` : "-";
        const worstHr = hrEntries.length ? `${hrEntries[hrEntries.length - 1][0]}:00 (${hrEntries[hrEntries.length - 1][1] >= 0 ? "+" : ""}$${hrEntries[hrEntries.length - 1][1].toFixed(2)})` : "-";
        return {
          date: d.date,
          trades: d.trades,
          wins: d.wins,
          losses: d.losses,
          winRate: d.trades ? Number(((d.wins / d.trades) * 100).toFixed(1)) : 0,
          buyNet: Number(d.buyNet.toFixed(2)),
          sellNet: Number(d.sellNet.toFixed(2)),
          grossProfit: Number(d.grossProfit.toFixed(2)),
          grossLoss: Number(d.grossLoss.toFixed(2)),
          netProfit: Number(d.netProfit.toFixed(2)),
          cumNet: Number(dailyCum.toFixed(2)),
          blockedCount: d.blockedCount,
          errorCount: d.errorCount,
          lots: Number(d.lots.toFixed(2)),
          bestHour: bestHr,
          worstHour: worstHr
        };
      });

    let hourCum = 0;
    const hourlyStats = hourlyArr.map(h => {
      hourCum += h.netProfit;
      return {
        hour: h.hour,
        label: `${h.hour}:00`,
        trades: h.trades,
        wins: h.wins,
        losses: h.losses,
        winRate: h.trades ? Number(((h.wins / h.trades) * 100).toFixed(1)) : 0,
        buyCount: h.buyCount,
        buyNet: Number(h.buyNet.toFixed(2)),
        sellCount: h.sellCount,
        sellNet: Number(h.sellNet.toFixed(2)),
        grossProfit: Number(h.grossProfit.toFixed(2)),
        grossLoss: Number(h.grossLoss.toFixed(2)),
        netProfit: Number(h.netProfit.toFixed(2)),
        cumNet: Number(hourCum.toFixed(2)),
        avgNet: h.trades ? Number((h.netProfit / h.trades).toFixed(2)) : 0,
        profitFactor: h.grossLoss > 0 ? Number((h.grossProfit / h.grossLoss).toFixed(2)) : h.grossProfit > 0 ? 99.99 : 0,
        blockedCount: h.blockedCount,
        avgDurationMin: h.trades ? Number((h.durationSum / h.trades).toFixed(1)) : 0
      };
    });

    const dateHourMatrix = Array.from(dateHourMap.values())
      .sort((a, b) => b.date.localeCompare(a.date))
      .map(row => {
        const cleanHours = {};
        for (const [hk, hv] of Object.entries(row.hours)) {
          cleanHours[hk] = { net: Number(hv.net.toFixed(2)), trades: hv.trades, wins: hv.wins };
        }
        return {
          date: row.date,
          totalNet: Number(row.totalNet.toFixed(2)),
          totalTrades: row.totalTrades,
          hours: cleanHours
        };
      });

    const commentStats = Array.from(commentMap.values())
      .map(c => ({
        comment: c.comment,
        family: c.family,
        trades: c.trades,
        wins: c.wins,
        directWins: c.directWins,
        rescuedWins: c.rescuedWins,
        losses: c.losses,
        be: c.be,
        winRate: c.trades ? Number(((c.wins / c.trades) * 100).toFixed(1)) : 0,
        buyCount: c.buyCount,
        buyNet: Number(c.buyNet.toFixed(2)),
        sellCount: c.sellCount,
        sellNet: Number(c.sellNet.toFixed(2)),
        lots: Number(c.lots.toFixed(2)),
        grossProfit: Number(c.grossProfit.toFixed(2)),
        grossLoss: Number(c.grossLoss.toFixed(2)),
        netProfit: Number(c.netProfit.toFixed(2)),
        avgProfit: c.trades ? Number((c.netProfit / c.trades).toFixed(2)) : 0,
        profitFactor: c.grossLoss > 0 ? Number((c.grossProfit / c.grossLoss).toFixed(2)) : c.grossProfit > 0 ? 99.99 : 0,
        maxWin: Number(c.maxWin.toFixed(2)),
        maxLoss: Number(c.maxLoss.toFixed(2)),
        avgDurationMin: c.trades ? Number((c.durationSum / c.trades).toFixed(1)) : 0,
        avgWinDurationMin: c.durationWinCount ? Number((c.durationWinSum / c.durationWinCount).toFixed(1)) : 0,
        avgLossDurationMin: c.durationLossCount ? Number((c.durationLossSum / c.durationLossCount).toFixed(1)) : 0,
        maxDurationMin: Number(c.maxDurationMin.toFixed(1)),
        maxWinDurationMin: Number(c.maxWinDurationMin.toFixed(1)),
        maxLossDurationMin: Number(c.maxLossDurationMin.toFixed(1)),
        holdLt1Count: c.holdLt1Count,
        holdLt1Net: Number(c.holdLt1Net.toFixed(2)),
        hold1to6Count: c.hold1to6Count,
        hold1to6Net: Number(c.hold1to6Net.toFixed(2)),
        hold6to24Count: c.hold6to24Count,
        hold6to24Net: Number(c.hold6to24Net.toFixed(2)),
        hold24to48Count: c.hold24to48Count,
        hold24to48Net: Number(c.hold24to48Net.toFixed(2)),
        holdGt48Count: c.holdGt48Count,
        holdGt48Net: Number(c.holdGt48Net.toFixed(2)),
        topClosingFn: Array.from(c.closingFns.entries()).sort((a, b) => b[1] - a[1])[0]?.[0] || "",
        sampleRaw: Array.from(c.sampleRaw)
      }))
      .sort((a, b) => b.netProfit - a.netProfit);

    const familyMap = new Map();
    for (const c of commentStats) {
      if (!familyMap.has(c.family)) {
        familyMap.set(c.family, {
          family: c.family,
          groups: 0,
          trades: 0,
          wins: 0,
          losses: 0,
          be: 0,
          buyCount: 0,
          buyNet: 0,
          sellCount: 0,
          sellNet: 0,
          lots: 0,
          grossProfit: 0,
          grossLoss: 0,
          netProfit: 0
        });
      }
      const fm = familyMap.get(c.family);
      fm.groups++;
      fm.trades += c.trades;
      fm.wins += c.wins;
      fm.losses += c.losses;
      fm.be += c.be;
      fm.buyCount += c.buyCount;
      fm.buyNet += c.buyNet;
      fm.sellCount += c.sellCount;
      fm.sellNet += c.sellNet;
      fm.lots += c.lots;
      fm.grossProfit += c.grossProfit;
      fm.grossLoss += c.grossLoss;
      fm.netProfit += c.netProfit;
    }
    const commentFamilyStats = Array.from(familyMap.values())
      .map(f => ({
        family: f.family,
        groups: f.groups,
        trades: f.trades,
        wins: f.wins,
        losses: f.losses,
        be: f.be,
        winRate: f.trades ? Number(((f.wins / f.trades) * 100).toFixed(1)) : 0,
        buyCount: f.buyCount,
        buyNet: Number(f.buyNet.toFixed(2)),
        sellCount: f.sellCount,
        sellNet: Number(f.sellNet.toFixed(2)),
        lots: Number(f.lots.toFixed(2)),
        grossProfit: Number(f.grossProfit.toFixed(2)),
        grossLoss: Number(f.grossLoss.toFixed(2)),
        netProfit: Number(f.netProfit.toFixed(2)),
        avgProfit: f.trades ? Number((f.netProfit / f.trades).toFixed(2)) : 0,
        profitFactor: f.grossLoss > 0 ? Number((f.grossProfit / f.grossLoss).toFixed(2)) : f.grossProfit > 0 ? 99.99 : 0
      }))
      .sort((a, b) => b.netProfit - a.netProfit);

    const methodStats = Array.from(methodMap.values())
      .map(m => ({
        method: m.method,
        trades: m.trades,
        wins: m.wins,
        losses: m.losses,
        winRate: m.trades ? Number(((m.wins / m.trades) * 100).toFixed(1)) : 0,
        lots: Number(m.lots.toFixed(2)),
        grossProfit: Number(m.grossProfit.toFixed(2)),
        grossLoss: Number(m.grossLoss.toFixed(2)),
        netProfit: Number(m.netProfit.toFixed(2)),
        avgProfit: m.trades ? Number((m.netProfit / m.trades).toFixed(2)) : 0,
        profitFactor: m.grossLoss > 0 ? Number((m.grossProfit / m.grossLoss).toFixed(2)) : m.grossProfit > 0 ? 99.99 : 0
      }))
      .sort((a, b) => b.netProfit - a.netProfit);

    const closingFunctionStats = Array.from(closingFnMap.values())
      .map(cf => ({
        closingFunction: cf.closingFunction,
        trades: cf.trades,
        wins: cf.wins,
        losses: cf.losses,
        winRate: cf.trades ? Number(((cf.wins / cf.trades) * 100).toFixed(1)) : 0,
        soloCount: cf.soloCount,
        comboCount: cf.comboCount,
        grossProfit: Number(cf.grossProfit.toFixed(2)),
        grossLoss: Number(cf.grossLoss.toFixed(2)),
        netProfit: Number(cf.netProfit.toFixed(2))
      }))
      .sort((a, b) => b.trades - a.trades);

    const exitReasonStats = Array.from(exitReasonMap.values())
      .map(ex => ({
        exitReason: ex.exitReason,
        closingFunction: ex.closingFunction,
        trades: ex.trades,
        wins: ex.wins,
        losses: ex.losses,
        winRate: ex.trades ? Number(((ex.wins / ex.trades) * 100).toFixed(1)) : 0,
        netProfit: Number(ex.netProfit.toFixed(2))
      }))
      .sort((a, b) => b.trades - a.trades);

    // Combo Group & Basket Size Analytics across filtered orders
    const filteredTicketSet = new Set(filteredOrders.map(o => `${o.runId}|${o.ticket}`));
    const filteredGroups = allGroups.filter(g => g.members.some(m => filteredTicketSet.has(`${m.runId}|${m.ticket}`)));

    const comboBucketMap = new Map([
      ["1 (Solo)", { label: "1 (Solo)", events: 0, orders: 0, winEvents: 0, lossEvents: 0, beEvents: 0, netProfit: 0 }],
      ["2 Orders", { label: "2 Orders", events: 0, orders: 0, winEvents: 0, lossEvents: 0, beEvents: 0, netProfit: 0 }],
      ["3 Orders", { label: "3 Orders", events: 0, orders: 0, winEvents: 0, lossEvents: 0, beEvents: 0, netProfit: 0 }],
      ["4 Orders", { label: "4 Orders", events: 0, orders: 0, winEvents: 0, lossEvents: 0, beEvents: 0, netProfit: 0 }],
      ["5+ Orders", { label: "5+ Orders", events: 0, orders: 0, winEvents: 0, lossEvents: 0, beEvents: 0, netProfit: 0 }]
    ]);
    let runningFilteredComboCum = 0;
    const multiOrderBaskets = [];
    for (const g of filteredGroups) {
      runningFilteredComboCum += g.comboNet;
      const bKey = g.size === 1 ? "1 (Solo)" : g.size === 2 ? "2 Orders" : g.size === 3 ? "3 Orders" : g.size === 4 ? "4 Orders" : "5+ Orders";
      const bk = comboBucketMap.get(bKey);
      bk.events++;
      bk.orders += g.size;
      if (g.outcome === "PROFIT") bk.winEvents++;
      else if (g.outcome === "LOSS") bk.lossEvents++;
      else bk.beEvents++;
      bk.netProfit += g.comboNet;

      if (g.size >= 2) {
        multiOrderBaskets.push({
          id: g.id,
          time: tz === "server" ? g.closeTimeSrv : g.closeTimeGst,
          closeTimeSrv: g.closeTimeSrv,
          closeTimeGst: g.closeTimeGst,
          size: g.size,
          buyCount: g.buyCount,
          sellCount: g.sellCount,
          primaryClosingFn: g.primaryClosingFn,
          primaryExitReason: g.primaryExitReason,
          comboNet: g.comboNet,
          outcome: g.outcome,
          filteredComboCum: Number(runningFilteredComboCum.toFixed(2)),
          multiComboCum: g.runningMultiComboCum,
          members: g.members.map(m => ({
            ticket: m.ticket,
            type: m.type,
            lots: m.lots,
            openTime: tz === "server" ? m.openTimeSrv : m.openTimeGst,
            closeTime: tz === "server" ? m.closeTimeSrv : m.closeTimeGst,
            netProfit: m.netProfit,
            closingFunction: m.closingFunction,
            exitReason: m.exitReason,
            comment: m.normalizedComment || m.orderComment,
            rootComment: m.rootComment
          }))
        });
      }
    }

    const comboSizeStats = Array.from(comboBucketMap.values()).map(b => ({
      label: b.label,
      events: b.events,
      orders: b.orders,
      winEvents: b.winEvents,
      lossEvents: b.lossEvents,
      beEvents: b.beEvents,
      winRate: b.events ? Number(((b.winEvents / b.events) * 100).toFixed(1)) : 0,
      netProfit: Number(b.netProfit.toFixed(2)),
      avgEventNet: b.events ? Number((b.netProfit / b.events).toFixed(2)) : 0
    }));

    if (isLite) {
      const startSession = filteredSessions.find(s => s.type === "SESSION_START" || s.type === "DAILY_ROLLOVER") || bundle.allSessions[0] || {};
      const lastAccount = [...filteredSessions].reverse().find(s => s.type === "ACCOUNT") || [...bundle.allSessions].reverse().find(s => s.type === "ACCOUNT") || {};
      return {
        env,
        runId: bundle.runId,
        tz,
        dateBasis,
        lite: true,
        sourceStats: {
          fileCount: bundle.fileCount,
          csvCount: bundle.csvCount,
          logCount: bundle.logCount,
          version: startSession.version || "",
          shortVersion: extractShortVersion(startSession.version || ""),
          symbol: startSession.symbol || "",
          account: lastAccount.account || bundle.orders[0]?.account || "",
          broker: lastAccount.broker || "",
          server: lastAccount.server || "",
          latestBalance: lastAccount.balance || "",
          latestEquity: lastAccount.equity || ""
        },
        kpis: {
          closedTrades: filteredOrders.length,
          wins,
          directWins,
          rescuedWins,
          pureLosses,
          rawLosses,
          breakeven,
          winRate: filteredOrders.length ? Number(((wins / filteredOrders.length) * 100).toFixed(2)) : 0,
          netProfit: Number(netProfit.toFixed(2)),
          grossProfit: Number(grossProfit.toFixed(2)),
          grossLoss: Number(grossLoss.toFixed(2)),
          profitFactor: grossLoss > 0 ? Number((grossProfit / grossLoss).toFixed(2)) : grossProfit > 0 ? 99.99 : 0,
          maxDrawdownUSD: Number(maxDrawdown.toFixed(2)),
          avgDurationMin: filteredOrders.length ? Number((totalDuration / filteredOrders.length).toFixed(1)) : 0,
          totalLots: Number(totalLots.toFixed(2)),
          blockedCount: filteredBlocked.length,
          errorCount: filteredErrors.length,
          protectionCount: filteredProtections.length,
          placementCount: bundle.allPlacements.length,
          multiComboCount: multiOrderBaskets.length,
          multiComboWinCount: multiOrderBaskets.filter(b => b.outcome === "PROFIT").length,
          multiComboNet: Number(multiOrderBaskets.reduce((s, b) => s + b.comboNet, 0).toFixed(2))
        },
        commentStats: commentStats.slice(0, 10),
        sessions: startSession && startSession.version ? [startSession] : [],
        orders: [...filteredOrders].reverse().slice(0, 10),
        totalMatchingOrders: filteredOrders.length
      };
    }

    const { closeCategoryStats, equityStepLedger, equityStepSummary } = buildCloseEquityAnalysis(
      filteredGroups,
      filteredOrders,
      filteredProtections,
      tz
    );

    const retraceFloorSummary = (() => {
      let targetHits = 0, stepHits = 0, resumedStepHits = 0;
      let retraceStops = 0, resumedRetraceStops = 0, maxLossCuts = 0;
      let eqAboveBalCollects = 0, legacyDailyEqPauses = 0;
      for (const p of filteredProtections) {
        const tag = p.tag || "";
        const msg = p.message || "";
        if (tag === "DAILY_EQUITY_TARGET_HIT") targetHits++;
        else if (tag === "DAILY_EQUITY_STEP_HIT") stepHits++;
        else if (tag === "DAILY_EQUITY_RESUMED_STEP_HIT") resumedStepHits++;
        else if (tag === "DAILY_EQUITY_RETRACE_STOP") retraceStops++;
        else if (tag === "DAILY_EQUITY_RESUMED_RETRACE_STOP") resumedRetraceStops++;
        else if (tag === "DAILY_EQUITY_MAX_LOSS_CUT") maxLossCuts++;
        else if (tag === "EQ_ABOVE_BAL_PROFIT_COLLECT") eqAboveBalCollects++;
        else if (tag === "TRADING_PAUSED" && /DAILY_EQUITY/i.test(msg) && !/ADVERSE_LOSS/i.test(msg)) legacyDailyEqPauses++;
      }
      const explicitTotal = retraceStops + resumedRetraceStops;
      return {
        targetHits,
        stepHits,
        resumedStepHits,
        retraceStops,
        resumedRetraceStops,
        legacyDailyEqPauses,
        totalRetraceFloorHits: explicitTotal > 0 ? explicitTotal : legacyDailyEqPauses,
        source: explicitTotal > 0 ? "EXPLICIT" : "LEGACY_PAUSE",
        maxLossCuts,
        eqAboveBalCollects
      };
    })();

    // Blocked summary
    const blockedGateMap = new Map();
    for (const b of filteredBlocked) {
      const k = `${b.gate} | ${b.direction}`;
      if (!blockedGateMap.has(k)) {
        blockedGateMap.set(k, {
          gate: b.gate,
          direction: b.direction,
          count: 0,
          methods: new Map(),
          sampleReason: b.reason,
          lastTime: tz === "server" ? b.timeSrv : b.timeGst
        });
      }
      const bg = blockedGateMap.get(k);
      bg.count++;
      bg.methods.set(b.method || "N/A", (bg.methods.get(b.method || "N/A") || 0) + 1);
      bg.lastTime = tz === "server" ? b.timeSrv : b.timeGst;
    }
    const blockedSummary = Array.from(blockedGateMap.values())
      .map(bg => ({
        gate: bg.gate,
        direction: bg.direction,
        count: bg.count,
        topMethod: Array.from(bg.methods.entries()).sort((a, b) => b[1] - a[1])[0]?.[0] || "",
        sampleReason: bg.sampleReason,
        lastTime: bg.lastTime
      }))
      .sort((a, b) => b.count - a.count);

    // Error summary
    const errMap = new Map();
    for (const e of filteredErrors) {
      const k = `${e.errCode}|${e.op}`;
      if (!errMap.has(k)) {
        errMap.set(k, { errCode: e.errCode, errDesc: e.errDesc, op: e.op, count: 0, lastCaller: e.caller, sampleDetails: e.details });
      }
      errMap.get(k).count++;
    }
    const errorSummary = Array.from(errMap.values()).sort((a, b) => b.count - a.count);

    // Active filter dropdown options derived from environment/run bundle
    const closedTicketSet = new Set(bundle.orders.map(o => `${o.runId}|${o.ticket}`));
    const filterOptions = {
      symbols: Array.from(new Set(bundle.orders.map(o => o.symbol).filter(Boolean))).sort(),
      accounts: Array.from(new Set(bundle.orders.map(o => o.account).filter(Boolean))).sort(),
      magics: Array.from(new Set(bundle.orders.map(o => o.magic).filter(Boolean))).sort(),
      comments: Array.from(new Set(bundle.orders.map(effectiveComment).filter(Boolean))).sort(),
      methods: Array.from(new Set(bundle.orders.map(o => o.methodName).filter(Boolean))).sort(),
      closingFunctions: Array.from(new Set(bundle.orders.map(o => o.closingFunction).filter(Boolean))).sort()
    };

    const startSession = filteredSessions.find(s => s.type === "SESSION_START" || s.type === "DAILY_ROLLOVER") || bundle.allSessions[0] || {};
    const lastAccount = [...filteredSessions].reverse().find(s => s.type === "ACCOUNT") || [...bundle.allSessions].reverse().find(s => s.type === "ACCOUNT") || {};

    return {
      env,
      runId: bundle.runId,
      tz,
      dateBasis,
      hourBasis,
      comboWindowSec,
      groupByRootComment,
      sourceStats: {
        fileCount: bundle.fileCount,
        csvCount: bundle.csvCount,
        logCount: bundle.logCount,
        version: startSession.version || "",
        shortVersion: extractShortVersion(startSession.version || ""),
        symbol: startSession.symbol || "",
        account: lastAccount.account || bundle.orders[0]?.account || "",
        broker: lastAccount.broker || "",
        server: lastAccount.server || "",
        latestBalance: lastAccount.balance || "",
        latestEquity: lastAccount.equity || ""
      },
      kpis: {
        closedTrades: filteredOrders.length,
        wins,
        directWins,
        rescuedWins,
        pureLosses,
        rawLosses,
        breakeven,
        winRate: filteredOrders.length ? Number(((wins / filteredOrders.length) * 100).toFixed(2)) : 0,
        netProfit: Number(netProfit.toFixed(2)),
        grossProfit: Number(grossProfit.toFixed(2)),
        grossLoss: Number(grossLoss.toFixed(2)),
        profitFactor: grossLoss > 0 ? Number((grossProfit / grossLoss).toFixed(2)) : grossProfit > 0 ? 99.99 : 0,
        maxDrawdownUSD: Number(maxDrawdown.toFixed(2)),
        avgDurationMin: filteredOrders.length ? Number((totalDuration / filteredOrders.length).toFixed(1)) : 0,
        totalLots: Number(totalLots.toFixed(2)),
        blockedCount: filteredBlocked.length,
        errorCount: filteredErrors.length,
        protectionCount: filteredProtections.length,
        placementCount: bundle.allPlacements.length,
        multiComboCount: multiOrderBaskets.length,
        multiComboWinCount: multiOrderBaskets.filter(b => b.outcome === "PROFIT").length,
        multiComboNet: Number(multiOrderBaskets.reduce((s, b) => s + b.comboNet, 0).toFixed(2))
      },
      filterOptions,
      equitySeries,
      dailyStats,
      hourlyStats,
      dateHourMatrix,
      commentStats,
      holdDurationBuckets: holdBuckets.map(b => ({
        key: b.key,
        label: b.label,
        trades: b.trades,
        wins: b.wins,
        losses: b.losses,
        winRate: b.trades ? Number(((b.wins / b.trades) * 100).toFixed(1)) : 0,
        grossLoss: Number(b.grossLoss.toFixed(2)),
        netProfit: Number(b.netProfit.toFixed(2)),
        bigLoss10: b.bigLoss10,
        bigLoss25: b.bigLoss25
      })),
      commentFamilyStats,
      methodStats,
      closingFunctionStats,
      exitReasonStats: exitReasonStats.slice(0, 60),
      comboSizeStats,
      closeCategoryStats,
      equityStepLedger,
      equityStepSummary,
      retraceFloorSummary,
      multiOrderBaskets: [...multiOrderBaskets].reverse().slice(0, 800),
      blockedSummary,
      blockedEvents: [...filteredBlocked].sort((a, b) => ((Number.isFinite(b.msGst) ? b.msGst : b.msSrv) || 0) - ((Number.isFinite(a.msGst) ? a.msGst : a.msSrv) || 0)).slice(0, 600),
      errorSummary,
      errorEvents: [...filteredErrors].sort((a, b) => ((Number.isFinite(b.msGst) ? b.msGst : b.msSrv) || 0) - ((Number.isFinite(a.msGst) ? a.msGst : a.msSrv) || 0)).slice(0, 500),
      protectionEvents: [...filteredProtections].sort((a, b) => ((Number.isFinite(b.msGst) ? b.msGst : b.msSrv) || 0) - ((Number.isFinite(a.msGst) ? a.msGst : a.msSrv) || 0)).slice(0, 600),
      sessions: [...filteredSessions].sort((a, b) => ((Number.isFinite(b.msGst) ? b.msGst : b.msSrv) || 0) - ((Number.isFinite(a.msGst) ? a.msGst : a.msSrv) || 0)).slice(0, 200),
      regimeStats: Array.from(regimeMap.values()).map(r => ({
        ...r,
        winRate: r.trades ? Number(((r.wins / r.trades) * 100).toFixed(1)) : 0,
        netProfit: Number(r.netProfit.toFixed(2))
      })),
      emaDistStats: emaDistBuckets.map(b => ({
        range: b.key,
        trades: b.trades,
        wins: b.wins,
        winRate: b.trades ? Number(((b.wins / b.trades) * 100).toFixed(1)) : 0,
        netProfit: Number(b.net.toFixed(2))
      })),
      durationStats: durationBuckets.map(b => ({
        range: b.key,
        trades: b.trades,
        wins: b.wins,
        winRate: b.trades ? Number(((b.wins / b.trades) * 100).toFixed(1)) : 0,
        netProfit: Number(b.net.toFixed(2))
      })),
      slHits: [...slHits].reverse().slice(0, 300),
      openOrUnclosedPlacements: (() => {
        const delMap = new Map((bundle.allDeletions || []).map(d => [`${d.runId}|${d.ticket}`, d]));
        const modCountMap = new Map();
        for (const m of (bundle.allModifications || [])) {
          const mk = `${m.runId}|${m.ticket}`;
          modCountMap.set(mk, (modCountMap.get(mk) || 0) + 1);
        }
        const combinedMap = new Map();
        for (const p of [...(bundle.allPlacements || []), ...(bundle.allOpenings || [])]) {
          const k = `${p.runId}|${p.ticket}`;
          if (closedTicketSet.has(k) || !inDateWindow(tz === "server" ? p.dateSrv : p.dateGst)) continue;
          const del = delMap.get(k);
          const mods = modCountMap.get(k) || 0;
          combinedMap.set(k, {
            ...p,
            status: del ? `DELETED PENDING (${del.timeGst})` : (p.tag === "ORDER_PLACED" ? "PENDING / UNCLOSED" : "STILL OPEN / UNCLOSED"),
            createCaller: p.caller || "",
            createWhy: p.why || p.reason || p.method || "",
            deleteCaller: del ? del.caller : "",
            deleteWhy: del ? del.why : "",
            modCount: mods
          });
        }
        return Array.from(combinedMap.values()).slice(-250).reverse();
      })(),
      orders: [...filteredOrders].reverse().slice(0, 2500),
      totalMatchingOrders: filteredOrders.length
    };
  }

  async buildComparison(limitRuns = 25, force = false) {
    const summarizeBundle = (label, env, runId, extra, bundle) => {
      const orders = bundle.orders;
      const groups = this.assignComboGroups(orders, 2);
      const multi = groups.filter(g => g.size >= 2);
      let gp = 0, gl = 0, net = 0, wins = 0, peak = 0, maxDd = 0, cum = 0;
      const commentNets = new Map();
      const hourNets = new Map();
      for (const o of orders) {
        net += o.netProfit;
        cum += o.netProfit;
        if (cum > peak) peak = cum;
        if (peak - cum > maxDd) maxDd = peak - cum;
        if (o.netProfit > 0) gp += o.netProfit;
        else gl += Math.abs(o.netProfit);
        if (o.netProfit > 0.05 || o.rescuedInBasket) wins++;
        const cn = o.normalizedComment;
        commentNets.set(cn, (commentNets.get(cn) || 0) + o.netProfit);
        const h = o.openHourGst;
        hourNets.set(h, (hourNets.get(h) || 0) + o.netProfit);
      }
      const cSorted = Array.from(commentNets.entries()).sort((a, b) => b[1] - a[1]);
      const hSorted = Array.from(hourNets.entries()).sort((a, b) => b[1] - a[1]);
      const sess = bundle.allSessions.find(s => s.version) || {};
      return {
        env,
        runId,
        label,
        version: sess.version || "",
        shortVersion: extractShortVersion(sess.version || ""),
        dateRange: extra.dateRange || "",
        trades: orders.length,
        winRate: orders.length ? Number(((wins / orders.length) * 100).toFixed(1)) : 0,
        netProfit: Number(net.toFixed(2)),
        grossProfit: Number(gp.toFixed(2)),
        grossLoss: Number(gl.toFixed(2)),
        profitFactor: gl > 0 ? Number((gp / gl).toFixed(2)) : gp > 0 ? 99.99 : 0,
        maxDrawdown: Number(maxDd.toFixed(2)),
        multiCombos: multi.length,
        multiComboNet: Number(multi.reduce((s, g) => s + g.comboNet, 0).toFixed(2)),
        blockedCount: bundle.allBlocked.length,
        errorCount: bundle.allErrors.length,
        topComment: cSorted[0] ? `${cSorted[0][0]} (${cSorted[0][1] >= 0 ? "+" : ""}$${cSorted[0][1].toFixed(2)})` : "-",
        worstComment: cSorted.length ? `${cSorted[cSorted.length - 1][0]} (${cSorted[cSorted.length - 1][1] >= 0 ? "+" : ""}$${cSorted[cSorted.length - 1][1].toFixed(2)})` : "-",
        bestHourGst: hSorted[0] ? `${hSorted[0][0]}:00 (+$${hSorted[0][1].toFixed(2)})` : "-"
      };
    };

    const getEnvFilesSig = (files) => {
      let totalBytes = 0, maxMtime = 0, minDate = "", maxDate = "";
      for (const f of files) {
        totalBytes += f.size || 0;
        if ((f.lastModified || 0) > maxMtime) maxMtime = f.lastModified;
        if (f.fileDate) {
          if (!minDate || f.fileDate < minDate) minDate = f.fileDate;
          if (!maxDate || f.fileDate > maxDate) maxDate = f.fileDate;
        }
      }
      return { sig: `${files.length}|${totalBytes}|${maxMtime}`, dateRange: minDate ? `${minDate} .. ${maxDate}` : "-" };
    };

    const loadEnvRow = async (env, label) => {
      const files = await this.getEnvFiles(env, force);
      const { sig, dateRange } = getEnvFilesSig(files);
      const cacheKey = `${env}|__ALL__`;
      const cached = this.compareRowCache.get(cacheKey);
      if (!force && cached && cached.sig === sig) return cached.row;
      const bundle = await this.loadEnvironmentBundle(env, "");
      const row = summarizeBundle(label, env, "__ALL__", { dateRange }, bundle);
      this.compareRowCache.set(cacheKey, { sig, row });
      return row;
    };

    const [demoRow, liveRow, meta] = await Promise.all([
      loadEnvRow("DEMO", "DEMO All Dates"),
      loadEnvRow("LIVE", "LIVE All Dates"),
      this.getReportMeta(force)
    ]);

    const runs = meta.testerRuns.filter(r => r.hasOrders).slice(0, limitRuns);
    const testerRows = await mapWithConcurrency(runs, 4, async r => {
      const sig = `${r.fileCount}|${r.csvBytes}|${r.logBytes}|${r.lastModified}`;
      const cacheKey = `TESTER|${r.runId}`;
      const cached = this.compareRowCache.get(cacheKey);
      if (!force && cached && cached.sig === sig) return cached.row;
      const tb = await this.loadEnvironmentBundle("TESTER", r.runId);
      const row = summarizeBundle(r.label, "TESTER", r.runId, {
        dateRange: `${r.minDate} .. ${r.maxDate}`
      }, tb);
      if (this.compareRowCache.size > 250) {
        const oldestKey = this.compareRowCache.keys().next().value;
        this.compareRowCache.delete(oldestKey);
      }
      this.compareRowCache.set(cacheKey, { sig, row });
      return row;
    });

    return { rows: [demoRow, liveRow, ...testerRows] };
  }

  async buildTesterRunsBreakdown(filters = {}) {
    const meta = await this.getReportMeta();
    const execDate = (filters.execDate || "").trim();
    const testStartDate = (filters.testStartDate || "").trim();
    const includeEmpty = filters.includeEmpty === "1" || filters.includeEmpty === "true";
    const limit = Math.min(200, Math.max(1, Number(filters.limit) || 60));

    let runs = meta.testerRuns;
    if (execDate && execDate !== "ALL") runs = runs.filter(r => r.currentRunDate === execDate);
    if (testStartDate && testStartDate !== "ALL") runs = runs.filter(r => r.testStartDate === testStartDate);
    if (!includeEmpty) runs = runs.filter(r => r.hasOrders || r.logBytes > 0);
    runs = runs.slice(0, limit);

    const items = [];
    for (const r of runs) {
      const bundle = await this.loadEnvironmentBundle("TESTER", r.runId);
      const orders = bundle.orders;
      const groups = this.assignComboGroups(orders, 2);
      const multi = groups.filter(g => g.size >= 2);
      let gp = 0, gl = 0, net = 0, wins = 0, peak = 0, maxDd = 0, cum = 0;
      const commentStats = new Map();
      const hourNets = new Map();
      for (const o of orders) {
        net += o.netProfit;
        cum += o.netProfit;
        if (cum > peak) peak = cum;
        if (peak - cum > maxDd) maxDd = peak - cum;
        if (o.netProfit > 0) gp += o.netProfit;
        else gl += Math.abs(o.netProfit);
        const w = o.netProfit > 0.05 || o.rescuedInBasket;
        if (w) wins++;
        const cn = o.normalizedComment;
        if (!commentStats.has(cn)) commentStats.set(cn, { comment: cn, trades: 0, wins: 0, net: 0 });
        const cs = commentStats.get(cn);
        cs.trades++;
        if (w) cs.wins++;
        cs.net += o.netProfit;
        const h = o.openHourGst;
        hourNets.set(h, (hourNets.get(h) || 0) + o.netProfit);
      }
      const cList = Array.from(commentStats.values()).map(c => ({ ...c, net: Number(c.net.toFixed(2)) })).sort((a, b) => b.net - a.net);
      const hSorted = Array.from(hourNets.entries()).sort((a, b) => b[1] - a[1]);
      const sess = bundle.allSessions.find(s => s.version) || {};
      items.push({
        runId: r.runId,
        shortId: r.shortId,
        label: r.label,
        currentRunDate: r.currentRunDate,
        runTime: r.runTime,
        testStartDate: r.testStartDate,
        dateRange: `${r.minDate} .. ${r.maxDate}`,
        version: sess.version || "",
        shortVersion: extractShortVersion(sess.version || ""),
        account: r.account,
        magic: r.magic,
        fileCount: r.fileCount,
        trades: orders.length,
        wins,
        losses: orders.length - wins,
        winRate: orders.length ? Number(((wins / orders.length) * 100).toFixed(1)) : 0,
        grossProfit: Number(gp.toFixed(2)),
        grossLoss: Number(gl.toFixed(2)),
        netProfit: Number(net.toFixed(2)),
        profitFactor: gl > 0 ? Number((gp / gl).toFixed(2)) : gp > 0 ? 99.99 : 0,
        maxDrawdown: Number(maxDd.toFixed(2)),
        multiCombos: multi.length,
        multiComboNet: Number(multi.reduce((s, g) => s + g.comboNet, 0).toFixed(2)),
        blockedCount: bundle.allBlocked.length,
        errorCount: bundle.allErrors.length,
        topComments: cList.slice(0, 3),
        worstComments: [...cList].reverse().filter(c => c.net < 0).slice(0, 3),
        bestHourGst: hSorted[0] ? `${hSorted[0][0]}:00 (+$${hSorted[0][1].toFixed(2)})` : "-",
        worstHourGst: hSorted.length ? `${hSorted[hSorted.length - 1][0]}:00 ($${hSorted[hSorted.length - 1][1].toFixed(2)})` : "-"
      });
    }

    return {
      execDate: execDate || "ALL",
      testStartDate: testStartDate || "ALL",
      totalRuns: items.length,
      runs: items
    };
  }

  async buildTicketJourney(env, ticketId, runId) {
    const tId = Number(ticketId);
    if (!Number.isFinite(tId) || tId <= 0) {
      throw Object.assign(new Error("Valid ticket number required."), { statusCode: 400 });
    }
    const bundle = await this.loadEnvironmentBundle(env.toUpperCase(), runId || "");
    const groups = this.assignComboGroups(bundle.orders, 2);
    const order = bundle.orders.find(o => o.ticket === tId) || null;
    const comboGroup = order ? groups.find(g => g.id === order.comboGroupId) : null;

    // Collect related partial-split lineage
    const relatedOrders = bundle.orders.filter(
      o =>
        o.ticket === tId ||
        o.parentTicket === tId ||
        o.rootTicket === tId ||
        (order && (o.ticket === order.rootTicket || o.rootTicket === order.rootTicket || o.ticket === order.parentTicket))
    );

    const targetRunKey = order ? order.runId : (runId && runId !== "__ALL__" ? runId : "");
    const matchTkt = item => item.ticket === tId && (!targetRunKey || !item.runId || item.runId === targetRunKey);
    const placement = bundle.allPlacements.find(matchTkt) || null;
    const opening = bundle.allOpenings.find(matchTkt) || null;
    const closedLog = (bundle.allClosedLogs || []).find(matchTkt) || null;
    const deletion = (bundle.allDeletions || []).find(matchTkt) || null;
    const modifications = (bundle.allModifications || [])
      .filter(matchTkt)
      .sort((a, b) => (a.msGst - b.msGst) || (a.step - b.step));
    const partialCloses = (bundle.allPartialCloses || [])
      .filter(pc => (pc.ticket === tId || pc.childTicket === tId) && (!targetRunKey || !pc.runId || pc.runId === targetRunKey))
      .sort((a, b) => a.msGst - b.msGst);
    const errors = bundle.allErrors.filter(matchTkt);

    const timeline = [];
    const pushStage = (rank, item) => timeline.push({ ...item, _rank: rank });

    if (placement) {
      pushStage(10, {
        timeGst: placement.timeGst,
        timeSrv: placement.timeSrv,
        msGst: placement.msGst,
        stage: "PLACED (Pending Signal)",
        detail: `${placement.orderType} @ ${placement.price} | SL=${placement.sl} | TP=${placement.tp} | Caller=${placement.caller || placement.method} | Why=${placement.why || placement.reason} | EMA=${placement.emaDir || "?"} Dist=${placement.emaDist || "?"} Ang=${placement.angle30 || "?"}`
      });
    }
    if (opening) {
      pushStage(20, {
        timeGst: opening.timeGst,
        timeSrv: opening.timeSrv,
        msGst: opening.msGst,
        stage: "OPENED (Market Active)",
        detail: `${opening.dir} ${opening.lots.toFixed(2)}L @ ${opening.price} | InitialSL=${opening.sl} | InitialTP=${opening.tp} | Trigger=${opening.trigger} | Caller=${opening.caller || opening.method} | Why=${opening.why || opening.reason} | EMA=${opening.emaDir || "?"} Dist=${opening.emaDist || "?"} Ang=${opening.angle30 || "?"}`
      });
    } else if (order) {
      pushStage(20, {
        timeGst: order.openTimeGst,
        timeSrv: order.openTimeSrv,
        msGst: order.openMsGst,
        stage: "OPENED (From CSV)",
        detail: `${order.type} ${order.lots.toFixed(2)}L @ ${order.openPrice} | InitialSL=${order.initialSL || order.sl} | InitialTP=${order.initialTP || order.tp} | Caller=${order.createCaller || order.methodName} | Why=${order.createReason || order.orderComment} | OpenEMA=$${order.openEmaDist}`
      });
    }
    for (const mod of modifications) {
      pushStage(30, {
        timeGst: mod.timeGst,
        timeSrv: mod.timeSrv,
        msGst: mod.msGst,
        stage: `MODIFIED #${mod.step || "?"} (${mod.caller})`,
        detail: `Why=${mod.why} | SL: ${mod.oldSL} -> ${mod.newSL} | TP: ${mod.oldTP} -> ${mod.newTP}${mod.oldOpen !== mod.newOpen ? ` | Open: ${mod.oldOpen} -> ${mod.newOpen}` : ""} | LivePx=${mod.livePx} | FloatPL=${mod.floatPL} | EMA=${mod.emaDir} Dist=${mod.emaDist} Ang=${mod.angle30}`
      });
    }
    for (const pc of partialCloses) {
      pushStage(35, {
        timeGst: pc.timeGst,
        timeSrv: pc.timeSrv,
        msGst: pc.msGst,
        stage: `PARTIAL CLOSE (${pc.caller})`,
        detail: `Closed ${pc.closedLots.toFixed(2)}L of ${pc.origLots.toFixed(2)}L @ ${pc.closePrice} | Child=#${pc.childTicket || "NONE"} (${pc.remLots.toFixed(2)}L) | EstPL=${pc.estPL} | Why=${pc.why}`
      });
    }
    for (const err of errors) {
      pushStage(40, {
        timeGst: err.timeGst,
        timeSrv: err.timeSrv,
        msGst: err.msGst,
        stage: `ERROR #${err.errCode} (${err.op})`,
        detail: `${err.errDesc} | Caller=${err.caller} | ${err.details}`
      });
    }
    if (deletion) {
      pushStage(50, {
        timeGst: deletion.timeGst,
        timeSrv: deletion.timeSrv,
        msGst: deletion.msGst,
        stage: `DELETED PENDING (${deletion.caller})`,
        detail: `${deletion.orderType} ${deletion.lots.toFixed(2)}L @ ${deletion.price} cancelled before fill | Why=${deletion.why} | CreatedBy=${deletion.createCaller} (${deletion.createWhy}) | EMADir=${deletion.emaDir} Dist=${deletion.emaDist}`
      });
    }
    if (order) {
      pushStage(60, {
        timeGst: order.closeTimeGst,
        timeSrv: order.closeTimeSrv,
        msGst: order.closeMsGst,
        stage: `CLOSED (${order.closingFunction})`,
        detail: `Close @ ${order.closePrice} | FinalSL=${order.sl} FinalTP=${order.tp} | Net=${order.netProfit >= 0 ? "+" : ""}$${order.netProfit.toFixed(2)} [${order.outcome}] | Caller=${order.closeCaller || order.closingFunction} | ExitReason=${order.exitReason} | LossReason=${order.lossReason} | TotalMods=${order.modCount}${order.lastModifyCaller ? ` (LastMod=${order.lastModifyCaller})` : ""} | CloseWith=${order.comboSize} orders (Combo Net ${order.comboNet >= 0 ? "+" : ""}$${order.comboNet.toFixed(2)})`
      });
    }

    timeline.sort((a, b) => {
      const ma = Number.isFinite(a.msGst) ? a.msGst : 0;
      const mb = Number.isFinite(b.msGst) ? b.msGst : 0;
      if (ma !== mb) return ma - mb;
      return (a._rank || 0) - (b._rank || 0);
    });
    for (const step of timeline) delete step._rank;

    // Find nearby blocked events within +-120 seconds of open if order exists
    let nearbyBlocks = [];
    if (order && Number.isFinite(order.openMsGst)) {
      nearbyBlocks = bundle.allBlocked
        .filter(b => Math.abs(b.msGst - order.openMsGst) <= 120000)
        .slice(-15);
    }

    return {
      ticket: tId,
      env: bundle.env,
      runId: bundle.runId,
      order,
      placement,
      opening,
      closedLog,
      deletion,
      modifications,
      partialCloses,
      errors,
      timeline,
      comboGroup,
      relatedOrders,
      nearbyBlocks
    };
  }
}

module.exports = {
  ReportEngine,
  listCanonicalFiles,
  listEnvFiles,
  resolveSafeFile
};
