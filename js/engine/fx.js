// GPU particles (smoke, sparks, fire, dust), tracers, bullet decals and skid marks – all pooled.
import * as THREE from 'three';

const VS = `attribute vec4 aData; attribute vec4 aColor; varying vec4 vC; varying float vR; uniform float uScale;
  void main(){ vC=aColor; vR=aData.y; vec4 v=modelViewMatrix*vec4(position,1.0); gl_Position=projectionMatrix*v; gl_PointSize=min(aData.x*uScale/max(-v.z,0.2),420.0); }`;
const FS = (soft) => `varying vec4 vC; varying float vR;
  float h(vec2 p){ return fract(sin(dot(p,vec2(41.3,289.1)))*43758.5); } float n(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
  void main(){ vec2 p=gl_PointCoord-0.5; float c=cos(vR),s=sin(vR); p=mat2(c,-s,s,c)*p; float d=length(p);
  ${soft ? 'float a=smoothstep(0.5,0.05,d+(n(p*7.0+vR*3.0)-0.5)*0.28);' : 'float a=pow(max(0.0,1.0-d*2.0),1.8);'}
  if(a*vC.a<0.004) discard; gl_FragColor=vec4(vC.rgb,a*vC.a);
  #include <tonemapping_fragment>
  #include <colorspace_fragment>
  }`;

class Pool {
  constructor(scene, max, additive) {
    this.max = max; this.p = []; this.free = []; const g = new THREE.BufferGeometry();
    this.pos = new THREE.BufferAttribute(new Float32Array(max * 3), 3); this.dat = new THREE.BufferAttribute(new Float32Array(max * 4), 4); this.col = new THREE.BufferAttribute(new Float32Array(max * 4), 4);
    for (const a of [this.pos, this.dat, this.col]) a.setUsage(THREE.DynamicDrawUsage);
    g.setAttribute('position', this.pos); g.setAttribute('aData', this.dat); g.setAttribute('aColor', this.col); g.setDrawRange(0, 0);
    this.mat = new THREE.ShaderMaterial({ uniforms: { uScale: { value: 600 } }, vertexShader: VS, fragmentShader: FS(!additive), transparent: true, depthWrite: false, blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending });
    this.mesh = new THREE.Points(g, this.mat); this.mesh.frustumCulled = false; this.mesh.renderOrder = additive ? 12 : 11; scene.add(this.mesh);
  }
  add(o) { if (this.p.length >= this.max) this.p.shift(); this.p.push(o); }
  update(dt) {
    let n = 0; const P = this.pos.array, D = this.dat.array, C = this.col.array, list = this.p;
    for (let i = 0; i < list.length; i++) {
      const q = list[i]; q.t += dt; if (q.t >= q.life) continue;
      q.vy += q.g * dt; const f = Math.exp(-q.drag * dt); q.vx *= f; q.vy *= f; q.vz *= f; q.x += q.vx * dt; q.y += q.vy * dt; q.z += q.vz * dt; if (q.floor != null && q.y < q.floor) { q.y = q.floor; q.vy *= -0.35; q.vx *= 0.6; q.vz *= 0.6; } q.r += q.spin * dt;
      list[n] = q; const k = q.t / q.life, a = q.a * Math.min(1, k * q.in) * (1 - k) ** q.fade;
      P[n * 3] = q.x; P[n * 3 + 1] = q.y; P[n * 3 + 2] = q.z; D[n * 4] = q.s0 + (q.s1 - q.s0) * Math.sqrt(k); D[n * 4 + 1] = q.r;
      C[n * 4] = q.c[0] + (q.c2[0] - q.c[0]) * k; C[n * 4 + 1] = q.c[1] + (q.c2[1] - q.c[1]) * k; C[n * 4 + 2] = q.c[2] + (q.c2[2] - q.c[2]) * k; C[n * 4 + 3] = a; n++;
    }
    list.length = n; this.mesh.geometry.setDrawRange(0, n); this.mesh.visible = n > 0; if (n) this.pos.needsUpdate = this.dat.needsUpdate = this.col.needsUpdate = true;
  }
}
const R = (a) => (Math.random() * 2 - 1) * a;

export class Effects {
  constructor(renderer) {
    this.r = renderer; const q = renderer.q.particles; this.k = q; const s = renderer.scene;
    this.soft = new Pool(s, Math.round(700 * q), false); this.glow = new Pool(s, Math.round(700 * q), true);
    // Tracers
    this.tr = []; const tg = new THREE.CylinderGeometry(0.012, 0.012, 1, 5, 1, true); tg.rotateX(Math.PI / 2); tg.translate(0, 0, 0.5); this.trGeo = tg; this.trMat = new THREE.MeshBasicMaterial({ color: 0xffd890, transparent: true, opacity: 0.8, blending: THREE.AdditiveBlending, depthWrite: false });
    // Decals (ring buffer of instanced quads)
    this.decN = 160; this.decI = 0; const c = document.createElement('canvas'); c.width = c.height = 64; const g = c.getContext('2d'), gr = g.createRadialGradient(32, 32, 2, 32, 32, 30); gr.addColorStop(0, 'rgba(8,8,8,1)'); gr.addColorStop(0.25, 'rgba(14,12,10,.95)'); gr.addColorStop(0.5, 'rgba(60,55,50,.5)'); gr.addColorStop(1, 'rgba(60,55,50,0)'); g.fillStyle = gr; g.fillRect(0, 0, 64, 64);
    this.dec = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(c), transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4 }), this.decN); this.dec.count = 0; this.dec.frustumCulled = false; this.dec.renderOrder = 3; s.add(this.dec);
    this.lights = Array.from({ length: q >= 0.7 ? 2 : 1 }, () => { const l = new THREE.PointLight(0xffb060, 0, 26, 1.8); s.add(l); return { l, t: 0, d: 1, i: 0 }; });
    this._d = new THREE.Object3D();
  }
  _p(pool, x, y, z, vx, vy, vz, o) { pool.add({ x, y, z, vx, vy, vz, t: 0, life: 1, g: 0, drag: 0.5, r: Math.random() * 6.28, spin: 0, s0: 0.5, s1: 1, a: 1, in: 12, fade: 1, c: [1, 1, 1], c2: o.c || [1, 1, 1], ...o }); }
  _n(n) { return Math.max(1, Math.round(n * this.k)); }
  smoke(x, y, z, { n = 1, size = 1, grow = 3, life = 1.4, col = [0.75, 0.75, 0.78], a = 0.4, up = 0.8, spread = 0.4, vx = 0, vz = 0 } = {}) { for (let i = this._n(n); i--;) this._p(this.soft, x + R(spread), y + R(spread * 0.4), z + R(spread), vx + R(spread), up * (0.6 + Math.random() * 0.8), vz + R(spread), { life: life * (0.7 + Math.random() * 0.6), s0: size * 0.6, s1: size * grow, a, c: col, spin: R(0.8), drag: 1.2, fade: 1.3 }); }
  sparks(x, y, z, { n = 10, speed = 6, nx = 0, ny = 0.5, nz = 0, col = [3, 1.8, 0.6], life = 0.5, size = 0.07 } = {}) { for (let i = this._n(n); i--;) this._p(this.glow, x, y, z, nx * speed * 0.6 + R(speed * 0.6), ny * speed * 0.6 + Math.random() * speed * 0.5, nz * speed * 0.6 + R(speed * 0.6), { life: life * (0.4 + Math.random()), g: -14, drag: 0.6, s0: size * 1.6, s1: size * 0.4, c: col, in: 100 }); }
  flame(x, y, z, vx, vy, vz, { col = [0.5, 1.2, 4], c2 = [0.4, 0.3, 1.5], size = 0.35, life = 0.12 } = {}) { this._p(this.glow, x, y, z, vx, vy, vz, { life, s0: size, s1: size * 0.3, c: col, c2, in: 100, drag: 0 }); }
  impact(x, y, z, nx, ny, nz, kind = 'stone') {
    if (kind === 'flesh') { for (let i = this._n(5); i--;) this._p(this.soft, x, y, z, nx * 2 + R(1), ny * 2 + R(1), nz * 2 + R(1), { life: 0.35, g: -6, s0: 0.1, s1: 0.32, a: 0.75, c: [0.35, 0.02, 0.02] }); return; }
    if (kind === 'metal') this.sparks(x, y, z, { nx, ny, nz, n: 8 });
    const c = kind === 'snow' ? [0.9, 0.93, 1] : kind === 'metal' ? [0.4, 0.4, 0.42] : kind === 'grass' ? [0.3, 0.26, 0.16] : [0.62, 0.55, 0.46];
    for (let i = this._n(kind === 'metal' ? 2 : 5); i--;) this._p(this.soft, x, y, z, nx * (1 + Math.random() * 2) + R(0.7), ny * 2 + Math.random(), nz * (1 + Math.random() * 2) + R(0.7), { life: 0.5 + Math.random() * 0.4, g: -2, drag: 2.5, s0: 0.12, s1: 0.75, a: 0.55, c });
  }
  decal(x, y, z, nx, ny, nz, size = 0.14) { const d = this._d; d.position.set(x + nx * 0.012, y + ny * 0.012, z + nz * 0.012); d.lookAt(x + nx * 2, y + ny * 2, z + nz * 2); d.rotateZ(Math.random() * 6); d.scale.setScalar(size * (0.8 + Math.random() * 0.5)); d.updateMatrix(); this.dec.setMatrixAt(this.decI, d.matrix); this.decI = (this.decI + 1) % this.decN; this.dec.count = Math.max(this.dec.count, this.decI, this.dec.count === this.decN ? this.decN : 0); if (this.decI === 0) this.dec.count = this.decN; this.dec.instanceMatrix.needsUpdate = true; }
  explosion(x, y, z, size = 1) {
    for (let i = this._n(18); i--;) this._p(this.glow, x + R(0.4), y + 0.3, z + R(0.4), R(6) * size, Math.random() * 7 * size, R(6) * size, { life: 0.3 + Math.random() * 0.4, drag: 4, s0: 1.2 * size, s1: 3.4 * size, a: 0.8, c: [4, 1.7, 0.45], c2: [0.8, 0.1, 0.02], in: 40 });
    for (let i = this._n(20); i--;) this._p(this.soft, x + R(0.8 * size), y + Math.random() * size, z + R(0.8 * size), R(3.4) * size, 1.5 + Math.random() * 4, R(3.4) * size, { life: 1.6 + Math.random() * 1.8, drag: 1.7, s0: 1.4 * size, s1: 5 * size, a: 0.72, c: [0.1, 0.085, 0.075], c2: [0.4, 0.38, 0.36], spin: R(1), in: 6 });
    this.sparks(x, y + 0.4, z, { n: 34, speed: 15 * size, ny: 1, life: 1.1, size: 0.11 }); this.flash(x, y + 1, z, 240 * size, 0.4);
  }
  flash(x, y, z, i = 40, d = 0.06, col = 0xffb060) { const L = this.lights.reduce((a, b) => (b.t < a.t ? b : a)); L.l.position.set(x, y, z); L.l.color.set(col); L.t = L.d = d; L.i = i; }
  tracer(ax, ay, az, bx, by, bz, col = 0xffd890) { const len = Math.hypot(bx - ax, by - ay, bz - az); if (len < 2) return; let t = this.tr.find((q) => !q.on); if (!t) { if (this.tr.length > 24) return; t = { m: new THREE.Mesh(this.trGeo, this.trMat.clone()) }; t.m.frustumCulled = false; this.r.scene.add(t.m); this.tr.push(t); } t.on = true; t.d = 0; t.len = len; t.a = [ax, ay, az]; t.dir = [(bx - ax) / len, (by - ay) / len, (bz - az) / len]; t.m.material.color.set(col); t.m.visible = true; t.m.position.set(ax, ay, az); t.m.lookAt(bx, by, bz); }
  update(dt) {
    const sc = this.r.h * this.r.gl.getPixelRatio() / (2 * Math.tan(this.r.camera.fov * Math.PI / 360)); this.soft.mat.uniforms.uScale.value = this.glow.mat.uniforms.uScale.value = sc;
    this.soft.update(dt); this.glow.update(dt);
    for (const L of this.lights) { L.t = Math.max(0, L.t - dt); L.l.intensity = L.i * (L.t / L.d) ** 1.5; }
    for (const t of this.tr) if (t.on) { t.d += dt * 260; const L = Math.min(9, t.len - t.d); if (L <= 0) { t.on = false; t.m.visible = false; continue; } t.m.position.set(t.a[0] + t.dir[0] * t.d, t.a[1] + t.dir[1] * t.d, t.a[2] + t.dir[2] * t.d); t.m.scale.set(1, 1, L); }
  }
  clear() { this.soft.p.length = this.glow.p.length = 0; this.dec.count = 0; this.decI = 0; }
}

/** Tyre marks: a ring buffer of quads laid on the road. */
export class SkidMarks {
  constructor(scene, max = 900) {
    this.max = max; this.i = 0; this.last = new Map(); const g = new THREE.BufferGeometry(); this.pos = new THREE.BufferAttribute(new Float32Array(max * 12), 3); this.a = new THREE.BufferAttribute(new Float32Array(max * 4), 1); const idx = []; for (let k = 0; k < max; k++) { const b = k * 4; idx.push(b, b + 1, b + 2, b + 2, b + 1, b + 3); }
    g.setAttribute('position', this.pos); g.setAttribute('aA', this.a); g.setIndex(idx);
    this.mesh = new THREE.Mesh(g, new THREE.ShaderMaterial({ transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -3, side: THREE.DoubleSide, vertexShader: 'attribute float aA; varying float v; void main(){ v=aA; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.0); }', fragmentShader: 'varying float v; void main(){ gl_FragColor=vec4(0.012,0.012,0.014,v*0.62); }' })); this.mesh.frustumCulled = false; this.mesh.renderOrder = 2; scene.add(this.mesh);
  }
  add(id, x, y, z, rx, rz, w, alpha) {
    const p = this.last.get(id), cur = [x - rx * w, y, z - rz * w, x + rx * w, y, z + rz * w, alpha]; 
    if (!p) { this.last.set(id, cur); return; } if (Math.hypot(p[0] - cur[0], p[2] - cur[2]) < 0.35) return; if (Math.hypot(p[0] - cur[0], p[2] - cur[2]) > 4) { this.last.set(id, cur); return; }
    const k = this.i, P = this.pos.array, A = this.a.array; P.set([p[0], p[1], p[2], p[3], p[4], p[5], cur[0], cur[1], cur[2], cur[3], cur[4], cur[5]], k * 12); A.set([p[6], p[6], alpha, alpha], k * 4); this.i = (k + 1) % this.max; this.last.set(id, cur); this.pos.needsUpdate = this.a.needsUpdate = true;
  }
  lift(id) { this.last.delete(id); }
  clear() { this.a.array.fill(0); this.a.needsUpdate = true; this.last.clear(); }
}
