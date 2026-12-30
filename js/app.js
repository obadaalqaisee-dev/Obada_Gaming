// Portal entry point: header, language, sound and wiring of the sections in js/portal/.
import { t, setLang, getLang, detectLang } from './i18n.js';
import { store } from './storage.js';
import { sfx } from './audio.js';
import { api } from './api.js';
import { maze } from './maze-ui.js';
import { initFx } from './fx.js';
import { check as checkAchievements, onProgressChange } from './progress.js';
import { $ } from './dom.js';
import { ui } from './portal/state.js';
import { initProfile, renderProfile, renderStats, renderLevel, renderAchievements, refreshGlobal } from './portal/profile.js';
import { initFeatured, renderFeatured } from './portal/featured.js';
import { initLibrary, renderLibrary, renderRecent, updateCards, toggleFav, focusCard } from './portal/library.js';
import { initHall, renderHall, refreshHall } from './portal/hall.js';
import { initLauncher, launch, prefetch, isOpen, gameInHash, debug } from './portal/launcher.js';

const el = { nav: $('#siteNav'), menuBtn: $('#menuBtn'), langBtn: $('#langBtn'), soundBtn: $('#soundBtn'), netPill: $('#netPill'), rights: $('#footerRights'), resetBtn: $('#resetBtn') };

function renderAll() { renderProfile(); renderFeatured(); renderLibrary(); renderHall(); }

// ---------------------------------------------------------------- header

function applyLang(lang) {
  setLang(lang);
  store.lang = lang;
  el.rights.textContent = t('footer.rights', { year: new Date().getFullYear() });
  renderAll();
  maze.relabel();
}

function applySound(muted) {
  store.muted = muted;
  sfx.setMuted(muted);
  el.soundBtn.setAttribute('aria-pressed', String(muted));
}

function toggleMenu(open) {
  el.nav.classList.toggle('is-open', open);
  el.menuBtn.setAttribute('aria-expanded', String(open));
}

function initHeader() {
  el.langBtn.addEventListener('click', () => applyLang(getLang() === 'ar' ? 'en' : 'ar'));
  el.soundBtn.addEventListener('click', () => { applySound(!store.muted); sfx.click(); });
  el.menuBtn.addEventListener('click', () => toggleMenu(!el.nav.classList.contains('is-open')));
  el.nav.addEventListener('click', (e) => { if (e.target.closest('a')) toggleMenu(false); });
  if (!('IntersectionObserver' in window)) return;
  const links = [...el.nav.querySelectorAll('a')];
  const io = new IntersectionObserver((entries) => {
    for (const e of entries) if (e.isIntersecting) links.forEach((a) => a.classList.toggle('is-active', a.hash === `#${e.target.id}`));
  }, { rootMargin: '-45% 0px -50% 0px' });
  for (const a of links) io.observe($(a.hash));
}

// Play / favourite / stage picker buttons anywhere on the page.
document.addEventListener('click', (e) => {
  const fav = e.target.closest('[data-fav]');
  if (fav) { toggleFav(fav); return; }
  if (e.target.closest('[data-stages]')) { maze.pickStage(); return; }
  const play = e.target.closest('[data-play]');
  if (play) { e.preventDefault(); launch(play.dataset.play); }
});

for (const type of ['pointerover', 'focusin', 'touchstart']) document.addEventListener(type, (e) => { const play = e.target.closest?.('[data-play]'); if (play && !isOpen()) prefetch(play.dataset.play); }, { passive: true });

el.resetBtn.addEventListener('click', () => {
  if (confirm(t('footer.resetConfirm'))) { store.resetProgress(); renderAll(); }
});

// ---------------------------------------------------------------- boot

initFx();
initHeader();
initProfile({ onRename: refreshHall });
initFeatured();
initLibrary({ onMazeHover: () => maze.warmUp() });
initHall();
initLauncher({
  onScore: () => { refreshGlobal(); if (ui.scope === 'global' && !isOpen()) refreshHall(); },
  onClosed: (game) => { renderStats(); renderRecent(); updateCards(); refreshHall(); focusCard(game.id); },
});
onProgressChange(() => { renderLevel(); renderAchievements(); });
applySound(store.muted);
applyLang(detectLang(store.lang));
checkAchievements();

// Backend (server mode): global leaderboards, live stats and the score ticker.
api.connect().then((online) => {
  el.netPill.hidden = !online;
  if (!online) return;
  ui.scope = 'global';
  refreshHall();
  refreshGlobal();
  setInterval(() => { if (!document.hidden && !isOpen()) refreshGlobal(); }, 30000);
});

// Deep links: index.html#play=snake opens that game directly (back returns to the portal).
const linked = gameInHash();
if (linked || location.hash.startsWith('#play')) history.replaceState(null, '', location.pathname + location.search + (linked ? '#games' : ''));
if (linked) launch(linked);

debug.store = store;
window.__obada = debug;
