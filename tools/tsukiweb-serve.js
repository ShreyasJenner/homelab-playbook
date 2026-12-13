// Serves the built Tsukihime (tsukiweb) game offline: the "dist" folder next to this file, on
// http://localhost:<port> (default 5173), with no dependencies. Shipped as serve.js in the offline
// package (follow-up 117) and started by tsukiweb-session.ps1 with the package's own node.exe.
//
//   node serve.js [port]
//
// - Listens on 127.0.0.1 and ::1 only, so nothing outside the laptop can reach it.
// - The port is fixed on purpose: the saves are Firefox's storage for the origin http://localhost:5173.
//   If the port is taken it exits with code 1 instead of picking another one.
// - Paths with no file extension that aren't files get index.html: the game routes with wouter, which
//   uses real URL paths.
// - Supports Range requests, so audio can seek.
'use strict';
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, 'dist');
const port = Number(process.argv[2] || 5173);
const types = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8', '.json': 'application/json; charset=utf-8', '.txt': 'text/plain; charset=utf-8',
  '.xml': 'application/xml', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
  '.gif': 'image/gif', '.webp': 'image/webp', '.avif': 'image/avif', '.ico': 'image/x-icon',
  '.woff': 'font/woff', '.woff2': 'font/woff2', '.ttf': 'font/ttf', '.otf': 'font/otf',
  '.mp3': 'audio/mpeg', '.ogg': 'audio/ogg', '.oga': 'audio/ogg', '.opus': 'audio/ogg', '.wav': 'audio/wav',
  '.flac': 'audio/flac', '.m4a': 'audio/mp4', '.mp4': 'video/mp4', '.webm': 'video/webm', '.ogv': 'video/ogg',
  '.webmanifest': 'application/manifest+json', '.wasm': 'application/wasm',
};

function resolveFile(urlPath) {
  let p;
  try { p = decodeURIComponent(urlPath.split('?')[0]); } catch { return null; }
  const file = path.normalize(path.join(root, p));
  if (file !== root && !file.startsWith(root + path.sep)) return null;   // no ".." out of dist
  try {
    const st = fs.statSync(file);
    if (st.isFile()) return { file, st };
    if (st.isDirectory()) {
      const idx = path.join(file, 'index.html');
      const s2 = fs.statSync(idx);
      if (s2.isFile()) return { file: idx, st: s2 };
    }
  } catch { /* not found */ }
  if (!path.extname(p)) {   // a client-side route
    const idx = path.join(root, 'index.html');
    return { file: idx, st: fs.statSync(idx) };
  }
  return null;
}

function handler(req, res) {
  if (req.method !== 'GET' && req.method !== 'HEAD') { res.writeHead(405, { Allow: 'GET, HEAD' }); res.end(); return; }
  const hit = resolveFile(req.url || '/');
  if (!hit) { res.writeHead(404, { 'Content-Type': 'text/plain' }); res.end('Not found'); return; }
  const { file, st } = hit;
  const headers = {
    'Content-Type': types[path.extname(file).toLowerCase()] || 'application/octet-stream',
    'Accept-Ranges': 'bytes',
    'Cache-Control': file.endsWith('index.html') ? 'no-cache' : 'max-age=3600',
  };
  let start = 0, end = st.size - 1, status = 200;
  const m = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || '');
  if (m && st.size > 0) {
    if (m[1] === '') { start = Math.max(0, st.size - Number(m[2])); }
    else { start = Number(m[1]); if (m[2] !== '') end = Math.min(end, Number(m[2])); }
    if (start > end || start >= st.size) {
      res.writeHead(416, { 'Content-Range': `bytes */${st.size}` }); res.end(); return;
    }
    status = 206;
    headers['Content-Range'] = `bytes ${start}-${end}/${st.size}`;
  }
  headers['Content-Length'] = st.size === 0 ? 0 : end - start + 1;
  res.writeHead(status, headers);
  if (req.method === 'HEAD' || st.size === 0) { res.end(); return; }
  fs.createReadStream(file, { start, end }).on('error', () => res.destroy()).pipe(res);
}

if (!fs.existsSync(path.join(root, 'index.html'))) {
  console.error(`No game found: ${path.join(root, 'index.html')} is missing.`);
  process.exit(1);
}
for (const host of ['127.0.0.1', '::1']) {
  const server = http.createServer(handler);
  server.on('error', (err) => {
    if (err.code === 'EADDRINUSE') { console.error(`Port ${port} is already in use on ${host}. Close whatever uses it and try again.`); process.exit(1); }
    console.error(`Not listening on ${host}: ${err.message}`);   // e.g. no IPv6: 127.0.0.1 is enough
    if (host === '127.0.0.1') process.exit(1);
  });
  server.listen(port, host, () => {
    console.log(`Tsukihime: serving ${root} at http://localhost:${port} (${host})`);
  });
}
