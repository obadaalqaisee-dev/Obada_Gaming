// Apex Dominion: tracks are valid, the car model behaves, AI drivers finish every mode, results are sane.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { TRACKS, buildTrack, project, pointAt } from '../js/games3d/apex/track.js';
import { CARS, createCar, stepCar, collideCars } from '../js/games3d/apex/physics.js';
import { Race, MODES, CAREER, medalTimes, getTrack } from '../js/games3d/apex/race.js';

const DRY = { mu: 1, drag: 0, slope: 0 }, run = (c, ctl, s, env = DRY) => { for (let i = 0; i < s * 60; i++) stepCar(c, { throttle: 0, brake: 0, steer: 0, hand: false, nitro: false, ...ctl }, env, 1 / 60); return c; };

for (const id of Object.keys(TRACKS)) test(`track ${id}: no kinks, no self-overlap, projection round-trips`, () => {
  const t = buildTrack(id); assert.ok(t.length > 1400, `length ${t.length}`);
  for (let i = 0; i < t.n; i++) { assert.ok(Math.abs(t.k[i]) < 1 / (t.wall + 1), `corner radius at ${i}: ${1 / Math.abs(t.k[i])}`); for (let j = i + 24; j < t.n; j++) { if (t.closed && t.n - j + i < 24) continue; assert.ok(Math.hypot(t.x[i] - t.x[j], t.z[i] - t.z[j]) > t.wall * 2 + 2, `overlap ${i}/${j}`); } }
  const p = pointAt(t, 500, 3), q = project(t, p.x, p.z); assert.ok(Math.abs(q.lat - 3) < 0.2 && Math.abs(q.s - 500) < 0.6);
});

test('car model: acceleration, top speed, braking, grip and drift', () => {
  for (const s of CARS) {
    const c = run(createCar(s), { throttle: 1 }, 40); assert.ok(Math.abs(c.fwd - s.top) < s.top * 0.12, `${s.id} top ${c.fwd.toFixed(1)} vs ${s.top}`);
    const v0 = c.fwd, z0 = c.z; run(c, { brake: 1 }, 1); assert.ok(c.fwd < v0 - 11, 'brakes work'); for (let i = 0; i < 400 && c.fwd > 1; i++) run(c, { brake: 1 }, 1 / 60); assert.ok(c.z - z0 < 260, `${s.id} stops in ${(c.z - z0).toFixed(0)} m`);
    const g = run(createCar(s), { throttle: 1 }, 4), y = g.yaw; run(g, { throttle: 0.5, steer: 1 }, 1.5); assert.ok(g.yaw > y + 0.35, `${s.id} turns left with +steer (${(g.yaw - y).toFixed(2)})`); assert.ok(Math.abs(g.slip) < 0.5, 'keeps grip in a normal corner');
    const d = run(createCar(s), { throttle: 1 }, 4); run(d, { throttle: 1, steer: 1, hand: true }, 0.8); assert.ok(Math.abs(d.slip) > 0.17, `${s.id} handbrake starts a drift (${d.slip.toFixed(2)})`); assert.ok(Object.values(d).every((v) => typeof v !== 'number' || Number.isFinite(v)));
    const r = run(createCar(s), { brake: 1 }, 3); assert.ok(r.fwd < -4, 'reverses');
  }
});
test('nitro is faster, rain has less grip', () => { const a = run(createCar(CARS[0]), { throttle: 1 }, 3), b = createCar(CARS[0]); b.nitro = 1; run(b, { throttle: 1, nitro: true }, 3); assert.ok(b.fwd > a.fwd + 2); assert.ok(b.nitro < 1); const lat = (mu) => { const c = run(createCar(CARS[2]), { throttle: 1 }, 5); run(c, { steer: 1, throttle: 0.3 }, 1, { ...DRY, mu }); return Math.abs(c.ay); }; assert.ok(lat(0.75) < lat(1)); });
test('car collisions separate and exchange momentum', () => { const a = createCar(CARS[0]), b = createCar(CARS[0]); a.vz = 20; b.z = 3.9; const h = collideCars(a, b); assert.ok(h > 10 && b.vz > 5 && a.vz < 20); });

const autopilot = (r) => r._ai(Object.assign(r.player, { skill: 0.95, mood: 1, lane: r.player.lane || 0 }), 1 / 60);
function simulate(cfg, max = 400) { const r = new Race(cfg); let t = 0, resets = 0; const o = r.reset.bind(r); r.reset = (c) => { resets++; o(c); }; while (!r.finished && t < max) { r.step(1 / 60, autopilot(r)); t += 1 / 60; } return { r, t, resets }; }
for (const [mode, track] of [['circuit', 'royal'], ['circuit', 'coast'], ['street', 'neon'], ['sprint', 'pass'], ['time', 'coast'], ['drift', 'royal']]) test(`${mode} on ${track} can be completed`, () => {
  const { r, t, resets } = simulate({ mode, track }); assert.ok(r.finished, `finished (${t.toFixed(0)} s, lap ${r.player.lap})`); assert.ok(resets <= 3, `few resets (${resets})`);
  const res = r.result(5000); assert.ok(res.score > 0 && res.score < 20000 && res.credits > 0); if (MODES[mode].rivals) { assert.equal(new Set(r.order.map((c) => c.pos)).size, r.cars.length); const spread = r.order.slice(-1)[0].prog / r.order[0].prog; assert.ok(spread > 0.75, `field stays together (${spread.toFixed(2)})`); }
});
test('rain race on hard finishes', () => { const { r } = simulate({ mode: 'circuit', track: 'coast', rain: true, difficulty: 'hard', car: 'imperator' }); assert.ok(r.finished); });
test('career events are valid and medal times are ordered', () => { for (const e of CAREER) { const t = getTrack(e.track); assert.ok(MODES[e.mode] && t && e.prize > 0); if (e.mode !== 'sprint') assert.ok(t.closed); } const m = medalTimes(getTrack('coast'), CARS[0]); assert.ok(m[0] < m[1] && m[1] < m[2]); });
test('idle player does not win and still gets a placement', () => { const r = new Race({ mode: 'circuit', track: 'royal', laps: 1 }); for (let i = 0; i < 60 * 100; i++) r.step(1 / 60, { throttle: 0, brake: 0, steer: 0 }); assert.equal(r.player.pos, r.cars.length); });
