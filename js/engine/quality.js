// Graphics quality: presets, hardware detection and the adaptive-resolution controller.
// Pure logic (no DOM / three.js needed), so it is unit-tested in Node.

export const PRESETS = {
  low: { pixelRatio: 0.75, shadows: 0, softShadows: false, shadowEvery: 1, texture: 256, aniso: 1, post: false, bloom: false, ao: false, smaa: false, msaa: 0, density: 0.35, drawDistance: 0.55, particles: 0.4, crowd: 0.35, reflections: 0.7 },
  medium: { pixelRatio: 1, shadows: 1024, softShadows: false, shadowEvery: 2, texture: 512, aniso: 4, post: true, bloom: true, ao: false, smaa: false, msaa: 0, density: 0.6, drawDistance: 0.75, particles: 0.7, crowd: 0.6, reflections: 1 },
  high: { pixelRatio: 1.25, shadows: 2048, softShadows: true, shadowEvery: 1, texture: 512, aniso: 8, post: true, bloom: true, ao: false, smaa: false, msaa: 4, density: 0.85, drawDistance: 1, particles: 1, crowd: 0.85, reflections: 1 },
  ultra: { pixelRatio: 2, shadows: 4096, softShadows: true, shadowEvery: 1, texture: 1024, aniso: 16, post: true, bloom: true, ao: true, smaa: false, msaa: 4, density: 1, drawDistance: 1.3, particles: 1.3, crowd: 1, reflections: 1 },
};
export const PRESET_IDS = ['low', 'medium', 'high', 'ultra'];

/** Picks a preset from what the browser reveals about the device. */
export function detectPreset({ gpu = '', cores = 4, memory = 4, mobile = false, webgl2 = true, maxTexture = 8192 } = {}) {
  const g = gpu.toLowerCase();
  if (!webgl2 || /swiftshader|llvmpipe|software|basic render/.test(g) || maxTexture < 4096) return 'low';
  if (mobile) return cores >= 8 && memory >= 6 ? 'medium' : 'low';
  if (/rtx|radeon rx (6[7-9]|7[6-9]|9)|apple m\d+ (pro|max|ultra)|arc a7/.test(g)) return 'ultra';
  if (/gtx 1[06]|gtx 9[78]|radeon rx|apple m\d|geforce|quadro|arc/.test(g)) return 'high';
  if (/iris|uhd|hd graphics|vega|radeon\(tm\) graphics|radeon graphics|mali|adreno/.test(g)) return cores >= 8 ? 'medium' : 'low';
  return cores >= 4 ? 'medium' : 'low'; // unknown GPU: start safe, the player can raise it
}

/** Keeps the frame rate near the target by scaling the render resolution in small steps. */
export class AdaptiveResolution {
  constructor({ target = 55, min = 0.5, max = 1, window = 40 } = {}) {
    Object.assign(this, { target, min, max, window });
    this.scale = max; this.enabled = true; this.reset();
  }
  reset() { this.n = 0; this.sum = 0; this.calm = 0; }
  /** Feed one frame time (seconds). Returns true when `scale` changed. */
  sample(dt) {
    if (!this.enabled || !(dt > 0) || dt > 0.5) return false;
    this.sum += dt; this.n++;
    if (this.n < this.window) return false;
    const fps = this.n / this.sum;
    this.n = 0; this.sum = 0;
    const before = this.scale;
    if (fps < this.target * 0.88) {
      this.calm = 0;
      this.scale = Math.max(this.min, this.scale * Math.max(0.8, Math.sqrt(fps / this.target)));
    } else if (fps > this.target * 1.03) {
      if (++this.calm >= 4) { this.scale = Math.min(this.max, this.scale + 0.05); this.calm = 0; }
    } else this.calm = 0;
    return Math.abs(before - this.scale) > 0.001;
  }
}

/** Adaptive resolution for the smaller 3D games: call tick() right before drawing each frame (resizing clears the canvas). */
export class FrameScaler {
  constructor(renderer, maxRatio) {
    this.renderer = renderer; this.maxRatio = maxRatio; this.last = 0;
    this.adaptive = new AdaptiveResolution({ min: 0.5 });
    this.apply();
  }
  get ratio() { return Math.min(globalThis.devicePixelRatio || 1, this.maxRatio) * this.adaptive.scale; }
  apply() { this.renderer.setPixelRatio(this.ratio); }
  tick(now = performance.now()) {
    const dt = (now - this.last) / 1000; this.last = now;
    if (this.adaptive.sample(dt)) this.apply();
  }
}

export const DEFAULT_SETTINGS = {
  quality: 'auto', resolution: 1, adaptive: true, shadows: 'auto', textures: 'auto', post: true, motionBlur: true,
  fps: false, autoCap: null, master: 0.8, music: 0.5, sfx: 0.9, mute: false, sensitivity: 1, invertY: false,
};

/** Clean settings coming from storage: unknown keys dropped, numbers clamped. */
export function sanitizeSettings(raw) {
  const s = { ...DEFAULT_SETTINGS };
  if (!raw || typeof raw !== 'object') return s;
  const num = (k, a, b) => { if (Number.isFinite(raw[k])) s[k] = Math.min(b, Math.max(a, raw[k])); };
  if (raw.quality === 'auto' || PRESETS[raw.quality]) s.quality = raw.quality;
  if (PRESETS[raw.autoCap]) s.autoCap = raw.autoCap;
  if (['auto', 'off', 'low', 'high'].includes(raw.shadows)) s.shadows = raw.shadows;
  if (['auto', 'low', 'high'].includes(raw.textures)) s.textures = raw.textures;
  num('resolution', 0.5, 1); num('master', 0, 1); num('music', 0, 1); num('sfx', 0, 1); num('sensitivity', 0.2, 3);
  for (const k of ['adaptive', 'post', 'motionBlur', 'fps', 'mute', 'invertY']) if (typeof raw[k] === 'boolean') s[k] = raw[k];
  return s;
}

/** Final numbers used by the renderer = preset + user overrides. */
export function resolveQuality(settings, detected) {
  const id = settings.quality === 'auto' ? detected : settings.quality;
  const q = { id, ...PRESETS[id] };
  if (settings.shadows !== 'auto') q.shadows = { off: 0, low: 1024, high: 4096 }[settings.shadows];
  if (settings.textures !== 'auto') q.texture = { low: 256, high: 1024 }[settings.textures];
  if (!settings.post) q.post = false;
  return q;
}
