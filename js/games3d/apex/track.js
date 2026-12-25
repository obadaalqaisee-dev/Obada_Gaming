// Track data and geometry math (no rendering): spline sampling, Frenet projection, racing line, speed profile.
import { clamp, lerp, wrapAngle } from '../../engine/math.js';

const STEP = 4; // metres between samples
// points: [x, z, height]
export const TRACKS = {
  coast: { closed: true, width: 14, shoulder: 4.5, theme: 'coast', time: 'day',
    pts: [[0, 0, 4], [150, 6, 4], [300, 30, 6], [420, 96, 10], [452, 220, 16], [390, 318, 22], [280, 344, 27], [214, 420, 31], [130, 500, 30], [4, 494, 25], [-70, 408, 20], [-46, 296, 16], [-120, 216, 13], [-236, 238, 12], [-344, 196, 11], [-362, 92, 8], [-280, 18, 5], [-140, 0, 4]] },
  neon: { closed: true, width: 15, shoulder: 3, theme: 'city', time: 'night',
    pts: [[0, 0, 0], [130, 0, 0], [262, 0, 0], [318, 22, 0], [336, 78, 0], [336, 170, 1], [336, 262, 2], [310, 316, 3], [250, 332, 3], [176, 332, 3], [122, 312, 3], [104, 258, 2], [100, 206, 1], [66, 168, 0], [6, 160, 0], [-54, 172, 0], [-88, 212, 0], [-98, 270, 0], [-128, 316, 0], [-186, 326, 0], [-232, 296, 0], [-244, 236, 0], [-244, 130, 0], [-240, 60, 0], [-212, 14, 0], [-150, 0, 0]] },
  pass: { closed: false, width: 13, shoulder: 3.5, theme: 'canyon', time: 'sunset',
    pts: [[0, 0, 92], [0, 130, 90], [40, 260, 84], [150, 340, 78], [280, 350, 71], [380, 430, 64], [390, 560, 58], [300, 650, 52], [170, 670, 47], [90, 760, 41], [120, 880, 36], [240, 940, 31], [380, 930, 27], [500, 990, 22], [540, 1120, 17], [470, 1230, 13], [340, 1270, 10], [210, 1310, 8], [150, 1430, 6], [190, 1560, 4], [320, 1630, 3], [470, 1640, 2], [640, 1640, 2]] },
  royal: { closed: true, width: 15, shoulder: 6, theme: 'circuit', time: 'morning',
    pts: [[0, 0, 3], [160, 0, 3], [310, 4, 3], [400, 44, 4], [420, 126, 6], [360, 178, 8], [280, 176, 9], [226, 220, 10], [250, 296, 11], [330, 334, 11], [356, 412, 10], [290, 470, 8], [190, 456, 7], [130, 386, 7], [92, 296, 8], [20, 262, 9], [-50, 304, 9], [-92, 386, 7], [-180, 420, 5], [-262, 370, 4], [-280, 274, 4], [-226, 200, 4], [-236, 116, 4], [-218, 36, 3], [-130, 2, 3]] },
};

const cr = (a, b, c, d, t) => 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t);

export function buildTrack(id) {
  const def = TRACKS[id], P = def.pts, n = P.length, closed = def.closed, at = (i) => (closed ? P[(i + n) % n] : P[clamp(i, 0, n - 1)]);
  const dense = []; const segs = closed ? n : n - 1; for (let i = 0; i < segs; i++) for (let k = 0; k < 40; k++) dense.push([0, 1, 2].map((c) => cr(at(i - 1)[c], at(i)[c], at(i + 1)[c], at(i + 2)[c], k / 40))); if (!closed) dense.push(P[n - 1].slice()); else dense.push(dense[0]);
  const L = [0]; for (let i = 1; i < dense.length; i++) L.push(L[i - 1] + Math.hypot(dense[i][0] - dense[i - 1][0], dense[i][1] - dense[i - 1][1])); const total = L[L.length - 1], N = Math.round(total / STEP), step = total / N, count = closed ? N : N + 1;
  const t = { id, ...def, half: def.width / 2, wall: def.width / 2 + def.shoulder, n: count, step, length: total, x: new Float64Array(count), y: new Float64Array(count), z: new Float64Array(count), tx: new Float64Array(count), tz: new Float64Array(count), k: new Float64Array(count), hd: new Float64Array(count), line: new Float64Array(count), v: new Float64Array(count), bank: new Float64Array(count) };
  let j = 0; for (let i = 0; i < count; i++) { const s = Math.min(i * step, total); while (j < L.length - 2 && L[j + 1] < s) j++; const f = (s - L[j]) / (L[j + 1] - L[j] || 1); t.x[i] = lerp(dense[j][0], dense[j + 1][0], f); t.z[i] = lerp(dense[j][1], dense[j + 1][1], f); t.y[i] = lerp(dense[j][2], dense[j + 1][2], f); }
  const w = t.w = (i) => (closed ? ((i % count) + count) % count : clamp(i, 0, count - 1));
  for (let i = 0; i < count; i++) { const a = w(i - 1), b = w(i + 1), dx = t.x[b] - t.x[a], dz = t.z[b] - t.z[a], l = Math.hypot(dx, dz); t.tx[i] = dx / l; t.tz[i] = dz / l; t.hd[i] = Math.atan2(dx, dz); }
  const raw = new Float64Array(count); for (let i = 0; i < count; i++) raw[i] = wrapAngle(t.hd[w(i + 2)] - t.hd[w(i - 2)]) / (4 * step); for (let i = 0; i < count; i++) { let s = 0; for (let q = -3; q <= 3; q++) s += raw[w(i + q)]; t.k[i] = s / 7; t.bank[i] = def.theme === 'city' ? 0 : clamp(t.k[i] * 5, -0.1, 0.1); }
  racingLine(t); return t;
}

/** Lateral axis (+ = left of travel) at sample i is (tz, -tx). */
export const leftOf = (t, i) => [t.tz[i], -t.tx[i]];

/** Minimises curvature by relaxing lateral offsets inside the road. */
function racingLine(t) {
  const lim = t.half - 1.7, o = t.line, px = (i) => t.x[i] + t.tz[i] * o[i], pz = (i) => t.z[i] - t.tx[i] * o[i];
  for (const g of [12, 6, 3, 1]) for (let it = 0; it < 90; it++) for (let i = 0; i < t.n; i++) { if (!t.closed && (i < g || i >= t.n - g)) continue; const a = t.w(i - g), b = t.w(i + g), mx = (px(a) + px(b)) / 2 - t.x[i], mz = (pz(a) + pz(b)) / 2 - t.z[i]; o[i] = clamp(lerp(o[i], mx * t.tz[i] - mz * t.tx[i], 0.5), -lim, lim); }
  const kl = t.kl = new Float64Array(t.n); for (let i = 0; i < t.n; i++) { const a = t.w(i - 3), b = t.w(i + 3), h1 = Math.atan2(px(i) - px(a), pz(i) - pz(a)), h2 = Math.atan2(px(b) - px(i), pz(b) - pz(i)); kl[i] = wrapAngle(h2 - h1) / (3 * t.step); }
}

/** Corner-limited speed for every sample given grip / braking / acceleration (m/s²). */
export function speedProfile(t, { grip = 14, brake = 16, top = 80 } = {}) {
  const v = new Float64Array(t.n); for (let i = 0; i < t.n; i++) { let k = 0; for (let q = -2; q <= 2; q++) k = Math.max(k, Math.abs(t.kl[t.w(i + q)])); v[i] = Math.min(top, Math.sqrt(grip / Math.max(k, 1e-4))); }
  for (let pass = 0; pass < 2; pass++) for (let i = t.n - 1; i >= 0; i--) { if (!t.closed && i === t.n - 1) continue; const nx = v[t.w(i + 1)]; v[i] = Math.min(v[i], Math.sqrt(nx * nx + 2 * brake * t.step)); }
  return v;
}

/** Projects a position on the track, starting from a hint index. → { i, f, lat, y, s } */
export function project(t, x, z, hint = -1, out = {}) {
  let best = -1, bd = 1e18; const test = (i) => { const dx = x - t.x[i], dz = z - t.z[i], d = dx * dx + dz * dz; if (d < bd) { bd = d; best = i; } };
  if (hint >= 0) for (let q = -14; q <= 14; q++) test(t.w(hint + q)); else for (let i = 0; i < t.n; i++) test(i);
  const dx = x - t.x[best], dz = z - t.z[best], along = clamp((dx * t.tx[best] + dz * t.tz[best]) / t.step, -1, 1), o = t.w(best + (along >= 0 ? 1 : -1)), f = Math.abs(along);
  out.i = best; out.f = along; out.lat = dx * t.tz[best] - dz * t.tx[best]; out.y = lerp(t.y[best], t.y[o], f); out.slope = ((t.y[t.w(best + 1)] - t.y[t.w(best - 1)]) / (2 * t.step)); out.hd = t.hd[best] + wrapAngle(t.hd[o] - t.hd[best]) * f; out.s = (best + along) * t.step; out.dist = Math.sqrt(bd); return out;
}
/** World position for arc-length s and lateral offset. */
export function pointAt(t, s, lat = 0, out = {}) {
  let u = s / t.step; if (t.closed) u = ((u % t.n) + t.n) % t.n; else u = clamp(u, 0, t.n - 1.001); const i = Math.floor(u), f = u - i, j = t.w(i + 1), tx = lerp(t.tx[i], t.tx[j], f), tz = lerp(t.tz[i], t.tz[j], f);
  out.x = lerp(t.x[i], t.x[j], f) + tz * lat; out.z = lerp(t.z[i], t.z[j], f) - tx * lat; out.y = lerp(t.y[i], t.y[j], f); out.hd = t.hd[i] + wrapAngle(t.hd[j] - t.hd[i]) * f; out.i = i; return out;
}
