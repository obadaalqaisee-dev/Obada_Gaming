// Race simulation (pure): grid, AI drivers, traffic, laps, positions, drift scoring, results. Rendering only reads it.
import { clamp, damp, wrapAngle, rng } from '../../engine/math.js';
import { buildTrack, project, pointAt, speedProfile } from './track.js';
import { CARS, carById, createCar, stepCar, collideCars } from './physics.js';

export const MODES = { circuit: { laps: 3, rivals: 7 }, street: { laps: 2, rivals: 5, traffic: 9 }, sprint: { laps: 1, rivals: 7 }, time: { laps: 3, rivals: 0 }, drift: { laps: 2, rivals: 0 } };
export const NAMES = ['K. Haddad', 'R. Varga', 'M. Okoro', 'J. Lindqvist', 'S. Tanaka', 'L. Moreau', 'A. Petrov', 'D. Costa'];
/** Championship: finish on the podium / win a medal to unlock the next event. */
export const CAREER = [
  { mode: 'circuit', track: 'royal', time: 'day', laps: 2, prize: 6000 }, { mode: 'time', track: 'coast', time: 'day', prize: 5000 }, { mode: 'drift', track: 'royal', time: 'sunset', prize: 6000 }, { mode: 'street', track: 'neon', time: 'night', prize: 9000 },
  { mode: 'sprint', track: 'pass', time: 'sunset', prize: 10000 }, { mode: 'circuit', track: 'coast', time: 'overcast', rain: true, prize: 12000 }, { mode: 'drift', track: 'neon', time: 'night', rain: true, prize: 11000 }, { mode: 'time', track: 'royal', time: 'morning', prize: 11000 }, { mode: 'street', track: 'neon', time: 'night', rain: true, laps: 3, prize: 16000 }, { mode: 'circuit', track: 'coast', time: 'sunset', laps: 4, prize: 25000 },
];
const SKILL = { easy: 0.86, normal: 0.94, hard: 1.01 };
export const DRIFT_GOALS = { easy: [6000, 12000, 20000], normal: [10000, 18000, 30000], hard: [14000, 26000, 42000] };
const cache = new Map();
export const getTrack = (id) => { if (!cache.has(id)) cache.set(id, buildTrack(id)); return cache.get(id); };

/** Medal times (gold, silver, bronze) from the ideal speed profile of the chosen car. */
export function medalTimes(track, spec, laps = 1) { const v = speedProfile(track, { grip: spec.grip * 0.96, brake: 15, top: spec.top * 0.95 }); let t = 0; for (const s of v) t += track.step / s; return [1.09, 1.17, 1.32].map((k) => (t * k + 2 / laps)); }

export class Race {
  constructor({ mode = 'circuit', track = 'royal', car = 'falco', difficulty = 'normal', rain = false, laps = 0, seed = 7 } = {}) {
    this.mode = mode; this.track = getTrack(track); this.rain = rain; this.difficulty = difficulty; this.rand = rng(seed); const M = MODES[mode]; this.laps = this.track.closed ? laps || M.laps : 1; this.mu = rain ? 0.8 : 1; this.time = 0; this.countdown = 3.999; this.started = false; this.finished = false; this.events = []; this.pickEnd = this.track.closed ? this.track.length : this.track.length - 60;
    const mine = carById(car); this.cars = []; const rivals = M.rivals, gridSlot = rivals; // player starts last
    for (let i = 0; i < rivals; i++) { const sp = CARS[(i * 5 + CARS.indexOf(mine) + 1) % CARS.length]; this._add({ ...sp, power: mine.power * 0.9 + sp.power * 0.1, top: mine.top * 0.9 + sp.top * 0.1, grip: mine.grip * 0.9 + sp.grip * 0.1, accel: mine.accel * 0.9 + sp.accel * 0.1 }, i, { ai: true, name: NAMES[i % NAMES.length], skill: SKILL[difficulty] * (0.955 + this.rand() * 0.06), color: sp.colors[(i * 5 + 1) % sp.colors.length], lane: 0, mood: this.rand() * 6 }); }
    this.player = this._add(mine, gridSlot, { player: true, name: 'YOU', color: mine.colors[0] });
    this.traffic = []; for (let i = 0; i < (M.traffic || 0); i++) { const s = this.track.length * (i + 1.4) / (M.traffic + 1), lane = i % 2 ? 1 : -1; const t = { s, lane: lane * 3.6, speed: 13 + this.rand() * 4, type: ['sedan', 'van', 'suv'][i % 3], mass: i % 3 ? 1.6 : 1.1, vx: 0, vz: 0, r: 0, yaw: 0, off: 0, spin: 0 }; this._placeTraffic(t, 0); this.traffic.push(t); }
    this.drift = { total: 0, cur: 0, mult: 1, t: 0, idle: 0, best: 0 }; this.best = Infinity; this.lapTimes = []; this.ghost = []; this.medals = mode === 'time' ? medalTimes(this.track, mine) : null; this._rank();
  }
  _add(spec, slot, extra) { const c = Object.assign(createCar(spec), extra), row = Math.floor(slot / 2), s = (this.track.closed ? -10 : 74) - row * 9 - (slot % 2) * 4.5, p = pointAt(this.track, s, slot % 2 ? -3.2 : 3.2); c.x = p.x; c.z = p.z; c.y = p.y; c.yaw = p.hd; c.pr = project(this.track, c.x, c.z); c.lap = this.track.closed ? -1 : 0; c.lastI = c.pr.i; c.prog = 0; c.done = false; c.time = 0; c.lapStart = 0; c.air = 0; c.wrong = 0; c.stuck = 0; c.vp = speedProfile(this.track, { grip: spec.grip * this.mu * 0.94, brake: 13.5 * this.mu, top: spec.top }); this.cars.push(c); this._prog(c); return c; }
  _prog(c) { c.prog = c.lap * this.track.length + (c.pr.i + c.pr.f) * this.track.step; }
  emit(type, data = {}) { this.events.push({ type, ...data }); }

  step(dt, ctl) {
    this.events.length = 0; if (this.countdown > 0) { const a = Math.ceil(this.countdown); this.countdown -= dt; const b = Math.ceil(this.countdown); if (b !== a) this.emit(b > 0 ? 'count' : 'go', { n: b }); if (this.countdown > 0) { for (const c of this.cars) { const th = c.player ? ctl.throttle : 0.5 + 0.3 * Math.sin(this.countdown * 9 + c.mood); c.rpm = damp(c.rpm, 0.15 + th * 0.7, 9, dt); c.load = th; } return; } this.started = true; }
    this.time += dt; for (const c of this.cars) this._car(c, c.player && !c.done ? ctl : this._ai(c, dt), dt);
    for (let i = 0; i < this.cars.length; i++) for (let j = i + 1; j < this.cars.length; j++) { const a = this.cars[i], b = this.cars[j], h = collideCars(a, b); if (h > 1.5) { if (a.player || b.player) this.emit('hit', { v: h, x: (a.x + b.x) / 2, y: a.y + 0.6, z: (a.z + b.z) / 2, car: true }); a.damage = Math.min(1, a.damage + h * 0.002); b.damage = Math.min(1, b.damage + h * 0.002); } }
    for (const t of this.traffic) this._traffic(t, dt); this._rank(); if (this.mode === 'drift') this._drift(dt);
    const p = this.player; if (this.mode === 'time' && !p.done) { if ((this._gt = (this._gt || 0) + dt) > 0.1) { this._gt = 0; (this.rec ||= []).push([p.x, p.y, p.z, p.yaw]); } }
  }

  _car(c, ctl, dt) {
    const T = this.track, lat = Math.abs(c.pr.lat), off = lat > T.half + 0.6; c.off = off; const slope = c.pr.slope * Math.cos(wrapAngle(c.yaw - c.pr.hd)); stepCar(c, ctl, { mu: this.mu * (off ? 0.62 : 1), drag: off ? 0.42 : 0, slope }, dt); project(T, c.x, c.z, c.pr.i, c.pr);
    const lim = T.wall - 0.95; if (Math.abs(c.pr.lat) > lim) { const s = Math.sign(c.pr.lat), i = c.pr.i, nx = T.tz[i] * s, nz = -T.tx[i] * s, o = Math.abs(c.pr.lat) - lim; c.x -= nx * o; c.z -= nz * o; const vn = c.vx * nx + c.vz * nz; if (vn > 0) { c.vx -= nx * vn * 1.35; c.vz -= nz * vn * 1.35; const f = 1 - Math.min(0.2, vn * 0.016) - dt * 0.3; c.vx *= f; c.vz *= f; const want = wrapAngle(c.pr.hd - c.yaw); if (Math.abs(want) < 1.6) c.r += clamp(want, -1, 1) * Math.min(vn, 8) * 0.24; if (vn > 1.2) { c.damage = Math.min(1, c.damage + vn * 0.0035); c.scrape = 0.15; if (c.player) this.emit('hit', { v: vn, x: c.x + nx, y: c.y + 0.5, z: c.z + nz }); } } }
    c.scrape = Math.max(0, (c.scrape || 0) - dt); c.y = c.pr.y; // laps: crossing sample 0 in the right direction
    const n = T.n, d = c.pr.i - c.lastI; if (T.closed) { if (d < -n / 2) { c.lap++; this._lapDone(c); } else if (d > n / 2) c.lap--; } c.lastI = c.pr.i; this._prog(c); if (!T.closed && !c.done && c.prog >= this.pickEnd) this._finish(c);
    const facing = Math.cos(wrapAngle(c.yaw - c.pr.hd)); c.wrong = c.fwd > 4 && facing < -0.3 ? c.wrong + dt : 0; if (Math.abs(c.slip) < 0.12 && c.speed > 12 && !c.boosting) c.nitro = Math.min(1, c.nitro + dt * 0.012); if (Math.abs(c.slip) > 0.16 && c.speed > 11 && !off) c.nitro = Math.min(1, c.nitro + dt * 0.12);
    // Slipstream
    if (c.speed > 25) for (const o of this.cars) if (o !== c) { const dx = o.x - c.x, dz = o.z - c.z, al = dx * Math.sin(c.yaw) + dz * Math.cos(c.yaw), la = Math.abs(dx * Math.cos(c.yaw) - dz * Math.sin(c.yaw)); if (al > 4 && al < 24 && la < 1.6) { c.vx += Math.sin(c.yaw) * 1.5 * dt; c.vz += Math.cos(c.yaw) * 1.5 * dt; c.draft = 0.2; } } c.draft = Math.max(0, (c.draft || 0) - dt);
  }
  _lapDone(c) {
    if (c.lap <= 0) { c.lapStart = this.time; return; } if (c.lap <= (c.maxLap || 0)) return; c.maxLap = c.lap; const lt = this.time - c.lapStart; c.lapStart = this.time; c.bestLap = Math.min(c.bestLap || 1e9, lt);
    if (c.player && !c.done) { this.lapTimes.push(lt); if (lt < this.best) { this.best = lt; if (this.rec) this.ghost = this.rec; } this.rec = []; this.emit('lap', { t: lt, lap: c.lap, left: this.laps - c.lap }); }
    if (c.lap >= this.laps && !c.done) this._finish(c);
  }
  _finish(c) { c.done = true; c.time = this.time; c.place = this.cars.filter((o) => o.done).length; if (c.player) { this._bank(); this.finished = true; this.emit('finish', { place: c.place }); } }
  _rank() { const l = [...this.cars].sort((a, b) => (a.done && b.done ? a.time - b.time : a.done ? -1 : b.done ? 1 : b.prog - a.prog)); l.forEach((c, i) => { c.pos = i + 1; }); this.order = l; }

  _ai(c, dt) {
    const T = this.track, i = c.pr.i, look = 7 + c.speed * 0.42, li = Math.round(look / T.step), lineAt = T.line[T.w(i + li)]; let want = 0;
    // Avoid: pick the side with more room around the nearest obstacle ahead
    const obs = (o, r) => { const dx = o.x - c.x, dz = o.z - c.z, al = dx * Math.sin(c.yaw) + dz * Math.cos(c.yaw), la = dx * Math.cos(c.yaw) - dz * Math.sin(c.yaw); if (al < -3 || al > r || Math.abs(la) > 3) return; const rel = c.speed - Math.hypot(o.vx, o.vz); if (al > 3 && rel < -1) return; const my = c.pr.lat, side = la > 0 ? -1 : 1, room = side > 0 ? T.half - my : T.half + my; want += (room > 2.6 ? side : -side) * (1 - Math.max(0, al) / r) * 3.4; if (al > 0 && al < 7 && Math.abs(la) < 1.5 && rel > 2) c.liftT = 0.12; };
    for (const o of this.cars) if (o !== c) obs(o, 16); for (const o of this.traffic) obs(o, 38);
    c.lane = damp(c.lane, clamp(want, -5, 5), 3.5, dt); const wob = Math.sin(this.time * 0.35 + c.mood) * 0.5, lat = clamp(lineAt + c.lane + wob, -T.half + 1.4, T.half - 1.4), p = pointAt(T, (i + li) * T.step, lat, (c._p ||= {})), err = wrapAngle(Math.atan2(p.x - c.x, p.z - c.z) - c.yaw);
    // Rubber band: small, symmetrical, off on hard
    const gap = this.player.prog - c.prog, band = this.difficulty === 'hard' ? 0 : clamp(gap / 900, -0.055, 0.05), sk = (c.done ? 0.6 : c.skill) + band; let v = Math.min(c.vp[T.w(i + 1)], c.vp[T.w(i + Math.round(c.speed * 0.12 / T.step) + 1)]) * sk; c.liftT = Math.max(0, (c.liftT || 0) - dt);
    let throttle = clamp((v - c.speed) * 0.6, 0, 1), brake = clamp((c.speed - v - 0.8) * 0.3, 0, 1); if (c.liftT > 0) { throttle = 0; brake = Math.max(brake, 0.35); }
    if (c.speed < 2 && !c.done) c.stuck += dt; else c.stuck = Math.max(0, c.stuck - dt * 2); if (c.stuck > 1.6) { this.reset(c); c.stuck = 0; } if (Math.abs(err) > 1.4) { throttle = 0.4; brake = 0; }
    const straight = Math.abs(T.kl[T.w(i + li)]) < 0.0025 && Math.abs(err) < 0.06; return { throttle, brake, steer: clamp(err * 3.1 - c.r * 0.12, -1, 1), hand: false, nitro: straight && c.nitro > 0.35 && c.skill > 0.9 && gap > -40 && c.speed < v - 4 };
  }
  _placeTraffic(t) { const p = pointAt(this.track, t.s, t.lane + t.off, (t._p ||= {})); t.x = p.x; t.y = p.y; t.z = p.z; t.yaw = p.hd + t.spin; }
  _traffic(t, dt) { const ox = t.x, oz = t.z; const nose = Math.sin(t.yaw), nz = Math.cos(t.yaw); let block = false; for (const c of this.cars) { const dx = c.x - t.x, dz = c.z - t.z, al = dx * nose + dz * nz; if (al > 0 && al < 9 && Math.abs(dx * nz - dz * nose) < 1.8 && c.speed < t.speed) block = true; } t.cur = damp(t.cur ?? t.speed, block ? 0 : t.speed, 2, dt); t.s += t.cur * dt; t.off = damp(t.off, 0, 0.5, dt); t.spin = damp(t.spin, 0, 1, dt); this._placeTraffic(t); t.vx = (t.x - ox) / dt; t.vz = (t.z - oz) / dt; const bx = t.x, bz = t.z; for (const c of this.cars) { const h = collideCars(c, t); if (h > 1.5) { const lx = t.x - bx, lz = t.z - bz; t.off = clamp(t.off + lx * Math.cos(t.yaw) - lz * Math.sin(t.yaw), -3, 3); t.spin = clamp(t.spin + (this.rand() - 0.5) * h * 0.05, -0.5, 0.5); t.cur *= 0.6; c.damage = Math.min(1, c.damage + h * 0.003); if (c.player) this.emit('hit', { v: h, x: (c.x + t.x) / 2, y: c.y + 0.6, z: (c.z + t.z) / 2, car: true }); } } }
  _drift(dt) {
    const c = this.player, D = this.drift; if (c.done) return; const a = Math.abs(c.slip), on = a > 0.17 && a < 1.4 && c.speed > 10 && !c.off && c.fwd > 0;
    if (c.scrape > 0 && D.cur > 0) { this.emit('driftlost', { n: D.cur }); D.cur = 0; D.mult = 1; D.t = 0; return; }
    if (on) { D.cur += a * c.speed * dt * 26 * D.mult; D.t += dt; D.idle = 0; D.mult = Math.min(5, 1 + Math.floor(D.t / 2.2)); } else if (D.cur > 0 && (D.idle += dt) > 1.1) this._bank();
  }
  _bank() { const D = this.drift; if (D.cur > 0) { D.total += D.cur; D.best = Math.max(D.best, D.cur); this.emit('drift', { n: Math.round(D.cur), mult: D.mult }); } D.cur = 0; D.mult = 1; D.t = 0; D.idle = 0; }
  reset(c) { const T = this.track, p = pointAt(T, (c.pr.i + 1) * T.step, 0); c.x = p.x; c.z = p.z; c.y = p.y; c.yaw = p.hd; c.vx = Math.sin(p.hd) * 6; c.vz = Math.cos(p.hd) * 6; c.r = 0; c.steer = 0; project(T, c.x, c.z, c.pr.i, c.pr); }

  /** Final evaluation: medal 1–3 (0 = none), prize and score. */
  result(prize = 4000) {
    const p = this.player; let medal = 0, base = 0; if (this.mode === 'time') { const i = this.medals.findIndex((m) => this.best <= m); medal = i < 0 ? 0 : i + 1; base = medal ? 5200 - medal * 1200 : 500; } else if (this.mode === 'drift') { const g = DRIFT_GOALS[this.difficulty], n = g.filter((x) => this.drift.total >= x).length; medal = n ? 4 - n : 0; base = Math.min(9000, this.drift.total / 4); } else { medal = p.pos <= 3 ? p.pos : 0; base = Math.max(300, 5200 - (p.pos - 1) * 750); }
    const clean = Math.round((1 - p.damage) * 1200); return { medal, win: medal > 0, credits: Math.round(prize * ([0.2, 1, 0.65, 0.4][medal]) / 100) * 100, score: Math.round(base + clean + (this.lapTimes.length + (this.track.closed ? 0 : 2)) * 250), clean };
  }
}
