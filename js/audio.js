// Tiny synthesized sound effects (no audio files to download).
let ctx = null;
let muted = false;

function ac() {
  if (!ctx) {
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return null;
    ctx = new AC();
  }
  if (ctx.state === 'suspended') ctx.resume();
  return ctx;
}

function tone(freq, start, dur, type = 'sine', gain = 0.15) {
  const a = ac(); if (!a || muted) return;
  const o = a.createOscillator(); const g = a.createGain();
  o.type = type; o.frequency.value = freq;
  const t0 = a.currentTime + start;
  g.gain.setValueAtTime(0.0001, t0);
  g.gain.exponentialRampToValueAtTime(gain, t0 + 0.02);
  g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
  o.connect(g).connect(a.destination);
  o.start(t0); o.stop(t0 + dur + 0.05);
}

function noise(dur, { freq = 1200, q = 0.7, type = 'bandpass', gain = 0.4, at = 0 } = {}) {
  const a = ac(); if (!a || muted) return;
  const len = Math.max(1, Math.floor(a.sampleRate * dur));
  const buf = a.createBuffer(1, len, a.sampleRate);
  const d = buf.getChannelData(0);
  for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 2.2);
  const src = a.createBufferSource(); src.buffer = buf;
  const f = a.createBiquadFilter(); f.type = type; f.frequency.value = freq; f.Q.value = q;
  const g = a.createGain(); g.gain.value = gain;
  src.connect(f).connect(g).connect(a.destination);
  src.start(a.currentTime + at);
}

export const sfx = {
  /** Gunshot: kind = 'rifle' | 'shotgun' | 'enemy'. */
  shot(kind = 'rifle') {
    if (kind === 'shotgun') { noise(0.35, { freq: 700, q: 0.5, gain: 0.7 }); tone(70, 0, 0.18, 'sine', 0.35); }
    else if (kind === 'enemy') { noise(0.12, { freq: 2600, q: 1.4, gain: 0.12 }); tone(520, 0, 0.08, 'square', 0.03); }
    else { noise(0.16, { freq: 1500, q: 0.8, gain: 0.45 }); tone(110, 0, 0.09, 'sine', 0.25); }
  },
  explosion() { noise(1.1, { freq: 380, q: 0.4, gain: 0.9, type: 'lowpass' }); tone(48, 0, 0.6, 'sine', 0.45); },
  /** Continuous engine sound. Returns { set(rpm 0..1, load 0..1), stop() }. */
  engine() {
    const a = ac();
    if (!a) return { set() {}, stop() {} };
    const o1 = a.createOscillator(), o2 = a.createOscillator(), f = a.createBiquadFilter(), g = a.createGain();
    o1.type = 'sawtooth'; o2.type = 'square'; f.type = 'lowpass'; f.frequency.value = 900; g.gain.value = 0;
    o1.connect(f); o2.connect(f); f.connect(g).connect(a.destination);
    o1.start(); o2.start();
    let stopped = false;
    return {
      set(rpm, load = 0.5) {
        if (stopped) return;
        const t = a.currentTime;
        const hz = 38 + rpm * 120;
        o1.frequency.setTargetAtTime(hz, t, 0.04);
        o2.frequency.setTargetAtTime(hz * 0.5, t, 0.04);
        f.frequency.setTargetAtTime(500 + rpm * 1800 + load * 600, t, 0.05);
        g.gain.setTargetAtTime(muted ? 0 : 0.035 + load * 0.05, t, 0.08);
      },
      stop() {
        if (stopped) return; stopped = true;
        g.gain.setTargetAtTime(0, a.currentTime, 0.05);
        setTimeout(() => { try { o1.stop(); o2.stop(); } catch { /* already stopped */ } }, 300);
      },
    };
  },

  setMuted(v) { muted = !!v; },
  unlock() { ac(); },
  click() { tone(660, 0, 0.08, 'triangle', 0.08); },
  start() { tone(440, 0, 0.12, 'triangle'); tone(660, 0.1, 0.18, 'triangle'); },
  win() { [523, 659, 784, 1047].forEach((f, i) => tone(f, i * 0.11, 0.35, 'triangle', 0.14)); },
  hit() {
    const a = ac(); if (!a || muted) return;
    const len = a.sampleRate * 0.4;
    const buf = a.createBuffer(1, len, a.sampleRate);
    const d = buf.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / len);
    const src = a.createBufferSource(); src.buffer = buf;
    const f = a.createBiquadFilter(); f.type = 'bandpass'; f.frequency.value = 700; f.Q.value = 0.8;
    const g = a.createGain(); g.gain.value = 0.35;
    src.connect(f).connect(g).connect(a.destination); src.start();
    tone(160, 0, 0.3, 'sawtooth', 0.06);
  },
};
