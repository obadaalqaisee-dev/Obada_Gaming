// Cinematic launch sequence shown before every game:
//   1) black screen, tornado vortex, "OBADA AL QAISEE — PRESENTS" slams in
//   2) the game's title card: cover art, tagline, features, how to play, controls
// Skippable (tap / click / any key) after a short moment.
import { t } from './i18n.js';
import { sfx } from './audio.js';
import { drawThumb } from './thumbs.js';
import { esc, reducedMotion } from './dom.js';

const BRAND_1 = 'OBADA';
const BRAND_2 = 'AL QAISEE';
const BRAND_3 = 'PRESENTS';


let el = null;
function ensure() {
  if (el) return el;
  el = document.createElement('div');
  el.className = 'splash';
  el.setAttribute('role', 'dialog');
  el.setAttribute('aria-modal', 'true');
  el.hidden = true;
  document.body.append(el);
  return el;
}

/**
 * Resolves when the intro is over. `brief` shows only the title card.
 * `signal` ends it at once (the player left the game); Escape calls `onExit`.
 */
export function playSplash(game, { long = false, brief = false, signal, onExit } = {}) {
  const root = ensure();
  const touch = matchMedia('(pointer: coarse)').matches;
  const letters = (word, cls) => [...word].map((ch, i) => `<span class="${cls}" style="--i:${i}">${ch === ' ' ? '&nbsp;' : ch}</span>`).join('');
  const feats = (game.features || []).map((k) => `<li>${esc(t(k))}</li>`).join('');
  const cats = game.cats.map((c) => `<span>${esc(t(`cat.${c}`))}</span>`).join('');
  root.style.setProperty('--accent', game.accent || '#d4af37');
  root.innerHTML = `
    <div class="sp-noise"></div>
    <div class="sp-stage sp-brand-stage">
      <div class="sp-vortex" aria-hidden="true"><i></i><i></i><i></i><i></i><i></i></div>
      <div class="sp-shock" aria-hidden="true"></div>
      <div class="sp-brand" dir="ltr" aria-label="${BRAND_1} ${BRAND_2} ${BRAND_3}">
        <div class="sp-word sp-w1">${letters(BRAND_1, 'sp-l')}</div>
        <div class="sp-word sp-w2">${letters(BRAND_2, 'sp-l2')}</div>
        <div class="sp-plate"><i></i><span>${BRAND_3}</span><i></i></div>
        <div class="sp-presents">TORNADO GAMING STUDIO</div>
      </div>
      <div class="sp-sparks" aria-hidden="true">${Array.from({ length: 26 }, (_, i) => `<b style="--a:${(i / 26) * 360}deg;--d:${(i % 5) * 40}ms"></b>`).join('')}</div>
    </div>
    <div class="sp-stage sp-game-stage">
      <div class="sp-card">
        <div class="sp-cover"><canvas></canvas><div class="sp-cover-glow"></div></div>
        <div class="sp-info">
          <div class="sp-cats">${cats}</div>
          <h2 class="sp-title">${esc(t(game.titleKey))}</h2>
          ${game.tagline ? `<p class="sp-tagline">${esc(t(game.tagline))}</p>` : ''}
          <p class="sp-desc">${esc(t(game.descKey))}</p>
          ${feats ? `<ul class="sp-feats">${feats}</ul>` : ''}
          ${long && game.howKey ? `<div class="sp-how"><b>${esc(t('splash.mission'))}</b><p>${esc(t(game.howKey))}</p><b>${esc(t('splash.controls'))}</b><p>${esc(t(touch ? game.touchKey : game.keysKey))}</p></div>` : ''}
          <div class="sp-ready"><span>${esc(t('splash.ready'))}</span><div class="sp-bar"><i></i></div></div>
        </div>
      </div>
    </div>
    <div class="sp-skip">${esc(t('splash.skip'))}</div>`;
  root.hidden = false;
  requestAnimationFrame(() => drawThumb(root.querySelector('.sp-cover canvas'), game.id, 1.2));

  return new Promise((resolve) => {
    const still = reducedMotion(); // no motion: a still title card instead of the animation
    const timers = [];
    const later = (fn, ms) => timers.push(setTimeout(fn, ms));
    const t0 = performance.now();
    let ended = false;

    const close = () => {
      timers.forEach(clearTimeout);
      removeEventListener('keydown', onKey, true);
      root.removeEventListener('pointerdown', skip);
      signal?.removeEventListener('abort', close);
      root.hidden = true; root.className = 'splash'; root.innerHTML = '';
      resolve();
    };
    const finish = () => {
      if (ended) return; ended = true;
      if (still) { close(); return; }
      root.classList.add('sp-out');
      later(close, 380);
    };
    const skip = (e) => {
      e.preventDefault(); e.stopPropagation();
      if (performance.now() - t0 < 250) return;
      // First skip jumps to the game card, second one starts the game.
      if (still || root.classList.contains('sp-phase2')) finish();
      else { root.classList.add('sp-phase2'); later(finish, long ? 1800 : 700); }
    };
    const onKey = (e) => {
      if (e.ctrlKey || e.metaKey || e.altKey || /^(F\d+|Tab|Shift.*|Audio.*|Volume.*)$/.test(e.code)) return; // browser shortcuts keep working
      if (e.code === 'Escape' && onExit) { e.preventDefault(); e.stopPropagation(); onExit(); return; }
      skip(e);
    };

    addEventListener('keydown', onKey, true);
    root.addEventListener('pointerdown', skip);
    if (signal?.aborted) { close(); return; }
    signal?.addEventListener('abort', close);
    if (still) { root.className = 'splash sp-still'; later(finish, brief ? 600 : 1500); return; }
    if (brief) { root.className = 'splash sp-run sp-phase2'; sfx.start(); later(finish, long ? 1600 : 700); return; }
    root.className = 'splash sp-run';
    later(() => { sfx.explosion(); root.classList.add('sp-slam'); }, 620);
    later(() => { root.classList.add('sp-phase2'); sfx.start(); }, 1900);
    later(finish, long ? 4400 : 3200);
  });
}
