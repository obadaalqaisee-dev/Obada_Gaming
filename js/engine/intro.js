// Cinematic opening shown before every studio game:
//   OBADA AL QAISEE — PRESENTS  →  game logo reveal.
// Runs on CSS compositor animations + a light 2D canvas, so it stays smooth while the 3D world loads behind it.
import { h, T } from './ui.js';

const NAME = 'OBADA AL QAISEE';
const reduced = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

export function playIntro(root, { title, tagline = '', accent = '#d4af37', theme = 'embers', audio = null, brief = false } = {}) {
  const words = NAME.split(' '); let i = 0;
  const el = h('div', { class: `st-intro th-${theme}`, role: 'dialog', 'aria-label': `${NAME} presents ${title}`, style: `--ac:${accent}` },
    h('canvas', { class: 'in-fx', 'aria-hidden': 'true' }), h('div', { class: 'in-rays', 'aria-hidden': 'true' }), h('div', { class: 'in-bar t' }), h('div', { class: 'in-bar b' }),
    h('div', { class: 'in-stage in-1', dir: 'ltr' }, h('div', { class: 'in-name' }, words.map((w) => h('span', { class: 'in-word' }, [...w].map((c) => h('i', { style: `--i:${i++}`, text: c }))))), h('div', { class: 'in-line' }), h('div', { class: 'in-pres', text: 'PRESENTS' })),
    h('div', { class: 'in-stage in-2' }, h('div', { class: 'in-logo', text: title, 'data-t': title }), h('div', { class: 'in-tag', text: tagline })),
    h('button', { type: 'button', class: 'in-skip', text: T('Skip ▸', 'تخطٍ ◂') }));
  root.append(el);
  let named; const name = new Promise((r) => { named = r; });
  const done = new Promise((res) => {
    const tm = []; let done = false, raf = 0; const still = reduced();
    const end = () => { if (done) return; done = true; tm.forEach(clearTimeout); el.classList.add('out'); removeEventListener('keydown', skip, true); setTimeout(() => { cancelAnimationFrame(raf); el.remove(); }, 650); res(); };
    let phase = 1; const t0 = performance.now(); const two = () => { if (phase === 2) return; phase = 2; setTimeout(named, 420); el.classList.add('p2'); if (audio) { audio.hiss({ dur: 1.6, freq: 300, to: 60, type: 'lowpass', vol: 0.7 }); audio.tone(55, { dur: 1.8, vol: 0.5, to: 32 }); [0, 0.06, 0.12].forEach((d, k) => audio.tone([220, 330, 440][k], { dur: 2.2, type: 'triangle', vol: 0.09, delay: d })); } };
    const skip = (e) => { if (performance.now() - t0 < 250) return; e?.preventDefault?.(); e?.stopPropagation?.(); if (phase === 1) { tm.forEach(clearTimeout); two(); tm.push(setTimeout(end, 900)); } else end(); };
    addEventListener('keydown', skip, true); el.addEventListener('pointerdown', skip);
    if (still) { el.classList.add('still'); if (brief) two(); tm.push(setTimeout(two, 1600), setTimeout(end, brief ? 900 : 2600)); return; }
    if (audio && !brief) { audio.hiss({ dur: 2.4, freq: 180, to: 2600, vol: 0.05, q: 0.5 }); audio.tone(41, { dur: 3.4, type: 'sawtooth', vol: 0.05 }); audio.tone(82, { dur: 3, vol: 0.12, delay: 0.3 }); [523, 659, 784].forEach((f, k) => audio.tone(f, { dur: 2, type: 'sine', vol: 0.045, delay: 1.15 + k * 0.12 })); }
    if (brief) two(); // the credit was already shown in this visit
    tm.push(setTimeout(two, 3000), setTimeout(end, brief ? 1500 : 4800));
    // Drifting embers / rain / dust / stars depending on the game's theme.
    const cv = el.firstChild, g = cv.getContext('2d'); let W, H; const size = () => { W = cv.width = Math.min(1280, innerWidth); H = cv.height = Math.round(W * innerHeight / innerWidth); }; size();
    const P = Array.from({ length: 110 }, () => ({ x: Math.random(), y: Math.random(), z: 0.2 + Math.random() * 0.8, s: Math.random() * 6.28 })); let last = performance.now();
    const draw = (now) => { const dt = Math.min(0.05, (now - last) / 1000); last = now; g.clearRect(0, 0, W, H); for (const p of P) { const v = { embers: [0.02, -0.09], rain: [-0.03, 1.5], dust: [0.16, 0.01], confetti: [0.01, 0.12] }[theme] || [0.02, -0.05]; p.x = (p.x + (v[0] + Math.sin(now / 900 + p.s) * 0.012) * p.z * dt + 1) % 1; p.y = (p.y + v[1] * p.z * dt + 1) % 1; g.globalAlpha = 0.15 + p.z * 0.55; g.fillStyle = theme === 'rain' ? '#a9c4e8' : accent; const r = p.z * 2.4; theme === 'rain' ? g.fillRect(p.x * W, p.y * H, 1, 20 * p.z) : (g.beginPath(), g.arc(p.x * W, p.y * H, r, 0, 7), g.fill()); } raf = requestAnimationFrame(draw); }; raf = requestAnimationFrame(draw);
  });
  /** name: resolves when the title card is on screen (safe to start heavy work); done: cinematic finished. */
  return { name, done };
}
