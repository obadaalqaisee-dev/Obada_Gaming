// Progress persistence. localStorage can throw (private mode, quota) — never let that break the game.
import { TOTAL_STAGES } from './maze.js';

const KEY = 'obada-gaming:v1';
const DEFAULTS = { lang: null, muted: false, minimap: true, tm: { best: {}, stars: {}, unlocked: 1 } };

function read() {
  try {
    const raw = JSON.parse(localStorage.getItem(KEY) || 'null');
    if (!raw || typeof raw !== 'object') return structuredClone(DEFAULTS);
    return { ...structuredClone(DEFAULTS), ...raw, tm: { ...structuredClone(DEFAULTS.tm), ...(raw.tm || {}) } };
  } catch {
    return structuredClone(DEFAULTS);
  }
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

  resetProgress() { state.tm = structuredClone(DEFAULTS.tm); write(); },
};
