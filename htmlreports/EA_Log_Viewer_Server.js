"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs/promises");
const fsSync = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const { ReportEngine, listCanonicalFiles, resolveSafeFile } = require("./EA_Log_Report_Engine");
const {
  analyzeAiOrders,
  loadAiMemory,
  saveAiMemory,
  applyRunToMemory,
  summarizeMemory,
  createEmptyMemory
} = require("./EA_AI_Orders_Engine");
const { runAiPatternLab, replayAllOrdersOnM1 } = require("./EA_Candle_Pattern_AI");

const AI_MEMORY_FILE = path.join(__dirname, "ai_orders_memory.json");
const candleCache = new Map();
const CANDLE_CACHE_TTL_MS = 60000;
const aiBundleCache = new Map();
const AI_BUNDLE_CACHE_TTL_MS = 25000;
let defaultTesterRunCache = { at: 0, runId: "" };
let filesListCache = { at: 0, list: null };

const HOST = "127.0.0.1";
const PORT = Number(process.env.PORT) || 1234;
const INGEST_HOST = process.env.INGEST_HOST || "0.0.0.0";
const INGEST_PORT = Number(process.env.INGEST_PORT) || 1235;
const INGEST_TOKEN_FILE = path.join(__dirname, ".log_ingest_token");
const INGEST_MAX_BYTES = 10 * 1024 * 1024;
const INGEST_SAFE_NAME_RE = /^(LIVE|DEMO)_[A-Za-z0-9._-]{1,120}\.(log|csv|txt)$/i;
const INGEST_CONNECTED_TIMEOUT_MS = 35000;
const ingestStatus = {
  lastPushAt: 0,
  lastFilePushAt: 0,
  lastFile: "",
  lastEnv: "",
  lastBytes: 0,
  totalPushes: 0,
  totalBytes: 0,
  lastClientIp: ""
};
function detectTerminalRoot(startDir) {
  let cur = path.resolve(startDir);
  for (let i = 0; i < 6; i++) {
    const parent = path.dirname(cur);
    if (parent === cur) break;
    if (fsSync.existsSync(path.join(cur, "MQL4", "Files")) || fsSync.existsSync(path.join(cur, "history"))) {
      return cur;
    }
    cur = parent;
  }
  return path.resolve(startDir, "..", "..", "..");
}
const TERMINAL_ROOT = detectTerminalRoot(__dirname);
const REPO_ROOT = path.resolve(__dirname, "..");
const REPO_EA_LOGS_REL = path.relative(TERMINAL_ROOT, path.join(REPO_ROOT, "EA_Logs")).split(path.sep).join("/");
const VIEWER_FILE = path.join(__dirname, "EA_Log_Viewer.html");
const PERF_VIEWER_FILE = path.join(__dirname, "Method_Time_Performance_Report.html");
const STAIRCASE_DOC_FILE = path.join(__dirname, "Staircase_Strategy_Doc.html");
const STAIRCASE_DAYWISE_FILE = path.join(__dirname, "Staircase_DayWise_Data.json");
const BOOKMARKS_HTML_FILE = path.join(__dirname, "Bookmarked_Versions.html");
const BOOKMARKS_DATA_FILE = path.join(__dirname, "Bookmarked_Versions_Data.json");
const SLIPPAGE_HTML_FILE = path.join(__dirname, "Slippage_History.html");
const HISTORY_ROOT = path.join(TERMINAL_ROOT, "history");
const ALLOWED_TFS = [1, 5, 15, 30, 60, 240, 1440];
const LOG_ROOTS = [
  REPO_EA_LOGS_REL,
  "MQL4/Experts/EA_Logs",
  "MQL4/Files/EA_Logs",
  "tester/files/EA_Logs",
  "logs",
  "MQL4/Logs",
  "tester/logs"
].filter((v, i, a) => v && !v.startsWith("..") && a.indexOf(v) === i);
const HTML_ROUTES = new Set(["/", "/EA_Log_Viewer.html", "/tester", "/demo", "/live", "/compare", "/logs"]);
const ALLOWED_HOSTS = new Set([`${HOST}:${PORT}`, `localhost:${PORT}`]);
const ALLOWED_ORIGINS = new Set([`http://${HOST}:${PORT}`, `http://localhost:${PORT}`]);

async function readHstRange(filePath, targetTfMin, fromSec, toSec, maxBars) {
  const fh = await fs.open(filePath, "r");
  try {
    const st = await fh.stat();
    if (st.size < 148) return null;
    const hdr = Buffer.alloc(148);
    await fh.read(hdr, 0, 148, 0);
    const version = hdr.readInt32LE(0);
    const barSize = version === 401 ? 60 : 44;
    const count = Math.floor((st.size - 148) / barSize);
    if (count <= 0) return null;
    const rec = Buffer.alloc(barSize);
    const readTimeAt = async (idx) => {
      await fh.read(rec, 0, barSize, 148 + idx * barSize);
      return version === 401 ? Number(rec.readBigInt64LE(0)) : rec.readInt32LE(0);
    };
    const fileFirstSec = await readTimeAt(0);
    const fileLastSec = await readTimeAt(count - 1);
    const effFrom = fromSec > 0 ? fromSec : Math.max(fileFirstSec, fileLastSec - targetTfMin * 60 * maxBars);
    const effTo = toSec > 0 ? toSec : fileLastSec;

    // Binary search start index (first bar with t >= effFrom)
    let lo = 0, hi = count - 1, startIdx = count;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const t = await readTimeAt(mid);
      if (t >= effFrom) { startIdx = mid; hi = mid - 1; }
      else lo = mid + 1;
    }
    // Binary search end index (last bar with t <= effTo)
    lo = 0; hi = count - 1; let endIdx = -1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const t = await readTimeAt(mid);
      if (t <= effTo) { endIdx = mid; lo = mid + 1; }
      else hi = mid - 1;
    }
    if (startIdx > endIdx || startIdx >= count || endIdx < 0) {
      return { fileFirstSec, fileLastSec, candles: [], truncated: false };
    }
    // Limit raw M1 read so huge multi-month requests stay instant
    const rawCap = Math.min(200000, Math.max(maxBars * 60, 12000));
    if (endIdx - startIdx + 1 > rawCap) {
      startIdx = endIdx - rawCap + 1;
    }
    const readCount = endIdx - startIdx + 1;
    const buf = Buffer.alloc(readCount * barSize);
    await fh.read(buf, 0, buf.length, 148 + startIdx * barSize);

    const bucketSec = targetTfMin * 60;
    const out = [];
    for (let i = 0; i < readCount; i++) {
      const off = i * barSize;
      let t, o, h, l, c, v;
      if (version === 401) {
        t = Number(buf.readBigInt64LE(off));
        o = buf.readDoubleLE(off + 8);
        h = buf.readDoubleLE(off + 16);
        l = buf.readDoubleLE(off + 24);
        c = buf.readDoubleLE(off + 32);
        v = Number(buf.readBigInt64LE(off + 40));
      } else {
        t = buf.readInt32LE(off);
        o = buf.readDoubleLE(off + 4);
        l = buf.readDoubleLE(off + 12);
        h = buf.readDoubleLE(off + 20);
        c = buf.readDoubleLE(off + 28);
        v = Math.round(buf.readDoubleLE(off + 36));
      }
      if (!Number.isFinite(t) || !Number.isFinite(o) || o <= 0) continue;
      const bt = Math.floor(t / bucketSec) * bucketSec;
      const last = out.length ? out[out.length - 1] : null;
      if (last && last[0] === bt) {
        if (h > last[2]) last[2] = h;
        if (l < last[3]) last[3] = l;
        last[4] = c;
        last[5] += Math.max(0, v || 0);
      } else {
        out.push([bt, o, h, l, c, Math.max(0, v || 0)]);
      }
    }
    let truncated = false;
    if (out.length > maxBars) {
      truncated = true;
      return { fileFirstSec, fileLastSec, candles: out.slice(out.length - maxBars), truncated };
    }
    return { fileFirstSec, fileLastSec, candles: out, truncated };
  } finally {
    await fh.close();
  }
}

async function loadBestCandlesForRange(rawSymbol, targetTf, fromSec, toSec, maxBars) {
  const cacheKey = `${rawSymbol.toLowerCase()}|${targetTf}|${Math.floor(fromSec / 300)}|${Math.floor(toSec / 300)}|${maxBars}`;
  const cached = candleCache.get(cacheKey);
  if (cached && (Date.now() - cached.at) < CANDLE_CACHE_TTL_MS) return cached.data;

  let serverDirs = [];
  try { serverDirs = await fs.readdir(HISTORY_ROOT, { withFileTypes: true }); } catch { serverDirs = []; }
  const symLower = rawSymbol.toLowerCase();
  const candidates = [];
  for (const dirent of serverDirs) {
    if (!dirent.isDirectory()) continue;
    const srvDir = path.join(HISTORY_ROOT, dirent.name);
    let files = [];
    try { files = await fs.readdir(srvDir); } catch { continue; }
    for (const f of files) {
      if (!f.toLowerCase().endsWith(".hst")) continue;
      const base = f.slice(0, -4);
      const m = base.match(/^(.*?)(\d+)$/);
      if (!m) continue;
      const fSym = m[1].toLowerCase();
      const fTf = Number(m[2]);
      if (!ALLOWED_TFS.includes(fTf)) continue;
      if (fSym !== symLower && fSym !== symLower + "m") continue;
      const fullPath = path.join(srvDir, f);
      let st, hdr;
      try {
        st = await fs.stat(fullPath);
        if (st.size < 208) continue;
        const fh = await fs.open(fullPath, "r");
        try {
          const b = Buffer.alloc(148);
          await fh.read(b, 0, 148, 0);
          const ver = b.readInt32LE(0);
          const barSz = ver === 401 ? 60 : 44;
          const cnt = Math.floor((st.size - 148) / barSz);
          if (cnt <= 0) continue;
          const rec = Buffer.alloc(barSz);
          await fh.read(rec, 0, barSz, 148);
          const first = ver === 401 ? Number(rec.readBigInt64LE(0)) : rec.readInt32LE(0);
          await fh.read(rec, 0, barSz, 148 + (cnt - 1) * barSz);
          const last = ver === 401 ? Number(rec.readBigInt64LE(0)) : rec.readInt32LE(0);
          hdr = { first, last, cnt };
        } finally { await fh.close(); }
      } catch { continue; }
      const overlapStart = fromSec > 0 ? Math.max(fromSec, hdr.first) : hdr.first;
      const overlapEnd = toSec > 0 ? Math.min(toSec, hdr.last) : hdr.last;
      const overlap = Math.max(0, overlapEnd - overlapStart);
      const isTrial = dirent.name.toLowerCase().includes("trial15") ? 1 : 0;
      const exactTf = fTf === targetTf ? 2 : (fTf < targetTf ? 1 : 0);
      candidates.push({
        source: `${dirent.name}/${f}`,
        fullPath,
        fileTf: fTf,
        fileFirstSec: hdr.first,
        fileLastSec: hdr.last,
        barCount: hdr.cnt,
        overlap,
        isTrial,
        exactTf
      });
    }
  }
  if (!candidates.length) {
    return { symbol: rawSymbol, requestedTf: targetTf, effectiveTf: targetTf, source: null, fileFirstSec: 0, fileLastSec: 0, candles: [], truncated: false };
  }
  candidates.sort((a, b) => {
    const aHas = a.overlap > 0 ? 1 : 0;
    const bHas = b.overlap > 0 ? 1 : 0;
    if (aHas !== bHas) return bHas - aHas;
    if (aHas && Math.abs(a.overlap - b.overlap) > 3600) return b.overlap - a.overlap;
    if (a.exactTf !== b.exactTf) return b.exactTf - a.exactTf;
    if (a.fileTf !== b.fileTf) return a.fileTf - b.fileTf;
    if (a.isTrial !== b.isTrial) return b.isTrial - a.isTrial;
    return b.fileLastSec - a.fileLastSec;
  });
  const best = candidates[0];
  const effTf = Math.max(targetTf, best.fileTf);
  const padSec = effTf * 60 * 30;
  const res = await readHstRange(best.fullPath, effTf, fromSec > 0 ? Math.max(0, fromSec - padSec) : 0, toSec > 0 ? toSec + padSec : 0, maxBars);
  const data = {
    symbol: rawSymbol,
    requestedTf: targetTf,
    effectiveTf: effTf,
    source: best.source,
    fileFirstSec: res ? res.fileFirstSec : best.fileFirstSec,
    fileLastSec: res ? res.fileLastSec : best.fileLastSec,
    truncated: res ? res.truncated : false,
    candles: res ? res.candles : []
  };
  if (candleCache.size > 16) candleCache.delete(candleCache.keys().next().value);
  candleCache.set(cacheKey, { at: Date.now(), data });
  return data;
}

async function handleCandlesApi(requestUrl, response) {
  const rawSymbol = String(requestUrl.searchParams.get("symbol") || "BTCUSDm").trim();
  if (!/^[A-Za-z0-9._-]{1,24}$/.test(rawSymbol)) {
    sendJson(response, 400, { error: "Invalid symbol parameter." });
    return;
  }
  const reqTf = Number(requestUrl.searchParams.get("tf")) || 5;
  const targetTf = ALLOWED_TFS.includes(reqTf) ? reqTf : 5;
  const fromSec = Math.max(0, Math.floor(Number(requestUrl.searchParams.get("from")) || 0));
  const toSec = Math.max(0, Math.floor(Number(requestUrl.searchParams.get("to")) || 0));
  const maxBars = Math.min(8000, Math.max(200, Math.floor(Number(requestUrl.searchParams.get("maxBars")) || 3500)));
  const data = await loadBestCandlesForRange(rawSymbol, targetTf, fromSec, toSec, maxBars);
  sendJson(response, 200, data);
}

async function readJsonBody(request, limitBytes = 16384) {
  return new Promise((resolve, reject) => {
    let total = 0;
    const chunks = [];
    request.on("data", chunk => {
      total += chunk.length;
      if (total > limitBytes) {
        const err = new Error("Request body too large.");
        err.statusCode = 413;
        reject(err);
        request.destroy();
        return;
      }
      chunks.push(chunk);
    });
    request.on("end", () => {
      try {
        const text = Buffer.concat(chunks).toString("utf8").trim();
        resolve(text ? JSON.parse(text) : {});
      } catch {
        const err = new Error("Invalid JSON payload.");
        err.statusCode = 400;
        reject(err);
      }
    });
    request.on("error", reject);
  });
}

async function computeAiOrdersAnalysis(params) {
  const env = String(params.env || "DEMO").toUpperCase();
  if (!["TESTER", "DEMO", "LIVE"].includes(env)) {
    const err = new Error("Invalid env parameter.");
    err.statusCode = 400;
    throw err;
  }
  const tz = params.tz === "server" ? "server" : "gst";
  const dateBasis = params.dateBasis === "open" ? "open" : "close";
  const dateFrom = String(params.dateFrom || "").trim();
  const dateTo = String(params.dateTo || "").trim();
  const horizonMin = Number(params.horizon || params.horizonMin) || 60;
  const baseLot = Number(params.baseLot) || 0.01;
  const spreadRaw = params.spreadRaw !== undefined && params.spreadRaw !== "" ? Number(params.spreadRaw) : 20;

  let runId = String(params.runId || "").trim();
  if (env === "TESTER" && !runId) {
    if (defaultTesterRunCache.runId && (Date.now() - defaultTesterRunCache.at) < 30000) {
      runId = defaultTesterRunCache.runId;
    } else {
      const meta = await reportEngine.getReportMeta();
      runId = meta.defaultTesterRun || "";
      defaultTesterRunCache = { at: Date.now(), runId };
    }
  }
  const bundleKey = `${env}|${env === "TESTER" ? runId : ""}`;
  let bundle;
  const cachedBundle = aiBundleCache.get(bundleKey);
  if (cachedBundle && (Date.now() - cachedBundle.at) < AI_BUNDLE_CACHE_TTL_MS) {
    bundle = cachedBundle.bundle;
  } else {
    bundle = await reportEngine.loadEnvironmentBundle(env, env === "TESTER" ? runId : "");
    if (aiBundleCache.size > 10) aiBundleCache.delete(aiBundleCache.keys().next().value);
    aiBundleCache.set(bundleKey, { at: Date.now(), bundle });
  }

  const inWindow = d => {
    if (!d) return !dateFrom && !dateTo;
    if (dateFrom && d < dateFrom) return false;
    if (dateTo && d > dateTo) return false;
    return true;
  };
  const directionFilter = String(params.direction || "ALL").toUpperCase();
  const orders = (bundle.orders || []).filter(o => {
    const od = dateBasis === "open"
      ? (tz === "server" ? o.openDateSrv : o.openDateGst)
      : (tz === "server" ? o.closeDateSrv : o.closeDateGst);
    if (!inWindow(od)) return false;
    if (directionFilter !== "ALL" && o.type !== directionFilter) return false;
    return true;
  });
  const blockedEvents = (bundle.allBlocked || []).filter(b => {
    const bd = tz === "server" ? b.dateSrv : b.dateGst;
    if (!inWindow(bd)) return false;
    if (directionFilter !== "ALL" && b.direction !== directionFilter) return false;
    return true;
  });

  const startSession = (bundle.allSessions || []).find(s => s.symbol || s.version) || {};
  const symbol = String((orders[0] && orders[0].symbol) || startSession.symbol || "BTCUSDm").trim();
  const version = String(startSession.version || "");

  // Determine candle window covering orders + blocked events
  let minSec = Infinity, maxSec = 0;
  for (const o of orders) {
    if (Number.isFinite(o.openMsSrv) && o.openMsSrv > 0) minSec = Math.min(minSec, Math.floor(o.openMsSrv / 1000));
    if (Number.isFinite(o.closeMsSrv) && o.closeMsSrv > 0) maxSec = Math.max(maxSec, Math.floor(o.closeMsSrv / 1000));
  }
  for (const b of blockedEvents) {
    if (Number.isFinite(b.msSrv) && b.msSrv > 0) {
      const s = Math.floor(b.msSrv / 1000);
      minSec = Math.min(minSec, s);
      maxSec = Math.max(maxSec, s);
    }
  }

  let candleData = { candles: [], source: null, effectiveTf: 5 };
  if (Number.isFinite(minSec) && maxSec > 0 && maxSec >= minSec && /^[A-Za-z0-9._-]{1,24}$/.test(symbol)) {
    const spanDays = (maxSec - minSec) / 86400;
    const reqTf = spanDays <= 14 ? 1 : 5;
    const maxBars = spanDays <= 14 ? 22000 : 22000;
    const padSec = Math.max(3600, horizonMin * 60 + 1800);
    candleData = await loadBestCandlesForRange(symbol, reqTf, Math.max(0, minSec - 1800), maxSec + padSec, maxBars);
  }

  const memory = await loadAiMemory(AI_MEMORY_FILE);
  const analysis = analyzeAiOrders({
    orders,
    blockedEvents,
    sessions: bundle.allSessions || [],
    candles: candleData.candles || [],
    candleSource: candleData.source || null,
    candleTfMin: candleData.effectiveTf || 5,
    env,
    runId: bundle.runId || runId,
    symbol,
    version,
    horizonMin,
    baseLot,
    spreadRaw,
    memory
  });
  return { analysis, memory };
}

const reportEngine = new ReportEngine(TERMINAL_ROOT, LOG_ROOTS);

function setCommonHeaders(response) {
  response.setHeader("X-Content-Type-Options", "nosniff");
  response.setHeader("Referrer-Policy", "no-referrer");
  response.setHeader("Cache-Control", "no-store");
}

function sendJson(response, statusCode, value) {
  setCommonHeaders(response);
  response.writeHead(statusCode, { "Content-Type": "application/json; charset=utf-8" });
  response.end(JSON.stringify(value));
}

async function handleRequest(request, response) {
  setCommonHeaders(response);
  if (!ALLOWED_HOSTS.has(request.headers.host)) {
    sendJson(response, 403, { error: "Requests must use the local viewer address." });
    return;
  }
  if (request.headers.origin && !ALLOWED_ORIGINS.has(request.headers.origin)) {
    sendJson(response, 403, { error: "Cross-origin requests are not allowed." });
    return;
  }
  const url = new URL(request.url, `http://${request.headers.host}`);

  // Local-only POST route for replaying ALL real MT4 orders (every comment & family) on M1 .hst candles
  if (request.method === "POST" && url.pathname === "/api/node-compare-orders") {
    try {
      const body = await readJsonBody(request, 8 * 1024 * 1024);
      const symbol = String((body && body.symbol) || "BTCUSDm").trim();
      if (!/^[A-Za-z0-9._-]{1,24}$/.test(symbol)) {
        sendJson(response, 400, { error: "Invalid symbol parameter." });
        return;
      }
      const orders = Array.isArray(body && body.orders) ? body.orders : [];
      const result = replayAllOrdersOnM1({
        terminalRoot: TERMINAL_ROOT,
        symbol,
        spreadRaw: body && body.spreadRaw !== undefined ? Number(body.spreadRaw) : 20,
        tp1: body && body.tp1 ? Number(body.tp1) : 500,
        sl1: body && body.sl1 ? Number(body.sl1) : 1000,
        tp2: body && body.tp2 ? Number(body.tp2) : 500,
        sl2: body && body.sl2 ? Number(body.sl2) : 2000,
        tp3: body && body.tp3 ? Number(body.tp3) : 1000,
        sl3: body && body.sl3 ? Number(body.sl3) : 2000,
        tp4: body && body.tp4 ? Number(body.tp4) : 500,
        sl4: body && body.sl4 ? Number(body.sl4) : 20000,
        tp5: body && body.tp5 ? Number(body.tp5) : 100,
        sl5: body && body.sl5 ? Number(body.sl5) : 20000,
        tp6: body && body.tp6 ? Number(body.tp6) : 200,
        sl6: body && body.sl6 ? Number(body.sl6) : 20000,
        holdMin: body && body.holdMin !== undefined ? Number(body.holdMin) : 0,
        cutoffTimeSrv: (body && body.cutoffTimeSrv) || "",
        cutoffTimeGst: (body && body.cutoffTimeGst) || "",
        orders
      });
      sendJson(response, 200, result);
    } catch (error) {
      console.error("Node ALL-orders replay failed:", error);
      sendJson(response, error.statusCode || 500, { error: error.message || "Node ALL-orders replay failed." });
    }
    return;
  }

  // Local-only POST routes for persistent AI observation memory
  if (request.method === "POST" && (url.pathname === "/api/ai-memory/learn" || url.pathname === "/api/ai-memory/reset")) {
    try {
      if (url.pathname === "/api/ai-memory/reset") {
        const empty = createEmptyMemory();
        await saveAiMemory(AI_MEMORY_FILE, empty);
        sendJson(response, 200, { ok: true, memorySummary: summarizeMemory(empty) });
        return;
      }
      const body = await readJsonBody(request, 16384);
      const { analysis, memory } = await computeAiOrdersAnalysis(body || {});
      const learnRes = applyRunToMemory(memory, analysis);
      if (learnRes.updated) await saveAiMemory(AI_MEMORY_FILE, memory);
      sendJson(response, 200, {
        ok: true,
        ...learnRes,
        memorySummary: summarizeMemory(memory)
      });
    } catch (error) {
      console.error("AI memory POST failed:", error);
      sendJson(response, error.statusCode || 500, { error: error.message || "AI memory update failed." });
    }
    return;
  }

  // Local-only POST route for persisting bookmarked EA versions & benchmarks
  if (request.method === "POST" && url.pathname === "/api/bookmarks") {
    try {
      const body = await readJsonBody(request, 2 * 1024 * 1024);
      if (!body || !Array.isArray(body.bookmarks)) {
        sendJson(response, 400, { error: "Invalid bookmarks payload." });
        return;
      }
      const clean = {
        schemaVersion: 1,
        updatedAt: new Date().toISOString(),
        benchmarkId: String(body.benchmarkId || (body.bookmarks[0] && body.bookmarks[0].id) || ""),
        bookmarks: body.bookmarks
      };
      const tmp = BOOKMARKS_DATA_FILE + ".tmp";
      await fs.writeFile(tmp, JSON.stringify(clean, null, 2), "utf8");
      await fs.rename(tmp, BOOKMARKS_DATA_FILE);
      sendJson(response, 200, { ok: true, count: clean.bookmarks.length, benchmarkId: clean.benchmarkId });
    } catch (error) {
      console.error("Bookmarks POST failed:", error);
      sendJson(response, error.statusCode || 500, { error: error.message || "Could not save Bookmarked_Versions_Data.json." });
    }
    return;
  }

  if (request.method !== "GET") {
    response.setHeader("Allow", "GET, POST");
    sendJson(response, 405, { error: "Only GET requests are supported (POST allowed for /api/ai-memory/* and /api/node-compare-orders)." });
    return;
  }
  if (HTML_ROUTES.has(url.pathname)) {
    try {
      const html = await fs.readFile(VIEWER_FILE);
      response.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Content-Security-Policy": "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'"
      });
      response.end(html);
    } catch (error) {
      console.error("Could not read the HTML viewer:", error);
      sendJson(response, 500, { error: "Could not read EA_Log_Viewer.html." });
    }
    return;
  }

  if (url.pathname === "/perf" || url.pathname === "/Method_Time_Performance_Report.html") {
    try {
      const html = await fs.readFile(PERF_VIEWER_FILE);
      response.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Content-Security-Policy": "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'"
      });
      response.end(html);
    } catch (error) {
      console.error("Could not read Method_Time_Performance_Report.html:", error);
      sendJson(response, 500, { error: "Could not read Method_Time_Performance_Report.html." });
    }
    return;
  }

  if (url.pathname === "/staircasedoc" || url.pathname === "/Staircase_Strategy_Doc.html") {
    try {
      const html = await fs.readFile(STAIRCASE_DOC_FILE);
      response.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Content-Security-Policy": "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'self'"
      });
      response.end(html);
    } catch (error) {
      console.error("Could not read Staircase_Strategy_Doc.html:", error);
      sendJson(response, 500, { error: "Could not read Staircase_Strategy_Doc.html." });
    }
    return;
  }

  if (url.pathname === "/bookmarks" || url.pathname === "/Bookmarked_Versions.html") {
    try {
      const html = await fs.readFile(BOOKMARKS_HTML_FILE);
      response.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Content-Security-Policy": "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'self'"
      });
      response.end(html);
    } catch (error) {
      console.error("Could not read Bookmarked_Versions.html:", error);
      sendJson(response, 500, { error: "Could not read Bookmarked_Versions.html." });
    }
    return;
  }

  if (url.pathname === "/slippage" || url.pathname === "/Slippage_History.html") {
    try {
      const html = await fs.readFile(SLIPPAGE_HTML_FILE);
      response.writeHead(200, {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "no-store"
      });
      response.end(html);
    } catch (error) {
      console.error("Could not read Slippage_History.html:", error);
      sendJson(response, 500, { error: "Could not read Slippage_History.html." });
    }
    return;
  }

  if (url.pathname === "/api/slippage") {
    try {
      const envFilter = String(url.searchParams.get("env") || "ALL").toUpperCase();
      const evtFilter = String(url.searchParams.get("event") || "ALL").toUpperCase();
      const daysParam = String(url.searchParams.get("days") || "ALL").toUpperCase();
      const limit = Math.max(50, Math.min(2000, Number(url.searchParams.get("limit")) || 500));
      const payload = await collectSlippageHistory({ envFilter, evtFilter, daysParam, limit });
      sendJson(response, 200, payload);
    } catch (error) {
      console.error("Slippage API failed:", error);
      sendJson(response, 500, { error: error.message || "Could not collect slippage history." });
    }
    return;
  }

  if (url.pathname === "/Bookmarked_Versions_Data.json" || url.pathname === "/api/bookmarks") {
    try {
      const json = await fs.readFile(BOOKMARKS_DATA_FILE);
      response.writeHead(200, {
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": "no-store"
      });
      response.end(json);
    } catch (error) {
      sendJson(response, 200, { schemaVersion: 1, benchmarkId: "", bookmarks: [] });
    }
    return;
  }

  if (url.pathname === "/Staircase_DayWise_Data.json" || url.pathname === "/api/staircase-daywise") {
    try {
      const json = await fs.readFile(STAIRCASE_DAYWISE_FILE);
      response.writeHead(200, {
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": "no-store"
      });
      response.end(json);
    } catch (error) {
      sendJson(response, 404, { error: "Staircase_DayWise_Data.json not found." });
    }
    return;
  }

  if (url.pathname === "/api/candles") {
    try {
      await handleCandlesApi(url, response);
    } catch (error) {
      console.error("Could not read HST candles:", error);
      sendJson(response, 500, { error: error.message || "Could not load candle history." });
    }
    return;
  }

  if (url.pathname === "/api/method-perf") {
    try {
      const readLatestPerf = async (relDir) => {
        const absDir = path.join(TERMINAL_ROOT, relDir);
        let names = [];
        try { names = await fs.readdir(absDir); } catch { return null; }
        const matches = names.filter(n => /_MethodTimePerf_.*\.csv$/i.test(n));
        if (!matches.length) return null;
        let newest = null;
        for (const n of matches) {
          const full = path.join(absDir, n);
          const st = await fs.stat(full);
          if (!newest || st.mtimeMs > newest.mtimeMs) newest = { name: n, full, mtimeMs: st.mtimeMs };
        }
        const text = await fs.readFile(newest.full, "utf8");
        const lines = text.split(/\r?\n/).filter(Boolean);
        if (lines.length < 2) return null;
        const parseLine = (line) => {
          const out = []; let cur = ""; let inQ = false;
          for (let i = 0; i < line.length; i++) {
            const ch = line[i];
            if (ch === '"') { if (inQ && line[i + 1] === '"') { cur += '"'; i++; } else inQ = !inQ; }
            else if (ch === ',' && !inQ) { out.push(cur); cur = ""; }
            else cur += ch;
          }
          out.push(cur);
          return out;
        };
        const headers = parseLine(lines[0]);
        const rows = [];
        let meta = null;
        for (let i = 1; i < lines.length; i++) {
          const cols = parseLine(lines[i]);
          if (cols.length < 18) continue;
          const o = {};
          headers.forEach((h, idx) => o[h] = cols[idx] || "");
          if (!meta) {
            meta = {
              mode: o.Mode, version: o.Version, symbol: o.Symbol, period: o.Period,
              account: o.Account, magic: o.Magic, updatedAt: o.UpdatedAt,
              ticks: Number(o.Ticks) || 0, elapsedWallSec: Number(o.ElapsedWallSec) || 0,
              totalTickMs: Number(o.TotalTickMs) || 0,
              filePath: path.join(relDir, newest.name).replace(/\\/g, "/")
            };
          }
          rows.push({
            slotId: Number(o.SlotId) || 0,
            methodName: o.MethodName,
            calls: Number(o.Calls) || 0,
            totalMs: Number(o.TotalMs) || 0,
            avgUs: Number(o.AvgUs) || 0,
            maxMs: Number(o.MaxMs) || 0,
            lastUs: Number(o.LastUs) || 0,
            pctOfOnTick: Number(o.PctOfOnTick) || 0,
            pctOfMeasured: Number(o.PctOfMeasured) || 0,
            callsPerTick: Number(o.CallsPerTick) || 0,
            over1ms: Number(o.Over1ms) || 0,
            over10ms: Number(o.Over10ms) || 0,
            over50ms: Number(o.Over50ms) || 0
          });
        }
        return meta ? { meta, rows } : null;
      };
      const [demo, tester, live] = await Promise.all([
        readLatestPerf("MQL4/Files/EA_Logs/DEMO"),
        readLatestPerf("tester/files/EA_Logs/TESTER"),
        readLatestPerf("MQL4/Files/EA_Logs/LIVE")
      ]);
      sendJson(response, 200, { demo, tester, live });
    } catch (error) {
      console.error("Could not load method perf CSVs:", error);
      sendJson(response, 500, { error: error.message || "Could not load method perf CSVs." });
    }
    return;
  }

  if (url.pathname === "/api/ingest/status") {
    const now = Date.now();
    const ageMs = ingestStatus.lastPushAt > 0 ? (now - ingestStatus.lastPushAt) : null;
    const connected = ageMs !== null && ageMs <= INGEST_CONNECTED_TIMEOUT_MS;
    sendJson(response, 200, {
      ok: true,
      connected,
      ageSec: ageMs !== null ? Math.round(ageMs / 1000) : null,
      lastPushAt: ingestStatus.lastPushAt || null,
      lastFilePushAt: ingestStatus.lastFilePushAt || null,
      lastFile: ingestStatus.lastFile,
      lastEnv: ingestStatus.lastEnv,
      lastBytes: ingestStatus.lastBytes,
      totalPushes: ingestStatus.totalPushes,
      totalBytes: ingestStatus.totalBytes,
      lastClientIp: ingestStatus.lastClientIp,
      ingestPort: INGEST_PORT
    });
    return;
  }

  if (url.pathname === "/api/files") {
    try {
      const force = url.searchParams.get("refresh") === "1";
      const envParam = String(url.searchParams.get("env") || "ALL").toUpperCase();
      let files;
      if (envParam === "LIVE" || envParam === "DEMO") {
        // Direct fast scan: avoids scanning 11,000+ Common/TESTER files (drops 6s -> ~3ms)
        const candidates = [
          { relBase: `${REPO_EA_LOGS_REL}/${envParam}`, abs: path.join(REPO_ROOT, "EA_Logs", envParam), src: "terminal" },
          { relBase: `MQL4/Experts/EA_Logs/${envParam}`, abs: path.join(TERMINAL_ROOT, "MQL4", "Experts", "EA_Logs", envParam), src: "terminal" },
          { relBase: `MQL4/Files/EA_Logs/${envParam}`,   abs: path.join(TERMINAL_ROOT, "MQL4", "Files", "EA_Logs", envParam),   src: "terminal" },
          { relBase: `COMMON/EA_Logs/${envParam}`,       abs: path.resolve(TERMINAL_ROOT, "..", "Common", "Files", "EA_Logs", envParam), src: "common" }
        ];
        const byName = new Map();
        for (const cand of candidates) {
          let names = [];
          try { names = await fs.readdir(cand.abs); } catch (_) { continue; }
          for (const nm of names) {
            const ext = path.extname(nm).toLowerCase();
            if (![".log", ".csv", ".txt"].includes(ext)) continue;
            const fp = path.join(cand.abs, nm);
            let st;
            try { st = await fs.stat(fp); } catch (_) { continue; }
            if (!st.isFile()) continue;
            const prev = byName.get(nm);
            if (!prev || st.size > prev.size || (st.size === prev.size && st.mtimeMs > prev.lastModified)) {
              byName.set(nm, {
                path: `${cand.relBase}/${nm}`,
                name: nm,
                size: st.size,
                lastModified: st.mtimeMs,
                env: envParam,
                kind: ext === ".csv" ? "orders_csv" : (ext === ".log" ? "ea_log" : "txt"),
                runId: `${envParam}_FAST`,
                runLabel: envParam,
                fileDate: (nm.match(/(\d{4}-\d{2}-\d{2})/) || ["", ""])[1],
                account: (nm.match(/Acc(\d+)/) || ["", ""])[1],
                magic: (nm.match(/_M(\d+)/) || ["", ""])[1],
                source: cand.src
              });
            }
          }
        }
        files = Array.from(byName.values()).sort((a, b) => b.name.localeCompare(a.name));
      } else {
        if (!force && filesListCache.list && (Date.now() - filesListCache.at) < 15000) {
          files = filesListCache.list;
        } else {
          files = await listCanonicalFiles(TERMINAL_ROOT, LOG_ROOTS);
          filesListCache = { at: Date.now(), list: files };
        }
      }
      sendJson(response, 200, files.map(f => ({
        path: f.path,
        name: f.name,
        size: f.size,
        lastModified: f.lastModified,
        env: f.env,
        kind: f.kind,
        runId: f.runId,
        runLabel: f.runLabel,
        fileDate: f.fileDate,
        account: f.account,
        magic: f.magic,
        source: f.source
      })));
    } catch (error) {
      console.error("Could not scan configured MT4 log folders:", error);
      sendJson(response, 500, { error: "Could not scan the configured MT4 log folders." });
    }
    return;
  }

  if (url.pathname === "/api/ai-patterns") {
    try {
      const sp = url.searchParams;
      const symbol = String(sp.get("symbol") || "BTCUSDm").trim();
      if (!/^[A-Za-z0-9._-]{1,24}$/.test(symbol)) {
        sendJson(response, 400, { error: "Invalid symbol parameter." });
        return;
      }
      const enabledRaw = String(sp.get("enabled") || "").trim();
      const enabledIds = enabledRaw ? enabledRaw.split(",").map(s => s.trim()).filter(Boolean) : null;
      const result = runAiPatternLab({
        terminalRoot: TERMINAL_ROOT,
        symbol,
        dateFrom: sp.get("dateFrom") || "",
        dateTo: sp.get("dateTo") || "",
        tz: sp.get("tz") === "server" ? "server" : "gst",
        fullHistory: sp.get("fullHistory") === "1" || sp.get("fullHistory") === "true",
        lot: Number(sp.get("lot")) || 0.01,
        spreadRaw: sp.get("spreadRaw") !== null && sp.get("spreadRaw") !== "" ? Number(sp.get("spreadRaw")) : 20,
        singlePosPerPattern: sp.get("singlePos") !== "0",
        enabledIds,
        maxTradesReturned: Number(sp.get("maxTrades")) || 1500
      });
      sendJson(response, 200, result);
    } catch (error) {
      console.error("Could not run AI Pattern Lab:", error);
      sendJson(response, 500, { error: error.message || "Could not run AI Pattern Lab." });
    }
    return;
  }

  if (url.pathname === "/api/ai-orders") {
    try {
      const params = Object.fromEntries(url.searchParams.entries());
      const { analysis } = await computeAiOrdersAnalysis(params);
      sendJson(response, 200, analysis);
    } catch (error) {
      console.error("Could not generate AI orders analysis:", error);
      sendJson(response, error.statusCode || 500, { error: error.message || "Could not generate AI orders analysis." });
    }
    return;
  }

  if (url.pathname === "/api/ai-memory") {
    try {
      const memory = await loadAiMemory(AI_MEMORY_FILE);
      sendJson(response, 200, summarizeMemory(memory));
    } catch (error) {
      console.error("Could not load AI memory:", error);
      sendJson(response, 500, { error: error.message || "Could not load AI memory." });
    }
    return;
  }

  if (url.pathname === "/api/report-meta") {
    try {
      const force = url.searchParams.get("refresh") === "1";
      sendJson(response, 200, await reportEngine.getReportMeta(force));
    } catch (error) {
      console.error("Could not build report metadata:", error);
      sendJson(response, 500, { error: "Could not build report metadata." });
    }
    return;
  }

  if (url.pathname === "/api/report") {
    try {
      const params = Object.fromEntries(url.searchParams.entries());
      sendJson(response, 200, await reportEngine.buildReport(params));
    } catch (error) {
      console.error("Could not generate report:", error);
      sendJson(response, error.statusCode || 500, { error: error.message || "Could not generate report." });
    }
    return;
  }

  if (url.pathname === "/api/tester-runs") {
    try {
      const params = Object.fromEntries(url.searchParams.entries());
      sendJson(response, 200, await reportEngine.buildTesterRunsBreakdown(params));
    } catch (error) {
      console.error("Could not list tester runs:", error);
      sendJson(response, error.statusCode || 500, { error: error.message || "Could not list tester runs." });
    }
    return;
  }

  if (url.pathname === "/api/compare") {
    try {
      const limit = Number(url.searchParams.get("limit")) || 25;
      const force = url.searchParams.get("refresh") === "1";
      sendJson(response, 200, await reportEngine.buildComparison(limit, force));
    } catch (error) {
      console.error("Could not build comparison:", error);
      sendJson(response, error.statusCode || 500, { error: error.message || "Could not build comparison." });
    }
    return;
  }

  if (url.pathname === "/api/ticket") {
    try {
      const env = url.searchParams.get("env") || "DEMO";
      const ticket = url.searchParams.get("ticket");
      const runId = url.searchParams.get("runId") || "";
      sendJson(response, 200, await reportEngine.buildTicketJourney(env, ticket, runId));
    } catch (error) {
      console.error("Could not build ticket journey:", error);
      sendJson(response, error.statusCode || 500, { error: error.message || "Could not inspect ticket." });
    }
    return;
  }

  if (url.pathname === "/api/file") {
    try {
      const { realPath, stat } = await resolveSafeFile(TERMINAL_ROOT, LOG_ROOTS, url.searchParams.get("path"));
      const rangeHeader = request.headers.range;
      if (rangeHeader) {
        const range = rangeHeader.match(/^bytes=(\d+)-(\d*)$/);
        if (!range) {
          response.setHeader("Content-Range", `bytes */${stat.size}`);
          response.writeHead(416);
          response.end();
          return;
        }
        const start = Number(range[1]);
        const end = range[2] ? Math.min(Number(range[2]), stat.size - 1) : stat.size - 1;
        if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start < 0 || start >= stat.size || end < start) {
          response.setHeader("Content-Range", `bytes */${stat.size}`);
          response.writeHead(416);
          response.end();
          return;
        }
        response.writeHead(206, {
          "Content-Type": "application/octet-stream",
          "Accept-Ranges": "bytes",
          "Content-Range": `bytes ${start}-${end}/${stat.size}`,
          "Content-Length": end - start + 1
        });
        const rangeStream = fsSync.createReadStream(realPath, { start, end });
        rangeStream.on("error", error => {
          console.error("Could not stream an MT4 log range:", error);
          if (response.headersSent) response.destroy(error);
          else sendJson(response, 500, { error: "Could not read the requested log range." });
        });
        rangeStream.pipe(response);
        return;
      }
      response.writeHead(200, {
        "Content-Type": "application/octet-stream",
        "Accept-Ranges": "bytes",
        "Content-Length": stat.size
      });
      const stream = fsSync.createReadStream(realPath);
      stream.on("error", error => {
        console.error("Could not stream an MT4 log file:", error);
        if (response.headersSent) response.destroy(error);
        else sendJson(response, 500, { error: "Could not read the requested log file." });
      });
      stream.pipe(response);
    } catch (error) {
      const statusCode = error.statusCode || (error.code === "ENOENT" ? 404 : 500);
      if (statusCode === 500) console.error("Could not resolve an MT4 log file:", error);
      sendJson(response, statusCode, { error: error.message || "Could not read the requested log file." });
    }
    return;
  }

  if (url.pathname === "/api/file-info") {
    try {
      const { stat } = await resolveSafeFile(TERMINAL_ROOT, LOG_ROOTS, url.searchParams.get("path"));
      sendJson(response, 200, { size: stat.size, lastModified: stat.mtimeMs });
    } catch (error) {
      const statusCode = error.statusCode || (error.code === "ENOENT" ? 404 : 500);
      if (statusCode === 500) console.error("Could not inspect an MT4 log file:", error);
      sendJson(response, statusCode, { error: error.message || "Could not inspect the requested log file." });
    }
    return;
  }

  sendJson(response, 404, { error: "Not found." });
}

function parseSimpleCsvLine(line) {
  const out = [];
  let cur = "";
  let inQ = false;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (inQ) {
      if (ch === '"' && line[i + 1] === '"') { cur += '"'; i++; }
      else if (ch === '"') inQ = false;
      else cur += ch;
    } else {
      if (ch === '"') inQ = true;
      else if (ch === ",") { out.push(cur); cur = ""; }
      else cur += ch;
    }
  }
  out.push(cur);
  return out;
}

async function listDirSafe(dirPath) {
  try {
    const entries = await fs.readdir(dirPath, { withFileTypes: true });
    return entries.filter(e => e.isFile()).map(e => path.join(dirPath, e.name));
  } catch (_) {
    return [];
  }
}

const spreadFileCache = new Map();
const slippageCsvFileCache = new Map();
const ordersSlipFileCache = new Map();
const execQualityFileCache = new Map();
const slippageResponseCache = new Map();
const slippageInflight = new Map();
const SLIPPAGE_RESPONSE_TTL_MS = 5000;

function trimMapCache(map, maxEntries = 400) {
  while (map.size > maxEntries) {
    map.delete(map.keys().next().value);
  }
}

async function pickUniqueEnvFiles(envDirs, nameFilter, testerCap = 60) {
  const seenDirs = new Set();
  const pickedByName = new Map();
  for (const { env, dir } of envDirs) {
    const dirKey = path.resolve(dir).toLowerCase();
    if (seenDirs.has(dirKey)) continue;
    seenDirs.add(dirKey);
    let files = (await listDirSafe(dir)).filter(f => nameFilter(path.basename(f))).sort();
    if (env === "TESTER" && testerCap > 0 && files.length > testerCap) files = files.slice(-testerCap);
    for (const fp of files) {
      let st;
      try { st = await fs.stat(fp); } catch (_) { continue; }
      const key = `${env}|${path.basename(fp)}`;
      const prev = pickedByName.get(key);
      if (!prev || st.size > prev.st.size || (st.size === prev.st.size && st.mtimeMs > prev.st.mtimeMs)) {
        pickedByName.set(key, { env, fp, st });
      }
    }
  }
  return Array.from(pickedByName.values()).sort((a, b) => path.basename(a.fp).localeCompare(path.basename(b.fp)));
}

async function collectSpreadStats(envDirs) {
  let samples = 0, sumPts = 0, minPts = Infinity, maxPts = -Infinity, latestPts = 0, latestFile = "", filesScanned = 0;
  const re = /Spread=(\d+)\s*pts/g;
  const uniqueFiles = await pickUniqueEnvFiles(envDirs, nm => nm.endsWith(".log"), 30);
  // Keep historical cap of 60 logs per non-TESTER env
  const capped = [];
  const envCounts = new Map();
  for (let i = uniqueFiles.length - 1; i >= 0; i--) {
    const u = uniqueFiles[i];
    const cap = u.env === "TESTER" ? 30 : 60;
    const c = envCounts.get(u.env) || 0;
    if (c >= cap) continue;
    envCounts.set(u.env, c + 1);
    capped.push(u);
  }
  capped.reverse();
  for (const { fp, st } of capped) {
    filesScanned++;
    let entry = spreadFileCache.get(fp);
    if (!entry || entry.mtimeMs !== st.mtimeMs || entry.size !== st.size) {
      let text = "";
      try { text = await fs.readFile(fp, "utf8"); } catch (_) { continue; }
      let c = 0, s = 0, mn = Infinity, mx = -Infinity, last = 0, m;
      re.lastIndex = 0;
      while ((m = re.exec(text)) !== null) {
        const v = Number(m[1]);
        if (v > 0 && v < 100000) {
          c++; s += v; last = v;
          if (v < mn) mn = v;
          if (v > mx) mx = v;
        }
      }
      entry = { mtimeMs: st.mtimeMs, size: st.size, count: c, sum: s, min: mn, max: mx, latest: last };
      trimMapCache(spreadFileCache, 400);
      spreadFileCache.set(fp, entry);
    }
    if (entry.count > 0) {
      samples += entry.count;
      sumPts += entry.sum;
      if (entry.min < minPts) minPts = entry.min;
      if (entry.max > maxPts) maxPts = entry.max;
      latestPts = entry.latest;
      latestFile = path.basename(fp);
    }
  }
  if (!samples) return { samples: 0, filesScanned, minPts: 0, avgPts: 0, maxPts: 0, latestPts: 0, minRaw: 0, avgRaw: 0, maxRaw: 0, latestRaw: 0, latestFile: "" };
  const avgPts = sumPts / samples;
  return {
    samples,
    filesScanned,
    minPts,
    avgPts: Number(avgPts.toFixed(1)),
    maxPts,
    latestPts,
    minRaw: Number((minPts / 100).toFixed(2)),
    avgRaw: Number((avgPts / 100).toFixed(2)),
    maxRaw: Number((maxPts / 100).toFixed(2)),
    latestRaw: Number((latestPts / 100).toFixed(2)),
    latestFile
  };
}

function getMt4ErrorFixHint(code) {
  switch (Number(code)) {
    case 3:   return "Invalid trade parameters — check normalized SL/TP/price & order type";
    case 6:   return "No connection to broker server — check VPS/internet or broker restart";
    case 129: return "Invalid price — ensure RefreshRates() and NormalizeDouble(px, Digits)";
    case 130: return "Invalid stops — widen SL/TP distance beyond StopLevel/FreezeLevel";
    case 131: return "Invalid volume — round lots to LotStep and clamp [MinLot..MaxLot]";
    case 132: return "Market closed — pause order calls during session close";
    case 133: return "Trading disabled by broker for this symbol";
    case 134: return "Not enough money — lower lot size or max open orders";
    case 135: return "Price changed — refresh rates before retry";
    case 136: return "Off quotes — widen Slippage or pause briefly on violent spikes";
    case 137: return "Broker busy — keep short retry backoff";
    case 138: return "Requote — refresh Bid/Ask and retry";
    case 139: return "Order locked — wait for previous server op to finish";
    case 141: return "Too many requests — raise MinSLJumpRaw / throttle OrderModify";
    case 145: return "Modify denied (freeze level) — order too close to market price";
    case 146: return "Trade context busy — serialize calls / retry after short Sleep";
    case 148: return "Too many orders — delete stale pending orders or raise limit";
    case 4108: return "Invalid ticket — order already closed/filled before delete/close call";
    case 4109: return "AutoTrading disabled in MT4 terminal";
    default: return "Inspect MT4 Experts/Journal tab for exact context";
  }
}

const logErrorFileCache = new Map();

async function collectHistoricalLogErrors(envDirs, daysParam = "ALL") {
  const re = /^\[(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})[^\]]*\] \[([A-Z]+)\] \[ERROR\] \[Err=(\d+): ([^\]]+)\] Op=([^|]+)\| Ticket=([^|]+)\|.*?Spr=(\d+).*?Details=(.*)$/;
  const rows = [];
  let filesScanned = 0;
  const uniqueFiles = await pickUniqueEnvFiles(envDirs, nm => nm.endsWith(".log"), 30);
  const capped = [];
  const envCounts = new Map();
  for (let i = uniqueFiles.length - 1; i >= 0; i--) {
    const u = uniqueFiles[i];
    const cap = u.env === "TESTER" ? 30 : 60;
    const c = envCounts.get(u.env) || 0;
    if (c >= cap) continue;
    envCounts.set(u.env, c + 1);
    capped.push(u);
  }
  capped.reverse();
  for (const { fp, st } of capped) {
    filesScanned++;
    let cached = logErrorFileCache.get(fp);
    if (!cached || cached.mtimeMs !== st.mtimeMs || cached.size !== st.size) {
      let text = "";
      try { text = await fs.readFile(fp, "utf8"); } catch (_) { continue; }
      const parsed = [];
      const lines = text.split(/\r?\n/);
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        if (!line.includes("[ERROR]")) continue;
        const m = re.exec(line);
        if (!m) continue;
        const tktRaw = m[6].trim().replace("#", "");
        parsed.push({
          time: m[1].replace(/-/g, "."),
          env: m[2].trim(),
          action: m[5].trim(),
          status: "FAIL",
          ticket: /^\d+$/.test(tktRaw) ? Number(tktRaw) : -1,
          type: "",
          lots: 0,
          reqPx: 0,
          fillPx: 0,
          slipRaw: 0,
          slipUSD: 0,
          errCode: Number(m[3]) || 0,
          errText: m[4].trim(),
          latencyMs: 0,
          spreadPts: Number(m[7]) || 0,
          caller: m[5].trim(),
          comment: m[8].trim(),
          source: "log_error"
        });
      }
      cached = { mtimeMs: st.mtimeMs, size: st.size, parsed };
      trimMapCache(logErrorFileCache, 400);
      logErrorFileCache.set(fp, cached);
    }
    for (const r of cached.parsed) rows.push(r);
  }
  rows.sort((a, b) => b.time.localeCompare(a.time));
  let filtered = rows;
  if (daysParam && daysParam !== "ALL" && filtered.length > 0) {
    const daysN = Math.max(1, Number(daysParam) || 7);
    const maxDay = filtered[0].time.slice(0, 10).replace(/\./g, "-");
    const maxMs = Date.parse(maxDay + "T23:59:59Z");
    if (!Number.isNaN(maxMs)) {
      const cutMs = maxMs - daysN * 86400000;
      filtered = filtered.filter(r => {
        const ms = Date.parse(r.time.slice(0, 10).replace(/\./g, "-") + "T12:00:00Z");
        return !Number.isNaN(ms) && ms >= cutMs;
      });
    }
  }
  return { filesScanned, errors: filtered };
}

async function collectExecQuality(envDirs, daysParam = "ALL") {
  const rows = [];
  const seenKeys = new Set();
  const uniqueFiles = await pickUniqueEnvFiles(envDirs, nm => nm.endsWith("_ExecQuality.csv"), 60);
  const fileCount = uniqueFiles.length;
  for (const { env, fp, st } of uniqueFiles) {
    let cached = execQualityFileCache.get(fp);
    if (!cached || cached.mtimeMs !== st.mtimeMs || cached.size !== st.size) {
      let text = "";
      try { text = await fs.readFile(fp, "utf8"); } catch (_) { continue; }
      const parsed = [];
      const lines = text.split(/\r?\n/);
      if (lines.length >= 2) {
        const hdr = parseSimpleCsvLine(lines[0]);
        const idx = {};
        hdr.forEach((h, i) => { idx[h.trim()] = i; });
        for (let i = 1; i < lines.length; i++) {
          if (!lines[i].trim()) continue;
          const c = parseSimpleCsvLine(lines[i]);
          const action = String(c[idx.Action] || "").toUpperCase();
          const status = String(c[idx.Status] || "").toUpperCase();
          if (!action || !status) continue;
          parsed.push({
            time: String(c[idx.Time] || ""),
            env: String(c[idx.Env] || env).toUpperCase(),
            action,
            status,
            ticket: Number(c[idx.Ticket]) || 0,
            type: String(c[idx.Type] || ""),
            lots: Number(c[idx.Lots]) || 0,
            reqPx: Number(c[idx.RequestedPrice]) || 0,
            fillPx: Number(c[idx.FillPrice]) || 0,
            slipRaw: Number(c[idx.SlipRaw]) || 0,
            slipUSD: Number(c[idx.SlipUSD]) || 0,
            errCode: Number(c[idx.ErrCode]) || 0,
            errText: String(c[idx.ErrText] || ""),
            latencyMs: Number(c[idx.LatencyMs]) || 0,
            spreadPts: Number(c[idx.SpreadPts]) || 0,
            caller: String(c[idx.Caller] || ""),
            comment: String(c[idx.Comment] || "")
          });
        }
      }
      cached = { mtimeMs: st.mtimeMs, size: st.size, parsed };
      trimMapCache(execQualityFileCache, 400);
      execQualityFileCache.set(fp, cached);
    }
    for (const r of cached.parsed) {
      const dk = `${r.env}|${r.time}|${r.action}|${r.status}|${r.ticket}|${r.errCode}|${r.caller}`;
      if (seenKeys.has(dk)) continue;
      seenKeys.add(dk);
      rows.push(r);
    }
  }
  rows.sort((a, b) => b.time.localeCompare(a.time) || b.ticket - a.ticket);

  let filtered = rows;
  if (daysParam && daysParam !== "ALL" && filtered.length > 0) {
    const daysN = Math.max(1, Number(daysParam) || 7);
    const maxDay = filtered[0].time.slice(0, 10).replace(/\./g, "-");
    const maxMs = Date.parse(maxDay + "T23:59:59Z");
    if (!Number.isNaN(maxMs)) {
      const cutMs = maxMs - daysN * 86400000;
      filtered = filtered.filter(r => {
        const ms = Date.parse(r.time.slice(0, 10).replace(/\./g, "-") + "T12:00:00Z");
        return !Number.isNaN(ms) && ms >= cutMs;
      });
    }
  }

  let ok = 0, fail = 0, latSum = 0, maxLatencyMs = 0, openSpreadSum = 0, openSpreadCnt = 0;
  const byActionMap = {};
  const byErrorMap = {};
  const recentFailures = [];

  for (const r of filtered) {
    if (r.status === "OK") ok++;
    else {
      fail++;
      if (recentFailures.length < 50) recentFailures.push(r);
      const ek = String(r.errCode);
      if (!byErrorMap[ek]) byErrorMap[ek] = { errCode: r.errCode, errText: r.errText || ("Err " + r.errCode), count: 0, actions: {}, hint: getMt4ErrorFixHint(r.errCode) };
      byErrorMap[ek].count++;
      byErrorMap[ek].actions[r.action] = (byErrorMap[ek].actions[r.action] || 0) + 1;
    }
    latSum += r.latencyMs;
    if (r.latencyMs > maxLatencyMs) maxLatencyMs = r.latencyMs;
    if (r.action === "OPEN" && r.spreadPts > 0) {
      openSpreadSum += r.spreadPts;
      openSpreadCnt++;
    }
    if (!byActionMap[r.action]) byActionMap[r.action] = { action: r.action, total: 0, ok: 0, fail: 0, latSum: 0 };
    const ac = byActionMap[r.action];
    ac.total++;
    if (r.status === "OK") ac.ok++; else ac.fail++;
    ac.latSum += r.latencyMs;
  }

  const total = filtered.length;
  return {
    fileCount,
    total,
    ok,
    fail,
    successRate: total ? Number(((100 * ok) / total).toFixed(1)) : 0,
    avgLatencyMs: total ? Math.round(latSum / total) : 0,
    maxLatencyMs,
    avgOpenSpreadPts: openSpreadCnt ? Number((openSpreadSum / openSpreadCnt).toFixed(1)) : 0,
    avgOpenSpreadRaw: openSpreadCnt ? Number((openSpreadSum / openSpreadCnt / 100).toFixed(2)) : 0,
    openSpreadSamples: openSpreadCnt,
    byAction: Object.values(byActionMap).map(a => ({
      action: a.action,
      total: a.total,
      ok: a.ok,
      fail: a.fail,
      avgLatencyMs: a.total ? Math.round(a.latSum / a.total) : 0
    })),
    byError: Object.values(byErrorMap)
      .sort((a, b) => b.count - a.count)
      .map(e => ({
        errCode: e.errCode,
        errText: e.errText,
        count: e.count,
        actionsText: Object.entries(e.actions).map(([k, v]) => `${k}:${v}`).join(", "),
        hint: e.hint
      })),
    recentFailures
  };
}

async function collectSlippageHistory({ envFilter = "ALL", evtFilter = "ALL", daysParam = "ALL", limit = 500 } = {}) {
  const cacheKey = `${envFilter}|${evtFilter}|${daysParam}|${limit}`;
  const cachedResp = slippageResponseCache.get(cacheKey);
  if (cachedResp && (Date.now() - cachedResp.at) < SLIPPAGE_RESPONSE_TTL_MS) {
    return cachedResp.data;
  }
  if (slippageInflight.has(cacheKey)) {
    return slippageInflight.get(cacheKey);
  }
  const promise = _computeSlippageHistory({ envFilter, evtFilter, daysParam, limit })
    .then(data => {
      trimMapCache(slippageResponseCache, 32);
      slippageResponseCache.set(cacheKey, { at: Date.now(), data });
      slippageInflight.delete(cacheKey);
      return data;
    })
    .catch(err => {
      slippageInflight.delete(cacheKey);
      throw err;
    });
  slippageInflight.set(cacheKey, promise);
  return promise;
}

async function _computeSlippageHistory({ envFilter = "ALL", evtFilter = "ALL", daysParam = "ALL", limit = 500 } = {}) {
  const commonEaLogs = path.resolve(TERMINAL_ROOT, "..", "Common", "Files", "EA_Logs");
  const allEnvDirs = [
    { env: "LIVE",   dir: path.join(REPO_ROOT, "EA_Logs", "LIVE") },
    { env: "LIVE",   dir: path.join(TERMINAL_ROOT, "MQL4", "Files", "EA_Logs", "LIVE") },
    { env: "LIVE",   dir: path.join(commonEaLogs, "LIVE") },
    { env: "DEMO",   dir: path.join(REPO_ROOT, "EA_Logs", "DEMO") },
    { env: "DEMO",   dir: path.join(TERMINAL_ROOT, "MQL4", "Files", "EA_Logs", "DEMO") },
    { env: "DEMO",   dir: path.join(commonEaLogs, "DEMO") },
    { env: "TESTER", dir: path.join(TERMINAL_ROOT, "tester", "files", "EA_Logs", "TESTER") }
  ];
  const envDirs = (envFilter && envFilter !== "ALL")
    ? allEnvDirs.filter(d => d.env === envFilter)
    : allEnvDirs;

  const allRecords = [];
  const seenKeys = new Set();
  const envCounts = { LIVE: 0, DEMO: 0, TESTER: 0 };
  const fileCounts = { slippageCsv: 0, ordersCsv: 0 };

  // 1. Primary source: *_Slippage.csv (deduped by env+basename, cached per file mtime+size)
  const slippageFiles = await pickUniqueEnvFiles(envDirs, nm => nm.endsWith("_Slippage.csv"), 60);
  fileCounts.slippageCsv = slippageFiles.length;
  for (const { env, fp, st } of slippageFiles) {
    let cached = slippageCsvFileCache.get(fp);
    if (!cached || cached.mtimeMs !== st.mtimeMs || cached.size !== st.size) {
      let text = "";
      try { text = await fs.readFile(fp, "utf8"); } catch (_) { continue; }
      const parsed = [];
      const lines = text.split(/\r?\n/);
      if (lines.length >= 2) {
        const hdr = parseSimpleCsvLine(lines[0]);
        const idx = {};
        hdr.forEach((h, i) => { idx[h.trim()] = i; });
        for (let i = 1; i < lines.length; i++) {
          if (!lines[i].trim()) continue;
          const c = parseSimpleCsvLine(lines[i]);
          const ticket = Number(c[idx.Ticket]) || 0;
          const event = String(c[idx.Event] || "").toUpperCase();
          const recEnv = String(c[idx.Env] || env).toUpperCase();
          const recTime = String(c[idx.Time] || "");
          if (!ticket || !event) continue;
          parsed.push({
            time: recTime,
            env: recEnv,
            ticket,
            type: String(c[idx.Type] || ""),
            lots: Number(c[idx.Lots]) || 0,
            event,
            reqPx: Number(c[idx.RequestedPrice]) || 0,
            fillPx: Number(c[idx.FillPrice]) || 0,
            slipRaw: Number(c[idx.SlipRaw]) || 0,
            slipUSD: Number(c[idx.SlipUSD]) || 0,
            comment: String(c[idx.Comment] || ""),
            source: "slippage_csv"
          });
        }
      }
      cached = { mtimeMs: st.mtimeMs, size: st.size, parsed };
      trimMapCache(slippageCsvFileCache, 400);
      slippageCsvFileCache.set(fp, cached);
    }
    for (const rec of cached.parsed) {
      const key = `${rec.env}|${rec.ticket}|${rec.event}|${rec.env === "TESTER" ? rec.time : ""}`;
      if (seenKeys.has(key)) continue;
      seenKeys.add(key);
      allRecords.push(rec);
      envCounts[rec.env] = (envCounts[rec.env] || 0) + 1;
    }
  }

  // 2. Backfill source: historical *_Orders.csv ([sl]/[tp] fills, deduped & cached per file mtime+size)
  const orderFiles = await pickUniqueEnvFiles(envDirs, nm => nm.endsWith("_Orders.csv"), 60);
  fileCounts.ordersCsv = orderFiles.length;
  for (const { env, fp, st } of orderFiles) {
    let cached = ordersSlipFileCache.get(fp);
    if (!cached || cached.mtimeMs !== st.mtimeMs || cached.size !== st.size) {
      let text = "";
      try { text = await fs.readFile(fp, "utf8"); } catch (_) { continue; }
      const parsed = [];
      const lines = text.split(/\r?\n/);
      if (lines.length >= 2) {
        const hdr = parseSimpleCsvLine(lines[0]);
        const idx = {};
        hdr.forEach((h, i) => { idx[h.trim()] = i; });
        for (let i = 1; i < lines.length; i++) {
          if (!lines[i].trim()) continue;
          const c = parseSimpleCsvLine(lines[i]);
          const cmt = String(c[idx.OrderComment] || "");
          const isSL = cmt.includes("[sl]");
          const isTP = !isSL && cmt.includes("[tp]");
          if (!isSL && !isTP) continue;
          const ticket = Number(c[idx.Ticket]) || 0;
          const event = isSL ? "SL" : "TP";
          const closeTime = String(c[idx.CloseTime] || "");
          const sl = Number(c[idx.StopLoss]) || 0;
          const tp = Number(c[idx.TakeProfit]) || 0;
          const reqPx = isSL ? sl : tp;
          const fillPx = Number(c[idx.ClosePrice]) || 0;
          const lots = Number(c[idx.Lots]) || 0;
          const type = String(c[idx.Type] || "").toUpperCase();
          if (!ticket || reqPx <= 0 || fillPx <= 0 || lots <= 0) continue;
          const slipRaw = type === "BUY" ? (fillPx - reqPx) : (reqPx - fillPx);
          const slipUSD = Number((slipRaw * lots).toFixed(2));
          parsed.push({
            time: closeTime,
            env,
            ticket,
            type,
            lots,
            event,
            reqPx,
            fillPx,
            slipRaw: Number(slipRaw.toFixed(2)),
            slipUSD,
            comment: cmt,
            source: "orders_csv"
          });
        }
      }
      cached = { mtimeMs: st.mtimeMs, size: st.size, parsed };
      trimMapCache(ordersSlipFileCache, 400);
      ordersSlipFileCache.set(fp, cached);
    }
    for (const rec of cached.parsed) {
      const key = `${rec.env}|${rec.ticket}|${rec.event}|${rec.env === "TESTER" ? rec.time : ""}`;
      if (seenKeys.has(key)) continue;
      seenKeys.add(key);
      allRecords.push(rec);
      envCounts[rec.env] = (envCounts[rec.env] || 0) + 1;
    }
  }

  // Sort newest first
  allRecords.sort((a, b) => b.time.localeCompare(a.time) || b.ticket - a.ticket);

  let filtered = allRecords;
  if (envFilter && envFilter !== "ALL") {
    filtered = filtered.filter(r => r.env === envFilter);
  }
  if (evtFilter && evtFilter !== "ALL") {
    filtered = filtered.filter(r => r.event === evtFilter);
  }
  if (daysParam && daysParam !== "ALL" && filtered.length > 0) {
    const daysN = Math.max(1, Number(daysParam) || 7);
    const maxDay = filtered[0].time.slice(0, 10).replace(/\./g, "-");
    const maxMs = Date.parse(maxDay + "T23:59:59Z");
    if (!Number.isNaN(maxMs)) {
      const cutMs = maxMs - daysN * 86400000;
      filtered = filtered.filter(r => {
        const dStr = r.time.slice(0, 10).replace(/\./g, "-");
        const ms = Date.parse(dStr + "T12:00:00Z");
        return !Number.isNaN(ms) && ms >= cutMs;
      });
    }
  }

  let sumRaw = 0, sumAbsRaw = 0, sumUSD = 0;
  let worse = 0, better = 0, exact = 0;
  let worstRaw = null, worstUSD = null;
  const byEvent = {};
  const byDayMap = new Map();

  for (const r of filtered) {
    sumRaw += r.slipRaw;
    sumAbsRaw += Math.abs(r.slipRaw);
    sumUSD += r.slipUSD;
    if (r.slipRaw < -0.01) worse++;
    else if (r.slipRaw > 0.01) better++;
    else exact++;
    if (!worstRaw || r.slipRaw < worstRaw.slipRaw) worstRaw = r;
    if (!worstUSD || r.slipUSD < worstUSD.slipUSD) worstUSD = r;

    if (!byEvent[r.event]) byEvent[r.event] = { event: r.event, count: 0, worse: 0, better: 0, exact: 0, sumRaw: 0, sumUSD: 0 };
    const ev = byEvent[r.event];
    ev.count++;
    ev.sumRaw += r.slipRaw;
    ev.sumUSD += r.slipUSD;
    if (r.slipRaw < -0.01) ev.worse++;
    else if (r.slipRaw > 0.01) ev.better++;
    else ev.exact++;

    const dk = r.time.slice(0, 10);
    if (dk) {
      if (!byDayMap.has(dk)) byDayMap.set(dk, { day: dk, count: 0, worse: 0, sumRaw: 0, sumUSD: 0, worstRaw: 0 });
      const dy = byDayMap.get(dk);
      dy.count++;
      if (r.slipRaw < -0.01) dy.worse++;
      dy.sumRaw += r.slipRaw;
      dy.sumUSD += r.slipUSD;
      if (r.slipRaw < dy.worstRaw) dy.worstRaw = r.slipRaw;
    }
  }

  const byEventArr = Object.values(byEvent).map(e => ({
    ...e,
    avgRaw: e.count ? Number((e.sumRaw / e.count).toFixed(2)) : 0,
    sumUSD: Number(e.sumUSD.toFixed(2))
  }));
  const byDayArr = Array.from(byDayMap.values())
    .sort((a, b) => b.day.localeCompare(a.day))
    .map(d => ({
      ...d,
      avgRaw: d.count ? Number((d.sumRaw / d.count).toFixed(2)) : 0,
      sumUSD: Number(d.sumUSD.toFixed(2)),
      worstRaw: Number(d.worstRaw.toFixed(2))
    }));

  const worst = [...filtered]
    .filter(r => r.slipRaw < -0.01)
    .sort((a, b) => a.slipRaw - b.slipRaw)
    .slice(0, 15);

  const spread = await collectSpreadStats(envDirs);
  const execQuality = await collectExecQuality(envDirs, daysParam);
  const logErrData = await collectHistoricalLogErrors(envDirs, daysParam);

  // Merge historical [ERROR] log rows into execQuality.byError / recentFailures (deduped by minute+err+ticket)
  const seenFailKeys = new Set();
  for (const f of execQuality.recentFailures) {
    seenFailKeys.add(`${f.env}|${f.time.slice(0, 16)}|${f.errCode}|${f.ticket}`);
  }
  const mergedErrMap = {};
  const addErrToMap = (r) => {
    const ek = String(r.errCode);
    if (!mergedErrMap[ek]) mergedErrMap[ek] = { errCode: r.errCode, errText: r.errText || ("Err " + r.errCode), count: 0, actions: {}, sources: {}, hint: getMt4ErrorFixHint(r.errCode) };
    mergedErrMap[ek].count++;
    mergedErrMap[ek].actions[r.action] = (mergedErrMap[ek].actions[r.action] || 0) + 1;
    const src = r.source === "log_error" ? "LOG" : "CSV";
    mergedErrMap[ek].sources[src] = (mergedErrMap[ek].sources[src] || 0) + 1;
  };
  const allFailures = execQuality.recentFailures.map(f => ({ ...f, source: f.source || "exec_csv" }));
  for (const e of execQuality.byError) {
    const ek = String(e.errCode);
    mergedErrMap[ek] = { errCode: e.errCode, errText: e.errText, count: e.count, actions: {}, sources: { CSV: e.count }, hint: e.hint };
    if (e.actionsText) {
      e.actionsText.split(",").forEach(pair => {
        const [k, v] = pair.trim().split(":");
        if (k) mergedErrMap[ek].actions[k] = Number(v) || 1;
      });
    }
  }
  let logFailAdded = 0;
  for (const le of logErrData.errors) {
    const dk = `${le.env}|${le.time.slice(0, 16)}|${le.errCode}|${le.ticket}`;
    if (seenFailKeys.has(dk)) continue;
    seenFailKeys.add(dk);
    logFailAdded++;
    allFailures.push(le);
    addErrToMap(le);
  }
  allFailures.sort((a, b) => b.time.localeCompare(a.time));
  execQuality.logFilesScanned = logErrData.filesScanned;
  execQuality.csvFail = execQuality.fail;
  execQuality.logFail = logFailAdded;
  execQuality.totalErrors = execQuality.csvFail + execQuality.logFail;
  execQuality.byError = Object.values(mergedErrMap)
    .sort((a, b) => b.count - a.count)
    .map(e => ({
      errCode: e.errCode,
      errText: e.errText,
      count: e.count,
      actionsText: Object.entries(e.actions).map(([k, v]) => `${k}:${v}`).join(", "),
      sourcesText: Object.entries(e.sources).map(([k, v]) => `${k}:${v}`).join(" "),
      hint: e.hint
    }));
  execQuality.recentFailures = allFailures.slice(0, 150);

  const openEv = byEvent.OPEN || { count: 0, sumRaw: 0 };
  const slEv = byEvent.SL || { count: 0, sumRaw: 0 };
  const openAvgRaw = openEv.count ? Number((openEv.sumRaw / openEv.count).toFixed(2)) : 0;
  const slAvgRaw = slEv.count ? Number((slEv.sumRaw / slEv.count).toFixed(2)) : 0;
  const extraSlipNegRaw = slEv.count
    ? Math.max(0, -(slEv.sumRaw / slEv.count))
    : (filtered.length ? Math.max(0, -(sumRaw / filtered.length)) : 0);
  const openSlipNegRaw = openEv.count ? Math.max(0, -(openEv.sumRaw / openEv.count)) : 0;
  const entryCostEstimate = [0.01, 0.02, 0.03].map(lot => {
    const spreadUSD = Number((spread.avgRaw * lot).toFixed(2));
    const maxSpreadUSD = Number((spread.maxRaw * lot).toFixed(2));
    const extraSlipUSD = Number((extraSlipNegRaw * lot).toFixed(2));
    const openSlipUSD = Number((openSlipNegRaw * lot).toFixed(2));
    const combinedUSD = Number((spreadUSD + extraSlipUSD).toFixed(2));
    return { lot, spreadUSD, maxSpreadUSD, extraSlipUSD, openSlipUSD, combinedUSD };
  });

  const count = filtered.length;
  return {
    updatedAt: new Date().toISOString(),
    envCounts,
    fileCounts,
    filters: { env: envFilter, event: evtFilter, days: daysParam, limit },
    spread,
    execQuality,
    entryCostEstimate,
    summary: {
      count,
      openCount: openEv.count,
      openAvgRaw,
      slAvgRaw,
      worse,
      better,
      exact,
      worsePct: count ? Number(((100 * worse) / count).toFixed(1)) : 0,
      avgRaw: count ? Number((sumRaw / count).toFixed(2)) : 0,
      avgAbsRaw: count ? Number((sumAbsRaw / count).toFixed(2)) : 0,
      totalUSD: Number(sumUSD.toFixed(2)),
      worstRaw,
      worstUSD
    },
    byEvent: byEventArr,
    byDay: byDayArr.slice(0, 60),
    worst,
    recent: filtered.slice(0, limit)
  };
}

const server = http.createServer((request, response) => {
  handleRequest(request, response).catch(error => {
    console.error("Unhandled local viewer request error:", error);
    if (!response.headersSent) sendJson(response, 500, { error: "The local viewer could not complete the request." });
    else response.destroy(error);
  });
});

server.on("error", error => {
  console.error(`Could not start the log viewer at http://${HOST}:${PORT}:`, error.message);
  process.exitCode = 1;
});

server.listen(PORT, HOST, () => {
  console.log(`EA Log Viewer: http://${HOST}:${PORT}/`);
  console.log(`Terminal data folder: ${TERMINAL_ROOT}`);
  console.log("Read-only viewer UI stays bound to localhost (127.0.0.1).");
  console.log("Press Ctrl+C to stop the server.");
});

// ===== Dedicated Token-Protected Live Log Ingest Server (Port 1235) =====
function isPrivateLanIp(addr) {
  const ip = String(addr || "").replace(/^::ffff:/, "").trim();
  if (ip === "127.0.0.1" || ip === "::1") return true;
  if (/^192\.168\.\d{1,3}\.\d{1,3}$/.test(ip)) return true;
  if (/^10\.\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(ip)) return true;
  const m172 = ip.match(/^172\.(\d{1,3})\.\d{1,3}\.\d{1,3}$/);
  if (m172 && Number(m172[1]) >= 16 && Number(m172[1]) <= 31) return true;
  return false;
}

function loadOrCreateIngestToken() {
  return (process.env.INGEST_TOKEN || "").trim();
}

function timingSafeTokenMatch(given, expected) {
  const a = Buffer.from(String(given || ""), "utf8");
  const b = Buffer.from(String(expected || ""), "utf8");
  if (a.length !== b.length || a.length === 0) return false;
  return crypto.timingSafeEqual(a, b);
}

function readRequestBodyLimited(req, maxBytes) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on("data", chunk => {
      total += chunk.length;
      if (total > maxBytes) {
        reject(Object.assign(new Error("Payload too large."), { statusCode: 413 }));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => resolve(Buffer.concat(chunks)));
    req.on("error", reject);
  });
}

async function handleIngestRequest(request, response, expectedToken) {
  const remoteIp = String(request.socket?.remoteAddress || "").replace(/^::ffff:/, "");
  if (!isPrivateLanIp(remoteIp)) {
    sendJson(response, 403, { error: "Forbidden: private LAN only." });
    return;
  }
  const reqUrl = new URL(request.url || "/", "http://127.0.0.1");
  if (request.method === "GET" && reqUrl.pathname === "/api/ingest/health") {
    sendJson(response, 200, { ok: true, service: "ea-live-log-ingest" });
    return;
  }
  if (request.method === "POST" && reqUrl.pathname === "/api/ingest/heartbeat") {
    if (expectedToken && !timingSafeTokenMatch(request.headers["x-log-token"], expectedToken)) {
      sendJson(response, 401, { error: "Unauthorized: invalid X-Log-Token." });
      return;
    }
    ingestStatus.lastPushAt = Date.now();
    ingestStatus.lastClientIp = remoteIp;
    sendJson(response, 200, { ok: true, connected: true });
    return;
  }
  if (request.method !== "POST" || reqUrl.pathname !== "/api/ingest/live-log") {
    sendJson(response, 404, { error: "Not found." });
    return;
  }
  if (expectedToken && !timingSafeTokenMatch(request.headers["x-log-token"], expectedToken)) {
    sendJson(response, 401, { error: "Unauthorized: invalid X-Log-Token." });
    return;
  }
  let payload;
  try {
    const raw = await readRequestBodyLimited(request, INGEST_MAX_BYTES + 65536);
    payload = JSON.parse(raw.toString("utf8"));
  } catch (err) {
    sendJson(response, err.statusCode || 400, { error: err.message || "Invalid JSON body." });
    return;
  }

  const filename = String(payload.filename || "").trim();
  if (!INGEST_SAFE_NAME_RE.test(filename) || filename.includes("..") || filename.includes("/") || filename.includes("\\")) {
    sendJson(response, 400, { error: "Invalid filename. Expected LIVE_*.log/csv/txt or DEMO_*.log/csv/txt." });
    return;
  }
  const env = filename.toUpperCase().startsWith("LIVE_") ? "LIVE" : "DEMO";
  const destDir = path.join(REPO_ROOT, "EA_Logs", env);
  const destPath = path.resolve(destDir, filename);
  if (path.dirname(destPath) !== path.resolve(destDir)) {
    sendJson(response, 403, { error: "Forbidden path." });
    return;
  }

  const mode = String(payload.mode || "append").toLowerCase();
  const dataBuf = Buffer.from(String(payload.contentBase64 || ""), "base64");
  if (dataBuf.length > INGEST_MAX_BYTES) {
    sendJson(response, 413, { error: "Decoded chunk exceeds 10 MB limit." });
    return;
  }

  await fs.mkdir(destDir, { recursive: true });
  let curSize = 0;
  try { curSize = (await fs.stat(destPath)).size; } catch (_) { curSize = 0; }

  if (mode === "replace") {
    const tmpPath = destPath + ".ingest.tmp";
    await fs.writeFile(tmpPath, dataBuf);
    await fs.rename(tmpPath, destPath);
    curSize = dataBuf.length;
  } else if (mode === "append") {
    const reqOffset = Number(payload.offset);
    if (Number.isFinite(reqOffset) && reqOffset >= 0 && reqOffset !== curSize) {
      sendJson(response, 409, { error: "Offset mismatch.", needReset: true, serverSize: curSize });
      return;
    }
    if (dataBuf.length > 0) {
      await fs.appendFile(destPath, dataBuf);
      curSize += dataBuf.length;
    }
  } else {
    sendJson(response, 400, { error: "Invalid mode. Use 'append' or 'replace'." });
    return;
  }

  // Invalidate caches so viewer tabs reflect incoming Live logs immediately
  filesListCache = { at: 0, list: null };
  spreadFileCache.delete(destPath);
  logErrorFileCache.delete(destPath);
  slippageCsvFileCache.delete(destPath);
  ordersSlipFileCache.delete(destPath);
  execQualityFileCache.delete(destPath);
  slippageResponseCache.clear();
  reportEngine.invalidateEnv(env);

  ingestStatus.lastPushAt = Date.now();
  ingestStatus.lastFilePushAt = ingestStatus.lastPushAt;
  ingestStatus.lastFile = filename;
  ingestStatus.lastEnv = env;
  ingestStatus.lastBytes = dataBuf.length;
  ingestStatus.totalPushes++;
  ingestStatus.totalBytes += dataBuf.length;
  ingestStatus.lastClientIp = String(request.socket?.remoteAddress || "").replace(/^::ffff:/, "");

  sendJson(response, 200, { ok: true, env, filename, mode, writtenBytes: dataBuf.length, serverSize: curSize });
}

if (INGEST_PORT > 0 && require.main === module) {
  const ingestToken = loadOrCreateIngestToken();
  const ingestServer = http.createServer((req, res) => {
    handleIngestRequest(req, res, ingestToken).catch(err => {
      console.error("Ingest server error:", err.message);
      if (!res.headersSent) sendJson(res, 500, { error: "Ingest write failed." });
      else res.destroy(err);
    });
  });
  ingestServer.on("error", err => {
    console.error(`Could not start Live log ingest server on ${INGEST_HOST}:${INGEST_PORT}:`, err.message);
  });
  ingestServer.listen(INGEST_PORT, INGEST_HOST, () => {
    console.log(`Live Log Ingest API: http://${INGEST_HOST}:${INGEST_PORT}/api/ingest/live-log (private LAN, ${ingestToken ? "token ON" : "no token"})`);
  });
}
