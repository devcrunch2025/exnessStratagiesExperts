"use strict";

const fs = require("node:fs/promises");
const fsSync = require("node:fs");
const http = require("node:http");
const path = require("node:path");

const HOST = "127.0.0.1";
const PORT = 1234;
const TERMINAL_ROOT = path.resolve(__dirname, "..", "..");
const VIEWER_FILE = path.join(__dirname, "EA_Log_Viewer.html");
const LOG_ROOTS = [
  "MQL4/Files/EA_Logs",
  "tester/files/EA_Logs",
  "logs",
  "MQL4/Logs",
  "tester/logs"
];
const LOG_EXTENSIONS = new Set([".log", ".txt", ".csv"]);
const ALLOWED_HOSTS = new Set([`${HOST}:${PORT}`, `localhost:${PORT}`]);
const ALLOWED_ORIGINS = new Set([`http://${HOST}:${PORT}`, `http://localhost:${PORT}`]);

function isWithinDirectory(parent, candidate) {
  const relative = path.relative(parent, candidate);
  return relative === "" || (!relative.startsWith(`..${path.sep}`) && relative !== ".." && !path.isAbsolute(relative));
}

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

async function getAvailableLogRoots() {
  const roots = [];
  for (const relativeRoot of LOG_ROOTS) {
    try {
      const root = await fs.realpath(path.resolve(TERMINAL_ROOT, relativeRoot));
      if (!isWithinDirectory(TERMINAL_ROOT, root))
        continue;
      const stat = await fs.stat(root);
      if (stat.isDirectory())
        roots.push(root);
    } catch (error) {
      if (error.code !== "ENOENT" && error.code !== "ENOTDIR")
        throw error;
    }
  }
  return roots;
}

async function scanDirectory(directory, allowedRoot, files) {
  const entries = await fs.readdir(directory, { withFileTypes: true });
  for (const entry of entries) {
    if (entry.isSymbolicLink())
      continue;

    const fullPath = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      await scanDirectory(fullPath, allowedRoot, files);
      continue;
    }
    if (!entry.isFile() || !LOG_EXTENSIONS.has(path.extname(entry.name).toLowerCase()))
      continue;

    const resolvedPath = await fs.realpath(fullPath);
    if (!isWithinDirectory(allowedRoot, resolvedPath))
      continue;
    const stat = await fs.stat(resolvedPath);
    files.push({
      path: path.relative(TERMINAL_ROOT, resolvedPath).split(path.sep).join("/"),
      name: path.basename(resolvedPath),
      size: stat.size,
      lastModified: stat.mtimeMs
    });
  }
}

async function listLogFiles() {
  const files = [];
  const roots = await getAvailableLogRoots();
  for (const root of roots)
    await scanDirectory(root, root, files);
  return files.sort((a, b) => b.lastModified - a.lastModified || a.path.localeCompare(b.path));
}

async function resolveLogFile(relativePath) {
  if (typeof relativePath !== "string" || !relativePath.trim())
    throw Object.assign(new Error("A log file path is required."), { statusCode: 400 });

  const candidate = path.resolve(TERMINAL_ROOT, relativePath);
  if (!isWithinDirectory(TERMINAL_ROOT, candidate) || !LOG_EXTENSIONS.has(path.extname(candidate).toLowerCase()))
    throw Object.assign(new Error("That path is not an allowed log file."), { statusCode: 403 });

  const realPath = await fs.realpath(candidate);
  const roots = await getAvailableLogRoots();
  if (!roots.some(root => isWithinDirectory(root, realPath)))
    throw Object.assign(new Error("That file is outside the configured MT4 log folders."), { statusCode: 403 });

  const stat = await fs.stat(realPath);
  if (!stat.isFile())
    throw Object.assign(new Error("The requested path is not a file."), { statusCode: 400 });
  return { realPath, stat };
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
  if (url.pathname === "/" || url.pathname === "/EA_Log_Viewer.html") {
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

  if (url.pathname === "/api/files") {
    try {
      sendJson(response, 200, await listLogFiles());
    } catch (error) {
      console.error("Could not scan configured MT4 log folders:", error);
      sendJson(response, 500, { error: "Could not scan the configured MT4 log folders." });
    }
    return;
  }

  if (url.pathname === "/api/file") {
    try {
      const { realPath, stat } = await resolveLogFile(url.searchParams.get("path"));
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
          if (response.headersSent)
            response.destroy(error);
          else
            sendJson(response, 500, { error: "Could not read the requested log range." });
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
        if (response.headersSent)
          response.destroy(error);
        else
          sendJson(response, 500, { error: "Could not read the requested log file." });
      });
      stream.pipe(response);
    } catch (error) {
      const statusCode = error.statusCode || (error.code === "ENOENT" ? 404 : 500);
      if (statusCode === 500)
        console.error("Could not resolve an MT4 log file:", error);
      sendJson(response, statusCode, { error: error.message || "Could not read the requested log file." });
    }
    return;
  }

  if (url.pathname === "/api/file-info") {
    try {
      const { stat } = await resolveLogFile(url.searchParams.get("path"));
      sendJson(response, 200, { size: stat.size, lastModified: stat.mtimeMs });
    } catch (error) {
      const statusCode = error.statusCode || (error.code === "ENOENT" ? 404 : 500);
      if (statusCode === 500)
        console.error("Could not inspect an MT4 log file:", error);
      sendJson(response, statusCode, { error: error.message || "Could not inspect the requested log file." });
    }
    return;
  }

  sendJson(response, 404, { error: "Not found." });
}

const server = http.createServer((request, response) => {
  handleRequest(request, response).catch(error => {
    console.error("Unhandled local viewer request error:", error);
    if (!response.headersSent)
      sendJson(response, 500, { error: "The local viewer could not complete the request." });
    else
      response.destroy(error);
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
