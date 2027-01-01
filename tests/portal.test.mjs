// Portal foundations: saved data survives damage, the page preloads exactly the modules it needs, strings are complete.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { sanitizeState } from '../js/storage.js';
import { STRINGS, t } from '../js/i18n.js';
import { GAMES } from '../js/catalog.js';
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

test('games on their own page are complete: cover, every file they load, and sizes that match the build', () => {
  for (const g of GAMES.filter((x) => x.type === 'page')) {
    assert.ok(fs.existsSync(`assets/covers/${g.id}.webp`));
    const dir = path.dirname(g.url), html = fs.readFileSync(g.url, 'utf8');
    for (const [, f] of html.matchAll(/(?:src|href)="([^"]+)"/g)) assert.ok(fs.existsSync(path.join(dir, f)), f);
  }
  const build = fs.readFileSync('assets/wrath/build.js', 'utf8'), size = (k) => Number(build.match(new RegExp(`${k}: (\\d+)`))[1]);
  for (const k of ['pack', 'wasm']) {
    const bytes = fs.statSync(`assets/wrath/wrath.${k === 'pack' ? 'pck' : k}`).size;
    assert.equal(size(k), bytes); assert.ok(bytes < 100e6, 'GitHub refuses files over 100 MB');
  }
});

test('English and Arabic strings match and unknown keys are harmless', () => {
  assert.deepEqual(Object.keys(STRINGS.ar).sort(), Object.keys(STRINGS.en).sort());
  assert.equal(t(undefined), '');
});

test('FrameScaler lowers the resolution on slow devices only', () => {
  const run = (dt) => { let ratio = 0, now = 0; const s = new FrameScaler({ setPixelRatio: (r) => { ratio = r; } }, 2); for (let i = 0; i < 400; i++) s.tick(now += dt); return ratio; };
  assert.equal(run(16), 1); assert.equal(run(50), 0.5);
});

test('each string is defined once per language, and every key used in the code exists', () => {
  const src = fs.readFileSync('js/i18n.js', 'utf8'), cut = src.indexOf(' ar: {');
  const keys = (s) => [...s.matchAll(/'([\w]+\.[\w.]+)':/g)].map((m) => m[1]);
  const en = keys(src.slice(0, cut)), ar = keys(src.slice(cut));
  for (const l of [en, ar]) assert.deepEqual(l.filter((k, i) => l.indexOf(k) !== i), [], 'duplicate keys');
  const have = new Set(en), files = fs.readdirSync('js', { recursive: true }).filter((f) => f.endsWith('.js') && !f.includes('vendor') && f !== 'i18n.js');
  const html = fs.readFileSync('index.html', 'utf8'), used = [...html.matchAll(/data-i18n="([\w.]+)"/g)].map((m) => m[1]);
  for (const f of files) {
    const s = fs.readFileSync(`js/${f}`, 'utf8');
    used.push(...[...s.matchAll(/\bt\('([\w]+\.[\w.]+)'/g)].map((m) => m[1]));
    for (const [, prefix] of s.matchAll(/\bt\(`([\w.]+\.\w*)\$\{/g)) assert.ok(en.some((k) => k.startsWith(prefix)), `${f}: no string starts with ${prefix}`);
  }
  assert.deepEqual([...new Set(used)].filter((k) => !have.has(k)), []);
});
