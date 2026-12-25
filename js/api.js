// Talks to the optional Node backend (server/server.js). On static hosting (e.g. GitHub Pages)
// there is no /api, so every call quietly resolves to null and the site stays in offline mode.
import { store } from './storage.js';

let online = null; // null = unknown, true / false after the first check
const listeners = new Set();

async function call(path, { method = 'GET', body, timeout = 4000 } = {}) {
  if (online === false && path !== '/api/health') return null;
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), timeout);
  try {
    const res = await fetch(path, {
      method, signal: ctrl.signal,
      headers: body ? { 'Content-Type': 'application/json' } : undefined,
      body: body ? JSON.stringify(body) : undefined,
    });
    if (!res.ok || !(res.headers.get('content-type') || '').includes('json')) return null;
    return await res.json();
  } catch {
    return null;
  } finally { clearTimeout(t); }
}

// Signed run tokens issued when a game starts; sent back with the score so the server can sanity-check it.
const runs = new Map();

export const api = {
  get online() { return online === true; },
  onChange(fn) { listeners.add(fn); },

  async connect() {
    if (location.protocol === 'file:') { online = false; return false; }
    const h = await call('/api/health', { timeout: 2500 });
    online = !!h?.ok;
    listeners.forEach((fn) => fn(online, h));
    if (online && store.nickname) this.saveName(store.nickname);
    return online;
  },

  stats: () => call('/api/stats'),
  top: (game, limit = 10) => call(`/api/scores?game=${encodeURIComponent(game)}&limit=${limit}`),
  recent: (limit = 12) => call(`/api/scores/recent?limit=${limit}`),
  submitScore: async (game, score) => call('/api/scores', { method: 'POST', body: { game, run: (await runs.get(game))?.run, score: Math.floor(score), playerId: store.playerId, name: store.nickname || 'Guest' } }),
  notePlay: (game) => {
    const p = call('/api/plays', { method: 'POST', body: { game, playerId: store.playerId, name: store.nickname || 'Guest' } });
    runs.set(game, p); return p;
  },
  saveName: (name) => call('/api/players', { method: 'POST', body: { playerId: store.playerId, name } }),
};
