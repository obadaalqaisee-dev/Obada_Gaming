// Player progression: XP → level (with royal rank titles) and achievements with unlock toasts.
import { t } from './i18n.js';
import { store } from './storage.js';
import { sfx } from './audio.js';
import { GAMES } from './catalog.js';

export const ACHIEVEMENTS = [
  { id: 'first_game', icon: '🎮' }, { id: 'explorer', icon: '🧭' }, { id: 'collector', icon: '👑' }, { id: 'marathon', icon: '🏃' },
  { id: 'score_1k', icon: '⭐' }, { id: 'score_10k', icon: '🌟' }, { id: 'hard_mode', icon: '🔥' }, { id: 'royal', icon: '💎' },
  { id: 'sharpshooter', icon: '🎯' }, { id: 'podium', icon: '🏆' }, { id: 'speed_demon', icon: '⚡' }, { id: 'defender', icon: '🛡️' },
  { id: 'jeweler', icon: '💠' }, { id: 'maze_10', icon: '🌪️' }, { id: 'maze_stars', icon: '✨' }, { id: 'night_owl', icon: '🦉' },
  { id: 'apex_king', icon: '🏁' }, { id: 'golden_boot', icon: '⚽' }, { id: 'falcon_hero', icon: '🦅' }, { id: 'city_legend', icon: '🌆' },
];
const GAME_GOALS = { sharpshooter: ['strike', 3000], podium: ['racer', 4000], speed_demon: ['tunnel', 1500], defender: ['guard', 2000], jeweler: ['jewels', 5000], apex_king: ['apex', 6000], golden_boot: ['football', 3000], falcon_hero: ['falcon', 5000], city_legend: ['city', 5000] };

/** Cumulative XP needed to reach level L: 50·(L−1)·L  (100, 300, 600, 1000…). */
export const xpFor = (L) => 50 * (L - 1) * L;
export const levelOf = (xp) => Math.max(1, Math.floor((1 + Math.sqrt(1 + (8 * xp) / 100)) / 2));
export const rankOf = (L) => Math.min(8, 1 + Math.floor((L - 1) / 3));

let toastBox = null;
let onChange = () => {};
export function onProgressChange(fn) { onChange = fn; }

function toast(icon, title, sub) {
  toastBox ||= document.getElementById('achToasts');
  if (!toastBox) return;
  const el = document.createElement('div');
  el.className = 'ach-toast';
  el.innerHTML = `<span class="ach-ico">${icon}</span><span><small></small><b></b></span>`;
  el.querySelector('small').textContent = sub;
  el.querySelector('b').textContent = title;
  toastBox.append(el);
  setTimeout(() => el.remove(), 4600);
}

function unlock(id) {
  if (!store.unlock(id)) return;
  const a = ACHIEVEMENTS.find((x) => x.id === id);
  toast(a?.icon || '🏅', t(`ach.${id}`), t('ach.unlocked'));
  sfx.win();
  addXp(75, { silent: true });
}

export function addXp(n, { silent = false } = {}) {
  const before = levelOf(store.xp);
  const xp = store.addXp(n);
  const after = levelOf(xp);
  if (after > before) { toast('⬆️', t('level.up', { n: after }), t(`rank.${rankOf(after)}`)); sfx.win(); }
  else if (!silent && n > 0) toast('✨', t('xp.gain', { n: Math.round(n) }), t('level.n', { n: after }));
  check();
  onChange();
}

/** Re-evaluate every achievement against the saved stats. */
export function check() {
  const played = GAMES.filter((g) => store.plays(g.id) > 0).length;
  if (store.totalPlays() >= 1) unlock('first_game');
  if (played >= 5) unlock('explorer');
  if (played >= GAMES.length) unlock('collector');
  if (store.totalPlays() >= 25) unlock('marathon');
  const best = Math.max(0, ...GAMES.map((g) => (g.type === 'maze' ? 0 : store.bestScore(g.id) || 0)));
  if (best >= 1000) unlock('score_1k');
  if (best >= 10000) unlock('score_10k');
  if (store.stat('hardBest') >= 500) unlock('hard_mode');
  for (const [id, [game, goal]] of Object.entries(GAME_GOALS)) if ((store.bestScore(game) || 0) >= goal) unlock(id);
  if (store.cleared() >= 10) unlock('maze_10');
  if (store.totalStars() >= 50) unlock('maze_stars');
  if (levelOf(store.xp) >= 10) unlock('royal');
  const h = new Date().getHours();
  if (store.totalPlays() > 0 && h < 5 && store.stat('nightPlay')) unlock('night_owl');
}

/** Called when any run starts. */
export function notePlayStarted() {
  if (new Date().getHours() < 5) store.bumpStat('nightPlay');
  check(); onChange();
}

/** Called at the end of an arcade run. */
export function noteRunFinished(id, score, difficulty) {
  if (difficulty === 'hard') store.maxStat('hardBest', score);
  const mult = { easy: 0.8, normal: 1, hard: 1.4 }[difficulty] || 1;
  addXp(Math.min(400, 15 + score / 40) * mult);
}

export function noteMazeWin(stars) { addXp(25 + stars * 15); }
