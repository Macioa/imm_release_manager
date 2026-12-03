// SSR server for Immutable Stack UIs. One file, no dependencies, Node >= 22.
//
// Serves the dist-ssr/ output of `pnpm run build:ssr` in one or more UI folders:
//   SSR_DIRS="../ssr_sample_umbrella/apps/ssr_sample_ui/dist-ssr" node server.js
//
// Env:
//   SSR_DIRS        dist-ssr folders, separated by the OS path delimiter (";" on Windows, ":" elsewhere)
//   SSR_DEFAULT_UI  base of the UI served at "/" (e.g. "/ui/"); defaults to the first in SSR_DIRS
//   PORT, HOST      listen address (default 0.0.0.0:4100)
import http from "node:http";
import path from "node:path";
import zlib from "node:zlib";
import { createReadStream } from "node:fs";
import { readFile, stat } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const PORT = Number(process.env.PORT || 4100);
const HOST = process.env.HOST || "0.0.0.0";
const SHUTDOWN_MS = 10_000;
const SSR_DIRS = (
  process.env.SSR_DIRS || "../ssr_sample_umbrella/apps/ssr_sample_ui/dist-ssr"
)
  .split(path.delimiter)
  .filter(Boolean)
  .map((dir) => path.resolve(import.meta.dirname, dir));

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".webp": "image/webp",
  ".ico": "image/x-icon",
  ".woff": "font/woff",
  ".woff2": "font/woff2",
  ".wasm": "application/wasm",
  ".txt": "text/plain; charset=utf-8",
};
const COMPRESSIBLE = /^(text\/|application\/(json|wasm)|image\/svg)/;

// --- UIs -------------------------------------------------------------------

const loadUi = async (dir) => {
  const { base, outlet } = JSON.parse(
    await readFile(path.join(dir, "ssr.json"), "utf8"),
  );
  const clientDir = path.join(dir, "client");
  const template = await readFile(path.join(clientDir, "index.html"), "utf8");
  const { render } = await import(
    pathToFileURL(path.join(dir, "server/entry-server.js")).href
  );
  return { base, outlet, clientDir, template, render };
};

const uis = await Promise.all(SSR_DIRS.map(loadUi));
const home =
  uis.find(({ base }) => base === process.env.SSR_DEFAULT_UI) ?? uis[0];

// Longest base first, so "/admin/" wins over "/"
const uiFor = (pathname) =>
  [...uis]
    .sort((a, b) => b.base.length - a.base.length)
    .find(({ base }) => pathname.startsWith(base) || `${pathname}/` === base) ??
  home;

// --- Responses ---------------------------------------------------------------

const encodingFor = (req, type) =>
  COMPRESSIBLE.test(type)
    ? ["br", "gzip"].find((enc) =>
        (req.headers["accept-encoding"] || "").includes(enc),
      )
    : undefined;

const compressor = (encoding) =>
  encoding === "br" ? zlib.createBrotliCompress() : zlib.createGzip();

const send = (req, res, status, type, body, headers = {}) => {
  const encoding = encodingFor(req, type);
  res.writeHead(status, {
    "Content-Type": type,
    Vary: "Accept-Encoding",
    ...(encoding && { "Content-Encoding": encoding }),
    ...headers,
  });
  if (req.method === "HEAD") return res.end();
  return encoding
    ? compressor(encoding).end(body).pipe(res)
    : res.end(body);
};

// Hashed build assets never change; everything else revalidates
const cacheFor = (file) =>
  file.includes(`${path.sep}assets${path.sep}`)
    ? "public, max-age=31536000, immutable"
    : "public, max-age=3600";

// A file inside root, or undefined (no index files, no escaping root)
const staticFile = async (root, relative) => {
  const file = path.join(root, path.normalize(decodeURIComponent(relative)));
  if (!file.startsWith(root + path.sep)) return undefined;
  const info = await stat(file).catch(() => undefined);
  return info?.isFile() ? { file, size: info.size } : undefined;
};

const sendFile = (req, res, { file, size }) => {
  const type = MIME[path.extname(file)] || "application/octet-stream";
  const encoding = encodingFor(req, type);
  res.writeHead(200, {
    "Content-Type": type,
    "Cache-Control": cacheFor(file),
    Vary: "Accept-Encoding",
    ...(encoding ? { "Content-Encoding": encoding } : { "Content-Length": size }),
  });
  if (req.method === "HEAD") return res.end();
  const stream = createReadStream(file);
  return encoding ? stream.pipe(compressor(encoding)).pipe(res) : stream.pipe(res);
};

// The template with an empty outlet is a working client-only page
const renderPage = (req, res, { template, outlet, render }) => {
  const markup = (() => {
    try {
      return render(req.url);
    } catch (error) {
      console.error(`SSR failed for ${req.url}`, error);
      return "";
    }
  })();
  send(req, res, 200, MIME[".html"], template.replace(outlet, markup), {
    "Cache-Control": "no-cache",
  });
};

// --- Routing -----------------------------------------------------------------

const handle = async (req, res) => {
  const { pathname } = new URL(req.url, "http://localhost");
  if (!["GET", "HEAD"].includes(req.method))
    return send(req, res, 405, MIME[".txt"], "Method Not Allowed", {
      Allow: "GET, HEAD",
    });
  if (pathname === "/healthz") return send(req, res, 200, MIME[".txt"], "ok");

  const ui = uiFor(pathname);
  // Build assets under the UI's base; public files (favicon) also at the root
  const file =
    (pathname.startsWith(ui.base) &&
      (await staticFile(ui.clientDir, pathname.slice(ui.base.length)))) ||
    (await staticFile(home.clientDir, pathname.slice(1)));
  return file ? sendFile(req, res, file) : renderPage(req, res, ui);
};

const server = http.createServer((req, res) =>
  handle(req, res).catch((error) => {
    console.error(`Request failed for ${req.url}`, error);
    res.headersSent
      ? res.destroy()
      : send(req, res, 500, MIME[".txt"], "Internal Server Error");
  }),
);

server.listen(PORT, HOST, () =>
  console.log(
    `SSR server on http://${HOST}:${PORT} serving ${uis.map(({ base }) => base).join(", ")}`,
  ),
);

const shutdown = (signal) => {
  console.log(`${signal} received, closing SSR server`);
  server.close(() => process.exit(0));
  server.closeIdleConnections();
  setTimeout(() => process.exit(1), SHUTDOWN_MS).unref();
};

["SIGTERM", "SIGINT"].forEach((signal) => process.on(signal, shutdown));
