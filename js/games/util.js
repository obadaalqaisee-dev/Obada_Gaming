// Small helpers shared by the 2D games.
export const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
export const rand = (a, b) => a + Math.random() * (b - a);
export const randInt = (a, b) => Math.floor(rand(a, b + 1));
export const pick = (arr) => arr[Math.floor(Math.random() * arr.length)];
export const GOLD = '#d4af37';
export const GOLD_HI = '#f3d36b';

export function roundRect(ctx, x, y, w, h, r) {
  const rr = Math.min(r, w / 2, h / 2);
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.arcTo(x + w, y, x + w, y + h, rr);
  ctx.arcTo(x + w, y + h, x, y + h, rr);
  ctx.arcTo(x, y + h, x, y, rr);
  ctx.arcTo(x, y, x + w, y, rr);
  ctx.closePath();
}

/** Lightweight particle system. */
export class Particles {
  constructor() { this.list = []; }
  burst(x, y, color, n = 14, speed = 160, life = 0.6, size = 3) {
    for (let i = 0; i < n; i++) {
      const a = Math.random() * Math.PI * 2, s = speed * (0.3 + Math.random() * 0.7);
      this.list.push({ x, y, vx: Math.cos(a) * s, vy: Math.sin(a) * s, life, max: life, color, size: size * (0.6 + Math.random() * 0.8) });
    }
  }
  update(dt, gravity = 0) {
    for (const p of this.list) { p.life -= dt; p.x += p.vx * dt; p.y += p.vy * dt; p.vy += gravity * dt; p.vx *= 0.98; p.vy *= 0.98; }
    this.list = this.list.filter((p) => p.life > 0);
  }
  render(ctx, ox = 0, oy = 0) {
    for (const p of this.list) {
      ctx.globalAlpha = Math.max(0, p.life / p.max);
      ctx.fillStyle = p.color;
      ctx.fillRect(p.x + ox - p.size / 2, p.y + oy - p.size / 2, p.size, p.size);
    }
    ctx.globalAlpha = 1;
  }
  clear() { this.list.length = 0; }
}

/** Floating score text ("+50"). */
export class Floaters {
  constructor() { this.list = []; }
  add(x, y, text, color = GOLD_HI) { this.list.push({ x, y, text, color, life: 0.9 }); }
  update(dt) { for (const f of this.list) { f.life -= dt; f.y -= 40 * dt; } this.list = this.list.filter((f) => f.life > 0); }
  render(ctx, font = 'bold 16px Orbitron, sans-serif', ox = 0, oy = 0) {
    ctx.font = font; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    for (const f of this.list) {
      ctx.globalAlpha = Math.min(1, f.life * 2);
      ctx.fillStyle = '#000'; ctx.fillText(f.text, f.x + ox + 1, f.y + oy + 1);
      ctx.fillStyle = f.color; ctx.fillText(f.text, f.x + ox, f.y + oy);
    }
    ctx.globalAlpha = 1;
  }
  clear() { this.list.length = 0; }
}

export function darkBackdrop(ctx, w, h, top = '#0d0b07', bottom = '#050505') {
  const g = ctx.createLinearGradient(0, 0, 0, h);
  g.addColorStop(0, top); g.addColorStop(1, bottom);
  ctx.fillStyle = g; ctx.fillRect(-20, -20, w + 40, h + 40);
}
