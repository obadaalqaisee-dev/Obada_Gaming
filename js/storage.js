// Progress persistence. localStorage can throw (private mode, quota) — never let that break the game.
import { TOTAL_STAGES } from './maze.js';

const KEY = 'obada-gaming:v1';
const DEFAULTS = {
  lang: null, muted: false, minimap: true, nickname: '', playerId: '',
  tm: { best: {}, stars: {}, unlocked: 1 },
  scores: {},      // gameId -> [{ name, score, date }] (top 10, best first)
  plays: {},       // gameId -> number of runs started
  lastPlayed: {},  // gameId -> timestamp
  favorites: [],
  difficulty: {},   // gameId -> 'easy' | 'normal' | 'hard'
  xp: 0,
  achievements: {}, // id -> unlock timestamp
  stats: {},        // counters for achievements
  studio: {},       // gameId -> save data of the large 3D games
  studioSettings: null, // graphics / audio / control settings shared by the large 3D games
};

const isObj = (v) => !!v && typeof v === 'object' && !Array.isArray(v);
/** Copy of an object that keeps only the entries whose value passes `ok`. */
const only = (v, ok) => (isObj(v) ? Object.fromEntries(Object.entries(v).filter(([, x]) => ok(x))) : {});
const isNum = Number.isFinite;

/** Turns whatever was stored (older version, edited by hand, damaged) into a valid state: bad parts are dropped, good ones kept. */
export function sanitizeState(raw) {
  const d = structuredClone(DEFAULTS);
  if (!isObj(raw)) return d;
  const tm = isObj(raw.tm) ? raw.tm : {};
  const scores = {};
  for (const [id, list] of Object.entries(isObj(raw.scores) ? raw.scores : {})) {
    if (!Array.isArray(list)) continue;
    const good = list.filter((r) => isObj(r) && isNum(r.score)).map((r) => ({ name: typeof r.name === 'string' ? r.name : null, score: r.score, date: isNum(r.date) ? r.date : 0 }));
    if (good.length) scores[id] = good.sort((a, b) => b.score - a.score).slice(0, 10);
  }
  return {
    lang: typeof raw.lang === 'string' ? raw.lang : d.lang,
    muted: !!raw.muted,
    minimap: raw.minimap !== false,
    nickname: typeof raw.nickname === 'string' ? raw.nickname.slice(0, 16) : d.nickname,
    playerId: typeof raw.playerId === 'string' ? raw.playerId : d.playerId,
    tm: {
      best: only(tm.best, isNum),
      stars: Object.fromEntries(Object.entries(only(tm.stars, isNum)).map(([k, v]) => [k, Math.min(3, Math.max(0, Math.round(v)))])),
      unlocked: isNum(tm.unlocked) ? tm.unlocked : d.tm.unlocked,
    },
    scores,
    plays: only(raw.plays, isNum),
    lastPlayed: only(raw.lastPlayed, isNum),
    favorites: Array.isArray(raw.favorites) ? raw.favorites.filter((x) => typeof x === 'string') : [],
    difficulty: only(raw.difficulty, (v) => ['easy', 'normal', 'hard'].includes(v)),
    xp: isNum(raw.xp) ? Math.max(0, raw.xp) : 0,
    achievements: only(raw.achievements, isNum),
    stats: only(raw.stats, isNum),
    studio: only(raw.studio, isObj),
    studioSettings: isObj(raw.studioSettings) ? raw.studioSettings : null,
  };
}

function read() {
  try { return sanitizeState(JSON.parse(localStorage.getItem(KEY) || 'null')); }
  catch { return structuredClone(DEFAULTS); }
}

let state = read();

function write() {
  try { localStorage.setItem(KEY, JSON.stringify(state)); } catch { /* ignore */ }
}

export const store = {
  get lang() { return state.lang; },
  set lang(v) { state.lang = v; write(); },
  get muted() { return state.muted; },
  set muted(v) { state.muted = !!v; write(); },
  get minimap() { return state.minimap; },
  set minimap(v) { state.minimap = !!v; write(); },

  unlocked() { return Math.min(TOTAL_STAGES, Math.max(1, state.tm.unlocked | 0)); },
  best(stage) { return state.tm.best[stage] ?? null; },
  stars(stage) { return state.tm.stars[stage] ?? 0; },
  totalStars() { return Object.values(state.tm.stars).reduce((a, b) => a + b, 0); },
  cleared() { return Object.keys(state.tm.best).length; },
  totalBest() { return Object.values(state.tm.best).reduce((a, b) => a + b, 0); },

  /** Records a finished run; returns { record, previousBest }. */
  recordRun(stage, time, stars) {
    const previousBest = this.best(stage);
    const record = previousBest == null || time < previousBest;
    if (record) state.tm.best[stage] = Math.round(time * 100) / 100;
    state.tm.stars[stage] = Math.max(this.stars(stage), stars);
    state.tm.unlocked = Math.max(this.unlocked(), Math.min(TOTAL_STAGES, stage + 1));
    write();
    return { record, previousBest };
  },

  resetProgress() {
    state.tm = structuredClone(DEFAULTS.tm);
    state.scores = {}; state.plays = {}; state.lastPlayed = {}; state.xp = 0; state.achievements = {}; state.stats = {}; state.studio = {};
    write();
  },

  // ---- portal-wide data
  /** Random anonymous id that links this device's scores on the global leaderboard. */
  get playerId() {
    if (!state.playerId) {
      const rnd = globalThis.crypto?.randomUUID?.() || `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 12)}`;
      state.playerId = rnd; write();
    }
    return state.playerId;
  },
  get nickname() { return state.nickname || ''; },
  set nickname(v) { state.nickname = String(v || '').trim().slice(0, 16); write(); },

  /** Adds a score to the game's local top-10. Returns its 1-based rank, or 0 if it didn't place. */
  addScore(id, score) {
    if (!(score > 0)) return 0;
    const list = (state.scores[id] ||= []);
    const entry = { name: this.nickname || null, score, date: Date.now() };
    list.push(entry);
    list.sort((a, b) => b.score - a.score || a.date - b.date);
    list.length = Math.min(list.length, 10);
    write();
    return list.indexOf(entry) + 1;
  },
  topScores(id) { return state.scores[id] || []; },
  bestScore(id) { return state.scores[id]?.[0]?.score ?? null; },

  notePlay(id) {
    state.plays[id] = (state.plays[id] || 0) + 1;
    state.lastPlayed[id] = Date.now();
    write();
  },
  plays(id) { return state.plays[id] || 0; },
  totalPlays() { return Object.values(state.plays).reduce((a, b) => a + b, 0); },
  recent(limit = 6) {
    return Object.entries(state.lastPlayed).sort((a, b) => b[1] - a[1]).slice(0, limit).map(([id]) => id);
  },

  /** Save data of a studio game (career, unlocks, missions…). Always returns a fresh object. */
  studioSave(id) { const v = state.studio?.[id]; return v && typeof v === 'object' ? structuredClone(v) : {}; },
  setStudioSave(id, v) { (state.studio ||= {})[id] = structuredClone(v); write(); },
  get studioSettings() { return state.studioSettings || null; },
  set studioSettings(v) { state.studioSettings = v; write(); },

  difficulty(id) { return state.difficulty?.[id] || 'normal'; },
  setDifficulty(id, d) { (state.difficulty ||= {})[id] = d; write(); },

  get xp() { return state.xp || 0; },
  addXp(n) { state.xp = (state.xp || 0) + Math.max(0, Math.round(n)); write(); return state.xp; },
  hasAchievement(id) { return !!state.achievements?.[id]; },
  unlock(id) { if (this.hasAchievement(id)) return false; (state.achievements ||= {})[id] = Date.now(); write(); return true; },
  achievementCount() { return Object.keys(state.achievements || {}).length; },
  stat(k) { return state.stats?.[k] || 0; },
  bumpStat(k, n = 1) { (state.stats ||= {})[k] = (state.stats[k] || 0) + n; write(); return state.stats[k]; },
  maxStat(k, v) { (state.stats ||= {}); if (v > (state.stats[k] || 0)) { state.stats[k] = v; write(); } return state.stats[k]; },

  isFav(id) { return state.favorites.includes(id); },
  toggleFav(id) {
    const i = state.favorites.indexOf(id);
    if (i >= 0) state.favorites.splice(i, 1); else state.favorites.push(id);
    write();
    return i < 0;
  },
};
