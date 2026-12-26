// Featured games carousel in the hero.
import { t, getLang } from '../i18n.js';
import { GAMES } from '../catalog.js';
import { mountThumb, kick } from '../thumbs.js';
import { $, esc, reducedMotion } from '../dom.js';
import { ui } from './state.js';

const INTERVAL = 6000;
const el = { root: $('#featured'), track: $('#featuredTrack'), dots: $('#featuredDots') };
let timer = 0;
let onScreen = true;

function slide(g, i) {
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
}

export function renderFeatured() {
  el.track.replaceChildren(...GAMES.map(slide));
  el.track.querySelectorAll('.slide-art').forEach((cv, i) => mountThumb(cv, GAMES[i].id, { animate: 'visible' }));
  el.dots.replaceChildren(...GAMES.map((g, i) => {
    const d = document.createElement('button');
    d.type = 'button'; d.className = 'dot'; d.setAttribute('role', 'tab');
    d.setAttribute('aria-label', t(g.titleKey));
    d.addEventListener('click', () => { goTo(i); restart(); });
    return d;
  }));
  goTo(ui.slide, false);
}

function goTo(i, animate = true) {
  ui.slide = (i + GAMES.length) % GAMES.length;
  el.track.style.transition = animate ? '' : 'none';
  const dir = getLang() === 'ar' ? 1 : -1;
  el.track.style.transform = `translateX(${dir * ui.slide * 100}%)`;
  [...el.dots.children].forEach((d, k) => d.setAttribute('aria-selected', String(k === ui.slide)));
  [...el.track.children].forEach((s, k) => { s.inert = k !== ui.slide; });
  kick();
}

function restart() {
  clearInterval(timer);
  if (reducedMotion()) return;
  timer = setInterval(() => {
    const busy = document.hidden || !onScreen || document.body.classList.contains('is-playing') || el.root.matches(':hover, :focus-within');
    if (!busy) goTo(ui.slide + 1);
  }, INTERVAL);
}

export function initFeatured() {
  let startX = null;
  el.root.addEventListener('pointerdown', (e) => { startX = e.clientX; });
  el.root.addEventListener('pointercancel', () => { startX = null; });
  el.root.addEventListener('pointerup', (e) => {
    if (startX == null) return;
    const dx = e.clientX - startX; startX = null;
    if (Math.abs(dx) <= 40) return;
    const forward = (dx < 0) !== (getLang() === 'ar');
    goTo(ui.slide + (forward ? 1 : -1)); restart();
  });
  if ('IntersectionObserver' in window) new IntersectionObserver((es) => { onScreen = es.at(-1).isIntersecting; }).observe(el.root);
  restart();
}
