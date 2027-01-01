// Game library: categories, search, favourites, cards, the "continue playing" row and the footer links.
import { t } from '../i18n.js';
import { store } from '../storage.js';
import { TOTAL_STAGES } from '../maze.js';
import { GAMES, CATEGORIES, byId } from '../catalog.js';
import { mountThumb } from '../thumbs.js';
import { reveal } from '../fx.js';
import { sfx } from '../audio.js';
import { $, esc } from '../dom.js';
import { ui } from './state.js';
import { bestLabel } from './labels.js';

const el = {
  chips: $('#catChips'), grid: $('#gamesGrid'), empty: $('#gamesEmpty'), search: $('#search'), headerSearch: $('#headerSearch'),
  recentSection: $('#recentSection'), recentRow: $('#recentRow'), footerGames: $('#footerGames'),
};

// ---------------------------------------------------------------- continue playing

export function renderRecent() {
  const ids = store.recent(6).filter(byId);
  el.recentSection.hidden = ids.length === 0;
  el.recentRow.replaceChildren(...ids.map((id) => {
    const g = byId(id);
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'recent-card'; b.dataset.play = id;
    b.style.setProperty('--accent', g.accent);
    b.innerHTML = `<canvas aria-hidden="true"></canvas><span class="rc-info"><b>${esc(t(g.titleKey))}</b><small>${esc(bestLabel(g) || t('card.plays', { n: store.plays(id) }))}</small></span><span class="rc-play" aria-hidden="true">▶</span>`;
    return b;
  }));
  el.recentRow.querySelectorAll('canvas').forEach((cv, i) => mountThumb(cv, ids[i]));
}

// ---------------------------------------------------------------- cards

function renderChips() {
  el.chips.replaceChildren(...CATEGORIES.map((c) => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'chip'; b.dataset.cat = c;
    b.textContent = t(`cat.${c}`);
    return b;
  }));
  syncChips();
}
function syncChips() { for (const b of el.chips.children) b.setAttribute('aria-pressed', String(ui.cat === b.dataset.cat)); }

function card(g) {
  const a = document.createElement('article');
  a.className = 'game-card';
  a.dataset.reveal = '';
  a.dataset.id = g.id;
  a.style.setProperty('--accent', g.accent);
  const isMaze = g.type === 'maze';
  a.innerHTML = `
    <div class="game-art" data-play="${g.id}">
      <canvas class="thumb" aria-hidden="true"></canvas>
      ${g.badge ? `<span class="badge badge-${g.badge}">${esc(t(`badge.${g.badge}`))}</span>` : ''}
      <span class="art-play" aria-hidden="true">▶</span>
    </div>
    <button class="fav-btn" type="button" data-fav="${g.id}">♥</button>
    <div class="game-info">
      <h3>${esc(t(g.titleKey))}</h3>
      <ul class="tags">${g.cats.map((c) => `<li>${esc(t(`cat.${c}`))}</li>`).join('')}</ul>
      <p>${esc(t(g.descKey))}</p>
      ${isMaze ? '<div class="progress" aria-hidden="true"><span></span></div>' : ''}
      <div class="card-meta"><span class="card-best"></span><span class="card-plays"></span></div>
      <div class="card-actions">
        <button class="btn btn-gold" type="button" data-play="${g.id}">${esc(t('card.play'))}</button>
        ${isMaze ? `<button class="btn btn-ghost" type="button" data-stages>${esc(t('tm.stages'))}</button>` : ''}
      </div>
    </div>`;
  return a;
}

function syncFav(btn, on) {
  const label = t(on ? 'card.unfav' : 'card.fav');
  btn.setAttribute('aria-pressed', String(on));
  btn.setAttribute('aria-label', label);
  btn.title = label;
}

/** Updates the numbers on the existing cards (after a game) without rebuilding them. */
export function updateCards() {
  for (const a of el.grid.children) {
    const g = byId(a.dataset.id), plays = store.plays(g.id);
    $('.card-best', a).textContent = g.type === 'page' ? '' : `🏆 ${bestLabel(g) || '—'}`;
    $('.card-plays', a).textContent = plays ? `▶ ${t('card.plays', { n: plays })}` : t('card.new');
    const bar = $('.progress span', a);
    if (bar) bar.style.width = `${(store.cleared() / TOTAL_STAGES) * 100}%`;
    syncFav($('.fav-btn', a), store.isFav(g.id));
  }
}

function filterGrid() {
  const q = ui.query.trim().toLowerCase();
  let shown = 0;
  for (const a of el.grid.children) {
    const g = byId(a.dataset.id);
    const inCat = ui.cat === 'all' || (ui.cat === 'fav' ? store.isFav(g.id) : g.cats.includes(ui.cat));
    const text = `${t(g.titleKey)} ${t(g.descKey)} ${g.cats.map((c) => t(`cat.${c}`)).join(' ')} ${g.id}`.toLowerCase();
    a.hidden = !(inCat && (!q || text.includes(q)));
    if (!a.hidden) shown++;
  }
  el.empty.hidden = shown > 0;
}

export function renderLibrary() {
  renderRecent();
  renderChips();
  el.grid.replaceChildren(...GAMES.map(card));
  el.grid.querySelectorAll('.thumb').forEach((cv) => mountThumb(cv, cv.closest('.game-card').dataset.id, { animate: 'hover' }));
  updateCards();
  filterGrid();
  reveal(el.grid);
  el.footerGames.replaceChildren(...GAMES.map((g) => {
    const a = document.createElement('a');
    a.href = `#play=${g.id}`; a.dataset.play = g.id; a.textContent = t(g.titleKey);
    return a;
  }));
}

export function focusCard(id) { $(`.game-card[data-id="${id}"] .btn[data-play]`, el.grid)?.focus({ preventScroll: true }); }

/** Handles a click on a favourite button. */
export function toggleFav(btn) {
  syncFav(btn, store.toggleFav(btn.dataset.fav));
  btn.classList.remove('pop'); void btn.offsetWidth; btn.classList.add('pop');
  sfx.click();
  if (ui.cat === 'fav') filterGrid();
}

/** `onMazeHover` lets the 3D maze engine warm up when the player shows interest. */
export function initLibrary({ onMazeHover }) {
  const setCat = (c) => { ui.cat = c; syncChips(); filterGrid(); };
  el.chips.addEventListener('click', (e) => { const b = e.target.closest('.chip'); if (b) setCat(b.dataset.cat); });
  const inputs = [el.search, el.headerSearch];
  for (const input of inputs) {
    input.addEventListener('input', () => {
      ui.query = input.value;
      for (const other of inputs) if (other !== input) other.value = input.value;
      filterGrid();
    });
  }
  el.headerSearch.addEventListener('focus', () => { if (ui.cat !== 'all') setCat('all'); });
  el.headerSearch.addEventListener('keydown', (e) => { if (e.key === 'Enter') $('#games').scrollIntoView({ behavior: 'smooth' }); });
  el.grid.addEventListener('pointerover', (e) => { if (e.target.closest('[data-id="maze"]')) onMazeHover(); }, { passive: true });
}
