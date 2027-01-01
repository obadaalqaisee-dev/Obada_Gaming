// Hall of fame: this device's scores or the global leaderboard.
import { t } from '../i18n.js';
import { store } from '../storage.js';
import { api } from '../api.js';
import { TOTAL_STAGES, formatTime } from '../maze.js';
import { SCORED, byId } from '../catalog.js';
import { $, esc } from '../dom.js';
import { ui } from './state.js';
import { fmtDate } from './labels.js';

const el = { tabs: $('#hofTabs'), panel: $('#hofPanel'), scope: $('#hofScope') };
const MEDALS = ['🥇', '🥈', '🥉'];
let request = 0; // ignores answers that arrive after another tab was opened

const head = (...keys) => `<tr>${keys.map((k) => `<th>${esc(t(k))}</th>`).join('')}</tr>`;
const topClass = (i) => (i < 3 ? `top top-${i + 1}` : '');

function show(g, headHTML, rowsHTML, emptyKey) {
  el.panel.innerHTML = rowsHTML
    ? `<table class="hof-table"><thead>${headHTML}</thead><tbody>${rowsHTML}</tbody></table>`
    : `<div class="hof-empty"><p>${esc(t(emptyKey))}</p><button class="btn btn-gold" type="button" data-play="${g.id}">▶ ${esc(t('card.play'))} ${esc(t(g.titleKey))}</button></div>`;
}

async function showGlobal(g) {
  const id = ++request;
  el.panel.innerHTML = '<div class="hof-loading"><span></span><span></span><span></span></div>';
  const data = await api.top(g.id, 10);
  if (id !== request) return;
  const rows = (data?.scores || []).map((r, i) => {
    const you = store.nickname && r.name === store.nickname;
    return `<tr class="${topClass(i)}${you ? ' is-you' : ''}"><td>${MEDALS[i] || i + 1}</td><td>${esc(r.name)}</td><td>${g.type === 'maze' ? `${r.score}★` : r.score.toLocaleString()}</td><td>${fmtDate(r.date)}</td></tr>`;
  }).join('');
  show(g, head('hof.rank', 'hof.player', g.type === 'maze' ? 'hof.stars' : 'hof.score', 'hof.date'), rows, 'hof.emptyGlobal');
}

function showLocalMaze(g) {
  const cleared = [];
  for (let s = TOTAL_STAGES; s >= 1 && cleared.length < 10; s--) if (store.best(s) != null) cleared.push(s);
  const rows = cleared.map((s) => `<tr><td>${s}</td><td>${formatTime(store.best(s))}</td><td class="stars-cell">${'★'.repeat(store.stars(s))}<span>${'★'.repeat(3 - store.stars(s))}</span></td></tr>`).join('');
  show(g, head('hof.stage', 'hof.time', 'hof.stars'), rows, 'hof.empty');
}

function showLocal(g) {
  const rows = store.topScores(g.id).map((r, i) => `<tr class="${topClass(i)}"><td>${MEDALS[i] || i + 1}</td><td>${esc(r.name || t('player.anon'))}</td><td>${r.score.toLocaleString()}</td><td>${fmtDate(r.date)}</td></tr>`).join('');
  show(g, head('hof.rank', 'hof.player', 'hof.score', 'hof.date'), rows, 'hof.empty');
}

/** Redraws the scores of the selected game. */
export function refreshHall() {
  request++;
  el.scope.hidden = !api.online;
  el.scope.querySelectorAll('[data-scope]').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.scope === ui.scope)));
  for (const b of el.tabs.children) b.setAttribute('aria-selected', String(b.dataset.id === ui.hof));
  const g = byId(ui.hof);
  if (api.online && ui.scope === 'global') showGlobal(g);
  else if (g.type === 'maze') showLocalMaze(g);
  else showLocal(g);
}

export function renderHall() {
  el.tabs.replaceChildren(...SCORED.map((g) => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'hof-tab'; b.dataset.id = g.id; b.setAttribute('role', 'tab');
    b.style.setProperty('--accent', g.accent);
    b.textContent = t(g.titleKey);
    return b;
  }));
  refreshHall();
}

export function initHall() {
  el.tabs.addEventListener('click', (e) => { const b = e.target.closest('.hof-tab'); if (b) { ui.hof = b.dataset.id; refreshHall(); } });
  el.scope.addEventListener('click', (e) => { const b = e.target.closest('[data-scope]'); if (b) { ui.scope = b.dataset.scope; refreshHall(); } });
}
