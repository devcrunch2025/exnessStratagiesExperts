"use strict";

const fs = require("node:fs/promises");
const fsSync = require("node:fs");
const http = require("node:http");
const path = require("node:path");
const { ReportEngine, listCanonicalFiles, resolveSafeFile } = require("./EA_Log_Report_Engine");

const HOST = "127.0.0.1";
const PORT = Number(process.env.PORT) || 1234;
const TERMINAL_ROOT = path.resolve(__dirname, "..", "..");
const VIEWER_FILE = path.join(__dirname, "EA_Log_Viewer.html");
const PERF_VIEWER_FILE = path.join(__dirname, "Method_Time_Performance_Report.html");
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
  if (request.method !== "GET") {
    response.setHeader("Allow", "GET");
    sendJson(response, 405, { error: "Only GET requests are supported." });
    return;
  }

  const url = new URL(request.url, `http://${request.headers.host}`);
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
