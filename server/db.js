// Database layer. Uses Node's built-in SQLite (node:sqlite, Node 22.5+) when available and falls back
// to a JSON file otherwise, so the site runs with zero `npm install` on any Node 18+.
import fs from 'node:fs';
import path from 'node:path';

const now = () => Date.now();

// ------------------------------------------------------------------ SQLite

async function openSqlite(file) {
  const { DatabaseSync } = await import('node:sqlite');
  const db = new DatabaseSync(file);
  db.exec(`
    PRAGMA journal_mode = WAL;
    CREATE TABLE IF NOT EXISTS players (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, created INTEGER NOT NULL, last_seen INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS scores (
      id INTEGER PRIMARY KEY AUTOINCREMENT, game TEXT NOT NULL, player_id TEXT NOT NULL,
      name TEXT NOT NULL, score INTEGER NOT NULL, created INTEGER NOT NULL
    );
    CREATE INDEX IF NOT EXISTS scores_game_score ON scores (game, score DESC);
    CREATE INDEX IF NOT EXISTS scores_created ON scores (created DESC);
    CREATE TABLE IF NOT EXISTS plays (game TEXT PRIMARY KEY, count INTEGER NOT NULL DEFAULT 0);
  `);
  const q = {
    upsertPlayer: db.prepare(`INSERT INTO players (id, name, created, last_seen) VALUES (?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET name = excluded.name, last_seen = excluded.last_seen`),
    touchPlayer: db.prepare(`INSERT INTO players (id, name, created, last_seen) VALUES (?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET last_seen = excluded.last_seen`),
    addScore: db.prepare('INSERT INTO scores (game, player_id, name, score, created) VALUES (?, ?, ?, ?, ?)'),
    renameScores: db.prepare('UPDATE scores SET name = ? WHERE player_id = ?'),
    top: db.prepare(`SELECT name, MAX(score) AS score, created AS date, player_id FROM scores
      WHERE game = ? GROUP BY player_id ORDER BY score DESC, date ASC LIMIT ?`),
    playerBest: db.prepare('SELECT MAX(score) AS best FROM scores WHERE game = ? AND player_id = ?'),
    rankOf: db.prepare(`SELECT COUNT(*) AS better FROM (SELECT MAX(score) AS s FROM scores WHERE game = ? GROUP BY player_id) WHERE s > ?`),
    recent: db.prepare('SELECT game, name, score, created AS date FROM scores ORDER BY created DESC LIMIT ?'),
    addPlay: db.prepare('INSERT INTO plays (game, count) VALUES (?, 1) ON CONFLICT(game) DO UPDATE SET count = count + 1'),
    plays: db.prepare('SELECT game, count FROM plays'),
    counts: db.prepare('SELECT (SELECT COUNT(*) FROM players) AS players, (SELECT COUNT(*) FROM scores) AS scores'),
    bests: db.prepare('SELECT game, MAX(score) AS best FROM scores GROUP BY game'),
  };
  return {
    kind: 'sqlite',
    savePlayer(id, name) { q.upsertPlayer.run(id, name, now(), now()); q.renameScores.run(name, id); },
    touchPlayer(id, name) { q.touchPlayer.run(id, name, now(), now()); },
    addScore(game, playerId, name, score) {
      q.addScore.run(game, playerId, name, score, now());
      const best = q.playerBest.get(game, playerId).best;
      const rank = q.rankOf.get(game, best).better + 1;
      return { best, rank };
    },
    top(game, limit) { return q.top.all(game, limit).map(({ player_id, ...r }) => r); },
    recent(limit) { return q.recent.all(limit); },
    addPlay(game) { q.addPlay.run(game); },
    stats() {
      const c = q.counts.get();
      const games = {};
      for (const r of q.plays.all()) games[r.game] = { plays: r.count, best: null };
      for (const r of q.bests.all()) (games[r.game] ||= { plays: 0 }).best = r.best;
      const plays = Object.values(games).reduce((a, g) => a + (g.plays || 0), 0);
      return { players: c.players, scores: c.scores, plays, games };
    },
    close() { db.close(); },
  };
}

// ------------------------------------------------------------------ JSON fallback

function openJson(file) {
  let data = { players: {}, scores: [], plays: {} };
  try { data = { ...data, ...JSON.parse(fs.readFileSync(file, 'utf8')) }; } catch { /* new database */ }
  let timer = null;
  const flush = () => {
    timer = null;
    const tmp = `${file}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(data));
    fs.renameSync(tmp, file); // atomic replace
  };
  const save = () => { if (!timer) timer = setTimeout(flush, 250); };
  const bestByPlayer = (game) => {
    const m = new Map();
    for (const s of data.scores) {
      if (s.game !== game) continue;
      const cur = m.get(s.player_id);
      if (!cur || s.score > cur.score) m.set(s.player_id, { name: s.name, score: s.score, date: s.created });
    }
    return [...m.values()].sort((a, b) => b.score - a.score || a.date - b.date);
  };
  return {
    kind: 'json',
    savePlayer(id, name) {
      const p = data.players[id] || { created: now() };
      data.players[id] = { ...p, name, last_seen: now() };
      for (const s of data.scores) if (s.player_id === id) s.name = name;
      save();
    },
    touchPlayer(id, name) {
      const p = data.players[id];
      data.players[id] = p ? { ...p, last_seen: now() } : { name, created: now(), last_seen: now() };
      save();
    },
    addScore(game, playerId, name, score) {
      data.scores.push({ game, player_id: playerId, name, score, created: now() });
      if (data.scores.length > 200000) data.scores.splice(0, data.scores.length - 200000);
      save();
      const list = bestByPlayer(game);
      const best = Math.max(...data.scores.filter((s) => s.game === game && s.player_id === playerId).map((s) => s.score));
      return { best, rank: list.filter((r) => r.score > best).length + 1 };
    },
    top(game, limit) { return bestByPlayer(game).slice(0, limit); },
    recent(limit) {
      return data.scores.slice(-limit).reverse().map((s) => ({ game: s.game, name: s.name, score: s.score, date: s.created }));
    },
    addPlay(game) { data.plays[game] = (data.plays[game] || 0) + 1; save(); },
    stats() {
      const games = {};
      for (const [g, n] of Object.entries(data.plays)) games[g] = { plays: n, best: null };
      for (const s of data.scores) { const g = (games[s.game] ||= { plays: 0, best: null }); g.best = Math.max(g.best ?? 0, s.score); }
      return {
        players: Object.keys(data.players).length, scores: data.scores.length,
        plays: Object.values(data.plays).reduce((a, b) => a + b, 0), games,
      };
    },
    close() { if (timer) { clearTimeout(timer); flush(); } },
  };
}

export async function openDatabase(dir, { prefer = 'sqlite' } = {}) {
  fs.mkdirSync(dir, { recursive: true });
  if (prefer === 'sqlite') {
    try { return await openSqlite(path.join(dir, 'obada-gaming.sqlite')); }
    catch (err) { console.warn(`[db] SQLite unavailable (${err.code || err.message}); using JSON file storage.`); }
  }
  return openJson(path.join(dir, 'obada-gaming.json'));
}
