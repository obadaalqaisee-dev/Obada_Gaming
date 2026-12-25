// Vehicle dynamics (pure): bicycle model with slip-angle tyres, traction circle, handbrake, gears, nitro.
// Shared by the racing game (player + AI) and the open-world cars. Heading 0 faces +z; positive yaw turns left.
import { clamp, damp, smooth } from '../../engine/math.js';

/** Car catalogue. power: m/s² × m/s, top: m/s, grip: m/s² lateral, turn: steering response, stability: yaw damping. */
export const CARS = [
  { id: 'falco', name: 'Falco RS', type: 'rally', price: 0, power: 300, top: 63, grip: 13.6, turn: 1.12, stab: 1, accel: 8.6, nitro: 1, cyl: 4, pitch: 1.35, colors: [0xf0a000, 0x1560d0, 0xe8e8e8, 0x202428] },
  { id: 'stallion', name: 'Stallion 71', type: 'muscle', price: 9000, power: 370, top: 68, grip: 13, turn: 0.96, stab: 0.86, accel: 9.6, nitro: 1.1, cyl: 8, pitch: 0.82, colors: [0x1040b0, 0xb01010, 0x101010, 0x2f6b3a] },
  { id: 'meridian', name: 'Meridian GT', type: 'gt', price: 18000, power: 420, top: 73, grip: 14.6, turn: 1.04, stab: 1.05, accel: 10, nitro: 1.05, cyl: 8, pitch: 1, colors: [0xb8c0c8, 0x7a0f1c, 0x0f3b57, 0xd9a520] },
  { id: 'sirocco', name: 'Sirocco X', type: 'gt', price: 32000, power: 480, top: 77, grip: 15.4, turn: 1.1, stab: 1.05, accel: 11, nitro: 1.1, cyl: 6, pitch: 1.22, colors: [0x14a06a, 0xff5a1f, 0xf2f2f2, 0x35206b] },
  { id: 'volt', name: 'Volt E-9', type: 'hyper', price: 52000, power: 560, top: 80, grip: 15.6, turn: 1.08, stab: 1.12, accel: 13.4, nitro: 0.9, cyl: 6, pitch: 1, electric: true, colors: [0xeef2f5, 0x00a5c8, 0x22252b, 0xc6ff3d] },
  { id: 'imperator', name: 'Imperator', type: 'hyper', price: 85000, power: 640, top: 87, grip: 16.6, turn: 1.14, stab: 1.1, accel: 13, nitro: 1.25, cyl: 12, pitch: 1.12, colors: [0xd01020, 0x111114, 0xd4af37, 0x3b0f5e] },
];
export const carById = (id) => CARS.find((c) => c.id === id) || CARS[0];

export function createCar(spec) { return { spec, x: 0, y: 0, z: 0, yaw: 0, vx: 0, vz: 0, r: 0, steer: 0, speed: 0, fwd: 0, lat: 0, slip: 0, rpm: 0.15, gear: 1, shift: 0, nitro: 0.5, boosting: false, damage: 0, wheelspin: 0, brake: false, hand: false, ax: 0, ay: 0, load: 0, lane: 0, mood: 0, skill: 1 }; }

const A = 1.32, B = 1.36, K2 = 1.75; // axle distances and yaw inertia / mass
const tyre = (alpha, mu, stiff) => -mu * Math.sin(1.45 * Math.atan(stiff * alpha));

/** ctl: { throttle 0..1, brake 0..1, steer -1..1 (+ = left), hand, nitro }; env: { mu, drag, slope } */
export function stepCar(c, ctl, env, dt) {
  const n = Math.max(1, Math.ceil(dt / (1 / 120))), h = dt / n; for (let i = 0; i < n; i++) sub(c, ctl, env, h);
}
function sub(c, ctl, env, dt) {
  const S = c.spec, sin = Math.sin(c.yaw), cos = Math.cos(c.yaw); let u = c.vx * sin + c.vz * cos, v = c.vx * cos - c.vz * sin; // forward / left
  const sp = Math.abs(u), dmg = 1 - c.damage * 0.14, mu = S.grip * env.mu, rearSlip = Math.atan2(v - c.r * B, Math.max(sp, 3));
  // Steering: narrower and slower at speed; partial automatic counter-steer keeps drifts controllable on a keyboard.
  const maxSteer = 0.62 / (1 + (sp / 21) ** 1.35) * S.turn + 0.028; let want = ctl.steer * maxSteer; if (sp > 6) want += clamp(rearSlip, -0.7, 0.7) * 0.62; c.steer = damp(c.steer, clamp(want, -0.68, 0.68), 11, dt);
  // Drivetrain
  c.shift = Math.max(0, c.shift - dt); const top = S.top * dmg * (c.boosting ? 1.16 : 1), gears = S.electric ? 1 : 6, gx = (sp / S.top) ** 0.86 * gears + 1, gr = clamp(gx > c.gear + 1 ? c.gear + 1 : gx < c.gear - 0.3 ? c.gear - 1 : c.gear, 1, gears);
  if (gr !== c.gear && c.shift <= 0) { if (gr > c.gear) c.shift = 0.14; c.gear = gr; }
  const lo = ((c.gear - 1) / gears) ** (1 / 0.86) * S.top, hi = (c.gear / gears) ** (1 / 0.86) * S.top, rpmT = clamp(0.28 + 0.72 * (sp - lo * 0.9) / (hi - lo * 0.9 || 1), 0.12, 1); c.rpm = damp(c.rpm, clamp(sp < 1.5 ? 0.14 + ctl.throttle * 0.6 : rpmT + c.wheelspin * 0.2, 0.1, 1.05), 14, dt);
  c.boosting = !!ctl.nitro && c.nitro > 0.01 && ctl.throttle > 0 && u > 4; if (c.boosting) c.nitro = Math.max(0, c.nitro - dt * 0.26 / S.nitro);
  const P = S.power * dmg * (c.boosting ? 1.55 : 1), drag = (P / top - 0.018 * top) / (top * top); let drive = 0;
  if (ctl.throttle > 0 && u > -1) drive = ctl.throttle * Math.min(S.accel * (c.boosting ? 1.3 : 1), P / Math.max(sp, 6)) * (c.shift > 0 ? 0.35 : 1);
  let brk = 0; c.brake = false; if (ctl.brake > 0) { if (u > 0.8) { brk = ctl.brake * (13 + mu * 0.35) * Math.min(1, env.mu + 0.1); c.brake = true; } else drive = -ctl.brake * 5 * (u < -11 ? 0 : 1); }
  if (ctl.hand) brk += sp > 0.5 ? 4.2 : 0; const load = clamp(c.ax * 0.018, -0.22, 0.22);
  // Tyres: longitudinal use of the rear tyres costs lateral grip (traction circle)
  const useR = clamp(Math.abs(drive) / (mu * 0.95), 0, 0.92), grF = mu * (1 - load) * (c.brake ? 0.94 : 1), grR = mu * (1.08 + load) * Math.sqrt(1 - useR * useR * 0.55) * (ctl.hand ? 0.42 : 1);
  const aF = Math.atan2(v + c.r * A, Math.max(sp, 2.2)) - c.steer * Math.sign(u || 1), aR = Math.atan2(v - c.r * B, Math.max(sp, 2.2)); let fF = tyre(aF, grF, 9) * 0.5, fR = tyre(aR, grR, 9.5) * 0.5;
  const low = smooth(1, 7, sp); fF *= low; fR *= low;
  c.slip = aR; c.wheelspin = clamp((Math.abs(drive) - mu * 0.8) / 6, 0, 1) * (sp < 14 ? 1 : 0);
  const fx = drive - Math.sign(u) * Math.min(brk, sp / dt) - drag * u * sp - u * (0.018 + env.drag) - fF * Math.sin(c.steer) - env.slope * 9.8 * 0.8, fy = fF * Math.cos(c.steer) + fR;
  c.ax = damp(c.ax, fx, 8, dt); c.ay = damp(c.ay, fy, 8, dt);
  const slide = Math.min(1, Math.abs(aR) * 1.6); c.r += ((fF * Math.cos(c.steer) * A - fR * B) / K2) * dt; c.r -= c.r * (1.5 * S.stab + slide * 0.9 + (ctl.hand ? -0.9 : 0)) * dt;
  u += (fx + c.r * v) * dt; v += (fy - c.r * u) * dt;
  // Low speed: kinematic steering so parking-lot manoeuvres stay crisp
  if (low < 1) { const kr = u * Math.tan(c.steer) / (A + B); c.r = c.r * low + kr * (1 - low); v *= 1 - (1 - low) * Math.min(1, 12 * dt); }
  if (sp < 0.25 && !ctl.throttle && !ctl.brake && Math.abs(env.slope) < 0.2) { u = 0; v *= 0.8; }
  c.yaw += c.r * dt; const s2 = Math.sin(c.yaw), c2 = Math.cos(c.yaw); c.vx = u * s2 + v * c2; c.vz = u * c2 - v * s2; c.x += c.vx * dt; c.z += c.vz * dt; c.fwd = u; c.lat = v; c.speed = Math.hypot(u, v); c.load = drive > 0 ? ctl.throttle : 0; c.hand = !!ctl.hand;
}

/** Resolves overlap between two cars (two circles each) with an impulse. Returns impact speed. */
export function collideCars(a, b, r = 0.98, half = 1.25) {
  if (Math.abs(a.x - b.x) > 6 || Math.abs(a.z - b.z) > 6) return 0; let hit = 0;
  for (const i of [-1, 1]) for (const j of [-1, 1]) {
    const ax = a.x + Math.sin(a.yaw) * half * i, az = a.z + Math.cos(a.yaw) * half * i, bx = b.x + Math.sin(b.yaw) * half * j, bz = b.z + Math.cos(b.yaw) * half * j; let dx = bx - ax, dz = bz - az; const d = Math.hypot(dx, dz) || 1e-3, o = r * 2 - d; if (o <= 0) continue; dx /= d; dz /= d;
    const ma = a.mass || 1, mb = b.mass || 1, t = ma + mb; a.x -= dx * o * (mb / t); a.z -= dz * o * (mb / t); b.x += dx * o * (ma / t); b.z += dz * o * (ma / t);
    const rv = (a.vx - b.vx) * dx + (a.vz - b.vz) * dz; if (rv <= 0) continue; const J = rv * 1.25 / (1 / ma + 1 / mb); a.vx -= dx * J / ma; a.vz -= dz * J / ma; b.vx += dx * J / mb; b.vz += dz * J / mb;
    const ta = (dx * Math.cos(a.yaw) - dz * Math.sin(a.yaw)), tb = (dx * Math.cos(b.yaw) - dz * Math.sin(b.yaw)); a.r = clamp((a.r || 0) - ta * J * i * 0.09, -3, 3); b.r = clamp((b.r || 0) + tb * J * j * 0.09, -3, 3); hit = Math.max(hit, rv);
  }
  return hit;
}
