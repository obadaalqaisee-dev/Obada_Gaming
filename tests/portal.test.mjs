// Portal foundations: saved data survives damage, the page preloads exactly the modules it needs, strings are complete.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { sanitizeState } from '../js/storage.js';
import { STRINGS, t } from '../js/i18n.js';
import { FrameScaler } from '../js/engine/quality.js';

test('damaged saves become a valid state instead of breaking the page', () => {
  const clean = sanitizeState(null);
  for (const bad of ['x', 5, [], { scores: null, plays: null, lastPlayed: null, tm: { best: null, stars: null }, stats: null, achievements: null, favorites: 'a', studio: 1 }]) assert.deepEqual(sanitizeState(bad), clean);
  const s = sanitizeState({
    nickname: 'Obada', xp: 420, tm: { best: { 1: 9.5, 2: 'x' }, stars: { 1: 9 }, unlocked: 2 },
    scores: { snake: [{ score: 5 }, null, { score: 'x' }, { name: 'A', score: 50, date: 7 }], orbit: 'x' },
    favorites: ['snake', 3], difficulty: { snake: 'hard', orbit: 'x' }, studio: { apex: { career: 2 } },
  });
  assert.equal(s.nickname, 'Obada'); assert.equal(s.xp, 420);
  assert.deepEqual(s.tm, { best: { 1: 9.5 }, stars: { 1: 3 }, unlocked: 2 });
  assert.deepEqual(s.scores, { snake: [{ name: 'A', score: 50, date: 7 }, { name: null, score: 5, date: 0 }] });
  assert.deepEqual(s.favorites, ['snake']); assert.deepEqual(s.difficulty, { snake: 'hard' });
  assert.deepEqual(s.studio, { apex: { career: 2 } });
  assert.deepEqual(sanitizeState(s), s, 'a valid state is unchanged');
});

test('index.html preloads exactly the static imports of app.js', () => {
  const seen = new Set();
  const visit = (file) => {
    if (seen.has(file)) return; seen.add(file);
    for (const m of fs.readFileSync(file, 'utf8').matchAll(/^(?:import|export)\b[^'"]*?from\s*'(\.[^']+)'/gm)) visit(path.posix.join(path.posix.dirname(file), m[1]));
  };
  visit('js/app.js'); seen.delete('js/app.js');
  const html = fs.readFileSync('index.html', 'utf8');
  const preloads = [...html.matchAll(/rel="modulepreload" href="([^"]+)"/g)].map((m) => m[1]);
  assert.deepEqual(preloads.sort(), [...seen].sort());
  assert.doesNotMatch(html, /fonts\.googleapis/, 'the page loads nothing from third parties');
});

test('English and Arabic strings match and unknown keys are harmless', () => {
  assert.deepEqual(Object.keys(STRINGS.ar).sort(), Object.keys(STRINGS.en).sort());
  assert.equal(t(undefined), '');
});

test('FrameScaler lowers the resolution on slow devices only', () => {
  const run = (dt) => { let ratio = 0, now = 0; const s = new FrameScaler({ setPixelRatio: (r) => { ratio = r; } }, 2); for (let i = 0; i < 400; i++) s.tick(now += dt); return ratio; };
  assert.equal(run(16), 1); assert.equal(run(50), 0.5);
});
