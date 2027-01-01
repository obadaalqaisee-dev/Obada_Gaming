// Obada Gaming server — static site + JSON API (global leaderboards, players, play counts).
// Zero dependencies. Run:  node server/server.js [--port 8080] [--open]
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import zlib from 'node:zlib';
import crypto from 'node:crypto';
import { exec } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import { openDatabase } from './db.js';
import { GAMES, SCORED } from '../js/catalog.js';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const argVal = (name, def) => { const i = args.indexOf(name); return i >= 0 && args[i + 1] ? args[i + 1] : def; };
const START_PORT = Number(process.env.PORT || argVal('--port', 8080));
const HOST = process.env.HOST || argVal('--host', '0.0.0.0');
const OPEN = args.includes('--open');
const DATA_DIR = path.resolve(ROOT, process.env.DATA_DIR || argVal('--data', 'data'));
const VERSION = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8')).version;

const GAME_IDS = new Set(GAMES.map((g) => g.id));
const SCORED_IDS = new Set(SCORED.map((g) => g.id));
const MAX_SCORE = { maze: 150 }; // maze reports total stars
const DEFAULT_MAX = 50_000_000;
const VERIFY = Object.fromEntries(GAMES.filter((g) => g.verify).map((g) => [g.id, g.verify]));

const MIME = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8', '.json': 'application/json; charset=utf-8', '.webmanifest': 'application/manifest+json',
  '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.webp': 'image/webp',
  '.ico': 'image/x-icon', '.woff2': 'font/woff2', '.txt': 'text/plain; charset=utf-8', '.md': 'text/plain; charset=utf-8',
  '.glb': 'model/gltf-binary', '.exr': 'image/x-exr', '.mp3': 'audio/mpeg',
  '.wasm': 'application/wasm', '.pck': 'application/octet-stream',
};
// Only these top-level paths are served — never server code, data or git internals.
const PUBLIC = /^\/(index\.html|site\.webmanifest|robots\.txt|(css|js|assets)\/[\w\-./]+)$/;

const db = await openDatabase(DATA_DIR);

// ------------------------------------------------------------------ helpers

const SECURITY_HEADERS = {
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'strict-origin-when-cross-origin',
  'X-Frame-Options': 'SAMEORIGIN',
  'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',
};

const COMPRESSIBLE = /text|json|javascript|svg|manifest|wasm/;
const acceptsGzip = (req) => /\bgzip\b/.test(req.headers['accept-encoding'] || '');

function send(req, res, status, body, type = 'application/json; charset=utf-8', extra = {}) {
  let buf = Buffer.isBuffer(body) ? body : Buffer.from(typeof body === 'string' ? body : JSON.stringify(body));
  const headers = { 'Content-Type': type, ...SECURITY_HEADERS, ...extra };
  if (buf.length > 1024 && !extra['Content-Encoding'] && acceptsGzip(req) && COMPRESSIBLE.test(type)) {
    buf = zlib.gzipSync(buf);
    headers['Content-Encoding'] = 'gzip';
    headers.Vary = 'Accept-Encoding';
  }
  headers['Content-Length'] = buf.length;
  res.writeHead(status, headers);
  res.end(req.method === 'HEAD' ? undefined : buf);
}

const json = (req, res, status, obj) => send(req, res, status, obj, 'application/json; charset=utf-8', { 'Cache-Control': 'no-store' });

function readBody(req, limit = 4096) {
  return new Promise((resolve, reject) => {
    let size = 0; const chunks = [];
    req.on('data', (c) => { size += c.length; if (size > limit) { chunks.length = 0; reject(Object.assign(new Error('too large'), { status: 413 })); } else chunks.push(c); });
    req.on('end', () => {
      let body = {};
      try { if (chunks.length) body = JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { body = null; }
      if (body && typeof body === 'object') resolve(body);
      else reject(Object.assign(new Error('bad json'), { status: 400 }));
    });
    req.on('error', reject);
  });
}

export function cleanName(name) {
  const s = String(name ?? '').normalize('NFC').replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2066-\u2069<>]/g, '').replace(/\s+/g, ' ').trim();
  return [...s].slice(0, 16).join('') || 'Guest';
}
const validId = (id) => typeof id === 'string' && /^[a-zA-Z0-9-]{8,64}$/.test(id);

// Simple sliding-window rate limit for writes (per IP).
const hits = new Map();
function limited(ip, max = 120, windowMs = 60_000) {
  const t = Date.now();
  const arr = (hits.get(ip) || []).filter((x) => t - x < windowMs);
  arr.push(t); hits.set(ip, arr);
  return arr.length > max;
}
setInterval(() => { const t = Date.now(); for (const [ip, arr] of hits) if (!arr.some((x) => t - x < 60_000)) hits.delete(ip); }, 60_000).unref();

// Run tokens: issued when a game starts, required with the score of every game that defines `verify`.
// They prove the run began on this server, how long it lasted, for which game and player, and are single-use.
// (The simulation runs on the client, so this stops trivial forgery and replay, not a determined cheater.)
const RUN_KEY = crypto.randomBytes(32), RUN_TTL = 6 * 3600_000, usedRuns = new Map();
const sign = (s) => crypto.createHmac('sha256', RUN_KEY).update(s).digest('base64url');
function issueRun(game, playerId) { const p = `${game}.${playerId}.${Date.now().toString(36)}.${crypto.randomBytes(9).toString('base64url')}`; return `${p}.${sign(p)}`; }
/** Returns an error code, or null when the score is plausible for the run. */
function checkRun(run, game, playerId, score) {
  const v = VERIFY[game]; if (!v) return null;
  if (typeof run !== 'string' || run.length > 300) return 'run_required';
  const i = run.lastIndexOf('.'), body = run.slice(0, i), mac = Buffer.from(run.slice(i + 1)), want = Buffer.from(sign(body));
  if (mac.length !== want.length || !crypto.timingSafeEqual(mac, want)) return 'bad_run';
  const [g, p, t0] = body.split('.'), age = Date.now() - parseInt(t0, 36);
  if (g !== game || p !== playerId) return 'bad_run';
  if (age > RUN_TTL || usedRuns.has(run)) return 'run_expired';
  if (score > v.max || age < v.minSeconds * 1000 || score > v.perMinute * Math.max(1, age / 60_000)) return 'implausible_score';
  usedRuns.set(run, Date.now()); return null;
}
setInterval(() => { const t = Date.now(); for (const [k, at] of usedRuns) if (t - at > RUN_TTL) usedRuns.delete(k); }, 600_000).unref();

// ------------------------------------------------------------------ API

async function api(req, res, url) {
  const ip = req.socket.remoteAddress || '?';
  const route = `${req.method} ${url.pathname}`;
  if (req.method === 'POST' && limited(ip)) return json(req, res, 429, { error: 'rate_limited' });

  switch (route) {
    case 'GET /api/health':
      return json(req, res, 200, { ok: true, db: db.kind, version: VERSION });

    case 'GET /api/stats':
      return json(req, res, 200, db.stats());

    case 'GET /api/scores': {
      const game = url.searchParams.get('game');
      if (!SCORED_IDS.has(game)) return json(req, res, 400, { error: 'unknown_game' });
      const limit = Math.min(50, Math.max(1, Number(url.searchParams.get('limit')) || 10));
      return json(req, res, 200, { game, scores: db.top(game, limit) });
    }

    case 'GET /api/scores/recent': {
      const limit = Math.min(30, Math.max(1, Number(url.searchParams.get('limit')) || 12));
      return json(req, res, 200, { scores: db.recent(limit) });
    }

    case 'POST /api/scores': {
      const b = await readBody(req);
      if (!SCORED_IDS.has(b.game)) return json(req, res, 400, { error: 'unknown_game' });
      if (!validId(b.playerId)) return json(req, res, 400, { error: 'bad_player' });
      const score = Number(b.score);
      if (!Number.isInteger(score) || score <= 0 || score > (MAX_SCORE[b.game] ?? DEFAULT_MAX)) return json(req, res, 400, { error: 'bad_score' });
      const bad = checkRun(b.run, b.game, b.playerId, score);
      if (bad) return json(req, res, 400, { error: bad });
      const name = cleanName(b.name);
      db.touchPlayer(b.playerId, name);
      const r = db.addScore(b.game, b.playerId, name, score);
      return json(req, res, 201, r);
    }

    case 'POST /api/players': {
      const b = await readBody(req);
      if (!validId(b.playerId)) return json(req, res, 400, { error: 'bad_player' });
      const name = cleanName(b.name);
      db.savePlayer(b.playerId, name);
      return json(req, res, 200, { ok: true, name });
    }

    case 'POST /api/plays': {
      const b = await readBody(req);
      if (!GAME_IDS.has(b.game)) return json(req, res, 400, { error: 'unknown_game' });
      if (validId(b.playerId)) db.touchPlayer(b.playerId, cleanName(b.name));
      db.addPlay(b.game);
      return json(req, res, 200, { ok: true, run: VERIFY[b.game] && validId(b.playerId) ? issueRun(b.game, b.playerId) : undefined });
    }

    default:
      return json(req, res, 404, { error: 'not_found' });
  }
}

// ------------------------------------------------------------------ static files

// Compressed copies of the text files, made once per file version instead of on every request.
const gzipCache = new Map(); // file -> { etag, buf: Promise<Buffer> }
const gzipAsync = promisify(zlib.gzip);
function gzipped(file, etag) {
  const hit = gzipCache.get(file);
  if (hit?.etag === etag) return hit.buf;
  const buf = fs.promises.readFile(file).then((raw) => gzipAsync(raw, { level: 9 }));
  buf.catch(() => gzipCache.delete(file));
  gzipCache.set(file, { etag, buf });
  return buf;
}

function serveStatic(req, res, url) {
  let p;
  try { p = decodeURIComponent(url.pathname); } catch { return send(req, res, 400, 'Bad request', 'text/plain'); }
  if (p === '/' || p === '') p = '/index.html';
  if (!PUBLIC.test(p) || p.includes('..')) return send(req, res, 404, 'Not found', 'text/plain; charset=utf-8');
  const file = path.join(ROOT, p);
  if (!file.startsWith(ROOT + path.sep)) return send(req, res, 403, 'Forbidden', 'text/plain');
  fs.stat(file, (err, st) => {
    if (err || !st.isFile()) return send(req, res, 404, 'Not found', 'text/plain; charset=utf-8');
    const etag = `"${st.size.toString(36)}-${st.mtimeMs.toString(36)}"`;
    // Code is revalidated on every load, so an update never mixes old and new modules (a 304 costs almost nothing).
    // Models, textures, sounds and fonts rarely change. The WRATH build is code too, and its parts must match each other.
    const headers = { ETag: etag, 'Cache-Control': p.startsWith('/assets/') && !p.startsWith('/assets/wrath/') ? 'public, max-age=86400' : 'no-cache' };
    if (req.headers['if-none-match'] === etag) { res.writeHead(304, headers); return res.end(); }
    const type = MIME[path.extname(file).toLowerCase()] || 'application/octet-stream';
    if (acceptsGzip(req) && COMPRESSIBLE.test(type) && st.size > 1024) {
      headers['Content-Encoding'] = 'gzip'; headers.Vary = 'Accept-Encoding';
      return gzipped(file, etag).then((buf) => send(req, res, 200, buf, type, headers), () => send(req, res, 500, 'Error', 'text/plain'));
    }
    fs.readFile(file, (e, buf) => (e ? send(req, res, 500, 'Error', 'text/plain') : send(req, res, 200, buf, type, headers)));
  });
}

// ------------------------------------------------------------------ boot

const server = http.createServer(async (req, res) => {
  try {
    let url;
    try { url = new URL(req.url, 'http://localhost'); } catch { return send(req, res, 400, 'Bad request', 'text/plain'); } // e.g. "GET //"
    if (url.pathname.startsWith('/api/')) return await api(req, res, url);
    if (req.method !== 'GET' && req.method !== 'HEAD') return send(req, res, 405, 'Method not allowed', 'text/plain');
    return serveStatic(req, res, url);
  } catch (err) {
    if (!err.status) console.error(err);
    if (res.headersSent) return res.end();
    if (err.status === 413) res.setHeader('Connection', 'close'); // don't wait for the rest of the body
    return json(req, res, err.status || 500, { error: err.status ? err.message : 'server_error' });
  }
});

function lanAddresses() {
  const out = [];
  for (const list of Object.values(os.networkInterfaces())) for (const a of list || []) if (a.family === 'IPv4' && !a.internal) out.push(a.address);
  return out;
}

function openBrowser(url) {
  const cmd = process.platform === 'win32' ? `start "" "${url}"` : process.platform === 'darwin' ? `open "${url}"` : `xdg-open "${url}"`;
  exec(cmd, () => {});
}

function listen(port, attempts = 10) {
  server.once('error', (err) => {
    if (err.code === 'EADDRINUSE' && attempts > 0) { console.log(`Port ${port} is busy, trying ${port + 1}…`); listen(port + 1, attempts - 1); }
    else { console.error(err); process.exit(1); }
  });
  server.listen(port, HOST, () => {
    const local = `http://localhost:${port}`;
    console.log('\n  👑  Obada Gaming is running!\n');
    console.log(`      This computer:   ${local}`);
    for (const ip of lanAddresses()) console.log(`      Phone / Wi-Fi:   http://${ip}:${port}`);
    console.log(`\n      Database: ${db.kind === 'sqlite' ? 'SQLite' : 'JSON file'} in ${DATA_DIR}`);
    console.log('      Press Ctrl+C to stop.\n');
    if (OPEN) openBrowser(local);
  });
}

const shutdown = () => { console.log('\nStopping…'); server.close(); db.close(); process.exit(0); };
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);

listen(START_PORT);
