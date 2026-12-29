"use strict";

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

const HOST = "127.0.0.1";
const PORT = Number(process.env.PORT) || 1234;
const TERMINAL_ROOT = path.resolve(__dirname, "..", "..", "..");
const VIEWER_FILE = path.join(__dirname, "EA_Log_Viewer.html");
const PERF_VIEWER_FILE = path.join(__dirname, "Method_Time_Performance_Report.html");
const STAIRCASE_DOC_FILE = path.join(__dirname, "Staircase_Strategy_Doc.html");
const STAIRCASE_DAYWISE_FILE = path.join(__dirname, "Staircase_DayWise_Data.json");
const BOOKMARKS_HTML_FILE = path.join(__dirname, "Bookmarked_Versions.html");
const BOOKMARKS_DATA_FILE = path.join(__dirname, "Bookmarked_Versions_Data.json");
const HISTORY_ROOT = path.join(TERMINAL_ROOT, "history");
const ALLOWED_TFS = [1, 5, 15, 30, 60, 240, 1440];
const LOG_ROOTS = [
  "MQL4/Files/EA_Logs",
  "tester/files/EA_Logs",
  "logs",
  "MQL4/Logs",
  "tester/logs"
];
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

  if (url.pathname === "/api/files") {
    try {
      const files = await listCanonicalFiles(TERMINAL_ROOT, LOG_ROOTS);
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
      sendJson(response, 200, await reportEngine.getReportMeta());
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
      sendJson(response, 200, await reportEngine.buildComparison(limit));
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
  console.log("Read-only file access is limited to the configured MT4 log folders.");
  console.log("Press Ctrl+C to stop the server.");
});
