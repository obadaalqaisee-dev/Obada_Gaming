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

export const sfx = {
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
