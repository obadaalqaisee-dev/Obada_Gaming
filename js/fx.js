// Portal motion layer: intro, ember particle background, scroll reveals, count-up numbers,
// 3D card tilt with spotlight, button ripples. Everything respects prefers-reduced-motion.
import { reducedMotion as reduced, finePointer } from './dom.js';

// ------------------------------------------------------------------ intro

export function intro() {
  const el = document.getElementById('intro');
  if (!el) return;
  const done = () => { el.classList.add('is-done'); setTimeout(() => el.remove(), 700); };
  if (reduced()) return el.remove();
  // This module runs once the page is usable, so the logo only has to finish appearing (time counts from navigation).
  setTimeout(done, Math.max(0, 700 - performance.now()));
}

// ------------------------------------------------------------------ background embers

/** Desktop only: a full-screen canvas costs phones battery and frame rate for a barely visible effect. */
export function background() {
  const cv = document.getElementById('fxBg');
  if (!cv) return;
  if (!finePointer() || reduced()) { cv.remove(); return; }
  const ctx = cv.getContext('2d');
  const FRAME_MS = 1000 / 30;
  const REST_MS = 5000; // the page goes idle when nobody touches it
  let w = 0, h = 0, parts = [], raf = 0, lastT = 0, active = performance.now();
  const mouse = { x: -999, y: -999 };

  const spawn = (anywhere) => ({
    x: Math.random() * w, y: anywhere ? Math.random() * h : h + 10,
    r: Math.random() * 1.8 + 0.4, vy: -(Math.random() * 18 + 6), vx: (Math.random() - 0.5) * 6,
    a: Math.random() * 0.6 + 0.2, tw: Math.random() * 6, color: Math.random() < 0.85 ? 'hsl(45 90% 65%)' : 'hsl(205 90% 65%)',
  });
  const resize = () => {
    w = cv.width = innerWidth; h = cv.height = innerHeight;
    parts = Array.from({ length: Math.round(Math.min(60, (w * h) / 26000)) }, () => spawn(true));
  };

  const frame = (now) => {
    raf = 0; schedule();
    if (now - lastT < FRAME_MS - 2) return;
    const dt = Math.min(0.05, (now - lastT) / 1000); lastT = now;
    ctx.clearRect(0, 0, w, h);
    for (const p of parts) {
      p.tw += dt; p.y += p.vy * dt; p.x += p.vx * dt + Math.sin(now / 1400 + p.tw) * 0.3;
      // Embers drift away from the cursor.
      const dx = p.x - mouse.x, dy = p.y - mouse.y, d2 = dx * dx + dy * dy;
      if (d2 < 12000) { const f = (1 - d2 / 12000) * 60 * dt / Math.sqrt(d2 + 1); p.x += dx * f; p.y += dy * f; }
      if (p.y < -10 || p.x < -10 || p.x > w + 10) Object.assign(p, spawn(false));
      ctx.globalAlpha = p.a * (0.6 + 0.4 * Math.sin(p.tw * 3));
      ctx.fillStyle = p.color;
      ctx.beginPath(); ctx.arc(p.x, p.y, p.r, 0, Math.PI * 2); ctx.fill();
    }
  };
  const schedule = () => {
    if (raf || performance.now() - active > REST_MS || document.hidden || document.body.classList.contains('is-playing')) return;
    raf = requestAnimationFrame(frame);
  };
  resize();
  addEventListener('resize', resize);
  const wake = () => { active = performance.now(); schedule(); };
  addEventListener('pointermove', (e) => { mouse.x = e.clientX; mouse.y = e.clientY; wake(); }, { passive: true });
  addEventListener('scroll', wake, { passive: true });
  document.addEventListener('visibilitychange', schedule);
  // Restart when a game overlay closes.
  new MutationObserver(schedule).observe(document.body, { attributes: true, attributeFilter: ['class'] });
  schedule();
}

// ------------------------------------------------------------------ scroll reveal

let revealIO = null;
export function reveal(root = document) {
  const els = root.querySelectorAll('[data-reveal]:not(.is-in)');
  if (reduced() || !('IntersectionObserver' in window)) { els.forEach((e) => e.classList.add('is-in')); return; }
  revealIO ||= new IntersectionObserver((entries) => {
    for (const e of entries) if (e.isIntersecting) { e.target.classList.add('is-in'); revealIO.unobserve(e.target); }
  }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });
  els.forEach((e, i) => { if (!e.style.getPropertyValue('--d')) e.style.setProperty('--d', `${(i % 6) * 70}ms`); revealIO.observe(e); });
}

// ------------------------------------------------------------------ count-up numbers

const counting = new WeakMap(); // element -> id of its running animation

export function countTo(el, value, format = (n) => Math.round(n).toLocaleString()) {
  cancelAnimationFrame(counting.get(el)); // a newer value replaces an animation that is still running
  if (typeof value !== 'number' || !isFinite(value)) { el.textContent = value; return; }
  const from = Number(el.dataset.v || 0);
  el.dataset.v = value;
  if (reduced() || from === value) { el.textContent = format(value); return; }
  const t0 = performance.now(), dur = Math.min(1400, 500 + Math.abs(value - from) * 4);
  const step = (now) => {
    const k = Math.min(1, Math.max(0, (now - t0) / dur)), e = 1 - Math.pow(1 - k, 3);
    el.textContent = format(from + (value - from) * e);
    if (k < 1) counting.set(el, requestAnimationFrame(step));
    else { el.classList.remove('bump'); void el.offsetWidth; el.classList.add('bump'); }
  };
  counting.set(el, requestAnimationFrame(step));
}

// ------------------------------------------------------------------ card tilt + spotlight

export function tilt() {
  if (!finePointer() || reduced()) return;
  let current = null, last = null, raf = 0;
  const update = () => {
    raf = 0;
    const card = last.target.closest?.('.game-card, .slide, .controls-card') || null;
    if (current && current !== card) { current.classList.remove('is-tilting'); current.style.removeProperty('--rx'); current.style.removeProperty('--ry'); }
    current = card;
    if (!card) return;
    const r = card.getBoundingClientRect();
    const x = (last.clientX - r.left) / r.width, y = (last.clientY - r.top) / r.height;
    card.classList.add('is-tilting');
    card.style.setProperty('--mx', `${x * 100}%`);
    card.style.setProperty('--my', `${y * 100}%`);
    if (card.classList.contains('game-card')) {
      card.style.setProperty('--rx', `${(0.5 - y) * 8}deg`);
      card.style.setProperty('--ry', `${(x - 0.5) * 10}deg`);
    }
  };
  document.addEventListener('pointermove', (e) => { last = e; raf ||= requestAnimationFrame(update); }, { passive: true });
}

// ------------------------------------------------------------------ ripples

export function ripples() {
  document.addEventListener('pointerdown', (e) => {
    const b = e.target.closest?.('.btn, .chip, .hof-tab');
    if (!b || reduced()) return;
    const r = b.getBoundingClientRect();
    const s = document.createElement('span');
    s.className = 'ripple';
    const size = Math.max(r.width, r.height) * 2;
    s.style.cssText = `width:${size}px;height:${size}px;left:${e.clientX - r.left - size / 2}px;top:${e.clientY - r.top - size / 2}px`;
    b.append(s);
    setTimeout(() => s.remove(), 650);
  });
}

export function initFx() { intro(); background(); reveal(); tilt(); ripples(); }
