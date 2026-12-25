// Portal shell: language, navigation, library (filters, search, favorites), featured carousel,
// hall of fame, and launching games (3D maze overlay or the 2D arcade shell).
import { t, setLang, getLang, detectLang } from './i18n.js';
import { store } from './storage.js';
import { sfx } from './audio.js';
import { TOTAL_STAGES, formatTime } from './maze.js';
import { GAMES, CATEGORIES, byId } from './catalog.js';
import { mountThumb } from './thumbs.js';
import { Arcade } from './arcade.js';
import { maze, setMazeHooks, nextStageToPlay } from './maze-ui.js';
import { api } from './api.js';
import { initFx, reveal, countTo } from './fx.js';
import { playSplash } from './splash.js';
import { ACHIEVEMENTS, xpFor, levelOf, rankOf, check as checkAchievements, notePlayStarted, noteRunFinished, noteMazeWin, onProgressChange } from './progress.js';

const $ = (sel) => document.querySelector(sel);
const el = {
  nav: $('#siteNav'), menuBtn: $('#menuBtn'), langBtn: $('#langBtn'), soundBtn: $('#soundBtn'),
  headerSearch: $('#headerSearch'), search: $('#search'), chips: $('#catChips'), grid: $('#gamesGrid'), empty: $('#gamesEmpty'),
  track: $('#featuredTrack'), dots: $('#featuredDots'), featured: $('#featured'),
  recentSection: $('#recentSection'), recentRow: $('#recentRow'),
  hofTabs: $('#hofTabs'), hofPanel: $('#hofPanel'),
  statGames: $('#statGames'), statPlays: $('#statPlays'), statRecords: $('#statRecords'), statPlayers: $('#statPlayers'),
  statPlaysLabel: $('#statPlaysLabel'), netPill: $('#netPill'), ticker: $('#ticker'), tickerTrack: $('#tickerTrack'), hofScope: $('#hofScope'),
  playerBtn: $('#playerBtn'), playerName: $('#playerName'),
  footerRights: $('#footerRights'), footerGames: $('#footerGames'), resetBtn: $('#resetBtn'),
};

const ui = { cat: 'all', query: '', slide: 0, hof: GAMES[0].id, scope: 'local', global: null };

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const fmtDate = (ts) => new Date(ts).toLocaleDateString(getLang() === 'ar' ? 'ar' : 'en', { day: 'numeric', month: 'short' });

// ---------------------------------------------------------------- language & sound

function applyLang(lang) {
  setLang(lang);
  store.lang = lang;
  el.footerRights.textContent = t('footer.rights', { year: new Date().getFullYear() });
  renderAll();
  maze.relabel();
}

function applySound(muted) {
  store.muted = muted;
  sfx.setMuted(muted);
  el.soundBtn.setAttribute('aria-pressed', String(muted));
}

el.langBtn.addEventListener('click', () => applyLang(getLang() === 'ar' ? 'en' : 'ar'));
el.soundBtn.addEventListener('click', () => { applySound(!store.muted); sfx.click(); });

// ---------------------------------------------------------------- navigation

el.menuBtn.addEventListener('click', () => {
  const open = el.nav.classList.toggle('is-open');
  el.menuBtn.setAttribute('aria-expanded', String(open));
});
el.nav.addEventListener('click', (e) => {
  if (e.target.closest('a')) { el.nav.classList.remove('is-open'); el.menuBtn.setAttribute('aria-expanded', 'false'); }
});

const navLinks = [...el.nav.querySelectorAll('a')];
if ('IntersectionObserver' in window) {
  const io = new IntersectionObserver((entries) => {
    for (const e of entries) {
      if (e.isIntersecting) navLinks.forEach((a) => a.classList.toggle('is-active', a.getAttribute('href') === `#${e.target.id}`));
    }
  }, { rootMargin: '-45% 0px -50% 0px' });
  ['home', 'games', 'hall', 'about'].forEach((id) => io.observe(document.getElementById(id)));
}

// ---------------------------------------------------------------- helpers

function bestLabel(g) {
  if (g.type === 'maze') {
    const c = store.cleared();
    return c ? `${c}/${TOTAL_STAGES} · ${store.totalStars()}★` : null;
  }
  const b = store.bestScore(g.id);
  return b != null ? t('card.best', { n: b.toLocaleString() }) : null;
}

function tagsHTML(g) {
  return g.cats.map((c) => `<li>${esc(t(`cat.${c}`))}</li>`).join('');
}

// ---------------------------------------------------------------- stats & player

function renderStats() {
  const g = ui.global;
  countTo(el.statGames, GAMES.length);
  countTo(el.statPlayers, g ? g.players : 1);
  countTo(el.statPlays, g ? g.plays : store.totalPlays());
  el.statPlaysLabel.textContent = t(g ? 'stats.playsGlobal' : 'stats.plays');
  countTo(el.statRecords, g ? g.scores : GAMES.filter((x) => x.type !== 'maze' && store.bestScore(x.id) != null).length + (store.cleared() ? 1 : 0));
  el.statPlayers.parentElement.hidden = !g;
  el.playerName.textContent = `${t('player.label')}: ${store.nickname || t('player.anon')}`;
}

async function refreshGlobal() {
  if (!api.online) return;
  const [stats, recent] = await Promise.all([api.stats(), api.recent(14)]);
  if (stats) { ui.global = stats; renderStats(); }
  if (recent) renderTicker(recent.scores);
}

function renderTicker(scores) {
  el.ticker.hidden = !scores?.length;
  if (!scores?.length) return;
  const items = scores.map((r) => {
    const g = byId(r.game);
    return `<span class="tick" style="--accent:${g?.accent || '#d4af37'}"><b>${esc(r.name)}</b> ${esc(t('ticker.scored'))} <em>${r.score.toLocaleString()}</em> · ${esc(g ? t(g.titleKey) : r.game)}</span>`;
  }).join('');
  el.tickerTrack.innerHTML = items + items; // duplicated for a seamless loop
  el.tickerTrack.style.setProperty('--dur', `${Math.max(20, scores.length * 4)}s`);
}

el.playerBtn.addEventListener('click', () => {
  const name = prompt(t('player.prompt'), store.nickname);
  if (name != null) { store.nickname = name; api.saveName(store.nickname); renderStats(); renderHof(); }
});

// ---------------------------------------------------------------- featured carousel

let slideTimer;
function renderFeatured() {
  el.track.replaceChildren(...GAMES.map((g, i) => {
    const s = document.createElement('article');
    s.className = 'slide';
    s.style.setProperty('--accent', g.accent);
    s.setAttribute('aria-roledescription', 'slide');
    s.setAttribute('aria-label', `${i + 1} / ${GAMES.length}`);
    s.innerHTML = `
      <canvas class="slide-art" aria-hidden="true"></canvas>
      <div class="slide-info">
        <span class="slide-kicker">${esc(t('hero.featured'))}${g.badge ? ` · <b>${esc(t(`badge.${g.badge}`))}</b>` : ''}</span>
        <h3>${esc(t(g.titleKey))}</h3>
        <p>${esc(t(g.descKey))}</p>
        <button class="btn btn-gold" type="button" data-play="${g.id}">▶ ${esc(t('hero.playNow'))}</button>
      </div>`;
    return s;
  }));
  el.track.querySelectorAll('.slide-art').forEach((cv, i) => mountThumb(cv, GAMES[i].id));
  el.dots.replaceChildren(...GAMES.map((g, i) => {
    const d = document.createElement('button');
    d.type = 'button'; d.className = 'dot'; d.setAttribute('role', 'tab');
    d.setAttribute('aria-label', t(g.titleKey));
    d.addEventListener('click', () => { goSlide(i); restartAuto(); });
    return d;
  }));
  goSlide(ui.slide, false);
}

function goSlide(i, animate = true) {
  ui.slide = (i + GAMES.length) % GAMES.length;
  el.track.style.transition = animate ? '' : 'none';
  const dir = getLang() === 'ar' ? 1 : -1;
  el.track.style.transform = `translateX(${dir * ui.slide * 100}%)`;
  [...el.dots.children].forEach((d, k) => d.setAttribute('aria-selected', String(k === ui.slide)));
  [...el.track.children].forEach((s, k) => { s.inert = k !== ui.slide; });
}

function restartAuto() {
  clearInterval(slideTimer);
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  slideTimer = setInterval(() => { if (!document.hidden && !el.featured.matches(':hover, :focus-within')) goSlide(ui.slide + 1); }, 6000);
}

let swipeX = null;
el.featured.addEventListener('pointerdown', (e) => { swipeX = e.clientX; });
el.featured.addEventListener('pointerup', (e) => {
  if (swipeX == null) return;
  const dx = e.clientX - swipeX; swipeX = null;
  if (Math.abs(dx) > 40) { const fwd = (dx < 0) !== (getLang() === 'ar'); goSlide(ui.slide + (fwd ? 1 : -1)); restartAuto(); }
});

// ---------------------------------------------------------------- recently played

function renderRecent() {
  const ids = store.recent(6).filter(byId);
  el.recentSection.hidden = ids.length === 0;
  el.recentRow.replaceChildren(...ids.map((id) => {
    const g = byId(id);
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'recent-card'; b.dataset.play = id;
    b.style.setProperty('--accent', g.accent);
    const best = bestLabel(g);
    b.innerHTML = `<canvas aria-hidden="true"></canvas><span class="rc-info"><b>${esc(t(g.titleKey))}</b><small>${esc(best || t('card.plays', { n: store.plays(id) }))}</small></span><span class="rc-play" aria-hidden="true">▶</span>`;
    return b;
  }));
  el.recentRow.querySelectorAll('canvas').forEach((cv, i) => mountThumb(cv, ids[i]));
}

// ---------------------------------------------------------------- library

function renderChips() {
  el.chips.replaceChildren(...CATEGORIES.map((c) => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'chip'; b.dataset.cat = c;
    b.textContent = t(`cat.${c}`);
    b.setAttribute('aria-pressed', String(ui.cat === c));
    return b;
  }));
}

el.chips.addEventListener('click', (e) => {
  const b = e.target.closest('.chip'); if (!b) return;
  ui.cat = b.dataset.cat;
  renderChips(); filterGrid();
});

function renderGrid() {
  el.grid.replaceChildren(...GAMES.map((g) => {
    const a = document.createElement('article');
    a.className = 'game-card';
    a.dataset.reveal = '';
    a.dataset.id = g.id;
    a.style.setProperty('--accent', g.accent);
    const fav = store.isFav(g.id);
    const best = bestLabel(g);
    const plays = store.plays(g.id);
    const mazeExtra = g.type === 'maze'
      ? `<div class="progress" aria-hidden="true"><span style="width:${(store.cleared() / TOTAL_STAGES) * 100}%"></span></div>`
      : '';
    a.innerHTML = `
      <div class="game-art" data-play="${g.id}">
        <canvas class="thumb" aria-hidden="true"></canvas>
        ${g.badge ? `<span class="badge badge-${g.badge}">${esc(t(`badge.${g.badge}`))}</span>` : ''}
        <span class="art-play" aria-hidden="true">▶</span>
      </div>
      <button class="fav-btn" type="button" data-fav="${g.id}" aria-pressed="${fav}" aria-label="${esc(t(fav ? 'card.unfav' : 'card.fav'))}" title="${esc(t(fav ? 'card.unfav' : 'card.fav'))}">♥</button>
      <div class="game-info">
        <h3>${esc(t(g.titleKey))}</h3>
        <ul class="tags">${tagsHTML(g)}</ul>
        <p>${esc(t(g.descKey))}</p>
        ${mazeExtra}
        <div class="card-meta">
          <span>🏆 ${esc(best || '—')}</span>
          <span>${plays ? '▶ ' + esc(t('card.plays', { n: plays })) : esc(t('card.new'))}</span>
        </div>
        <div class="card-actions">
          <button class="btn btn-gold" type="button" data-play="${g.id}">${esc(t('card.play'))}</button>
          ${g.type === 'maze' ? `<button class="btn btn-ghost" type="button" data-stages>${esc(t('tm.stages'))}</button>` : ''}
        </div>
      </div>`;
    return a;
  }));
  el.grid.querySelectorAll('.thumb').forEach((cv) => mountThumb(cv, cv.closest('.game-card').dataset.id));
  filterGrid();
  reveal(el.grid);
}

function filterGrid() {
  const q = ui.query.trim().toLowerCase();
  let shown = 0;
  for (const card of el.grid.children) {
    const g = byId(card.dataset.id);
    const text = `${t(g.titleKey)} ${t(g.descKey)} ${g.cats.map((c) => t(`cat.${c}`)).join(' ')} ${g.id}`.toLowerCase();
    const catOk = ui.cat === 'all' || (ui.cat === 'fav' ? store.isFav(g.id) : g.cats.includes(ui.cat));
    const ok = catOk && (!q || text.includes(q));
    card.hidden = !ok;
    if (ok) shown++;
  }
  el.empty.hidden = shown > 0;
}

function onSearch(value, from) {
  ui.query = value;
  if (from !== el.search) el.search.value = value;
  if (from !== el.headerSearch) el.headerSearch.value = value;
  filterGrid();
}
el.search.addEventListener('input', () => onSearch(el.search.value, el.search));
el.headerSearch.addEventListener('input', () => onSearch(el.headerSearch.value, el.headerSearch));
el.headerSearch.addEventListener('keydown', (e) => {
  if (e.key === 'Enter') { document.getElementById('games').scrollIntoView({ behavior: 'smooth' }); }
});
el.headerSearch.addEventListener('focus', () => { if (ui.cat !== 'all') { ui.cat = 'all'; renderChips(); filterGrid(); } });

// Delegated clicks: play / favorite / stage picker anywhere on the page.
document.addEventListener('click', (e) => {
  const fav = e.target.closest('[data-fav]');
  if (fav) {
    const on = store.toggleFav(fav.dataset.fav);
    fav.setAttribute('aria-pressed', String(on));
    fav.setAttribute('aria-label', t(on ? 'card.unfav' : 'card.fav'));
    fav.title = fav.getAttribute('aria-label');
    fav.classList.remove('pop'); void fav.offsetWidth; fav.classList.add('pop');
    sfx.click();
    if (ui.cat === 'fav') filterGrid();
    return;
  }
  if (e.target.closest('[data-stages]')) { maze.pickStage(); return; }
  const play = e.target.closest('[data-play]');
  if (play) launch(play.dataset.play);
});

// Warm up the 3D engine when the user shows interest in the maze.
el.grid.addEventListener('pointerover', (e) => { if (e.target.closest('[data-id="maze"]')) maze.warmUp(); }, { passive: true });

// ---------------------------------------------------------------- hall of fame

let hofToken = 0;
async function renderGlobalHof(g) {
  const token = ++hofToken;
  el.hofPanel.innerHTML = `<div class="hof-loading"><span></span><span></span><span></span></div>`;
  const data = await api.top(g.id, 10);
  if (token !== hofToken) return;
  const rows = (data?.scores || []).map((r, i) => {
    const you = store.nickname && r.name === store.nickname;
    return `<tr class="${i < 3 ? `top top-${i + 1}` : ''}${you ? ' is-you' : ''}"><td>${['🥇', '🥈', '🥉'][i] || i + 1}</td><td>${esc(r.name)}</td><td>${g.type === 'maze' ? `${r.score}★` : r.score.toLocaleString()}</td><td>${fmtDate(r.date)}</td></tr>`;
  }).join('');
  const head = `<tr><th>${t('hof.rank')}</th><th>${t('hof.player')}</th><th>${t(g.type === 'maze' ? 'hof.stars' : 'hof.score')}</th><th>${t('hof.date')}</th></tr>`;
  el.hofPanel.innerHTML = rows
    ? `<table class="hof-table"><thead>${head}</thead><tbody>${rows}</tbody></table>`
    : `<div class="hof-empty"><p>${esc(t('hof.emptyGlobal'))}</p><button class="btn btn-gold" type="button" data-play="${g.id}">▶ ${esc(t('card.play'))} ${esc(t(g.titleKey))}</button></div>`;
}

el.hofScope.addEventListener('click', (e) => {
  const b = e.target.closest('[data-scope]'); if (!b) return;
  ui.scope = b.dataset.scope; renderHof();
});

function renderHof() {
  el.hofScope.hidden = !api.online;
  el.hofScope.querySelectorAll('[data-scope]').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.scope === ui.scope)));
  el.hofTabs.replaceChildren(...GAMES.map((g) => {
    const b = document.createElement('button');
    b.type = 'button'; b.className = 'hof-tab'; b.setAttribute('role', 'tab');
    b.setAttribute('aria-selected', String(ui.hof === g.id));
    b.style.setProperty('--accent', g.accent);
    b.textContent = t(g.titleKey);
    b.addEventListener('click', () => { ui.hof = g.id; renderHof(); });
    return b;
  }));
  const g = byId(ui.hof);
  if (api.online && ui.scope === 'global') { renderGlobalHof(g); return; }
  let rows = '', head = '';
  if (g.type === 'maze') {
    head = `<tr><th>${t('hof.stage')}</th><th>${t('hof.time')}</th><th>${t('hof.stars')}</th></tr>`;
    const cleared = [];
    for (let s = TOTAL_STAGES; s >= 1 && cleared.length < 10; s--) if (store.best(s) != null) cleared.push(s);
    rows = cleared.map((s) => `<tr><td>${s}</td><td>${formatTime(store.best(s))}</td><td class="stars-cell">${'★'.repeat(store.stars(s))}<span>${'★'.repeat(3 - store.stars(s))}</span></td></tr>`).join('');
  } else {
    head = `<tr><th>${t('hof.rank')}</th><th>${t('hof.player')}</th><th>${t('hof.score')}</th><th>${t('hof.date')}</th></tr>`;
    rows = store.topScores(g.id).map((r, i) => `<tr class="${i < 3 ? `top top-${i + 1}` : ''}"><td>${['🥇', '🥈', '🥉'][i] || i + 1}</td><td>${esc(r.name || t('player.anon'))}</td><td>${r.score.toLocaleString()}</td><td>${fmtDate(r.date)}</td></tr>`).join('');
  }
  el.hofPanel.innerHTML = rows
    ? `<table class="hof-table"><thead>${head}</thead><tbody>${rows}</tbody></table>`
    : `<div class="hof-empty"><p>${esc(t('hof.empty'))}</p><button class="btn btn-gold" type="button" data-play="${g.id}">▶ ${esc(t('card.play'))} ${esc(t(g.titleKey))}</button></div>`;
}

// ---------------------------------------------------------------- footer

function renderFooter() {
  el.footerGames.replaceChildren(...GAMES.map((g) => {
    const a = document.createElement('a');
    a.href = `#play=${g.id}`; a.dataset.play = g.id; a.textContent = t(g.titleKey);
    a.addEventListener('click', (e) => e.preventDefault());
    return a;
  }));
}

el.resetBtn.addEventListener('click', () => {
  if (confirm(t('footer.resetConfirm'))) { store.resetProgress(); renderAll(); }
});

function renderLevel() {
  const xp = store.xp, L = levelOf(xp), a = xp - xpFor(L), b = xpFor(L + 1) - xpFor(L);
  $('#levelBadge').textContent = L;
  $('#levelTitle').textContent = `${t('level.n', { n: L })} · ${t(`rank.${rankOf(L)}`)}`;
  $('#levelXp').textContent = t('level.xp', { a: Math.round(a), b });
  $('#levelBar').style.width = `${Math.min(100, (a / b) * 100)}%`;
  $('#achCount').textContent = `${store.achievementCount()}/${ACHIEVEMENTS.length}`;
}

function renderAchievements() {
  const grid = $('#achGrid');
  grid.innerHTML = ACHIEVEMENTS.map((a) => `<div class="ach${store.hasAchievement(a.id) ? ' is-on' : ''}" data-reveal><span class="ach-ico">${a.icon}</span><span><b>${esc(t(`ach.${a.id}`))}</b><small>${esc(t(`ach.${a.id}.d`))}</small></span></div>`).join('')
    + `<p class="ach-progress">${esc(t('ach.progress', { a: store.achievementCount(), b: ACHIEVEMENTS.length }))}</p>`;
  reveal(grid);
}

onProgressChange(() => { renderLevel(); renderAchievements(); });

function renderAll() {
  renderStats(); renderFeatured(); renderRecent(); renderChips(); renderGrid(); renderHof(); renderFooter(); renderLevel(); renderAchievements();
}

// ---------------------------------------------------------------- launching games

const arcade = new Arcade($('#arcade'), {
  onExit: () => requestClose(),
  onScore: () => { refreshGlobal(); if (ui.scope === 'global') renderHof(); },
  onFinish: (id, score, { difficulty }) => noteRunFinished(id, score, difficulty),
  onStart: () => notePlayStarted(),
});

// The large 3D games run in their own shell, downloaded only when one is launched.
let studio = null;
async function openStudio(g) {
  try {
    const { Studio } = await import('./engine/studio.js');
    if (openId !== g.id) return;
    studio ||= new Studio({
      onExit: () => requestClose(), onStart: () => notePlayStarted(),
      onScore: () => { refreshGlobal(); if (ui.scope === 'global') renderHof(); },
      onFinish: (id, score, { difficulty }) => noteRunFinished(id, score, difficulty),
    });
    window.__obada.studio = studio;
    await studio.open(g);
  } catch (err) {
    console.error(err); alert(t('error.load')); requestClose();
  }
}

let openId = null;

async function launch(id) {
  const g = byId(id);
  if (!g || openId) return;
  sfx.unlock();
  openId = id;
  if (history.state?.overlay !== true) history.pushState({ overlay: true }, '', `#play=${id}`);
  document.body.classList.add('is-playing');
  if (g.type === 'studio') { openStudio(g); return; } // has its own cinematic opening
  if (g.type === 'maze') maze.warmUp();
  // Cinematic intro: OBADA AL QAISEE PRESENTS, then the game's title card.
  await playSplash(g, { long: g.type === 'maze' });
  if (openId !== id) return; // closed (e.g. back button) during the intro
  if (g.type === 'maze') { maze.open(nextStageToPlay()); notePlayStarted(); }
  else arcade.open(g);
}

/** Close whichever game is open. */
function closeOverlay({ fromHistory = false } = {}) {
  if (!openId) return;
  const g = byId(openId);
  openId = null;
  if (g.type === 'maze') maze.close({ fromHistory });
  else if (g.type === 'studio') studio?.close();
  else arcade.close();
  document.body.classList.remove('is-playing');
  if (!fromHistory && history.state?.overlay === true) history.back();
  renderStats(); renderRecent(); renderGrid(); renderHof();
  document.querySelector(`.game-card[data-id="${g.id}"] [data-play]`)?.focus({ preventScroll: true });
}

function requestClose() { closeOverlay(); }

setMazeHooks({
  onOpen: () => {
    // The stage picker opens the maze directly; register it as the open overlay too.
    if (!openId) {
      openId = 'maze';
      if (history.state?.overlay !== true) history.pushState({ overlay: true }, '', '#play=maze');
      document.body.classList.add('is-playing');
    }
  },
  onClose: () => {},
  onProgress: () => { renderStats(); refreshGlobal(); },
  onWin: (stars) => noteMazeWin(stars),
  requestClose,
});

window.addEventListener('popstate', () => { if (openId) closeOverlay({ fromHistory: true }); });

// ---------------------------------------------------------------- boot

initFx();
checkAchievements();
applySound(store.muted);
applyLang(detectLang(store.lang));
restartAuto();

// Backend (server mode): global leaderboards, live stats and the score ticker.
api.connect().then((online) => {
  el.netPill.hidden = !online;
  if (!online) return;
  ui.scope = 'global';
  renderHof();
  refreshGlobal();
  setInterval(() => { if (!document.hidden && !openId) refreshGlobal(); }, 30000);
});

// Deep links: index.html#play=snake opens that game directly (back returns to the portal).
const deep = location.hash.match(/^#play=([\w-]+)/);
if (deep && byId(deep[1])) {
  history.replaceState(null, '', location.pathname + location.search + '#games');
  launch(deep[1]);
} else if (location.hash.startsWith('#play')) {
  history.replaceState(null, '', location.pathname + location.search);
}

// Tiny hook for automated tests / debugging.
window.__obada = { store, launch, closeOverlay, arcade, maze, get game() { return maze.debug; }, openGame: (s) => maze.open(s) };
