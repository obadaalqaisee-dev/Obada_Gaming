// Site shell: language, navigation, progress, stage picker, game overlay & HUD.
import { t, setLang, getLang, detectLang } from './i18n.js';
import { store } from './storage.js';
import { sfx } from './audio.js';
import { TOTAL_STAGES, difficultyOf, formatTime, starsFor } from './maze.js';

const $ = (sel) => document.querySelector(sel);

const el = {
  nav: $('#siteNav'), menuBtn: $('#menuBtn'), langBtn: $('#langBtn'), soundBtn: $('#soundBtn'),
  heroPlay: $('#heroPlay'), heroContinue: $('#heroContinue'),
  statCleared: $('#statCleared'), statStars: $('#statStars'), statTime: $('#statTime'),
  tmPlay: $('#tmPlay'), tmStages: $('#tmStages'), tmBar: $('#tmProgressBar'), tmText: $('#tmProgressText'),
  footerRights: $('#footerRights'), resetBtn: $('#resetBtn'),
  stageDialog: $('#stageDialog'), stageGroups: $('#stageGroups'),
  game: $('#game'), hudStage: $('#hudStage'), hudTimer: $('#hudTimer'), hudSub: $('#hudSub'),
  exitBtn: $('#exitBtn'), pauseBtn: $('#pauseBtn'), mapBtn: $('#mapBtn'), minimap: $('#minimap'),
  hint: $('#hint'), toast: $('#toast'), dpad: $('#dpad'),
  pausePanel: $('#pausePanel'), resumeBtn: $('#resumeBtn'), restartBtn: $('#restartBtn'), pauseExitBtn: $('#pauseExitBtn'),
  winPanel: $('#winPanel'), winTitle: $('#winTitle'), winStars: $('#winStars'), winTime: $('#winTime'), winRecord: $('#winRecord'),
  winMeta: $('#winMeta'), nextBtn: $('#nextBtn'), retryBtn: $('#retryBtn'), winMenuBtn: $('#winMenuBtn'),
  errorPanel: $('#errorPanel'), errorText: $('#errorText'), errorClose: $('#errorClose'),
  confetti: $('#confetti'),
};

// ---------------------------------------------------------------- language & sound

function applyLang(lang) {
  setLang(lang);
  store.lang = lang;
  el.footerRights.textContent = t('footer.rights', { year: new Date().getFullYear() });
  renderProgress();
  if (el.stageDialog.open) renderStageGrid();
  if (game.stage) updateHudLabels();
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
  ['home', 'games', 'about'].forEach((id) => io.observe(document.getElementById(id)));
}

// ---------------------------------------------------------------- progress

function nextStageToPlay() {
  const unlocked = store.unlocked();
  for (let s = 1; s <= unlocked; s++) if (store.best(s) == null) return s;
  return unlocked;
}

function renderProgress() {
  const cleared = store.cleared();
  const stars = store.totalStars();
  el.statCleared.textContent = `${cleared}/${TOTAL_STAGES}`;
  el.statStars.textContent = `${stars}/${TOTAL_STAGES * 3}`;
  el.statTime.textContent = cleared ? formatTime(store.totalBest()) : '—';
  el.tmBar.style.width = `${(cleared / TOTAL_STAGES) * 100}%`;
  el.tmText.textContent = t('tm.progress', { done: cleared, total: TOTAL_STAGES, stars });
  const next = nextStageToPlay();
  el.heroContinue.hidden = cleared === 0;
  el.heroContinue.textContent = t('hero.continue', { n: next });
}

el.resetBtn.addEventListener('click', () => {
  if (confirm(t('footer.resetConfirm'))) { store.resetProgress(); renderProgress(); }
});

// ---------------------------------------------------------------- stage picker

function renderStageGrid() {
  const unlocked = store.unlocked();
  const current = nextStageToPlay();
  const groups = [
    ['easy', 1, 10, 'var(--easy)'],
    ['medium', 11, 30, 'var(--medium)'],
    ['hard', 31, 50, 'var(--hard)'],
  ];
  el.stageGroups.replaceChildren(...groups.map(([key, from, to, color]) => {
    const wrap = document.createElement('section');
    wrap.className = 'stage-group';
    wrap.style.setProperty('--c', color);
    const h = document.createElement('h3');
    h.textContent = `${t(`stage.${key}`)} · ${from}–${to}`;
    const grid = document.createElement('div');
    grid.className = 'stage-grid';
    for (let s = from; s <= to; s++) {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'stage-btn';
      b.style.setProperty('--c', color);
      b.dataset.stage = s;
      const locked = s > unlocked;
      b.disabled = locked;
      if (s === current) b.classList.add('is-current');
      const stars = store.stars(s);
      const best = store.best(s);
      b.innerHTML = `<span>${s}</span><span class="s-stars">${[1, 2, 3].map((i) => `<span class="${i <= stars ? 'on' : ''}">★</span>`).join('')}</span>`;
      b.title = locked ? t('stage.locked') : `${t('stage.label', { n: s })}${best != null ? ` · ${t('stage.best', { t: formatTime(best) })}` : ''}`;
      b.setAttribute('aria-label', b.title);
      grid.append(b);
    }
    wrap.append(h, grid);
    return wrap;
  }));
}

function openStagePicker() {
  renderStageGrid();
  el.stageDialog.showModal();
  el.stageDialog.querySelector('.is-current')?.focus();
  warmUpEngine();
}

el.stageGroups.addEventListener('click', (e) => {
  const b = e.target.closest('.stage-btn');
  if (!b || b.disabled) return;
  el.stageDialog.close();
  openGame(Number(b.dataset.stage));
});
el.stageDialog.addEventListener('click', (e) => {
  if (e.target === el.stageDialog || e.target.closest('[data-close]')) el.stageDialog.close();
});

el.tmStages.addEventListener('click', openStagePicker);
el.tmPlay.addEventListener('click', () => openGame(nextStageToPlay()));
el.heroPlay.addEventListener('click', () => openGame(nextStageToPlay()));
el.heroContinue.addEventListener('click', () => openGame(nextStageToPlay()));
['pointerenter', 'focus', 'touchstart'].forEach((ev) => [el.tmPlay, el.heroPlay, el.tmStages].forEach((b) => b.addEventListener(ev, warmUpEngine, { once: true, passive: true })));

// ---------------------------------------------------------------- game lifecycle

const game = { engine: null, loading: null, stage: 0, state: 'closed' }; // closed | loading | playing | paused | won

function warmUpEngine() {
  if (!game.loading) game.loading = import('./game.js').catch((err) => { game.loading = null; throw err; });
  return game.loading;
}

async function ensureEngine() {
  if (game.engine) return game.engine;
  const mod = await warmUpEngine();
  if (!mod.webglAvailable()) throw Object.assign(new Error('webgl'), { code: 'webgl' });
  game.engine = new mod.TornadoMazeGame(el.game, {
    minimap: el.minimap,
    pad: Object.fromEntries([...el.dpad.querySelectorAll('[data-dir]')].map((b) => [b.dataset.dir, b])),
    onTime: onTick,
    onWin,
    onHit,
    onFirstMove: () => hideHint(),
    onPauseRequest: () => togglePause(),
  });
  game.engine.setMinimap(store.minimap);
  return game.engine;
}

async function openGame(stage) {
  sfx.unlock();
  game.stage = stage;
  el.game.hidden = false;
  document.body.classList.add('is-playing');
  if (history.state?.game !== true) history.pushState({ game: true }, '', '#play');
  hidePanels();
  updateHudLabels();
  el.hudTimer.textContent = formatTime(0);
  game.state = 'loading';
  try {
    const engine = await ensureEngine();
    if (game.state !== 'loading') return; // user exited while loading
    engine.resize();
    engine.start(stage);
    game.state = 'playing';
    updateHudLabels();
    showHint(stage);
    sfx.start();
  } catch (err) {
    console.error(err);
    game.state = 'error';
    el.errorText.textContent = t(err?.code === 'webgl' ? 'error.webgl' : 'error.load');
    el.errorPanel.hidden = false;
    el.errorClose.focus();
  }
}

function closeGame({ fromHistory = false } = {}) {
  if (game.state === 'closed') return;
  game.engine?.stop();
  game.state = 'closed';
  game.stage = 0;
  hidePanels();
  hideHint();
  el.game.hidden = true;
  document.body.classList.remove('is-playing');
  renderProgress();
  if (!fromHistory && history.state?.game === true) history.back();
  el.tmPlay.focus({ preventScroll: true });
}

window.addEventListener('popstate', () => { if (game.state !== 'closed') closeGame({ fromHistory: true }); });
if (location.hash === '#play') history.replaceState(null, '', location.pathname + location.search);

function startStage(stage) {
  game.stage = stage;
  hidePanels();
  updateHudLabels();
  game.engine.start(stage);
  game.state = 'playing';
  showHint(stage);
  sfx.start();
}

function togglePause(force) {
  if (!game.engine) return;
  const shouldPause = force ?? game.state === 'playing';
  if (shouldPause && game.state === 'playing') {
    game.engine.pause();
    game.state = 'paused';
    el.pausePanel.hidden = false;
    el.resumeBtn.focus();
  } else if (!shouldPause && game.state === 'paused') {
    el.pausePanel.hidden = true;
    game.state = 'playing';
    game.engine.resume();
  }
}

function hidePanels() {
  el.pausePanel.hidden = el.winPanel.hidden = el.errorPanel.hidden = true;
}

// ---------------------------------------------------------------- HUD

let lastTimerText = '';
function onTick(time) {
  const text = formatTime(time);
  if (text !== lastTimerText) { el.hudTimer.textContent = text; lastTimerText = text; }
}

function updateHudLabels() {
  el.hudStage.textContent = `${t('hud.stage', { n: game.stage })} · ${t(`stage.${difficultyOf(game.stage)}`)}`;
  const best = store.best(game.stage);
  const par = game.engine?.stage === game.stage ? game.engine.par : null;
  el.hudSub.textContent = [par ? t('hud.par', { t: formatTime(par) }) : '', best != null ? t('hud.best', { t: formatTime(best) }) : ''].filter(Boolean).join(' · ');
}

let hintTimer;
function showHint(stage) {
  const lines = [t('hint.goal')];
  if (game.engine?.tornadoes.length) lines.push(t('hint.tornado'));
  const touch = matchMedia('(pointer: coarse)').matches;
  el.hint.innerHTML = '';
  const main = document.createElement('div');
  main.textContent = lines[0];
  el.hint.append(main);
  for (const extra of [lines[1], touch ? null : t('hint.keys')].filter(Boolean)) {
    const s = document.createElement('small');
    s.textContent = extra;
    el.hint.append(s);
  }
  el.hint.classList.add('is-visible');
  clearTimeout(hintTimer);
  hintTimer = setTimeout(hideHint, stage <= 2 || stage === 11 ? 6000 : 3000);
}
function hideHint() { el.hint.classList.remove('is-visible'); }

let toastTimer;
function onHit() {
  sfx.hit();
  el.toast.textContent = t('hit');
  el.toast.classList.add('is-visible');
  el.game.classList.remove('is-hit');
  void el.game.offsetWidth; // restart the flash animation
  el.game.classList.add('is-hit');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.toast.classList.remove('is-visible'), 1200);
}

function onWin({ stage, time, par }) {
  game.state = 'won';
  const stars = starsFor(time, par);
  const { record, previousBest } = store.recordRun(stage, time, stars);
  const final = stage >= TOTAL_STAGES;

  el.winTitle.textContent = final ? t('final.title') : t('win.title');
  el.winTime.textContent = final ? t('final.text') : t('win.time', { n: stage, t: formatTime(time) });
  el.winRecord.hidden = !(record && previousBest != null);
  const best = store.best(stage);
  el.winMeta.textContent = [
    final ? t('win.time', { n: stage, t: formatTime(time) }) : null,
    stars < 3 ? t('win.par', { t: formatTime(par) }) : null,
    !record ? t('win.best', { t: formatTime(best) }) : null,
  ].filter(Boolean).join(' · ');
  el.nextBtn.hidden = final;

  const starEls = [...el.winStars.children];
  starEls.forEach((s) => s.classList.remove('on', 'is-shown'));
  el.winPanel.hidden = false;
  starEls.forEach((s, i) => setTimeout(() => {
    s.classList.add('is-shown');
    if (i < stars) s.classList.add('on');
  }, 250 + i * 220));
  el.winStars.setAttribute('aria-label', `${stars}/3 ★`);
  (final ? el.winMenuBtn : el.nextBtn).focus();
  hideHint();
  sfx.win();
  confetti(final ? 260 : stars === 3 ? 140 : 70);
  renderProgress();
}

// ---------------------------------------------------------------- game controls

el.exitBtn.addEventListener('click', () => closeGame());
el.pauseBtn.addEventListener('click', () => togglePause(true));
el.resumeBtn.addEventListener('click', () => togglePause(false));
el.restartBtn.addEventListener('click', () => startStage(game.stage));
el.pauseExitBtn.addEventListener('click', () => closeGame());
el.retryBtn.addEventListener('click', () => startStage(game.stage));
el.nextBtn.addEventListener('click', () => startStage(Math.min(TOTAL_STAGES, game.stage + 1)));
el.winMenuBtn.addEventListener('click', () => closeGame());
el.errorClose.addEventListener('click', () => closeGame());
el.mapBtn.addEventListener('click', toggleMinimap);

function toggleMinimap() {
  store.minimap = !store.minimap;
  el.mapBtn.setAttribute('aria-pressed', String(store.minimap));
  game.engine?.setMinimap(store.minimap);
}

window.addEventListener('keydown', (e) => {
  if (game.state === 'closed' || e.ctrlKey || e.metaKey || e.altKey) return;
  switch (e.code) {
    case 'Escape':
    case 'KeyP':
      if (game.state === 'playing' || game.state === 'paused') { e.preventDefault(); togglePause(); }
      else if (game.state === 'won' || game.state === 'error') { e.preventDefault(); closeGame(); }
      break;
    case 'KeyR':
      if (game.state === 'playing' || game.state === 'paused' || game.state === 'won') startStage(game.stage);
      break;
    case 'KeyM':
      if (game.state === 'playing') toggleMinimap();
      break;
    case 'KeyN':
      if (game.state === 'won' && game.stage < TOTAL_STAGES) startStage(game.stage + 1);
      break;
  }
});

document.addEventListener('visibilitychange', () => { if (document.hidden && game.state === 'playing') togglePause(true); });

// ---------------------------------------------------------------- confetti

function confetti(count) {
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  const cv = el.confetti;
  const ctx = cv.getContext('2d');
  const dpr = Math.min(devicePixelRatio || 1, 2);
  cv.width = innerWidth * dpr; cv.height = innerHeight * dpr;
  ctx.scale(dpr, dpr);
  const colors = ['#d4af37', '#f3d36b', '#1e88ff', '#ffffff', '#ff9800'];
  const parts = Array.from({ length: count }, () => ({
    x: innerWidth / 2 + (Math.random() - 0.5) * 120, y: innerHeight * 0.35,
    vx: (Math.random() - 0.5) * 14, vy: -Math.random() * 13 - 4,
    s: 4 + Math.random() * 6, r: Math.random() * 6, vr: (Math.random() - 0.5) * 0.4,
    c: colors[(Math.random() * colors.length) | 0],
  }));
  const t0 = performance.now();
  (function step(now) {
    const k = (now - t0) / 2600;
    ctx.clearRect(0, 0, innerWidth, innerHeight);
    if (k >= 1) return;
    ctx.globalAlpha = 1 - k * k;
    for (const p of parts) {
      p.vy += 0.35; p.vx *= 0.99; p.x += p.vx; p.y += p.vy; p.r += p.vr;
      ctx.save(); ctx.translate(p.x, p.y); ctx.rotate(p.r); ctx.fillStyle = p.c; ctx.fillRect(-p.s / 2, -p.s / 4, p.s, p.s / 2); ctx.restore();
    }
    requestAnimationFrame(step);
  })(t0);
}

// ---------------------------------------------------------------- boot

applySound(store.muted);
el.mapBtn.setAttribute('aria-pressed', String(store.minimap));
applyLang(detectLang(store.lang));

// Expose a tiny hook for automated tests / debugging.
window.__obada = { game, store, openGame, closeGame };
