// Procedural cover art for each game card (drawn on a canvas, so no image files to download).
import { finePointer, reducedMotion } from './dom.js';

const GOLD = '#d4af37', GOLD_HI = '#f3d36b';

function rr(ctx, x, y, w, h, r) { ctx.beginPath(); ctx.roundRect ? ctx.roundRect(x, y, w, h, r) : ctx.rect(x, y, w, h); }

// Studio games use captures of real gameplay as cover art, with a slow pan so the cards feel alive.
const COVERS = new Map();
function cover(id) {
  let c = COVERS.get(id);
  if (!c) {
    const im = new Image();
    c = { im, waiting: new Map() }; // canvas context -> redraw, so each canvas waits only once
    COVERS.set(id, c);
    im.decoding = 'async';
    im.onload = () => { c.waiting.forEach((redraw) => redraw()); c.waiting.clear(); };
    im.onerror = () => { c.waiting.clear(); };
    im.src = `assets/covers/${id}.webp`;
  }
  return c;
}
const photo = (id) => (ctx, w, h, t) => {
  const { im, waiting } = cover(id); ctx.fillStyle = '#0b0c10'; ctx.fillRect(0, 0, w, h);
  if (!im.complete || !im.naturalWidth) { if (!im.complete) waiting.set(ctx, () => photo(id)(ctx, w, h, t)); return; }
  const z = 1.08 + Math.sin(t * 0.25) * 0.04, k = Math.max(w / im.naturalWidth, h / im.naturalHeight) * z, iw = im.naturalWidth * k, ih = im.naturalHeight * k;
  ctx.drawImage(im, (w - iw) / 2 + Math.sin(t * 0.18) * (iw - w) * 0.45, (h - ih) / 2, iw, ih);
  const g = ctx.createLinearGradient(0, h * 0.55, 0, h); g.addColorStop(0, 'rgba(5,5,8,0)'); g.addColorStop(1, 'rgba(5,5,8,.55)'); ctx.fillStyle = g; ctx.fillRect(0, h * 0.55, w, h * 0.45);
};

const ART = {
  wrath: photo('wrath'), apex: photo('apex'), football: photo('football'), falcon: photo('falcon'), city: photo('city'),
  strike(ctx, w, h, t) {
    const g = ctx.createLinearGradient(0, 0, 0, h); g.addColorStop(0, '#1b2440'); g.addColorStop(0.55, '#c26b4a'); g.addColorStop(0.62, '#f0a060'); g.addColorStop(0.63, '#4a4c50'); g.addColorStop(1, '#2a2b2e');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = '#2e6f9e'; ctx.fillRect(w * 0.05, h * 0.42, w * 0.3, h * 0.22); ctx.fillStyle = '#a33b2a'; ctx.fillRect(w * 0.7, h * 0.45, w * 0.28, h * 0.19);
    ctx.fillStyle = 'rgba(0,0,0,.25)'; for (let x = 0; x < w * 0.3; x += 6) ctx.fillRect(w * 0.05 + x, h * 0.42, 2, h * 0.22);
    // robots
    for (const [x, s, ph] of [[0.42, 1, 0], [0.6, 0.75, 1.5], [0.28, 0.6, 3]]) {
      const bx = w * x + Math.sin(t * 1.3 + ph) * 8, by = h * 0.63, k = h * 0.0042 * s * 40;
      ctx.fillStyle = '#455a64'; ctx.fillRect(bx - k * 0.35, by - k * 1.9, k * 0.7, k * 0.75); ctx.fillRect(bx - k * 0.22, by - k * 2.35, k * 0.44, k * 0.38);
      ctx.fillRect(bx - k * 0.3, by - k * 1.15, k * 0.22, k * 1.15); ctx.fillRect(bx + k * 0.08, by - k * 1.15, k * 0.22, k * 1.15);
      ctx.fillStyle = '#ff1744'; ctx.shadowColor = '#ff1744'; ctx.shadowBlur = 10; ctx.fillRect(bx - k * 0.18, by - k * 2.2, k * 0.36, k * 0.09); ctx.shadowBlur = 0;
    }
    // rifle viewmodel + muzzle flash
    ctx.fillStyle = '#1d1f22'; ctx.beginPath(); ctx.moveTo(w * 0.62, h); ctx.lineTo(w * 0.7, h * 0.7); ctx.lineTo(w * 0.78, h * 0.68); ctx.lineTo(w * 0.86, h); ctx.fill();
    ctx.fillStyle = '#c9a227'; ctx.fillRect(w * 0.705, h * 0.69, w * 0.06, 3);
    if (Math.sin(t * 9) > 0.4) {
      const fx = w * 0.69, fy = h * 0.66, r = ctx.createRadialGradient(fx, fy, 0, fx, fy, 30); r.addColorStop(0, 'rgba(255,255,220,1)'); r.addColorStop(1, 'rgba(255,140,0,0)');
      ctx.fillStyle = r; ctx.beginPath(); ctx.arc(fx, fy, 30, 0, 7); ctx.fill();
      ctx.strokeStyle = 'rgba(255,224,130,.8)'; ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(fx, fy); ctx.lineTo(w * 0.42, h * 0.43); ctx.stroke();
    }
    ctx.strokeStyle = 'rgba(255,255,255,.9)'; ctx.lineWidth = 2; const cx = w / 2, cy = h * 0.45;
    ctx.beginPath(); ctx.moveTo(cx - 14, cy); ctx.lineTo(cx - 5, cy); ctx.moveTo(cx + 5, cy); ctx.lineTo(cx + 14, cy); ctx.moveTo(cx, cy - 14); ctx.lineTo(cx, cy - 5); ctx.moveTo(cx, cy + 5); ctx.lineTo(cx, cy + 14); ctx.stroke();
  },
  racer(ctx, w, h, t) {
    const g = ctx.createLinearGradient(0, 0, 0, h * 0.55); g.addColorStop(0, '#2a3466'); g.addColorStop(0.7, '#e0814f'); g.addColorStop(1, '#ffb36b');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h * 0.55);
    ctx.fillStyle = '#5a4e6e'; for (let i = 0; i < 7; i++) { ctx.beginPath(); ctx.moveTo(i * w / 6 - 40, h * 0.55); ctx.lineTo(i * w / 6 + 20, h * 0.36 + (i % 2) * 14); ctx.lineTo(i * w / 6 + 80, h * 0.55); ctx.fill(); }
    ctx.fillStyle = '#4c7a36'; ctx.fillRect(0, h * 0.55, w, h * 0.45);
    // road in perspective
    const vx = w * 0.5 + Math.sin(t * 0.8) * w * 0.06, vy = h * 0.55;
    ctx.fillStyle = '#3b3d41'; ctx.beginPath(); ctx.moveTo(vx - 8, vy); ctx.lineTo(vx + 8, vy); ctx.lineTo(w * 0.95, h); ctx.lineTo(w * 0.05, h); ctx.fill();
    for (let i = 0; i < 8; i++) { const k = ((i / 8 + t * 0.9) % 1), y = vy + (h - vy) * k * k, x = vx + (w * 0.5 - vx) * k * k; ctx.fillStyle = i % 2 ? '#e53935' : '#fafafa'; const ww = 4 + k * 26; ctx.fillRect(x - (w * 0.45) * k * k - ww - 4, y, ww, 3 + k * 6); ctx.fillRect(x + (w * 0.45) * k * k + 4, y, ww, 3 + k * 6); ctx.fillStyle = '#f5f5f5'; if (i % 2) ctx.fillRect(x - 2 * k - 1, y, 2 + 4 * k, 4 + k * 10); }
    // car
    const cx = w * 0.5 + Math.sin(t * 1.6) * w * 0.08, cy = h * 0.8;
    ctx.fillStyle = 'rgba(0,0,0,.4)'; ctx.beginPath(); ctx.ellipse(cx, cy + 22, 56, 9, 0, 0, 7); ctx.fill();
    ctx.fillStyle = '#d4af37'; ctx.beginPath(); ctx.moveTo(cx - 52, cy + 16); ctx.lineTo(cx - 48, cy - 4); ctx.lineTo(cx - 28, cy - 22); ctx.lineTo(cx + 28, cy - 22); ctx.lineTo(cx + 48, cy - 4); ctx.lineTo(cx + 52, cy + 16); ctx.fill();
    ctx.fillStyle = '#0b0f17'; ctx.beginPath(); ctx.moveTo(cx - 24, cy - 20); ctx.lineTo(cx + 24, cy - 20); ctx.lineTo(cx + 32, cy - 6); ctx.lineTo(cx - 32, cy - 6); ctx.fill();
    ctx.fillStyle = '#ff1744'; ctx.shadowColor = '#ff1744'; ctx.shadowBlur = 12; ctx.fillRect(cx - 46, cy + 2, 22, 5); ctx.fillRect(cx + 24, cy + 2, 22, 5); ctx.shadowBlur = 0;
    ctx.fillStyle = '#111'; ctx.fillRect(cx - 50, cy + 14, 16, 10); ctx.fillRect(cx + 34, cy + 14, 16, 10);
    ctx.fillStyle = '#d4af37'; ctx.fillRect(cx - 44, cy - 28, 88, 4);
    if (Math.sin(t * 3) > 0) { ctx.fillStyle = 'rgba(64,196,255,.85)'; ctx.beginPath(); ctx.moveTo(cx - 12, cy + 18); ctx.lineTo(cx - 6, cy + 40); ctx.lineTo(cx, cy + 18); ctx.moveTo(cx + 2, cy + 18); ctx.lineTo(cx + 8, cy + 40); ctx.lineTo(cx + 14, cy + 18); ctx.fill(); }
  },
  guard(ctx, w, h, t) {
    ctx.fillStyle = '#030212'; ctx.fillRect(0, 0, w, h);
    for (let i = 0; i < 50; i++) { ctx.fillStyle = `rgba(255,255,255,${(i * 31 % 10) / 12})`; ctx.fillRect((i * 89) % w, (i * 61) % h, 1.4, 1.4); }
    const cx = w / 2, cy = h * 0.58, R = h * 0.26;
    const ag = ctx.createRadialGradient(cx, cy, R * 0.9, cx, cy, R * 1.4); ag.addColorStop(0, 'rgba(79,195,247,.4)'); ag.addColorStop(1, 'rgba(79,195,247,0)');
    ctx.fillStyle = ag; ctx.beginPath(); ctx.arc(cx, cy, R * 1.4, 0, 7); ctx.fill();
    const pg = ctx.createRadialGradient(cx - R * 0.4, cy - R * 0.4, 4, cx, cy, R); pg.addColorStop(0, '#5ab4f0'); pg.addColorStop(1, '#0f3f75');
    ctx.fillStyle = pg; ctx.beginPath(); ctx.arc(cx, cy, R, 0, 7); ctx.fill();
    ctx.fillStyle = '#4f9a4a'; ctx.beginPath(); ctx.ellipse(cx - R * 0.3 + Math.sin(t * 0.5) * 6, cy - R * 0.1, R * 0.35, R * 0.2, 0.4, 0, 7); ctx.fill();
    const rocks = [[0.12, 0.2, 9], [0.85, 0.18, 12], [0.78, 0.8, 7], [0.2, 0.75, 8]];
    rocks.forEach(([rx, ry, r], i) => {
      const k = ((t * 0.25 + i * 0.25) % 1), x = rx * w + (cx - rx * w) * k * 0.5, y = ry * h + (cy - ry * h) * k * 0.5;
      ctx.strokeStyle = 'rgba(255,112,67,.5)'; ctx.lineWidth = r; ctx.lineCap = 'round'; ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x - (cx - x) * 0.25, y - (cy - y) * 0.25); ctx.stroke();
      ctx.fillStyle = '#8d6e63'; ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.fill();
    });
    if (Math.sin(t * 5) > 0.3) { ctx.strokeStyle = '#80d8ff'; ctx.lineWidth = 2; ctx.shadowColor = '#80d8ff'; ctx.shadowBlur = 10; ctx.beginPath(); ctx.moveTo(cx + R * 0.7, cy - R * 0.7); ctx.lineTo(w * 0.83, h * 0.22); ctx.stroke(); ctx.shadowBlur = 0; }
  },
  jewels(ctx, w, h, t) {
    const g = ctx.createLinearGradient(0, 0, 0, h); g.addColorStop(0, '#160a22'); g.addColorStop(1, '#07040c');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    const cols = ['#ff5c7a', '#4fc3f7', '#69f0ae', '#ffd54a', '#ce93d8', '#ff9e57'];
    const n = 7, c = Math.min(w / (n + 1), h / 4.6), x0 = (w - c * n) / 2, y0 = (h - c * 4) / 2;
    for (let r = 0; r < 4; r++) for (let q = 0; q < n; q++) {
      const k = (r * 3 + q * 5) % 6; const pulse = r === 1 && q >= 2 && q <= 4 ? 1 + Math.sin(t * 6) * 0.15 : 1;
      const x = x0 + (q + 0.5) * c, y = y0 + (r + 0.5) * c + (r === 1 && q >= 2 && q <= 4 ? -Math.abs(Math.sin(t * 3)) * 4 : 0);
      const rg = ctx.createRadialGradient(x - c * 0.12, y - c * 0.14, 1, x, y, c * 0.42); rg.addColorStop(0, '#fff'); rg.addColorStop(0.3, r === 1 && q >= 2 && q <= 4 ? cols[3] : cols[k]); rg.addColorStop(1, 'rgba(0,0,0,.6)');
      ctx.fillStyle = rg; ctx.beginPath(); ctx.arc(x, y, c * 0.38 * pulse, 0, 7); ctx.fill();
    }
  },
  glider(ctx, w, h, t) {
    const g = ctx.createLinearGradient(0, 0, 0, h); g.addColorStop(0, '#f6b26b'); g.addColorStop(0.55, '#f4a46b'); g.addColorStop(0.56, '#1d6f9a'); g.addColorStop(1, '#0f3f5c');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = '#ffe08a'; ctx.beginPath(); ctx.arc(w * 0.28, h * 0.5, h * 0.16, Math.PI, 0); ctx.fill();
    for (let i = 0; i < 6; i++) { ctx.strokeStyle = 'rgba(255,255,255,.25)'; ctx.beginPath(); const y = h * 0.6 + i * 10; ctx.moveTo(((i * 40 + t * 30) % w) - 30, y); ctx.lineTo(((i * 40 + t * 30) % w) + 10, y); ctx.stroke(); }
    ctx.fillStyle = '#5b4632'; ctx.beginPath(); ctx.moveTo(w * 0.72, h * 0.56); ctx.lineTo(w * 0.8, h * 0.3); ctx.lineTo(w * 0.88, h * 0.56); ctx.fill();
    ctx.fillStyle = '#4f9a4a'; ctx.beginPath(); ctx.moveTo(w * 0.77, h * 0.37); ctx.lineTo(w * 0.8, h * 0.28); ctx.lineTo(w * 0.83, h * 0.37); ctx.fill();
    for (let i = 0; i < 3; i++) { const s = 1 - i * 0.25; ctx.strokeStyle = `rgba(255,196,0,${1 - i * 0.25})`; ctx.lineWidth = 5 * s; ctx.beginPath(); ctx.ellipse(w * (0.55 + i * 0.09), h * (0.36 - i * 0.04), 22 * s, 26 * s, 0, 0, 7); ctx.stroke(); }
    const gx = w * 0.42, gy = h * 0.42 + Math.sin(t * 2) * 6, bank = Math.sin(t * 1.3) * 0.25;
    ctx.save(); ctx.translate(gx, gy); ctx.rotate(bank);
    ctx.fillStyle = '#d4af37'; ctx.beginPath(); ctx.moveTo(-38, 4); ctx.lineTo(0, -6); ctx.lineTo(38, 4); ctx.lineTo(0, 0); ctx.fill();
    ctx.fillStyle = '#f3d36b'; ctx.beginPath(); ctx.moveTo(0, -14); ctx.lineTo(5, 6); ctx.lineTo(-5, 6); ctx.fill();
    ctx.restore();
  },
  tunnel(ctx, w, h, t) {
    ctx.fillStyle = '#05010d'; ctx.fillRect(0, 0, w, h);
    const cx = w / 2, cy = h / 2;
    for (let i = 14; i > 0; i--) {
      const z = (i - (t * 2) % 1) / 14; const r = 12 + (1 - z) * Math.max(w, h) * 0.75;
      ctx.strokeStyle = `hsla(${(280 + i * 14 + t * 40) % 360}, 100%, 60%, ${0.9 - z * 0.6})`; ctx.lineWidth = 2 + (1 - z) * 3;
      ctx.beginPath(); ctx.arc(cx, cy, r, 0, 7); ctx.stroke();
    }
    ctx.fillStyle = '#ff2d75'; ctx.shadowColor = '#ff2d75'; ctx.shadowBlur = 16;
    for (let a = 0; a < 12; a++) { if (a >= 2 && a <= 4) continue; const ang = a * Math.PI / 6 + t * 0.4; ctx.save(); ctx.translate(cx + Math.cos(ang) * h * 0.32, cy + Math.sin(ang) * h * 0.32); ctx.rotate(ang + Math.PI / 2); ctx.fillRect(-10, -5, 20, 10); ctx.restore(); }
    ctx.shadowBlur = 0;
    ctx.fillStyle = '#d4af37'; ctx.beginPath(); ctx.moveTo(cx, h * 0.72); ctx.lineTo(cx - 16, h * 0.86); ctx.lineTo(cx + 16, h * 0.86); ctx.fill();
    ctx.fillStyle = '#40c4ff'; ctx.beginPath(); ctx.arc(cx, h * 0.88, 4 + Math.random() * 2, 0, 7); ctx.fill();
  },
  orbit(ctx, w, h, t) {
    const g = ctx.createLinearGradient(0, 0, 0, h); g.addColorStop(0, '#0c0a24'); g.addColorStop(1, '#1c1446');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    for (let i = 0; i < 40; i++) { ctx.fillStyle = `rgba(255,255,255,${(i * 37 % 10) / 12})`; ctx.fillRect((i * 97) % w, (i * 53) % h, 1.5, 1.5); }
    const planets = [[0.3, 0.72, 22, '#4fc3f7', '#01579b'], [0.7, 0.38, 18, '#ff8a65', '#bf360c'], [0.25, 0.12, 14, '#aed581', '#33691e']];
    for (const [px, py, r, a, b] of planets) {
      ctx.setLineDash([3, 6]); ctx.strokeStyle = 'rgba(255,255,255,.2)'; ctx.beginPath(); ctx.arc(px * w, py * h, r + 24, 0, 7); ctx.stroke(); ctx.setLineDash([]);
      const pg = ctx.createRadialGradient(px * w - r * 0.4, py * h - r * 0.4, 2, px * w, py * h, r); pg.addColorStop(0, a); pg.addColorStop(1, b);
      ctx.fillStyle = pg; ctx.beginPath(); ctx.arc(px * w, py * h, r, 0, 7); ctx.fill();
    }
    const ang = t * 2, sx = 0.3 * w + Math.cos(ang) * 46, sy = 0.72 * h + Math.sin(ang) * 46;
    ctx.fillStyle = '#fff'; ctx.shadowColor = '#fff'; ctx.shadowBlur = 12; ctx.beginPath(); ctx.arc(sx, sy, 5, 0, 7); ctx.fill(); ctx.shadowBlur = 0;
    ctx.strokeStyle = 'rgba(128,216,255,.5)'; ctx.setLineDash([2, 5]); ctx.beginPath(); ctx.moveTo(0.3 * w + 30, 0.72 * h - 36); ctx.quadraticCurveTo(0.5 * w, 0.5 * h, 0.7 * w - 30, 0.38 * h + 20); ctx.stroke(); ctx.setLineDash([]);
  },
  mirror(ctx, w, h, t) {
    ctx.fillStyle = '#050b18'; ctx.fillRect(0, 0, w, h);
    const n = 5, c = Math.min(w, h) / (n + 1), x0 = (w - c * n) / 2, y0 = (h - c * n) / 2;
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) { ctx.fillStyle = (x + y) % 2 ? '#0e1a30' : '#0c1729'; ctx.fillRect(x0 + x * c, y0 + y * c, c, c); }
    const P = (x, y) => [x0 + (x + 0.5) * c, y0 + (y + 0.5) * c];
    const path = [[-0.6, 1], [2, 1], [2, 3], [4, 3]];
    ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    for (const [lw, a] of [[10, 0.18], [4, 0.5], [2, 1]]) { ctx.strokeStyle = '#40c4ff'; ctx.globalAlpha = a * (0.8 + Math.sin(t * 6) * 0.2); ctx.lineWidth = lw; ctx.beginPath(); path.forEach(([x, y], i) => { const [px, py] = P(x, y); i ? ctx.lineTo(px, py) : ctx.moveTo(px, py); }); ctx.stroke(); }
    ctx.globalAlpha = 1;
    for (const [x, y, rot] of [[2, 1, Math.PI / 4], [2, 3, -Math.PI / 4], [3, 0, Math.PI / 4 + t], [0, 3, -Math.PI / 4]]) {
      const [px, py] = P(x, y); ctx.save(); ctx.translate(px, py); ctx.rotate(rot); ctx.fillStyle = '#e8f0f8'; ctx.fillRect(-c * 0.38, -3, c * 0.76, 6); ctx.restore();
    }
    const [kx, ky] = P(4, 3); ctx.fillStyle = '#e040fb'; ctx.shadowColor = '#e040fb'; ctx.shadowBlur = 18;
    ctx.beginPath(); ctx.moveTo(kx, ky - 12); ctx.lineTo(kx + 9, ky); ctx.lineTo(kx, ky + 12); ctx.lineTo(kx - 9, ky); ctx.fill(); ctx.shadowBlur = 0;
  },
  maze(ctx, w, h, t) {
    const g = ctx.createLinearGradient(0, 0, 0, h); g.addColorStop(0, '#dce9f5'); g.addColorStop(1, '#a9bfd4');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    ctx.save();
    ctx.translate(w / 2, h * 0.62); ctx.scale(1, 0.55); ctx.rotate(Math.PI / 4);
    const n = 7, c = Math.min(w, h) * 0.13;
    const map = ['1111111', '1000101', '1110101', '1000001', '1011101', '1000100', '1111111'];
    for (let r = 0; r < n; r++) for (let q = 0; q < n; q++) {
      const x = (q - n / 2) * c, y = (r - n / 2) * c;
      ctx.fillStyle = map[r][q] === '1' ? '#b8994a' : (r + q) % 2 ? '#e9e4d8' : '#ddd6c6';
      ctx.fillRect(x, y, c + 0.5, c + 0.5);
    }
    ctx.restore();
    const bx = w * 0.42 + Math.sin(t * 1.5) * w * 0.05, by = h * 0.6;
    ctx.fillStyle = 'rgba(0,0,0,.2)'; ctx.beginPath(); ctx.ellipse(bx, by + 10, 14, 5, 0, 0, 7); ctx.fill();
    const bg = ctx.createRadialGradient(bx - 5, by - 6, 2, bx, by, 15); bg.addColorStop(0, '#9fd0ff'); bg.addColorStop(1, '#0b5fc0');
    ctx.fillStyle = bg; ctx.beginPath(); ctx.arc(bx, by, 14, 0, 7); ctx.fill();
    // tornado
    const tx = w * 0.7 + Math.sin(t * 2) * 8, ty = h * 0.55;
    for (let i = 0; i < 7; i++) {
      const k = i / 6; ctx.strokeStyle = `rgba(90,104,120,${0.85 - k * 0.4})`; ctx.lineWidth = 4;
      ctx.beginPath(); ctx.ellipse(tx + Math.sin(t * 6 + i) * 4, ty - i * 11, 6 + k * 26, 3 + k * 7, 0, 0, 7); ctx.stroke();
    }
  },
  fighter(ctx, w, h, t) {
    ctx.fillStyle = '#0c0a10'; ctx.fillRect(0, 0, w, h);
    const v = ctx.createRadialGradient(w / 2, h / 2, 10, w / 2, h / 2, w * 0.6); v.addColorStop(0, 'rgba(179,136,255,.25)'); v.addColorStop(1, 'rgba(0,0,0,0)');
    ctx.fillStyle = v; ctx.fillRect(0, 0, w, h);
    const px = w / 2, py = h * 0.58;
    const enemies = [[0.18, 0.35, 16], [0.82, 0.3, 20], [0.15, 0.78, 12], [0.86, 0.75, 14], [0.5, 0.18, 11]];
    for (const [ex, ey, r] of enemies) {
      const x = ex * w + Math.sin(t * 2 + ex * 9) * 4, y = ey * h;
      ctx.fillStyle = '#2a1838'; ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.fill();
      ctx.fillStyle = '#ff3b3b'; ctx.shadowColor = '#ff3b3b'; ctx.shadowBlur = 8;
      ctx.beginPath(); ctx.arc(x - r * 0.3, y - 2, 2.5, 0, 7); ctx.arc(x + r * 0.3, y - 2, 2.5, 0, 7); ctx.fill(); ctx.shadowBlur = 0;
    }
    const a = t * 3 % (Math.PI * 2);
    ctx.fillStyle = 'rgba(243,211,107,.4)'; ctx.beginPath(); ctx.moveTo(px, py); ctx.arc(px, py, 56, a, a + 2); ctx.closePath(); ctx.fill();
    const g = ctx.createRadialGradient(px - 4, py - 4, 2, px, py, 18); g.addColorStop(0, GOLD_HI); g.addColorStop(1, '#8a6c14');
    ctx.fillStyle = g; ctx.beginPath(); ctx.arc(px, py, 18, 0, 7); ctx.fill();
    ctx.fillStyle = GOLD; ctx.beginPath(); ctx.moveTo(px - 10, py - 16); ctx.lineTo(px - 10, py - 26); ctx.lineTo(px - 4, py - 20); ctx.lineTo(px, py - 28); ctx.lineTo(px + 4, py - 20); ctx.lineTo(px + 10, py - 26); ctx.lineTo(px + 10, py - 16); ctx.fill();
  },
  runner(ctx, w, h, t) {
    const g = ctx.createLinearGradient(0, 0, 0, h); g.addColorStop(0, '#0b1026'); g.addColorStop(1, '#3a2340');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = '#fff3c4'; ctx.shadowColor = '#fff3c4'; ctx.shadowBlur = 20; ctx.beginPath(); ctx.arc(w * 0.8, h * 0.25, 16, 0, 7); ctx.fill(); ctx.shadowBlur = 0;
    ctx.fillStyle = '#17112a';
    for (let i = 0; i < 8; i++) { const x = ((i * 70 - t * 20) % (w + 70) + w + 70) % (w + 70) - 40; ctx.fillRect(x, h * 0.45 + (i % 3) * 12, 36, h); }
    const off = (t * 90) % 260;
    ctx.fillStyle = '#0d0a14';
    for (let i = -1; i < 3; i++) { const x = i * 260 - off; ctx.fillRect(x, h * 0.72, 200, h); ctx.fillStyle = GOLD; ctx.fillRect(x, h * 0.72, 200, 3); ctx.fillStyle = '#0d0a14'; }
    const jy = Math.abs(Math.sin(t * 2.4)) * 30;
    ctx.fillStyle = GOLD; ctx.fillRect(w * 0.3 - 11, h * 0.72 - 34 - jy, 22, 22);
    ctx.fillStyle = '#7a1212'; ctx.fillRect(w * 0.3 - 14, h * 0.72 - 28 - jy, 5, 18);
    ctx.fillStyle = GOLD_HI;
    for (let i = 0; i < 4; i++) { ctx.beginPath(); ctx.ellipse(w * 0.55 + i * 26, h * 0.5 - Math.sin(i / 3 * Math.PI) * 18, Math.abs(Math.cos(t * 4 + i)) * 7 + 2, 8, 0, 0, 7); ctx.fill(); }
  },
  breaker(ctx, w, h, t) {
    ctx.fillStyle = '#0b0d16'; ctx.fillRect(0, 0, w, h);
    const cols = 8, bw = (w - 30) / cols, colors = ['#ff6b6b', '#9c6bff', '#3fa7ff', '#3fa7ff'];
    for (let r = 0; r < 4; r++) for (let c = 0; c < cols; c++) {
      if ((r === 2 && c % 3 === 1)) continue;
      ctx.fillStyle = colors[r]; rr(ctx, 15 + c * bw + 2, 18 + r * 18, bw - 4, 14, 3); ctx.fill();
    }
    const bx = w / 2 + Math.sin(t * 2) * w * 0.3, by = h * 0.55 + Math.cos(t * 3) * h * 0.12;
    ctx.fillStyle = '#fff'; ctx.shadowColor = '#fff'; ctx.shadowBlur = 12; ctx.beginPath(); ctx.arc(bx, by, 6, 0, 7); ctx.fill(); ctx.shadowBlur = 0;
    const px = w / 2 + Math.sin(t * 2) * w * 0.25;
    ctx.fillStyle = GOLD; rr(ctx, px - 40, h * 0.85, 80, 10, 5); ctx.fill();
  },
  snake(ctx, w, h, t) {
    ctx.fillStyle = '#0d0b07'; ctx.fillRect(0, 0, w, h);
    const c = Math.min(w, h) / 9;
    for (let x = 0; x < w / c; x++) for (let y = 0; y < h / c; y++) if ((x + y) % 2) { ctx.fillStyle = 'rgba(255,255,255,.03)'; ctx.fillRect(x * c, y * c, c, c); }
    const path = [[2, 5], [3, 5], [4, 5], [5, 5], [5, 4], [5, 3], [6, 3], [7, 3]];
    const shift = Math.floor(t * 2) % 2;
    path.forEach(([x, y], i) => { ctx.fillStyle = i === path.length - 1 ? GOLD_HI : `rgba(212,175,55,${0.45 + i * 0.07})`; rr(ctx, x * c + 2 + shift, y * c + 2, c - 4, c - 4, c * 0.3); ctx.fill(); });
    ctx.fillStyle = '#e53935'; ctx.beginPath(); ctx.arc(9.5 * c, 3.5 * c, c * 0.35, 0, 7); ctx.fill();
    ctx.fillStyle = GOLD_HI; ctx.shadowColor = GOLD_HI; ctx.shadowBlur = 14; ctx.beginPath(); ctx.arc(2.5 * c, 2.5 * c, c * 0.38 * (1 + Math.sin(t * 5) * 0.1), 0, 7); ctx.fill(); ctx.shadowBlur = 0;
  },
  memory(ctx, w, h, t) {
    const g = ctx.createLinearGradient(0, 0, 0, h); g.addColorStop(0, '#120d1c'); g.addColorStop(1, '#060508');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    const cw = Math.min(w / 6, h / 2.6), ch = cw * 1.3, gap = 10;
    const syms = ['👑', '', '💎', '', '🐉', '👑', '', '💎'];
    const x0 = (w - (cw * 4 + gap * 3)) / 2, y0 = (h - (ch * 2 + gap)) / 2;
    syms.forEach((s, i) => {
      const x = x0 + (i % 4) * (cw + gap), y = y0 + Math.floor(i / 4) * (ch + gap);
      const flip = i === 1 ? Math.abs(Math.cos(t * 1.5)) : 1;
      ctx.save(); ctx.translate(x + cw / 2, y + ch / 2); ctx.scale(flip, 1);
      if (s) { ctx.fillStyle = '#f4efe1'; rr(ctx, -cw / 2, -ch / 2, cw, ch, 6); ctx.fill(); ctx.font = `${cw * 0.5}px "Apple Color Emoji","Segoe UI Emoji","Noto Color Emoji",sans-serif`; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillText(s, 0, 2); }
      else { ctx.fillStyle = '#3b2a5c'; rr(ctx, -cw / 2, -ch / 2, cw, ch, 6); ctx.fill(); ctx.strokeStyle = GOLD; ctx.lineWidth = 2; ctx.stroke(); ctx.fillStyle = GOLD; ctx.font = `800 ${cw * 0.35}px Cinzel, serif`; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillText('O', 0, 2); }
      ctx.restore();
    });
  },
};

// ------------------------------------------------------------------ mounting

const FRAME_MS = 1000 / 30;  // covers move slowly, 30 fps is plenty
const items = new Map();     // canvas -> item
let raf = 0, lastFrame = 0;

/** Sizes a canvas to its box and returns the drawing state. */
function fit(canvas) {
  const dpr = Math.min(devicePixelRatio || 1, 1.5);
  const w = canvas.clientWidth || 320, h = canvas.clientHeight || 180;
  canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr);
  const ctx = canvas.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  return { ctx, w, h };
}
function redraw(it) { Object.assign(it, fit(it.canvas)); it.dirty = false; it.draw(it.ctx, it.w, it.h, it.t); }

// Covers are drawn shortly before they scroll into view and again when their box changes size.
const nearIO = new IntersectionObserver((entries) => {
  for (const e of entries) { const it = items.get(e.target); if (!it) continue; it.near = e.isIntersecting; if (it.near && it.dirty) redraw(it); }
  kick();
}, { rootMargin: '200px' });
const sizeRO = new ResizeObserver((entries) => {
  for (const e of entries) { const it = items.get(e.target); if (!it) continue; if (it.near) redraw(it); else it.dirty = true; }
});

function release(canvas) { nearIO.unobserve(canvas); sizeRO.unobserve(canvas); items.delete(canvas); }

/**
 * Draws a game's cover into a canvas. `animate`: 'hover' moves it while the pointer is on its card, 'visible' moves it
 * while it is on screen, false keeps it still. Covers never animate on touch devices or with reduced motion.
 */
export function mountThumb(canvas, id, { animate = false } = {}) {
  for (const old of items.keys()) if (!old.isConnected) release(old); // sections were rebuilt
  const draw = ART[id];
  if (!draw) return;
  const it = { canvas, draw, near: false, dirty: true, hover: false, animate: finePointer() && !reducedMotion() ? animate : false, t: 0.6 };
  items.set(canvas, it);
  if (it.animate === 'hover') {
    const card = canvas.closest('.game-card, .slide') || canvas;
    card.addEventListener('pointerenter', () => { it.hover = true; kick(); });
    card.addEventListener('pointerleave', () => { it.hover = false; });
  }
  nearIO.observe(canvas); sizeRO.observe(canvas);
}

const moving = (it) => it.near && !it.dirty && (it.animate === 'visible' ? !it.canvas.closest('[inert]') : it.hover);

/** Restarts the animation loop after something that may move became visible. */
export function kick() {
  if (raf || document.hidden || document.body.classList.contains('is-playing')) return;
  raf = requestAnimationFrame(loop);
}
function loop(now) {
  raf = 0;
  const due = now - lastFrame >= FRAME_MS - 2;
  const dt = Math.min(0.1, (now - lastFrame) / 1000);
  let any = false;
  for (const it of items.values()) {
    if (!moving(it)) continue;
    any = true;
    if (due) { it.t += dt; it.ctx.clearRect(0, 0, it.w, it.h); it.draw(it.ctx, it.w, it.h, it.t); }
  }
  if (due) lastFrame = now;
  if (any) kick();
}
document.addEventListener('visibilitychange', kick);
// Wake up when a game closes.
new MutationObserver(kick).observe(document.body, { attributes: true, attributeFilter: ['class'] });

/** Draws a single still frame of a game's cover (no animation loop). */
export function drawThumb(canvas, id, t = 0.8) {
  const draw = ART[id]; if (!draw || !canvas) return;
  const { ctx, w, h } = fit(canvas);
  draw(ctx, w, h, t);
}
