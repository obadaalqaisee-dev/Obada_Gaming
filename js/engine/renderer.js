// Rendering pipeline: WebGL2 renderer, HDR post-processing chain (AO → bloom → tone mapping → grading),
// shadow rig, adaptive resolution. Low preset renders directly (forward, no post) for weak GPUs.
import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { GTAOPass } from 'three/addons/postprocessing/GTAOPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { AdaptiveResolution, detectPreset, resolveQuality, PRESET_IDS } from './quality.js';

const GradeShader = {
  uniforms: {
    tDiffuse: { value: null }, uTime: { value: 0 }, uVignette: { value: 0.35 }, uBlur: { value: 0 }, uAberration: { value: 0 },
    uTint: { value: new THREE.Color(1, 1, 1) }, uContrast: { value: 1.06 }, uSaturation: { value: 1.08 }, uGrain: { value: 0.018 },
    uDamage: { value: 0 }, uFade: { value: 0 }, uCenter: { value: new THREE.Vector2(0.5, 0.5) },
  },
  vertexShader: 'varying vec2 vUv; void main(){ vUv=uv; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
  fragmentShader: `
    uniform sampler2D tDiffuse; uniform float uTime,uVignette,uBlur,uAberration,uContrast,uSaturation,uGrain,uDamage,uFade; uniform vec3 uTint; uniform vec2 uCenter; varying vec2 vUv;
    float h(vec2 p){ return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453); }
    void main(){
      vec2 d=vUv-uCenter; float r=length(d); vec3 c;
      if(uBlur>0.003){ c=vec3(0.0); float m=smoothstep(0.12,0.75,r)*uBlur; float j=h(vUv+uTime)*0.5;
        for(int i=0;i<8;i++){ float k=(float(i)+j)/8.0; c+=texture2D(tDiffuse,vUv-d*m*k*0.22).rgb; } c/=8.0; }
      else c=texture2D(tDiffuse,vUv).rgb;
      if(uAberration>0.0005){ c.r=mix(c.r,texture2D(tDiffuse,vUv+d*uAberration).r,0.8); c.b=mix(c.b,texture2D(tDiffuse,vUv-d*uAberration).b,0.8); }
      float l=dot(c,vec3(0.2126,0.7152,0.0722));
      c=mix(vec3(l),c,uSaturation); c=(c-0.5)*uContrast+0.5; c*=uTint;
      c*=1.0-uVignette*smoothstep(0.35,0.95,r);
      c=mix(c,vec3(0.45,0.0,0.0),uDamage*smoothstep(0.25,0.8,r));
      c+=(h(vUv*vec2(1.3,1.7)+fract(uTime))-0.5)*uGrain;
      gl_FragColor=vec4(mix(c,vec3(0.0),uFade),1.0);
    }`,
};

export function readGpu(gl) {
  let gpu = '';
  try { const e = gl.getExtension('WEBGL_debug_renderer_info'); gpu = String(gl.getParameter(e ? e.UNMASKED_RENDERER_WEBGL : gl.RENDERER)); } catch { /* hidden by the browser */ }
  return gpu;
}

export class Renderer {
  constructor(host, settings) {
    const probe = document.createElement('canvas');
    const gl = probe.getContext('webgl2');
    if (!gl) throw Object.assign(new Error('webgl'), { code: 'webgl' });
    const gpu = readGpu(gl);
    this.info = {
      gpu, webgl2: true, maxTexture: gl.getParameter(gl.MAX_TEXTURE_SIZE), cores: navigator.hardwareConcurrency || 4,
      memory: navigator.deviceMemory || 4, mobile: matchMedia('(pointer: coarse)').matches,
    };
    gl.getExtension('WEBGL_lose_context')?.loseContext();
    this.detected = detectPreset(this.info);
    // A lighter preset learned from an earlier slow session on this device
    if (settings.autoCap && PRESET_IDS.indexOf(settings.autoCap) < PRESET_IDS.indexOf(this.detected)) this.detected = settings.autoCap;
    this.settings = settings;
    this.q = resolveQuality(settings, this.detected);
    this.host = host;
    this.gl = new THREE.WebGLRenderer({ antialias: !this.q.post && this.q.id !== 'low', powerPreference: 'high-performance', stencil: false });
    this.gl.toneMapping = THREE.ACESFilmicToneMapping;
    this.gl.outputColorSpace = THREE.SRGBColorSpace;
    this.shadowTick = 0;
    this.gl.domElement.className = 'st-canvas';
    this.gl.domElement.setAttribute('aria-hidden', 'true');
    host.prepend(this.gl.domElement);
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(60, 1, 0.1, 2000);
    this.adaptive = new AdaptiveResolution();
    this.fps = 60; this.time = 0;
    this.fx = { blur: 0, aberration: 0, damage: 0, fade: 0, vignette: 0.35, saturation: 1.08, contrast: 1.06, tint: new THREE.Color(1, 1, 1), bloom: 0.35, bloomThreshold: 0.9 };
    this.gl.domElement.addEventListener('webglcontextlost', (e) => { e.preventDefault(); this.lost = true; this.onLost?.(); });
    this.gl.domElement.addEventListener('webglcontextrestored', () => { this.lost = false; });
    this.applyQuality();
  }

  applyQuality() {
    if (!this.settings.autoCap) this.detected = detectPreset(this.info);
    this.q = resolveQuality(this.settings, this.detected);
    this.adaptive.enabled = this.settings.adaptive;
    this.adaptive.min = this.q.id === 'low' ? 0.6 : 0.5;
    this.adaptive.scale = 1; this.adaptive.reset(); this.starved = 0;
    this.gl.shadowMap.enabled = this.q.shadows > 0; this.gl.shadowMap.type = this.q.softShadows ? THREE.PCFSoftShadowMap : THREE.PCFShadowMap;
    this.gl.shadowMap.autoUpdate = this.q.shadowEvery === 1; this.gl.shadowMap.needsUpdate = true;
    if (this.sun) this._sunShadow();
    this._buildPost();
    this.resize();
    this.scene.traverse((o) => { const m = o.material; if (m) (Array.isArray(m) ? m : [m]).forEach((x) => { x.needsUpdate = true; }); });
  }

  _buildPost() {
    this.composer?.dispose(); this.passes?.forEach((p) => p.dispose?.());
    this.composer = null; this.passes = [];
    if (!this.q.post) return;
    const rt = new THREE.WebGLRenderTarget(4, 4, { type: THREE.HalfFloatType, samples: this.q.msaa });
    this.composer = new EffectComposer(this.gl, rt);
    this.renderPass = new RenderPass(this.scene, this.camera);
    const add = (p) => { this.passes.push(p); this.composer.addPass(p); return p; };
    add(this.renderPass);
    this.aoPass = null;
    if (this.q.ao) {
      this.aoPass = add(new GTAOPass(this.scene, this.camera, 4, 4));
      this.aoPass.updateGtaoMaterial({ radius: 0.6, distanceExponent: 1.4, thickness: 1, scale: 1.1, samples: 12 });
    }
    this.bloomPass = this.q.bloom ? add(new UnrealBloomPass(new THREE.Vector2(4, 4), 0.35, 0.5, 0.9)) : null;
    add(new OutputPass());
    this.grade = add(new ShaderPass(GradeShader));
  }

  get pixelRatio() { return Math.min(devicePixelRatio || 1, this.q.pixelRatio) * this.settings.resolution * this.adaptive.scale * (this.q.pixelRatio < 1 ? this.q.pixelRatio : 1); }

  resize() {
    const w = Math.max(2, this.host.clientWidth || innerWidth), h = Math.max(2, this.host.clientHeight || innerHeight);
    this.w = w; this.h = h; this.applied = this.adaptive.scale;
    this.gl.setPixelRatio(this.pixelRatio);
    this.gl.setSize(w, h, false);
    if (this.composer) { this.composer.setPixelRatio(this.pixelRatio); this.composer.setSize(w, h); }
    this.camera.aspect = w / h; this.camera.updateProjectionMatrix();
  }

  setCamera(cam) { this.camera = cam; cam.aspect = this.w / this.h; cam.updateProjectionMatrix(); if (this.renderPass) this.renderPass.camera = cam; if (this.aoPass) this.aoPass.camera = cam; }

  /** Directional light whose shadow frustum follows a target; snapped to texels to avoid shimmering. */
  addSun({ color = 0xffffff, intensity = 3, dir = [0.5, 1, 0.3], range = 60, depth = 260 } = {}) {
    const sun = new THREE.DirectionalLight(color, intensity);
    this.sun = sun; this.sunRange = range; this.sunDepth = depth;
    this.sunDir = new THREE.Vector3(...dir).normalize();
    this.scene.add(sun, sun.target);
    this._sunShadow(); this.followSun(new THREE.Vector3());
    return sun;
  }
  _sunShadow() {
    const s = this.sun; const n = this.q.shadows;
    s.castShadow = n > 0;
    if (!n) return;
    s.shadow.mapSize.set(n, n); s.shadow.map?.dispose(); s.shadow.map = null;
    const c = s.shadow.camera, r = this.sunRange;
    c.left = c.bottom = -r; c.right = c.top = r; c.near = 1; c.far = this.sunDepth; c.updateProjectionMatrix();
    s.shadow.bias = -0.0004; s.shadow.normalBias = 0.04 + r / n * 1.4;
  }
  followSun(p) {
    if (!this.sun) return;
    const step = (this.sunRange * 2) / (this.q.shadows || 1024) * 4;
    const x = Math.round(p.x / step) * step, z = Math.round(p.z / step) * step, y = p.y || 0;
    this.sun.target.position.set(x, y, z);
    this.sun.position.copy(this.sunDir).multiplyScalar(this.sunDepth * 0.5).add(this.sun.target.position);
  }

  /** Measure real frame time; drives the FPS counter and adaptive resolution. */
  tick(realDt) {
    if (realDt > 0 && realDt < 1) this.fps += (1 / realDt - this.fps) * 0.08;
    const a = this.adaptive;
    // Every resize reallocates the render targets, so small corrections are saved up instead of applied one by one.
    if (a.sample(realDt) && (Math.abs(a.scale - this.applied) >= 0.075 || ((a.scale === a.min || a.scale === a.max) && a.scale !== this.applied))) this.resize();
    // Still slow at the lowest resolution: the preset is too heavy for this device.
    this.starved = a.enabled && realDt < 0.5 && a.scale === a.min && this.fps < a.target * 0.8 ? this.starved + realDt : 0;
    if (this.starved > 3) { this.starved = 0; this.stepDown(); }
  }

  /** Auto quality only: moves to the next lighter preset. Returns false when there is none. */
  stepDown() {
    const i = PRESET_IDS.indexOf(this.q.id); if (this.settings.quality !== 'auto' || i <= 0) return false;
    this.detected = this.settings.autoCap = PRESET_IDS[i - 1]; this.applyQuality(); this.onStepDown?.(this.detected); return true;
  }

  /** Compiles the shaders of everything in the scene without blocking the page, then draws once to upload textures. */
  async warm(limit = 9000) {
    if (this.lost) return; const old = this.gl.getRenderTarget();
    if (this.composer) this.gl.setRenderTarget(this.composer.readBuffer); // programs depend on where they draw
    const parallel = this.gl.extensions.has('KHR_parallel_shader_compile'), ready = parallel ? this.gl.compileAsync(this.scene, this.camera) : Promise.resolve(this.gl.compile(this.scene, this.camera)); this.gl.setRenderTarget(old);
    let timer; await Promise.race([ready.catch(() => {}), new Promise((r) => { timer = setTimeout(r, limit); })]); clearTimeout(timer);
    // Two real frames upload textures and compile the shadow and post passes; reading a pixel waits until the GPU is done.
    for (let i = 0; i < 2 && !this.dead && !this.lost; i++) { this.gl.shadowMap.needsUpdate = true; this.render(0); await new Promise((r) => setTimeout(r, 0)); }
    if (!this.dead && !this.lost) { const g = this.gl.getContext(); g.readPixels(0, 0, 1, 1, g.RGBA, g.UNSIGNED_BYTE, new Uint8Array(4)); }
  }

  render(dt = 0.016) {
    if (this.lost) return;
    this.time += dt; if (!this.gl.shadowMap.autoUpdate && ++this.shadowTick % this.q.shadowEvery === 0) this.gl.shadowMap.needsUpdate = true;
    const f = this.fx;
    if (!this.composer) { this.gl.render(this.scene, this.camera); return; }
    if (this.bloomPass) { this.bloomPass.strength = f.bloom; this.bloomPass.threshold = f.bloomThreshold; }
    const u = this.grade.uniforms;
    u.uTime.value = this.time % 100; u.uVignette.value = f.vignette; u.uBlur.value = this.settings.motionBlur ? f.blur : 0;
    u.uAberration.value = f.aberration; u.uDamage.value = f.damage; u.uFade.value = f.fade; u.uTint.value.copy(f.tint);
    u.uSaturation.value = f.saturation; u.uContrast.value = f.contrast;
    this.composer.render(dt);
  }

  dispose() {
    this.onLost = null; this.lost = true; // forceContextLoss() below fires a late event
    disposeTree(this.scene);
    this.composer?.dispose(); this.passes.forEach((p) => p.dispose?.());
    this.gl.dispose(); this.gl.forceContextLoss(); this.gl.domElement.remove();
  }
}

/** Frees every geometry, material and texture under `root`. */
export function disposeTree(root) {
  const seen = new Set();
  root.traverse((o) => {
    if (o.geometry && !seen.has(o.geometry)) { seen.add(o.geometry); o.geometry.dispose(); }
    o.skeleton?.dispose?.();
    for (const m of o.material ? (Array.isArray(o.material) ? o.material : [o.material]) : []) {
      if (seen.has(m)) continue; seen.add(m);
      for (const v of Object.values(m)) if (v?.isTexture && !seen.has(v)) { seen.add(v); v.dispose(); }
      m.dispose();
    }
    o.dispose?.();
  });
}
