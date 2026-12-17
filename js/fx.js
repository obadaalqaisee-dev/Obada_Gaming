// Portal motion layer: intro, ember particle background, scroll reveals, count-up numbers,
// 3D card tilt with spotlight, button ripples. Everything respects prefers-reduced-motion.
const reduced = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
const finePointer = () => matchMedia('(hover: hover) and (pointer: fine)').matches;

// ------------------------------------------------------------------ intro

export function intro() {
  const el = document.getElementById('intro');
  if (!el) return;
  const done = () => { el.classList.add('is-done'); setTimeout(() => el.remove(), 700); };
  if (reduced()) return el.remove();
  // Leave as soon as the page is ready, but show the logo animation for at least ~0.9 s.
  const start = performance.now();
  const finish = () => setTimeout(done, Math.max(0, 900 - (performance.now() - start)));
  if (document.readyState === 'complete') finish(); else addEventListener('load', finish, { once: true });
  setTimeout(done, 3000); // never block for long on a slow connection
}

// ------------------------------------------------------------------ background embers

export function background() {
  const cv = document.getElementById('fxBg');
  if (!cv) return;
  const ctx = cv.getContext('2d');
  let w, h, dpr, parts = [], shooting = [], raf = 0, lastT = 0, mouse = { x: -999, y: -999 };

  const resize = () => {
    dpr = Math.min(devicePixelRatio || 1, 1.5);
    w = innerWidth; h = innerHeight;
    cv.width = w * dpr; cv.height = h * dpr;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const n = Math.round(Math.min(110, (w * h) / 16000));
    parts = Array.from({ length: n }, () => spawn(true));
  };
  const spawn = (anywhere) => ({
    x: Math.random() * w, y: anywhere ? Math.random() * h : h + 10,
    r: Math.random() * 1.8 + 0.4, vy: -(Math.random() * 18 + 6), vx: (Math.random() - 0.5) * 6,
    a: Math.random() * 0.6 + 0.2, tw: Math.random() * 6, hue: Math.random() < 0.85 ? 45 : 205,
  });

  const frame = (t) => {
    raf = 0;
    const dt = Math.min(0.05, (t - lastT) / 1000 || 0.016); lastT = t;
    ctx.clearRect(0, 0, w, h);
    for (const p of parts) {
      p.y += p.vy * dt; p.x += p.vx * dt + Math.sin(t / 1400 + p.tw) * 0.15; p.tw += dt;
      // Embers drift away from the cursor.
      const dx = p.x - mouse.x, dy = p.y - mouse.y, d2 = dx * dx + dy * dy;
      if (d2 < 12000) { const f = (1 - d2 / 12000) * 60 * dt; p.x += (dx / Math.sqrt(d2 + 1)) * f; p.y += (dy / Math.sqrt(d2 + 1)) * f; }
      if (p.y < -10 || p.x < -10 || p.x > w + 10) Object.assign(p, spawn(false));
      const alpha = p.a * (0.6 + 0.4 * Math.sin(p.tw * 3));
      ctx.fillStyle = `hsla(${p.hue}, 90%, 65%, ${alpha})`;
      ctx.beginPath(); ctx.arc(p.x, p.y, p.r, 0, Math.PI * 2); ctx.fill();
    }
    if (Math.random() < 0.004) shooting.push({ x: Math.random() * w * 0.8, y: Math.random() * h * 0.4, life: 1 });
    for (const s of shooting) {
      s.life -= dt * 1.4; s.x += 900 * dt; s.y += 380 * dt;
      const g = ctx.createLinearGradient(s.x, s.y, s.x - 120, s.y - 50);
      g.addColorStop(0, `rgba(255,240,200,${s.life})`); g.addColorStop(1, 'rgba(255,240,200,0)');
      ctx.strokeStyle = g; ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(s.x, s.y); ctx.lineTo(s.x - 120, s.y - 50); ctx.stroke();
    }
    shooting = shooting.filter((s) => s.life > 0);
    schedule();
  };
  const schedule = () => {
    if (raf || document.hidden || document.body.classList.contains('is-playing') || reduced()) return;
    raf = requestAnimationFrame(frame);
  };
  resize();
  addEventListener('resize', resize);
  addEventListener('pointermove', (e) => { mouse.x = e.clientX; mouse.y = e.clientY; }, { passive: true });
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

export function countTo(el, value, format = (n) => Math.round(n).toLocaleString()) {
  if (typeof value !== 'number' || !isFinite(value)) { el.textContent = value; return; }
  const from = Number(el.dataset.v || 0);
  el.dataset.v = value;
  if (reduced() || from === value) { el.textContent = format(value); return; }
  const t0 = performance.now(), dur = Math.min(1400, 500 + Math.abs(value - from) * 4);
  const step = (t) => {
    const k = Math.min(1, (t - t0) / dur), e = 1 - Math.pow(1 - k, 3);
    el.textContent = format(from + (value - from) * e);
    if (k < 1) requestAnimationFrame(step);
    else { el.classList.remove('bump'); void el.offsetWidth; el.classList.add('bump'); }
  };
  requestAnimationFrame(step);
}

// ------------------------------------------------------------------ card tilt + spotlight

export function tilt() {
  if (!finePointer()) return;
  document.addEventListener('pointermove', (e) => {
    const card = e.target.closest?.('.game-card, .slide, .controls-card');
    document.querySelectorAll('.is-tilting').forEach((c) => { if (c !== card) { c.classList.remove('is-tilting'); c.style.removeProperty('--rx'); c.style.removeProperty('--ry'); } });
    if (!card || reduced()) return;
    const r = card.getBoundingClientRect();
    const x = (e.clientX - r.left) / r.width, y = (e.clientY - r.top) / r.height;
    card.classList.add('is-tilting');
    card.style.setProperty('--mx', `${x * 100}%`);
    card.style.setProperty('--my', `${y * 100}%`);
    if (card.classList.contains('game-card')) {
      card.style.setProperty('--rx', `${(0.5 - y) * 8}deg`);
      card.style.setProperty('--ry', `${(x - 0.5) * 10}deg`);
    }
  }, { passive: true });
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
