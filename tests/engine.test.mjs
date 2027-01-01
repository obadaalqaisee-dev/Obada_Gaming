// Shared engine logic: quality detection, adaptive resolution, settings, saves, geometry helpers, catalog + assets integrity.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { detectPreset, AdaptiveResolution, sanitizeSettings, resolveQuality, DEFAULT_SETTINGS, PRESETS } from '../js/engine/quality.js';
import { segBox, circleBox, wrapAngle, rng, fbm, turnTo } from '../js/engine/math.js';
import { GAMES } from '../js/catalog.js';
import { STRINGS } from '../js/i18n.js';

test('hardware detection scales from software rendering to high-end GPUs', () => {
  const d = (gpu, o = {}) => detectPreset({ gpu, cores: 8, memory: 8, ...o });
  assert.equal(d('ANGLE (Google, Vulkan SwiftShader)'), 'low'); assert.equal(d('Intel(R) UHD Graphics 620', { cores: 4 }), 'low'); assert.equal(d('Intel(R) Iris(R) Xe Graphics'), 'medium'); assert.equal(d('NVIDIA GeForce GTX 1660'), 'high'); assert.equal(d('NVIDIA GeForce RTX 4070'), 'ultra'); assert.equal(d('Adreno 740', { mobile: true }), 'medium'); assert.equal(d('Mali-G52', { mobile: true, cores: 4, memory: 3 }), 'low'); assert.equal(d('', { webgl2: false }), 'low');
});
test('adaptive resolution lowers under load, recovers, and respects limits', () => {
  const a = new AdaptiveResolution({ target: 55, min: 0.5 }); for (let i = 0; i < 2000; i++) a.sample(1 / 20); assert.equal(a.scale, 0.5); for (let i = 0; i < 6000; i++) a.sample(1 / 60); assert.ok(a.scale > 0.95); const b = new AdaptiveResolution(); b.enabled = false; assert.equal(b.sample(1), false); assert.equal(b.scale, 1);
});
test('settings from storage are sanitised', () => {
  assert.deepEqual(sanitizeSettings(null), DEFAULT_SETTINGS); const s = sanitizeSettings({ quality: 'insane', master: 9, sensitivity: -4, mute: 'yes', resolution: NaN, shadows: 'off', evil: 1 }); assert.equal(s.quality, 'auto'); assert.equal(s.master, 1); assert.equal(s.sensitivity, 0.2); assert.equal(s.mute, false); assert.equal(s.resolution, 1); assert.equal(s.shadows, 'off'); assert.ok(!('evil' in s));
  const q = resolveQuality({ ...DEFAULT_SETTINGS, quality: 'ultra', shadows: 'off', post: false }, 'low'); assert.equal(q.id, 'ultra'); assert.equal(q.shadows, 0); assert.equal(q.post, false); assert.ok(PRESETS.low.density < PRESETS.ultra.density);
});
test('geometry helpers', () => {
  const b = { x0: -1, x1: 1, y0: 0, y1: 2, z0: 4, z1: 6 }; assert.ok(Math.abs(segBox(0, 1, 0, 0, 0, 10, b) - 0.4) < 1e-9); assert.equal(segBox(0, 3, 0, 0, 0, 10, b), -1); const p = { x: 0.9, z: 3.8 }; assert.ok(circleBox(p, 0.5, b)); assert.ok(p.z <= 3.51); const q = { x: 0, z: 5 }; circleBox(q, 0.5, b); assert.ok(Math.abs(q.x) >= 1.49 || q.z <= 3.51 || q.z >= 6.49); assert.ok(Math.abs(wrapAngle(7) - (7 - Math.PI * 2)) < 1e-9); assert.ok(Math.abs(turnTo(3, -3, 0.1) - 3.1) < 1e-9); const r1 = rng(5), r2 = rng(5); assert.equal(r1(), r2()); for (let i = 0; i < 50; i++) { const f = fbm(i * 0.37, i * 0.11, 5); assert.ok(f >= 0 && f <= 1); }
});
test('every catalog game has strings in both languages and its module exists', () => {
  for (const g of GAMES) { for (const k of [g.titleKey, g.descKey, g.howKey, g.keysKey, g.touchKey, g.tagline, ...(g.features || []), ...g.cats.map((c) => `cat.${c}`)].filter(Boolean)) for (const l of ['en', 'ar']) assert.ok(STRINGS[l][k], `${l}:${k}`); const f = g.type === 'studio' ? `js/games3d/${g.id}/index.js` : g.type === 'arcade' ? `js/games/${g.id}.js` : g.type === 'page' ? g.url : 'js/maze-ui.js'; assert.ok(fs.existsSync(f), f); if (g.type === 'studio') { assert.ok(g.verify?.max > 0); assert.ok(fs.existsSync(`assets/covers/${g.id}.webp`), 'cover'); } }
});
test('every audio, model, texture and HDRI reference exists and is listed in the licence inventory', () => {
  const audio = fs.readFileSync('js/engine/audio.js', 'utf8'), block = audio.slice(audio.indexOf('SAMPLES = {'), audio.indexOf('};', audio.indexOf('SAMPLES = {'))); const names = [...block.matchAll(/: '([^']+)'/g)].map((m) => m[1]); assert.ok(names.length > 40); for (const n of names) assert.ok(fs.existsSync(`assets/sfx/${n}.mp3`), n); const inv = fs.readFileSync('docs/ASSETS.md', 'utf8'); for (const d of ['models', 'hdri', 'textures', 'sfx']) for (const f of fs.readdirSync(`assets/${d}`)) assert.ok(inv.includes(f), `${f} documented`);
});
test('every studio game opens with the required credit', () => { const s = fs.readFileSync('js/engine/intro.js', 'utf8'); assert.match(s, /OBADA AL QAISEE/); assert.match(s, /PRESENTS/); assert.match(fs.readFileSync('js/engine/studio.js', 'utf8'), /playIntro\(/); const sp = fs.readFileSync('js/splash.js', 'utf8'); assert.match(sp, /'OBADA'/); assert.match(sp, /'AL QAISEE'/); assert.match(sp, /'PRESENTS'/); });
