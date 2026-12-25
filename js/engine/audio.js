// Audio system: master / music / sfx buses, recorded CC0 samples (lazy), layered engine synth,
// ambience loops, a crowd model and a small generative music sequencer (no licensed soundtracks).
const BASE = new URL('../../assets/sfx/', import.meta.url).href;
export const SAMPLES = {
  crowd: 'crowd-1', applause: 'applause-1', shot1: 'gunshot-1', shot2: 'gunshot-2', shot3: 'gunshot-3', shot4: 'gunshot-4',
  reload1: 'reload-1', reload2: 'reload-2', reload3: 'reload-3', casing: 'casing-1', boom1: 'explosionCrunch_000', boom2: 'explosionCrunch_002', boom3: 'explosionCrunch_004', boomLow: 'lowFrequency_explosion_000',
  step1: 'footstep_concrete_000', step2: 'footstep_concrete_001', step3: 'footstep_concrete_002', step4: 'footstep_concrete_003',
  grass1: 'footstep_grass_000', grass2: 'footstep_grass_001', grass3: 'footstep_grass_002', snow1: 'footstep_snow_000', snow2: 'footstep_snow_001', snow3: 'footstep_snow_002',
  punch1: 'impactPunch_heavy_000', punch2: 'impactPunch_heavy_001', metal1: 'impactMetal_heavy_000', metal2: 'impactMetal_heavy_001', metal3: 'impactMetal_heavy_002',
  ball1: 'impactSoft_heavy_000', ball2: 'impactSoft_heavy_001', ball3: 'impactSoft_heavy_002', crash1: 'car_crash-1', crash2: 'car_crash-2', horn: 'car_horn-1', carStart: 'car_start-1', skid: 'tire_skid-4',
  rain: 'rain-1', thunder: 'thunder-1', wind: 'wind-4', traffic: 'traffic-1', siren: 'siren-1', ocean: 'ocean_wave-1', heli: 'helicopter-1', coins: 'handleCoins', confirm: 'confirmation_001', select: 'select_001', back: 'back_001',
  glass1: 'impactGlass_heavy_000', glass2: 'impactGlass_heavy_001', doorOpen: 'doorOpen_1', doorClose: 'doorClose_1', heart: 'heartbeat-1', whoosh: 'whoosh-1', whoosh2: 'whoosh-4', forest: 'forest-1', wood1: 'impactPlank_medium_000', wood2: 'impactPlank_medium_001',
};

const NOTE = (n) => 440 * 2 ** ((n - 69) / 12);
// Generative music styles: tempo, chord roots (MIDI), chord shape and layer patterns (16 steps).
const STYLES = {
  drive: { bpm: 124, roots: [45, 41, 48, 43], shape: [0, 3, 7, 10], bass: 'x.x.x.x.x.x.x.x.', kick: 'x...x...x...x...', snare: '....x.......x...', hat: '..x...x...x...x.', arp: 'x.xx.xx.x.xx.xx.', wave: 'sawtooth', arpGain: 0.045 },
  stadium: { bpm: 108, roots: [48, 55, 57, 53], shape: [0, 4, 7, 12], bass: 'x...x...x...x.x.', kick: 'x..x..x.x..x..x.', snare: '....x.......x..x', hat: 'x.x.x.x.x.x.x.x.', arp: 'x...x...x..x..x.', wave: 'triangle', arpGain: 0.08 },
  tension: { bpm: 92, roots: [38, 38, 41, 37], shape: [0, 3, 7, 8], bass: 'x.......x..x....', kick: 'x.........x.....', snare: '........x.......', hat: '....x.......x.x.', arp: '......x.......x.', wave: 'sawtooth', arpGain: 0.03 },
  city: { bpm: 86, roots: [50, 47, 43, 45], shape: [0, 3, 7, 10], bass: 'x..x....x.x.....', kick: 'x..x....x.x.....', snare: '....x.......x...', hat: 'x.xxx.x.x.xxx.xx', arp: 'x.....x...x.....', wave: 'triangle', arpGain: 0.07 },
  menu: { bpm: 76, roots: [45, 52, 50, 41], shape: [0, 7, 12, 15], bass: 'x...............', kick: '................', snare: '................', hat: '................', arp: 'x...x...x...x...', wave: 'triangle', arpGain: 0.06 },
};

export class AudioSystem {
  constructor(settings, isMuted = () => false) {
    this.settings = settings; this.isMuted = isMuted; this.buf = new Map(); this.loops = new Set(); this.listener = { x: 0, y: 0, z: 0, rx: 1, rz: 0 };
    this.last = {};
  }
  /** Must run inside a user gesture the first time (autoplay policies). */
  unlock() {
    if (!this.ctx) {
      const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return;
      const c = this.ctx = new AC();
      this.master = c.createGain(); this.comp = c.createDynamicsCompressor(); this.comp.threshold.value = -14; this.comp.ratio.value = 5;
      this.music = c.createGain(); this.sfx = c.createGain(); this.music.connect(this.master); this.sfx.connect(this.master);
      this.master.connect(this.comp).connect(c.destination);
      const n = c.createBuffer(1, c.sampleRate * 2, c.sampleRate), d = n.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1; this.noise = n;
      this.apply();
    }
    if (this.ctx.state === 'suspended') this.ctx.resume().catch(() => {});
  }
  apply() {
    if (!this.ctx) return; const s = this.settings, t = this.ctx.currentTime;
    this.master.gain.setTargetAtTime(s.mute || this.isMuted() ? 0 : s.master, t, 0.03);
    this.music.gain.setTargetAtTime(s.music * 0.7, t, 0.05); this.sfx.gain.setTargetAtTime(s.sfx, t, 0.03);
  }
  async load(names) {
    await Promise.all(names.map(async (n) => {
      if (this.buf.has(n) || !SAMPLES[n]) return;
      this.buf.set(n, null);
      try {
        const r = await fetch(`${BASE}${SAMPLES[n]}.mp3`); if (!r.ok) throw new Error(`${r.status}`);
        const raw = await r.arrayBuffer();
        const C = this.ctx || new (window.OfflineAudioContext || window.webkitOfflineAudioContext)(1, 1, 44100);
        this.buf.set(n, await C.decodeAudioData(raw));
      } catch (e) { console.warn(`[audio] ${n}: ${e.message}`); }
    }));
  }
  _spatial(pos, range) {
    if (!pos) return { g: 1, pan: 0 };
    const dx = pos.x - this.listener.x, dy = (pos.y || 0) - this.listener.y, dz = pos.z - this.listener.z, d = Math.hypot(dx, dy, dz);
    if (d > range * 4) return { g: 0, pan: 0 };
    return { g: 1 / (1 + (d / range) ** 1.6 * 3), pan: d < 0.5 ? 0 : Math.max(-0.85, Math.min(0.85, (dx * this.listener.rx + dz * this.listener.rz) / d)) };
  }
  setListener(cam) { const e = cam.matrixWorld.elements; Object.assign(this.listener, { x: e[12], y: e[13], z: e[14], rx: e[0], rz: e[2] }); }
  /** One-shot. name may be an array (random pick). gap = min seconds between plays of the same name. */
  play(name, { vol = 1, rate = 1, pos = null, range = 25, jitter = 0.06, gap = 0, delay = 0, filter = 0 } = {}) {
    if (Array.isArray(name)) name = name[(Math.random() * name.length) | 0];
    const c = this.ctx, b = this.buf.get(name); if (!c || !b || c.state !== 'running') return null;
    if (gap && c.currentTime - (this.last[name] ?? -9) < gap) return null; this.last[name] = c.currentTime;
    const { g, pan } = this._spatial(pos, range); if (g * vol < 0.004) return null;
    const s = c.createBufferSource(); s.buffer = b; s.playbackRate.value = rate * (1 + (Math.random() * 2 - 1) * jitter);
    const v = c.createGain(); v.gain.value = vol * g; let node = s;
    if (filter) { const f = c.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = filter; node = node.connect(f); }
    node = node.connect(v); if (pan) { const p = c.createStereoPanner(); p.pan.value = pan; node = node.connect(p); }
    node.connect(this.sfx); s.start(c.currentTime + delay); return s;
  }
  /** Looping sample; returns { set(vol, rate), stop() }. */
  loop(name, { vol = 0, rate = 1, filter = 0 } = {}) {
    const c = this.ctx, b = this.buf.get(name); if (!c || !b) return { set() {}, stop() {} };
    const s = c.createBufferSource(); s.buffer = b; s.loop = true; s.loopStart = Math.min(0.05, b.duration * 0.05); s.loopEnd = b.duration * 0.95; s.playbackRate.value = rate;
    const v = c.createGain(); v.gain.value = vol; let n = s; if (filter) { const f = c.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = filter; n = n.connect(f); }
    n.connect(v).connect(this.sfx); s.start();
    const h = { set: (vv, r) => { v.gain.setTargetAtTime(vv, c.currentTime, 0.08); if (r) s.playbackRate.setTargetAtTime(r, c.currentTime, 0.05); }, stop: () => { this.loops.delete(h); v.gain.setTargetAtTime(0, c.currentTime, 0.1); try { s.stop(c.currentTime + 0.5); } catch { /* stopped */ } } };
    this.loops.add(h); return h;
  }
  tone(freq, { dur = 0.2, type = 'sine', vol = 0.2, to = 0, delay = 0, bus = 'sfx' } = {}) {
    const c = this.ctx; if (!c || c.state !== 'running') return; const t = c.currentTime + delay;
    const o = c.createOscillator(), g = c.createGain(); o.type = type; o.frequency.setValueAtTime(freq, t); if (to) o.frequency.exponentialRampToValueAtTime(to, t + dur);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + 0.012); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g).connect(this[bus]); o.start(t); o.stop(t + dur + 0.05);
  }
  hiss({ dur = 0.3, freq = 1200, q = 0.8, type = 'bandpass', vol = 0.3, delay = 0, to = 0, bus = 'sfx' } = {}) {
    const c = this.ctx; if (!c || c.state !== 'running') return; const t = c.currentTime + delay;
    const s = c.createBufferSource(); s.buffer = this.noise; const f = c.createBiquadFilter(); f.type = type; f.Q.value = q; f.frequency.setValueAtTime(freq, t); if (to) f.frequency.exponentialRampToValueAtTime(to, t + dur);
    const g = c.createGain(); g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0001, t + dur); s.connect(f).connect(g).connect(this[bus]); s.start(t, Math.random()); s.stop(t + dur + 0.05);
  }
  ui(kind) { this.play({ move: 'select', ok: 'confirm', back: 'back' }[kind] || 'select', { vol: 0.35, jitter: 0 }); }
  whistle(long = false) { const n = long ? [0, 0.35, 0.7] : [0]; n.forEach((d, i) => { const len = long && i === 2 ? 0.9 : 0.28; for (const f of [2350, 2480]) this.tone(f, { dur: len, type: 'square', vol: 0.03, delay: d }); this.hiss({ dur: len, freq: 2400, q: 6, vol: 0.12, delay: d }); }); }
  fanfare(win) { (win ? [60, 64, 67, 72, 76] : [60, 58, 55, 51]).forEach((n, i) => { this.tone(NOTE(n), { dur: 0.7, type: 'triangle', vol: 0.16, delay: i * 0.13 }); this.tone(NOTE(n - 12), { dur: 0.6, type: 'sawtooth', vol: 0.035, delay: i * 0.13 }); }); }

  /** Engine: harmonics + intake noise + optional turbo whine, driven by rpm and load (0..1). */
  engine({ cylinders = 6, pitch = 1, vol = 1, electric = false } = {}) {
    const c = this.ctx; if (!c) return { set() {}, stop() {} };
    const out = c.createGain(); out.gain.value = 0; const lp = c.createBiquadFilter(); lp.type = 'lowpass'; lp.Q.value = 1.2;
    const shape = c.createWaveShaper(); const curve = new Float32Array(257); for (let i = 0; i < 257; i++) curve[i] = Math.tanh((i / 128 - 1) * 2.6); shape.curve = curve;
    const mix = c.createGain(); mix.gain.value = 0.5; const oscs = (electric ? [[2, 'sine', 0.5], [3.02, 'triangle', 0.25], [6, 'sine', 0.12]] : [[0.5, 'sawtooth', 0.55], [1, 'sawtooth', 0.5], [1.5, 'square', 0.16], [2.01, 'sawtooth', 0.22]]).map(([m, type, g]) => { const o = c.createOscillator(), v = c.createGain(); o.type = type; v.gain.value = g; o.connect(v).connect(mix); o.start(); return [o, m]; });
    const ns = c.createBufferSource(); ns.buffer = this.noise; ns.loop = true; const nf = c.createBiquadFilter(); nf.type = 'bandpass'; nf.Q.value = 0.9; const ng = c.createGain(); ng.gain.value = 0; ns.connect(nf).connect(ng).connect(out); ns.start();
    mix.connect(shape).connect(lp).connect(out); out.connect(this.sfx); let dead = false;
    const h = {
      set: (rpm, load, v = 1) => { if (dead) return; const t = c.currentTime, hz = (electric ? 90 + rpm * 520 : (18 + rpm * 118) * (cylinders / 6)) * pitch; for (const [o, m] of oscs) o.frequency.setTargetAtTime(hz * m, t, 0.025); lp.frequency.setTargetAtTime(260 + rpm * 2600 + load * 1500, t, 0.04); nf.frequency.setTargetAtTime(500 + rpm * 2400, t, 0.05); ng.gain.setTargetAtTime((0.02 + load * 0.07) * v, t, 0.05); out.gain.setTargetAtTime((0.09 + load * 0.13 + rpm * 0.05) * vol * v, t, 0.05); },
      stop: () => { if (dead) return; dead = true; this.loops.delete(h); out.gain.setTargetAtTime(0, c.currentTime, 0.06); setTimeout(() => { try { oscs.forEach(([o]) => o.stop()); ns.stop(); out.disconnect(); } catch { /* stopped */ } }, 400); },
    };
    this.loops.add(h); return h;
  }

  playMusic(style) {
    if (this._style === style && this._seq) return; this.stopMusic(); const st = STYLES[style]; if (!st || !this.ctx) { this._style = style; return; }
    this._style = style; const c = this.ctx, step = 60 / st.bpm / 4; let i = 0, next = c.currentTime + 0.1; const bus = c.createGain(); bus.gain.value = 0; bus.gain.setTargetAtTime(1, c.currentTime, 0.8); bus.connect(this.music); this._mbus = bus; this.intensity ??= 1;
    const note = (f, t, d, type, g, cut) => { const o = c.createOscillator(), v = c.createGain(), l = c.createBiquadFilter(); l.type = 'lowpass'; l.frequency.setValueAtTime(cut, t); l.frequency.exponentialRampToValueAtTime(Math.max(120, cut * 0.35), t + d); o.type = type; o.frequency.value = f; v.gain.setValueAtTime(0.0001, t); v.gain.exponentialRampToValueAtTime(g, t + 0.01); v.gain.exponentialRampToValueAtTime(0.0001, t + d); o.connect(l).connect(v).connect(bus); o.start(t); o.stop(t + d + 0.02); };
    const hit = (t, d, freq, type, g) => { const s = c.createBufferSource(), f = c.createBiquadFilter(), v = c.createGain(); s.buffer = this.noise; f.type = type; f.frequency.value = freq; v.gain.setValueAtTime(g, t); v.gain.exponentialRampToValueAtTime(0.0001, t + d); s.connect(f).connect(v).connect(bus); s.start(t, Math.random()); s.stop(t + d); };
    this._seq = setInterval(() => {
      if (c.state !== 'running') { next = c.currentTime + 0.1; return; }
      while (next < c.currentTime + 0.25) {
        const s = i % 16, bar = Math.floor(i / 16), root = st.roots[bar % st.roots.length], on = (p) => p[s] === 'x', full = bar % 16 >= 4 || style === 'menu';
        if (s === 0) for (const n of st.shape) note(NOTE(root + 12 + n), next, step * 15.5, 'sawtooth', 0.016, 900);
        if (on(st.bass)) note(NOTE(root - 12), next, step * 1.8, 'sawtooth', 0.11, 520);
        if (on(st.kick)) { const o = c.createOscillator(), v = c.createGain(); o.frequency.setValueAtTime(130, next); o.frequency.exponentialRampToValueAtTime(42, next + 0.12); v.gain.setValueAtTime(0.32, next); v.gain.exponentialRampToValueAtTime(0.0001, next + 0.24); o.connect(v).connect(bus); o.start(next); o.stop(next + 0.26); }
        if (full && on(st.snare)) { hit(next, 0.16, 1800, 'highpass', 0.09); note(190, next, 0.09, 'triangle', 0.08, 900); }
        if (full && on(st.hat)) hit(next, 0.045, 7500, 'highpass', 0.045);
        if (on(st.arp) && bar % 8 >= 2) note(NOTE(root + 24 + st.shape[(i * 7 + bar) % st.shape.length]), next, step * 2.4, st.wave, st.arpGain, 2600);
        next += step; i++;
      }
    }, 60);
  }
  stopMusic() { clearInterval(this._seq); this._seq = null; this._style = null; const b = this._mbus; if (b) { b.gain.setTargetAtTime(0, this.ctx.currentTime, 0.2); setTimeout(() => b.disconnect(), 1500); this._mbus = null; } }
  stopLoops() { [...this.loops].forEach((l) => l.stop()); }
  suspend() { this.ctx?.suspend?.().catch(() => {}); }
  resume() { this.ctx?.resume?.().catch(() => {}); }
  dispose() { this.stopMusic(); this.stopLoops(); const c = this.ctx; this.ctx = null; setTimeout(() => c?.close?.().catch(() => {}), 500); }
}
