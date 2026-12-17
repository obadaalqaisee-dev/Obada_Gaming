// Smoke test: every 2D game runs for a while with random input without throwing, keeps a sane score,
// and can be reset. Uses a no-op canvas context so it runs in plain Node.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { GAMES } from '../js/catalog.js';

globalThis.navigator ??= {};

function fakeCtx() {
  const gradient = { addColorStop() {} };
  return new Proxy({}, {
    get(target, prop) {
      if (prop in target) return target[prop];
      if (prop === 'createLinearGradient' || prop === 'createRadialGradient') return () => gradient;
      if (prop === 'measureText') return () => ({ width: 10 });
      return () => {};
    },
    set(target, prop, value) { target[prop] = value; return true; },
  });
}

function fakeApi(w, h, touch, difficulty = 'normal') {
  const held = new Set();
  let score = 0, over = 0;
  return {
    api: {
      w, h, touch, lang: 'en', difficulty, dm: { easy: 0.75, normal: 1, hard: 1.35 }[difficulty],
      safe: { top: 76, bottom: touch ? 200 : 16, left: 12, right: 12 },
      t: (k, v) => k + (v ? JSON.stringify(v) : ''),
      sfx: new Proxy({}, { get: () => () => {} }),
      held: (a) => held.has(a),
      axis: () => ({ x: (held.has('right') ? 1 : 0) - (held.has('left') ? 1 : 0), y: (held.has('down') ? 1 : 0) - (held.has('up') ? 1 : 0) }),
      setScore(n) { score = n; }, addScore(n) { score += n; }, get score() { return score; },
      setInfo() {}, toast() {}, shake() {}, vibrate() {},
      over() { over++; },
    },
    held,
    get score() { return score; },
    get overs() { return over; },
  };
}

const ACTIONS = ['up', 'down', 'left', 'right', 'action'];

for (const g of GAMES.filter((x) => x.type === 'arcade' && !x.three)) {
  for (const [w, h, touch, diff] of [[1280, 800, false, 'normal'], [390, 844, true, 'easy'], [1024, 768, false, 'hard']]) {
    test(`${g.id} runs (${w}x${h}, ${diff})`, async () => {
      const mod = await import(`../js/games/${g.id}.js`);
      const harness = fakeApi(w, h, touch, diff);
      const game = mod.default.create(harness.api);
      game.resize?.(w, h);
      game.reset();
      const ctx = fakeCtx();
      let seed = 1;
      const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
      for (let frame = 0; frame < 60 * 40; frame++) {
        if (frame % 9 === 0) {
          const a = ACTIONS[Math.floor(rnd() * ACTIONS.length)];
          if (rnd() < 0.5) { harness.held.add(a); game.onPress?.(a); } else harness.held.delete(a);
        }
        if (frame % 23 === 0) game.onPointer?.('down', rnd() * w, rnd() * h);
        if (frame % 23 === 3) game.onPointer?.('up', rnd() * w, rnd() * h);
        game.update(1 / 60);
        game.render(ctx);
        if (harness.overs) { game.reset(); }
        assert.ok(Number.isFinite(harness.score) && harness.score >= 0, 'score is a finite number');
      }
      game.resize?.(h, w); // rotate
      game.update(1 / 60); game.render(ctx);
    });
  }
}
