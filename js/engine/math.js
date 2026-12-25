// Small math helpers shared by simulations (no dependencies, usable in Node tests).
export const TAU = Math.PI * 2;
export const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
export const lerp = (a, b, t) => a + (b - a) * t;
export const damp = (a, b, k, dt) => a + (b - a) * (1 - Math.exp(-k * dt));
export const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a || 1e-9), 0, 1); return t * t * (3 - 2 * t); };
export const wrapAngle = (a) => { a = (a + Math.PI) % TAU; return (a < 0 ? a + TAU : a) - Math.PI; };
export const dampAngle = (a, b, k, dt) => a + wrapAngle(b - a) * (1 - Math.exp(-k * dt));
export const turnTo = (a, b, max) => a + clamp(wrapAngle(b - a), -max, max);
export const dist2 = (ax, az, bx, bz) => Math.hypot(ax - bx, az - bz);

/** Deterministic random generator (mulberry32). */
export function rng(seed = 1) {
  let a = seed >>> 0;
  const f = () => { a = (a + 0x6d2b79f5) >>> 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
  f.range = (lo, hi) => lo + f() * (hi - lo);
  f.int = (lo, hi) => Math.floor(f.range(lo, hi + 1));
  f.pick = (arr) => arr[Math.floor(f() * arr.length)];
  return f;
}

const hash = (x, y) => { let n = Math.imul(x, 374761393) + Math.imul(y, 668265263); n = Math.imul(n ^ (n >>> 13), 1274126177); return ((n ^ (n >>> 16)) >>> 0) / 4294967296; };
/** Value noise in 0..1; pass `wrap` for a tileable pattern. */
export function noise2(x, y, wrap = 0) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const w = (n) => (wrap ? ((n % wrap) + wrap) % wrap : n);
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = hash(w(xi), w(yi)), b = hash(w(xi + 1), w(yi)), c = hash(w(xi), w(yi + 1)), d = hash(w(xi + 1), w(yi + 1));
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
export function fbm(x, y, oct = 4, wrap = 0) {
  let s = 0, a = 0.5, n = 0;
  for (let i = 0; i < oct; i++) { s += a * noise2(x, y, wrap); n += a; x *= 2; y *= 2; wrap *= 2; a *= 0.5; }
  return s / n;
}

/** Segment vs axis-aligned box {x0,y0,z0,x1,y1,z1}. Returns entry fraction 0..1 or -1. */
export function segBox(ox, oy, oz, dx, dy, dz, b) {
  let t0 = 0, t1 = 1;
  for (let i = 0; i < 3; i++) {
    const o = i === 0 ? ox : i === 1 ? oy : oz, d = i === 0 ? dx : i === 1 ? dy : dz;
    const lo = i === 0 ? b.x0 : i === 1 ? b.y0 : b.z0, hi = i === 0 ? b.x1 : i === 1 ? b.y1 : b.z1;
    if (Math.abs(d) < 1e-9) { if (o < lo || o > hi) return -1; continue; }
    let a = (lo - o) / d, c = (hi - o) / d;
    if (a > c) { const t = a; a = c; c = t; }
    if (a > t0) t0 = a; if (c < t1) t1 = c;
    if (t0 > t1) return -1;
  }
  return t0;
}

/** Pushes a vertical circle (x,z,r) out of a box footprint. Mutates p; returns true on contact. */
export function circleBox(p, r, b) {
  const nx = clamp(p.x, b.x0, b.x1), nz = clamp(p.z, b.z0, b.z1);
  let dx = p.x - nx, dz = p.z - nz; const d = Math.hypot(dx, dz);
  if (d >= r) return false;
  if (d > 1e-6) { p.x = nx + (dx / d) * r; p.z = nz + (dz / d) * r; return true; }
  const l = p.x - b.x0, R = b.x1 - p.x, n = p.z - b.z0, f = b.z1 - p.z, m = Math.min(l, R, n, f);
  if (m === l) p.x = b.x0 - r; else if (m === R) p.x = b.x1 + r; else if (m === n) p.z = b.z0 - r; else p.z = b.z1 + r;
  return true;
}
