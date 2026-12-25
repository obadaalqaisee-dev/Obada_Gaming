// PBR surfaces. Photo-scanned Poly Haven materials (CC0) are used when loaded with loadSurfaces(); otherwise the
// procedural version below is generated, so every surface always exists. Each returns { map, normalMap, roughnessMap } generated from tileable noise,
// so the games ship detailed materials without large downloads. Cached per size.
import * as THREE from 'three';
import { fbm, noise2, clamp, rng } from './math.js';

let SIZE = 512, ANISO = 8;
const cache = new Map();
export function configureTextures(size, aniso) { if (size !== SIZE) clearTextures(); SIZE = size; ANISO = aniso; }
export function clearTextures() { cache.clear(); }

export function canvasTexture(w, h, draw, { srgb = true, repeat = null, mip = true } = {}) {
  const c = document.createElement('canvas'); c.width = w; c.height = h; draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c); if (srgb) t.colorSpace = THREE.SRGBColorSpace; t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = ANISO;
  if (!mip) { t.generateMipmaps = false; t.minFilter = THREE.LinearFilter; }
  if (repeat) t.repeat.set(...repeat); return t;
}

const PHOTO = new Map(), TEX = new URL('../../assets/textures/', import.meta.url).href;
/** Downloads scanned materials. Missing files are skipped: the procedural surface takes over. */
export async function loadSurfaces(names) {
  await Promise.all(names.map(async (n) => {
    if (PHOTO.has(n)) return;
    try { const [d, nor, r] = await Promise.all(['d', 'n', 'r'].map(async (m) => { const im = new Image(); im.src = `${TEX}${n}_${m}.webp`; await im.decode(); return im; })); PHOTO.set(n, { d, n: nor, r }); }
    catch { console.warn(`[textures] ${n}: using the procedural version`); }
  }));
}
/** Scanned material re-balanced to the average colour the game asks for; null when it is not loaded. */
function scan(name, avg, detail = 1) {
  const p = PHOTO.get(name); if (!p) return null; const n = SIZE >= 512 ? 1024 : 512, k = `scan:${name}:${avg.map(Math.round)}:${n}`; if (cache.has(k)) return cache.get(k);
  const map = canvasTexture(n, n, (g) => { g.drawImage(p.d, 0, 0, n, n); const im = g.getImageData(0, 0, n, n), a = im.data, m = [0, 0, 0]; for (let i = 0; i < a.length; i += 64) for (let c = 0; c < 3; c++) m[c] += a[i + c]; for (let c = 0; c < 3; c++) m[c] /= a.length / 64; const L = (m[0] + m[1] + m[2]) / 3; for (let i = 0; i < a.length; i += 4) { const l = (a[i] + a[i + 1] + a[i + 2]) / 3 / L; for (let c = 0; c < 3; c++) a[i + c] = avg[c] * (1 + ((a[i + c] / m[c]) * 0.6 + l * 0.4 - 1) * detail); } g.putImageData(im, 0, 0); });
  const flat = (im, s) => canvasTexture(s, s, (g) => g.drawImage(im, 0, 0, s, s), { srgb: false }); const res = { map, normalMap: flat(p.n, n), roughnessMap: flat(p.r, 512) }; cache.set(k, res); return res;
}
const mid = (a, b) => a.map((v, i) => (v + b[i]) / 2);

/** fn(u,v) → [height 0..1, r, g, b, roughness] with colours 0..255. */
function bake(key, fn, strength = 2, size = Math.min(SIZE, 512)) {
  const k = `${key}:${size}`; if (cache.has(k)) return cache.get(k);
  const n = size, H = new Float32Array(n * n), col = new Uint8ClampedArray(n * n * 4), rgh = new Uint8ClampedArray(n * n * 4), nor = new Uint8ClampedArray(n * n * 4);
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    const i = y * n + x, o = fn(x / n, y / n), j = i * 4; H[i] = o[0]; col[j] = o[1]; col[j + 1] = o[2]; col[j + 2] = o[3]; col[j + 3] = 255;
    rgh[j] = 255; rgh[j + 1] = o[4] * 255; rgh[j + 2] = 0; rgh[j + 3] = 255;
  }
  const s = strength * n / 256;
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    const l = H[y * n + ((x + n - 1) % n)], r = H[y * n + ((x + 1) % n)], u = H[((y + n - 1) % n) * n + x], d = H[((y + 1) % n) * n + x];
    const nx = (l - r) * s * 4, ny = (d - u) * s * 4, m = 1 / Math.hypot(nx, ny, 1), j = (y * n + x) * 4;
    nor[j] = (nx * m * 0.5 + 0.5) * 255; nor[j + 1] = (ny * m * 0.5 + 0.5) * 255; nor[j + 2] = (m * 0.5 + 0.5) * 255; nor[j + 3] = 255;
  }
  const mk = (data, srgb) => canvasTexture(n, n, (c) => c.putImageData(new ImageData(data, n, n), 0, 0), { srgb });
  const res = { map: mk(col, true), normalMap: mk(nor, false), roughnessMap: mk(rgh, false) }; cache.set(k, res); return res;
}
const mix3 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];

export const surface = {
  asphalt: (tint = 1) => scan('asphalt', [84, 81, 76].map((v) => v * tint)) || bake(`asphalt${tint}`, (u, v) => { const g = noise2(u * 256, v * 256, 256), f = fbm(u * 6, v * 6, 4, 6), c = (52 + g * 46 + f * 26) * tint; const crack = Math.abs(fbm(u * 5 + 3, v * 5, 4, 5) - 0.5) < 0.004 ? 0.55 : 1; return [g * 0.5 * crack, c * 1.08 * crack, c * 1.02 * crack, c * 0.93 * crack, clamp(0.72 + g * 0.25 - f * 0.12, 0, 1)]; }, 1.2),
  concrete: (c = [150, 146, 138]) => scan('concrete', c.map((v) => v * 0.98), 0.75) || bake(`concrete${c}`, (u, v) => { const f = fbm(u * 5, v * 5, 5, 5), g = noise2(u * 128, v * 128, 128), seam = (u * 2) % 1 < 0.008 || (v * 2) % 1 < 0.008 ? 0.6 : 1, k = (0.72 + f * 0.42 + g * 0.08) * seam; return [f * 0.4 + g * 0.1 + (seam < 1 ? -0.4 : 0), c[0] * k, c[1] * k, c[2] * k, 0.82 + g * 0.12]; }, 1.4),
  paving: (c = [142, 136, 128]) => scan('paving', c) || bake(`paving${c}`, (u, v) => { const s = 8, y = Math.floor(v * s), x = u * s + (y % 2) * 0.5, fx = x % 1, fy = (v * s) % 1, e = Math.min(fx, 1 - fx, fy, 1 - fy), id = noise2(Math.floor(x) % s * 3.7 + 9, y * 5.1), g = noise2(u * 200, v * 200, 200), gap = e < 0.04, k = gap ? 0.45 : 0.78 + id * 0.3 + g * 0.1; return [gap ? 0 : 0.6 + id * 0.1 + g * 0.05, c[0] * k, c[1] * k, c[2] * k, gap ? 1 : 0.7 + g * 0.2]; }, 1.6),
  grass: (a = [50, 78, 30], b = [92, 118, 48]) => scan('grass', mid(a, b).map((v) => v * 1.12)) || bake(`grass${a}${b}`, (u, v) => { const f = fbm(u * 8, v * 8, 4, 8), g = noise2(u * 220, v * 110, 110) * 0.6 + noise2(u * 256, v * 256, 256) * 0.4, c = mix3(a, b, clamp(f * 0.8 + g * 0.5 - 0.15, 0, 1)); const k = 0.95 + g * 0.32; return [g, c[0] * k, c[1] * k, c[2] * k, 0.92]; }, 0.7),
  sand: (a = [176, 138, 92], b = [214, 180, 130]) => scan('sand', mid(a, b)) || bake(`sand${a}`, (u, v) => { const f = fbm(u * 5, v * 5, 5, 5), w = Math.sin((v * 26 + fbm(u * 4, v * 4, 3, 4) * 5) * Math.PI * 2) * 0.5 + 0.5, g = noise2(u * 256, v * 256, 256), c = mix3(a, b, clamp(f * 0.7 + w * 0.25, 0, 1)), k = 0.86 + g * 0.18; return [w * 0.35 + g * 0.15, c[0] * k, c[1] * k, c[2] * k, 0.95]; }, 1.2),
  rock: (a = [96, 78, 62], b = [158, 128, 98]) => scan(a[0] > a[2] * 2 ? 'cliff' : 'rock', mid(a, b)) || bake(`rock${a}`, (u, v) => { const f = fbm(u * 6, v * 6, 6, 6), r = 1 - Math.abs(fbm(u * 4 + 7, v * 9, 5, 0) * 2 - 1), c = mix3(a, b, clamp(f * 1.1 - 0.1, 0, 1)), k = 0.55 + r * 0.6; return [f * 0.7 + r * 0.5, c[0] * k, c[1] * k, c[2] * k, 0.9]; }, 3),
  snow: () => scan('snow', [226, 233, 242], 0.7) || bake('snow', (u, v) => { const f = fbm(u * 6, v * 6, 5, 6), g = noise2(u * 256, v * 256, 256), c = 214 + f * 34 + g * 6; return [f * 0.7 + g * 0.08, c * 0.95, c * 0.98, c + 4, 0.68 + g * 0.25]; }, 1.4),
  brick: (c = [146, 84, 62]) => scan('brick', c) || bake(`brick${c}`, (u, v) => { const R = 16, y = Math.floor(v * R), x = u * 8 + (y % 2) * 0.5, fx = x % 1, fy = (v * R) % 1, m = fx < 0.05 || fy < 0.1, id = noise2((Math.floor(x) % 8) * 5.3 + 1, y * 3.9), g = noise2(u * 180, v * 180, 180), k = 0.62 + id * 0.45 + g * 0.15; return m ? [0, 150 + g * 30, 144 + g * 30, 134 + g * 30, 1] : [0.7 + g * 0.2, c[0] * k, c[1] * k, c[2] * k, 0.85]; }, 1.8),
  sandbag: () => bake('sandbag', (u, v) => { const y = Math.floor(v * 5), x = u * 3 + (y % 2) * 0.5, fx = (x % 1) * 2 - 1, fy = ((v * 5) % 1) * 2 - 1, d = Math.min(1, Math.abs(fx) ** 5 + Math.abs(fy) ** 3), hgt = Math.sqrt(Math.max(0, 1 - d)), id = noise2((Math.floor(x) % 3) * 4.1 + 2, y * 3.3), w = noise2(u * 256, v * 256, 256), k = (0.35 + hgt * 0.6) * (0.85 + id * 0.3) + w * 0.08; return [hgt * 0.9 + w * 0.05, 168 * k, 146 * k, 104 * k, 0.96]; }, 3),
  metal: (c = [110, 114, 120]) => bake(`metal${c}`, (u, v) => { const s = noise2(u * 4, v * 256, 0), f = fbm(u * 5, v * 5, 4, 5), rust = f > 0.62 ? clamp((f - 0.62) * 9, 0, 1) : 0, e = Math.min((u * 2) % 1, (v * 2) % 1), seam = e < 0.01 ? 0.5 : 1, b = [c[0] * (0.8 + s * 0.25), c[1] * (0.8 + s * 0.25), c[2] * (0.8 + s * 0.25)], q = mix3(b, [112, 62, 34], rust * 0.8); return [seam < 1 ? 0 : 0.5 + s * 0.05 + rust * 0.1, q[0] * seam, q[1] * seam, q[2] * seam, 0.38 + s * 0.15 + rust * 0.4]; }, 1.2),
  container: (c) => bake(`container${c}`, (u, v) => { const r = Math.sin(u * Math.PI * 2 * 16), k = clamp(r * 1.8, -1, 1), f = fbm(u * 6, v * 6, 5, 6), rust = f > 0.6 ? clamp((f - 0.6) * 8, 0, 1) : 0, q = mix3(c, [104, 60, 36], rust * 0.75), s = 0.72 + k * 0.12 + f * 0.25; return [k * 0.5 + 0.5, q[0] * s, q[1] * s, q[2] * s, 0.55 + rust * 0.35]; }, 2.2),
  plaster: (c = [196, 172, 136]) => scan('plaster', c, 0.8) || bake(`plaster${c}`, (u, v) => { const f = fbm(u * 5, v * 5, 5, 5), g = noise2(u * 160, v * 160, 160), chip = fbm(u * 4 + 5, v * 4, 4, 4) > 0.68, k = 0.74 + f * 0.36 + g * 0.06; return chip ? [0.1, 132 * k, 110 * k, 88 * k, 1] : [0.6 + g * 0.12 + f * 0.2, c[0] * k, c[1] * k, c[2] * k, 0.9]; }, 1.4),
  wood: (c = [120, 84, 50]) => scan('wood', c.map((v) => v * 1.05)) || bake(`wood${c}`, (u, v) => { const p = Math.floor(u * 6), g = fbm(u * 60 + p * 9, v * 4 + p * 3, 3), seam = (u * 6) % 1 < 0.03, k = seam ? 0.3 : 0.65 + g * 0.6 + noise2(p * 3.3, 1) * 0.15; return [seam ? 0 : 0.5 + g * 0.3, c[0] * k, c[1] * k, c[2] * k, 0.8]; }, 1.4),
  camo: (a = [70, 76, 48], b = [44, 50, 32], c = [112, 104, 72]) => bake(`camo${a}${b}`, (u, v) => { const f = fbm(u * 5, v * 5, 3, 5), g = fbm(u * 7 + 11, v * 7, 3, 7), w = noise2(u * 220, v * 220, 220), q = f > 0.56 ? b : g > 0.56 ? c : a, k = 0.85 + w * 0.25; return [w * 0.3, q[0] * k, q[1] * k, q[2] * k, 0.92]; }, 0.8),
};
export function material(s, { repeat = [1, 1], normal = 1, ...o } = {}) {
  const t = {}; for (const k of ['map', 'normalMap', 'roughnessMap']) { t[k] = s[k].clone(); t[k].repeat.set(...repeat); t[k].needsUpdate = true; }
  return new THREE.MeshStandardMaterial({ ...t, normalScale: new THREE.Vector2(normal, normal), ...o });
}

/** Building facade: colour + emissive (lit windows) + roughness. style: glass | office | stone | shop | industrial */
export function facade(style, seed = 1, base = [150, 150, 155]) {
  const key = `facade:${style}:${seed}:${base}:${SIZE}`; if (cache.has(key)) return cache.get(key);
  const W = Math.max(256, SIZE), r = rng(seed * 97 + 13), cols = { glass: 8, office: 6, stone: 5, shop: 4, industrial: 4 }[style], rows = 8, cw = W / cols, ch = W / rows;
  const lit = Array.from({ length: cols * rows }, () => (r() < 0.42 ? r.pick(['#ffd79a', '#ffe9c4', '#cfe4ff', '#ffc873']) : null)), sh = lit.map(() => r());
  const css = (k) => `rgb(${base.map((v) => clamp(v * k, 0, 255) | 0)})`;
  const rect = (i) => { const x = (i % cols) * cw, y = Math.floor(i / cols) * ch; const m = { glass: [0.03, 0.05], office: [0.12, 0.2], stone: [0.25, 0.2], shop: [0.12, 0.2], industrial: [0.18, 0.4] }[style]; return [x + cw * m[0], y + ch * m[1], cw * (1 - 2 * m[0]), ch * (1 - 1.6 * m[1])]; };
  const map = canvasTexture(W, W, (g) => {
    g.fillStyle = css(1); g.fillRect(0, 0, W, W);
    for (let i = 0; i < 900; i++) { g.fillStyle = `rgba(${r() < 0.5 ? '0,0,0' : '255,255,255'},${r() * 0.05})`; g.fillRect(r() * W, r() * W, r() * 30, r() * 40); }
    for (let y = 0; y < rows; y++) { g.fillStyle = css(0.7); g.fillRect(0, y * ch, W, ch * 0.05); }
    lit.forEach((_, i) => { const [x, y, w, h] = rect(i), gr = g.createLinearGradient(x, y, x + w, y + h), s = sh[i]; gr.addColorStop(0, `rgb(${40 + s * 40},${58 + s * 48},${78 + s * 52})`); gr.addColorStop(1, `rgb(${16 + s * 18},${24 + s * 20},${36 + s * 24})`); g.fillStyle = css(0.55); g.fillRect(x - 2, y - 2, w + 4, h + 4); g.fillStyle = gr; g.fillRect(x, y, w, h); g.fillStyle = css(0.6); if (style !== 'glass') g.fillRect(x + w / 2 - 1, y, 2, h); if (style === 'stone') { g.fillStyle = css(1.15); g.fillRect(x - 5, y + h, w + 10, 5); } });
  });
  const emissiveMap = canvasTexture(W, W, (g) => { g.fillStyle = '#000'; g.fillRect(0, 0, W, W); lit.forEach((c, i) => { if (!c) return; const [x, y, w, h] = rect(i); g.globalAlpha = 0.45 + sh[i] * 0.55; g.fillStyle = c; g.fillRect(x, y, w, h); g.globalAlpha = 0.25; g.fillStyle = '#000'; g.fillRect(x, y + h * 0.6, w * sh[i], h * 0.4); g.globalAlpha = 1; }); });
  const roughnessMap = canvasTexture(W, W, (g) => { g.fillStyle = 'rgb(0,225,0)'; g.fillRect(0, 0, W, W); g.fillStyle = 'rgb(0,28,0)'; lit.forEach((_, i) => g.fillRect(...rect(i))); }, { srgb: false });
  const res = { map, emissiveMap, roughnessMap }; cache.set(key, res); return res;
}

/** Foliage card (alpha-tested) used by instanced trees. */
export function foliage(kind = 'oak') {
  const key = `leaf:${kind}`; if (cache.has(key)) return cache.get(key);
  const t = canvasTexture(256, 256, (g, W) => {
    const r = rng(kind.length * 31 + 5); g.clearRect(0, 0, W, W);
    const tone = { oak: [[42, 68, 24], [104, 134, 48]], pine: [[22, 46, 26], [58, 92, 46]], autumn: [[128, 58, 18], [214, 138, 40]], palm: [[46, 78, 28], [120, 148, 62]] }[kind];
    if (kind === 'palm') { for (let i = 0; i < 13; i++) { const a = -Math.PI / 2 + (i / 12 - 0.5) * 4.4, L = 112; g.save(); g.translate(128, 120); for (let k = 0; k < 26; k++) { const u = k / 26, x = Math.cos(a) * L * u, y = Math.sin(a) * L * u + u * u * 74, c = mix3(...tone, r() * 0.7 + u * 0.2); g.strokeStyle = `rgb(${c.map(Math.round)})`; g.lineWidth = 2.6; for (const s of [-1, 1]) { g.beginPath(); g.moveTo(x, y); g.lineTo(x + Math.cos(a + s * 1.1) * 19 * (1 - u * 0.5), y + Math.sin(a + s * 1.1) * 14 + 10); g.stroke(); } } g.restore(); } return; }
    const n = kind === 'pine' ? 900 : 760;
    for (let i = 0; i < n; i++) { let x, y; if (kind === 'pine') { const v = r(); y = 10 + v * 236; const hw = (8 + v * 108) * (0.72 + 0.28 * ((v * 7) % 1)); x = 128 + (r() * 2 - 1) * hw; } else { const a = r() * 6.28, q = Math.sqrt(r()) * 112, b = 0.86 + 0.14 * Math.sin(a * 5); x = 128 + Math.cos(a) * q * b; y = 128 + Math.sin(a) * q * b * 0.92; }
      const light = clamp(0.25 + (1 - y / 256) * 0.55 + r() * 0.35, 0, 1), c = mix3(tone[0], tone[1], light); g.fillStyle = `rgb(${c.map(Math.round)})`; g.save(); g.translate(x, y); g.rotate(r() * 6.28); g.beginPath(); kind === 'pine' ? g.ellipse(0, 0, 9, 2.2, 0, 0, 7) : g.ellipse(0, 0, 8 + r() * 5, 4 + r() * 3, 0, 0, 7); g.fill(); g.restore(); }
  });
  cache.set(key, t); return t;
}
