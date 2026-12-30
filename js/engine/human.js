// Animated humans built from the CC0 Quaternius rigs. Every look is merged into ONE skinned mesh (one draw call)
// with vertex colours painted per body region, so the same rig becomes a footballer, soldier or pedestrian.
// The animator blends locomotion by speed/direction and layers upper-body poses (aiming, carrying) on top.
import * as THREE from 'three';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { clamp, damp, wrapAngle } from './math.js';
import { buildFace, faceDetail, faceHead, faceUniforms, identity, loadHead, headReady } from './face.js';

export const SKINS = [[0.53, 0.35, 0.24], [0.5, 0.31, 0.19], [0.36, 0.21, 0.12], [0.2, 0.11, 0.065], [0.6, 0.41, 0.3], [0.11, 0.06, 0.04]];
export const HAIRS = [[0.02, 0.014, 0.01], [0.06, 0.032, 0.015], [0.2, 0.11, 0.04], [0.42, 0.28, 0.11], [0.3, 0.3, 0.3], [0.16, 0.05, 0.02]];
const FINGER = /^(Index|Middle|Ring|Pinky|Thumb)\d/;
const UPPER = /^(Abdomen|Torso|Chest|Neck|Head|Shoulder|UpperArm|LowerArm|Wrist|Index|Middle|Ring|Pinky|Thumb)/;
const _a = new THREE.Vector3(), _b = new THREE.Vector3(), _q = new THREE.Quaternion(), _q2 = new THREE.Quaternion(), _q3 = new THREE.Quaternion(), _r1 = new THREE.Vector3(), _r2 = new THREE.Vector3(), _r3 = new THREE.Vector3(), _r4 = new THREE.Vector3();
const templates = new Map(), clipCache = new Map();
const live = new Set(); // humans in the world, for distance-based detail
export const clearHumans = () => { templates.clear(); clipCache.clear(); live.clear(); };
/** Swaps every human beyond NEAR metres (scaled by zoom) to the light geometry. Called once per frame by the studio loop. */
const NEAR = 7;
export function updateHumanDetail(camera) {
  const zoom = Math.tan(camera.fov * Math.PI / 360) / 0.577, near = NEAR / Math.max(0.05, zoom), e = camera.matrixWorld.elements;
  for (const h of live) { if (!h.geoLow) continue; const p = h.root.position, d = Math.hypot(p.x - e[12], p.y + 1 - e[13], p.z - e[14]), low = d > near * (h.low ? 0.9 : 1.1); if (low !== h.low) { h.low = low; h.mesh.geometry = low ? h.geoLow : h.geoHigh; } }
}

/** Clips by short name, plus :upper / :lower halves. */
function clipsOf(gltf, name) {
  if (clipCache.has(name)) return clipCache.get(name);
  const out = {};
  for (const a of gltf.animations) {
    const n = a.name.split('|').pop(); if (out[n]) continue;
    const c = a.clone(); c.name = n; c.tracks = c.tracks.filter((t) => !t.name.endsWith('.scale'));
    out[n] = c;
    for (const [k, up] of [['upper', true], ['lower', false]]) { const h = c.clone(); h.name = `${n}:${k}`; h.tracks = c.tracks.filter((t) => UPPER.test(t.name) === up); out[h.name] = h; }
    const lt = out[`${n}:upper`].clone(); lt.name = `${n}:light`; lt.tracks = lt.tracks.filter((t) => !FINGER.test(t.name)); out[lt.name] = lt;
  }
  clipCache.set(name, out); return out;
}

/** Averages normals of coincident vertices unless the crease is sharp – turns the faceted rig into smooth cloth. */
function smoothNormals(P, N, R) {
  const m = new Map(); for (let i = 0; i < P.length; i += 3) { const k = `${Math.round(R[i] * 700)},${Math.round(R[i + 1] * 700)},${Math.round(R[i + 2] * 700)}`; let a = m.get(k); if (!a) m.set(k, a = []); a.push(i); }
  const O = N.slice(); for (const l of m.values()) for (const i of l) { let x = 0, y = 0, z = 0; for (const j of l) if (O[i] * O[j] + O[i + 1] * O[j + 1] + O[i + 2] * O[j + 2] > 0.35) { x += O[j]; y += O[j + 1]; z += O[j + 2]; } const q = Math.hypot(x, y, z) || 1; N[i] = x / q; N[i + 1] = y / q; N[i + 2] = z / q; }
}

/** Merges identical vertices (the painter works on loose triangles), so each one is skinned once instead of about six times. */
function indexed(a) {
  const n = a.zone.length, index = new Uint32Array(n), first = [], seen = new Map();
  for (let i = 0; i < n; i++) {
    const j = i * 3, k = i * 4, q = (v, s) => Math.round(v * s);
    const key = `${q(a.p[j], 3e4)},${q(a.p[j + 1], 3e4)},${q(a.p[j + 2], 3e4)},${q(a.n[j], 60)},${q(a.n[j + 1], 60)},${q(a.n[j + 2], 60)},${q(a.c[j], 250)},${q(a.c[j + 1], 250)},${q(a.c[j + 2], 250)},${a.zone[i]},${a.si[k]},${q(a.rest[j], 3e3)},${q(a.rest[j + 1], 3e3)}`;
    let v = seen.get(key); if (v === undefined) { v = first.length; seen.set(key, v); first.push(i); } index[i] = v;
  }
  const take = (src, size, Type) => { const out = new Type(first.length * size); first.forEach((i, v) => { for (let c = 0; c < size; c++) out[v * size + c] = src[i * size + c]; }); return new THREE.BufferAttribute(out, size); };
  const g = new THREE.BufferGeometry(); g.setAttribute('position', take(a.p, 3, Float32Array)); g.setAttribute('normal', take(a.n, 3, Float32Array)); g.setAttribute('color', take(a.c, 3, Float32Array)); g.setAttribute('aRest', take(a.rest, 3, Float32Array)); g.setAttribute('aZone', take(a.zone, 1, Float32Array)); g.setAttribute('skinIndex', take(a.si, 4, Uint16Array)); g.setAttribute('skinWeight', take(a.sw, 4, Float32Array));
  g.setIndex(new THREE.BufferAttribute(first.length < 65536 ? new Uint16Array(index) : index, 1)); return g;
}

/** Standard material whose clothing zones (aZone > 0) are painted per pixel from the rest pose: kits, numbers, camouflage. */
function clothMaterial(body, face) {
  const cloth = face ? { id: `${body?.id || 'plain'}+face`, uniforms: { ...body?.uniforms, ...faceUniforms(face) }, head: `${body?.head || ''}\n${faceHead}`, body: body?.body || '' } : body;
  const m = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.74, metalness: 0 }); m.userData.env = 0.6; if (!cloth) return m;
  m.userData.u = {}; for (const [k, v] of Object.entries(cloth.uniforms)) m.userData.u[k] = { value: Array.isArray(v) ? new THREE.Color(...v) : v };
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, m.userData.u);
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nattribute vec3 aRest; attribute float aZone; varying vec3 vRest; varying float vZone;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvRest=aRest; vZone=aZone;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>\nvarying vec3 vRest; varying float vZone;\n${Object.entries(cloth.uniforms).map(([k, v]) => `uniform ${Array.isArray(v) ? 'vec3' : typeof v === 'number' ? 'float' : 'sampler2D'} ${k};`).join('')}\n${cloth.head || ''}`)
      .replace('#include <color_fragment>', `#include <color_fragment>\n${face ? 'if(vZone>2.5){ vec3 R=vRest; diffuseColor.rgb=vZone<3.5?paintFace(diffuseColor.rgb,R):vZone<4.5?paintEye(normalize(R)):vZone<5.5?paintHair(diffuseColor.rgb,R):vZone<6.5?paintScarf(diffuseColor.rgb,R):vZone<7.5?paintBeard(diffuseColor.rgb,R):vZone<8.5?paintScalpHair(diffuseColor.rgb,R):paintScarfEdge(diffuseColor.rgb,R); } else ' : ''}if(vZone>0.5){ vec3 c=diffuseColor.rgb; vec3 R=vRest; bool arm=vZone>1.5; ${cloth.body} float wv=sin(R.x*900.0)*sin(R.y*900.0); diffuseColor.rgb=c*(0.96+0.05*wv); }`);
    if (face) s.fragmentShader = s.fragmentShader.replace('#include <roughnessmap_fragment>', '#include <roughnessmap_fragment>\nif(vZone>2.5) roughnessFactor=faceRough;').replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\nif(vZone>2.5&&vZone<3.5) totalEmissiveRadiance+=faceGlow*1.3;');
  };
  m.customProgramCacheKey = () => cloth.id; return m;
}
const zoneOf = (p) => (/Hair|Eye|Skin/.test(p.mat) ? 0 : /^(UpperArm|LowerArm|Shoulder|Wrist)/.test(p.bone) ? 2 : 1);

/** Shirt number texture (white digits on transparent), projected on back and front. */
function numberTexture(n) {
  const c = document.createElement('canvas'); c.width = 128; c.height = 128; const g = c.getContext('2d'); g.fillStyle = '#000'; g.fillRect(0, 0, 128, 128); g.fillStyle = '#fff'; g.font = '800 112px Orbitron, Impact, sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(String(n), 64, 70, 120); const t = new THREE.CanvasTexture(c); t.anisotropy = 4; return t;
}

/** look = { model, key, drop:[mesh/material names], colors:{Mat:[r,g,b]}, paint(info) → [r,g,b] | false (= remove triangle) } */
function buildTemplate(gltf, look) {
  const src = SkeletonUtils.clone(gltf.scene); src.updateMatrixWorld(true);
  const meshes = []; src.traverse((o) => { if (o.isSkinnedMesh) meshes.push(o); });
  const ref = meshes.reduce((a, b) => (b.skeleton.bones.length > a.skeleton.bones.length ? b : a)), bones = ref.skeleton.bones, refInv = ref.skeleton.boneInverses;
  const P = [], N = [], C = [], SI = [], SW = [], RS = [], ZN = [], v = new THREE.Vector3(), n = new THREE.Vector3(), w = new THREE.Vector3(), tmp = new THREE.Vector3(), Q = new THREE.Matrix4(), NQ = new THREE.Matrix3(), BM = bones.map((b, i) => new THREE.Matrix4().multiplyMatrices(b.matrixWorld, refInv[i]));
  for (const m of meshes) {
    const mat = m.material, g = m.geometry; if (look.face && headReady() && /_Head/.test(`${m.name} ${m.parent?.name}`)) continue; if (look.drop?.some((d) => mat.name === d || m.name.includes(d) || m.parent?.name.includes(d))) continue;
    const map = m.skeleton.bones.map((b) => bones.indexOf(b)); const j = map.findIndex((x) => x >= 0);
    Q.copy(refInv[map[j]]).invert().multiply(m.skeleton.boneInverses[j]); NQ.getNormalMatrix(Q);
    const pos = g.attributes.position, nor = g.attributes.normal, si = g.attributes.skinIndex, sw = g.attributes.skinWeight, idx = g.index;
    const base = look.colors?.[mat.name] || mat.color.toArray();
    for (let t = 0; t < idx.count; t += 3) {
      const tri = []; let cx = 0, cy = 0, cz = 0;
      for (let k = 0; k < 3; k++) {
        const i = idx.getX(t + k); v.fromBufferAttribute(pos, i).applyMatrix4(Q); n.fromBufferAttribute(nor, i).applyMatrix3(NQ).normalize();
        const I = [si.getX(i), si.getY(i), si.getZ(i), si.getW(i)].map((q) => Math.max(0, map[q])), W = [sw.getX(i), sw.getY(i), sw.getZ(i), sw.getW(i)]; const s = W[0] + W[1] + W[2] + W[3] || 1; for (let q = 0; q < 4; q++) W[q] /= s;
        w.set(0, 0, 0); let bi = 0; for (let q = 0; q < 4; q++) { if (W[q]) w.addScaledVector(tmp.copy(v).applyMatrix4(BM[I[q]]), W[q]); if (W[q] > W[bi]) bi = q; }
        tri.push([v.x, v.y, v.z, n.x, n.y, n.z, I, W, bones[I[bi]].name, w.x, w.y, w.z]); cx += w.x / 3; cy += w.y / 3; cz += w.z / 3;
      }
      let col = base, keep = true;
      const cols = tri.map((q) => { if (!look.paint) return col; const c = look.paint({ mat: mat.name, bone: q[8], x: q[9], y: q[10], z: q[11], cx, cy, cz, color: base }); if (c === false) keep = false; return c || col; });
      if (!keep) continue;
      tri.forEach((q, k) => { P.push(q[0], q[1], q[2]); N.push(q[3], q[4], q[5]); C.push(...cols[k]); SI.push(...q[6]); SW.push(...q[7]); RS.push(q[9], q[10], q[11]); ZN.push(look.zone ? look.zone({ mat: mat.name, bone: q[8], cy }) : 0); });
    }
  }
  smoothNormals(P, N, RS);
  const hb = bones.findIndex((b) => b.name === 'Head'), nb = bones.findIndex((b) => b.name === 'Neck');
  /** Body plus the realistic head at one detail level: rigid on the Head bone, blending into the neck. */
  const assemble = (lod) => {
    const out = { p: P.slice(), n: N.slice(), c: C.slice(), si: SI.slice(), sw: SW.slice(), rest: RS.slice(), zone: ZN.slice() }, face = look.face && buildFace(look.face, look.fit, lod);
    if (face) { const inv = BM[hb].clone().invert(), nm = new THREE.Matrix3().getNormalMatrix(inv); for (let i = 0; i < face.zone.length; i++) { const k = i * 3; v.set(face.p[k], face.p[k + 1], face.p[k + 2]); const h = clamp((v.y - 1.52) / 0.05, 0, 1); v.applyMatrix4(inv); n.set(face.n[k], face.n[k + 1], face.n[k + 2]).applyMatrix3(nm).normalize(); out.p.push(v.x, v.y, v.z); out.n.push(n.x, n.y, n.z); out.c.push(face.c[k], face.c[k + 1], face.c[k + 2]); out.si.push(hb, nb, 0, 0); out.sw.push(h, 1 - h, 0, 0); out.rest.push(face.rest[k], face.rest[k + 1], face.rest[k + 2]); out.zone.push(face.zone[i]); } }
    return indexed(out);
  };
  const face = look.face && headReady(), g = assemble(faceDetail()); if (face && faceDetail() === 0) g.low = assemble(1);
  const mesh = new THREE.SkinnedMesh(g, clothMaterial(look.cloth, face ? look.face : null)); mesh.name = 'body'; mesh.castShadow = true; mesh.receiveShadow = true; mesh.frustumCulled = false;
  const loose = []; src.traverse((o) => { if (o.isMesh) loose.push(o); }); loose.forEach((m) => m.removeFromParent()); // rigid props (e.g. a sword) too
  src.add(mesh); mesh.bind(new THREE.Skeleton(bones, refInv), new THREE.Matrix4());
  return src;
}

export { identity };
export async function humanTemplate(assets, look) {
  const key = look.key; if (templates.has(key)) return templates.get(key);
  const [gltf] = await Promise.all([assets.model(look.model || 'adventurer'), look.face ? loadHead() : null]);
  if (!templates.has(key)) templates.set(key, { scene: buildTemplate(gltf, look), clips: clipsOf(gltf, look.model || 'adventurer') });
  return templates.get(key);
}

const NAT = { Walk: 1.55, Run: 5.2, Run_Back: 3.4, Run_Left: 4.2, Run_Right: 4.2 };
export class Human {
  constructor(tpl, { scale = 1, light = false, uniforms = null } = {}) {
    this.root = new THREE.Group(); this.model = SkeletonUtils.clone(tpl.scene); this.root.add(this.model); this.model.scale.multiplyScalar(scale);
    this.bones = {}; this.model.traverse((o) => { if (o.isBone) this.bones[o.name] = o; if (o.isSkinnedMesh) this.mesh = o; });
    this.geoHigh = this.mesh.geometry; this.geoLow = this.geoHigh.low || null; this.low = false; live.add(this);
    if (uniforms) { const src = this.mesh.material, m = this.mesh.material = src.clone(); m.userData.env = 0.6; m.onBeforeCompile = src.onBeforeCompile; m.customProgramCacheKey = src.customProgramCacheKey; const u = {}; for (const [k, v] of Object.entries(src.userData.u || {})) u[k] = { value: v.value }; for (const [k, v] of Object.entries(uniforms)) u[k] = { value: v }; const inject = src.onBeforeCompile; m.onBeforeCompile = (sh, r) => { inject.call(src, sh, r); Object.assign(sh.uniforms, u); }; }
    this.mixer = new THREE.AnimationMixer(this.model); this.clips = tpl.clips; this.upperKey = light ? 'light' : 'upper'; this.act = {}; this.loco = { Idle_Neutral: 1 }; this.w = {}; this.pose = null; this.poseW = 0; this.one = null; this.oneW = 0; this.speed = 0; this.dir = 0; this.aimPitch = 0; this.phase = Math.random();
  }
  _a(name) { let a = this.act[name]; if (!a) { const c = this.clips[name]; if (!c) return null; a = this.act[name] = this.mixer.clipAction(c); a.play(); a.setEffectiveWeight(0); if (/^(Idle|Walk|Run)/.test(name)) a.time = this.phase * c.duration; } return a; }
  /** speed in m/s; dir = movement direction relative to facing (0 = forward). */
  move(speed, dir = 0) { this.speed = speed; this.dir = dir; }
  /** Upper-body pose layer, e.g. 'Idle_Gun_Pointing'. null clears it. */
  setPose(name) { if (this.pose !== name) { this.prevPose = this.pose; this.pose = name; } }
  /** Full-body (or upper-only) one-shot. Returns its duration. */
  once(name, { rate = 1, upper = false, hold = false, fade = 0.12, from = 0 } = {}) {
    const key = upper ? `${name}:${this.upperKey}` : name, c = this.clips[key]; if (!c) return 0;
    this.one?.a.stop(); delete this.act[this.one?.key]; const a = this.mixer.clipAction(c); a.reset(); a.setLoop(THREE.LoopOnce, 1); a.clampWhenFinished = true; a.timeScale = rate; a.time = from; a.play(); a.setEffectiveWeight(0.001); this.act[key] = a;
    this.one = { key, a, upper, hold, fade, t: 0, dur: (c.duration - from) / rate }; return this.one.dur;
  }
  stopOnce() { if (this.one) { this.one.hold = false; this.one.t = Math.max(this.one.t, this.one.dur - this.one.fade); } }
  get busy() { return !!this.one; }
  update(dt) {
    const s = this.speed, d = wrapAngle(this.dir), tgt = {}; const back = Math.abs(d) > 2.2, side = !back && Math.abs(d) > 0.9;
    const walk = clamp(s / 1.2, 0, 1), run = clamp((s - 2) / 1.8, 0, 1); tgt.Idle_Neutral = 1 - walk;
    if (back) tgt.Run_Back = walk; else if (side) tgt[d > 0 ? 'Run_Left' : 'Run_Right'] = walk; else { tgt.Walk = walk * (1 - run); tgt.Run = walk * run; }
    if (this.one) { const o = this.one; o.t += dt; const inn = clamp(o.t / o.fade, 0, 1), out = o.hold ? 1 : clamp((o.dur - o.t) / o.fade, 0, 1); this.oneW = Math.min(inn, out); if (!o.hold && o.t >= o.dur) { o.a.stop(); delete this.act[o.key]; this.one = null; this.oneW = 0; } } else this.oneW = 0;
    this.poseW = damp(this.poseW, this.pose ? 1 : 0, 10, dt); const full = this.one && !this.one.upper ? 1 - this.oneW : 1, up = full * (this.one?.upper ? 1 - this.oneW : 1);
    for (const k of new Set([...Object.keys(this.w), ...Object.keys(tgt)])) {
      const w = this.w[k] = damp(this.w[k] ?? (k === 'Idle_Neutral' ? 1 : 0), tgt[k] || 0, 11, dt); if (w < 0.004 && !tgt[k]) { delete this.w[k]; this._off(`${k}:lower`); this._off(`${k}:${this.upperKey}`); continue; }
      const rate = NAT[k] ? clamp(s / NAT[k], 0.55, 1.75) : 1; const lo = this._a(`${k}:lower`), hi = this._a(`${k}:${this.upperKey}`);
      if (lo) { lo.setEffectiveWeight(w * full); lo.setEffectiveTimeScale(rate); } if (hi) { hi.setEffectiveWeight(w * up * (1 - this.poseW)); hi.setEffectiveTimeScale(rate); if (lo) hi.time = lo.time; }
    }
    const pk = this.pose || this.prevPose; if (pk) { const p = this._a(`${pk}:${this.upperKey}`); p?.setEffectiveWeight(this.poseW * up); if (this.prevPose && this.prevPose !== pk) this._off(`${this.prevPose}:${this.upperKey}`); }
    if (this.one) this.one.a.setEffectiveWeight(Math.max(0.0001, this.oneW));
    this.mixer.update(dt);
    if (this.aimPitch) { this.bones.Torso?.rotateX(-this.aimPitch * 0.5); this.bones.Chest?.rotateX(-this.aimPitch * 0.5); }
  }
  /** Bends a limb so bone→child points along a world direction (weight 0…1). Call after update(). */
  aimBone(name, child, dx, dy, dz, w = 1) {
    const b = this.bones[name], c = this.bones[child]; if (!b || !c || w <= 0) return; b.updateWorldMatrix(true, false); c.updateWorldMatrix(false, false); _a.setFromMatrixPosition(b.matrixWorld); _b.setFromMatrixPosition(c.matrixWorld).sub(_a).normalize(); _q.setFromUnitVectors(_b, _a.set(dx, dy, dz).normalize()); _q2.identity().slerp(_q, w); b.parent.getWorldQuaternion(_q); const inv = _q3.copy(_q).invert(); b.quaternion.premultiply(_q).premultiply(_q2).premultiply(inv); b.updateMatrix(); b.updateMatrixWorld(true);
  }
  /** Two-bone IK: places the end joint at a world target; pole = preferred elbow / knee direction. */
  reach(upper, lower, end, tx, ty, tz, px, py, pz, lenB = 0) {
    const a = this.bones[upper], b = this.bones[lower]; if (!a || !b) return; a.updateWorldMatrix(true, true); const A = _r1.setFromMatrixPosition(a.matrixWorld), B = _r2.setFromMatrixPosition(b.matrixWorld), l1 = A.distanceTo(B), l2 = lenB || B.distanceTo(_r3.setFromMatrixPosition(this.bones[end].matrixWorld)); const D = _r3.set(tx, ty, tz).sub(A), d = Math.min(D.length(), (l1 + l2) * 0.999); D.normalize(); const c = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), h = l1 * Math.sqrt(Math.max(0, 1 - c * c)); const P = _r4.set(px, py, pz); P.addScaledVector(D, -P.dot(D)).normalize(); const ex = D.x * l1 * c + P.x * h, ey = D.y * l1 * c + P.y * h, ez = D.z * l1 * c + P.z * h, Ax = A.x, Ay = A.y, Az = A.z; this.aimBone(upper, lower, ex, ey, ez); this.aimBone(lower, end, tx - Ax - ex, ty - Ay - ey, tz - Az - ez);
  }
  /** Kneel: lowers the hips and re-plants the legs (0 = standing, 1 = crouched). Call after update(). */
  kneel(k) {
    if (k < 0.02) return; this.root.updateMatrixWorld(true); const s = this.root.getWorldScale(_r1).y, yaw = this.root.rotation.y, sn = Math.sin(yaw), cs = Math.cos(yaw), hip = this.bones.Body, w = (o, v) => v.setFromMatrixPosition(o.matrixWorld); const shift = (b, dx, dy, dz) => { const v = w(b, new THREE.Vector3()); v.x += dx; v.y += dy; v.z += dz; b.parent.worldToLocal(v); b.position.copy(v); b.updateMatrixWorld(true); };
    shift(hip, 0, -0.44 * k * s, 0); shift(this.bones.FootL, sn * 0.3 * k * s, 0, cs * 0.3 * k * s); shift(this.bones.FootR, -sn * 0.28 * k * s, 0.03 * k, -cs * 0.28 * k * s); for (const q of ['L', 'R']) { const f = w(this.bones[`Foot${q}`], new THREE.Vector3()), L = 0.44 * s; this.reach(`UpperLeg${q}`, `LowerLeg${q}`, `Foot${q}`, f.x, f.y + 0.06, f.z, sn, q === 'R' ? -0.5 : 0.35, cs, L); }
  }
  _off(k) { const a = this.act[k]; if (a) { a.stop(); delete this.act[k]; } }
  /** Attach an object to a bone, compensating the rig's internal scale. */
  attach(bone, obj, pos = [0, 0, 0], rot = [0, 0, 0]) { const b = this.bones[bone]; this.root.updateMatrixWorld(true); const s = b.getWorldScale(new THREE.Vector3()), r = this.root.getWorldScale(new THREE.Vector3()); const g = new THREE.Group(); g.scale.setScalar(r.x / s.x); g.position.set(...pos).multiplyScalar(r.x / s.x); g.rotation.set(...rot); g.add(obj); b.add(g); return g; }
  dispose() { live.delete(this); this.mixer.stopAllAction(); this.root.removeFromParent(); this.mesh.skeleton.dispose(); }
}

// ------------------------------------------------------------------ looks

/** Everyday clothes: the source model's pauldrons are left out. */
const NOPADS = (p) => (/^(Metal|Gold)$/.test(p.mat) && p.cy > 1.2 ? false : null);
/** Where the head sits on each body. */
const FIT = { hooded_adventurer: { top: 1.76, cz: 0.05, scale: 1.06 } };
/** Everyday person: jacket / T-shirt, trousers / shorts, shoes, skin, hair. */
export function civilianLook(r, id) {
  const hue = () => new THREE.Color().setHSL(r(), 0.12 + r() * 0.38, 0.06 + r() * 0.24).toArray(), fem = r() < 0.4, skin = r.pick(SKINS), hr = r.pick(HAIRS), hair = (hr === HAIRS[4] && (fem || r() < 0.5)) || skin[0] < 0.25 ? HAIRS[0] : hr, top = hue(), trim = hue(), pants = r.pick([[0.03, 0.045, 0.09], [0.02, 0.02, 0.025], [0.2, 0.16, 0.1], [0.08, 0.09, 0.1], [0.06, 0.08, 0.05]]), tee = r() < 0.55, beard = r() < 0.35;
  const face = identity(id * 13 + 5, { female: fem, skin, hair }); if (!fem) face.beard = beard ? (r() < 0.5 ? 1 : 0.6) : r() < 0.5 ? 0.3 : 0;
  if (fem) return { key: `civ${id}`, face, fit: FIT.hooded_adventurer, model: 'hooded_adventurer', drop: ['Sword'], paint: (p) => NOPADS(p) ?? (/^LowerArm/.test(p.bone) && p.mat !== 'Skin' ? (face.style === 'hijab' ? top : skin) : null), colors: { Skin: skin, Brown: hair, Black: face.style === 'hijab' ? top : pants, LightBrown: top, DarkBrown: top.map((v) => v * 0.75), Metal: top.map((v) => v * 0.6), Gold: top.map((v) => v * 0.6) } };
  return { key: `civ${id}`, face, model: 'adventurer', drop: ['Backpack'], colors: { Skin: skin, Hair: hair, Eyebrows: hair, Green: top, LightGreen: trim, Brown: pants, Brown2: pants, Grey: [0.6, 0.6, 0.6], Black: r.pick([[0.02, 0.02, 0.02], [0.5, 0.5, 0.5], [0.15, 0.07, 0.03]]) },
    paint: (p) => (tee && p.mat !== 'Skin' && /^LowerArm/.test(p.bone) ? skin : p.mat === 'Hair' && !beard && p.cy < 1.69 && p.cz > -0.02 ? false : null) };
}
/** Footballer: shirt pattern, number, sleeve trim, shorts, bare knees, socks with band, boots – painted per pixel. */
export function footballerLook(kit, skinI, hairI, id, { keeper = false, beard = false, bald = false, seed = undefined } = {}) {
  const skin = SKINS[skinI % SKINS.length], hair = HAIRS[hairI % HAIRS.length], L = (h) => new THREE.Color(h).toArray();
  const face = identity(seed ?? skinI * 31 + hairI * 7 + 3, { skin, hair }); face.beard = beard ? 1 : seed % 3 === 0 ? 0.45 : 0; if (bald) face.style = seed % 2 ? 'bald' : 'buzz'; else if (face.style === 'bald') face.style = 'crop';
  return { key: `fb${id}`, face, model: 'adventurer', drop: ['Backpack'], colors: { Skin: skin, Hair: hair, Eyebrows: hair }, zone: zoneOf,
    paint: (p) => (p.mat === 'Hair' ? (p.cy < 1.69 && p.cz > -0.02 ? (beard ? hair : false) : bald ? false : hair) : p.mat === 'Skin' && keeper && /^(Wrist|Index|Middle|Ring|Pinky|Thumb)/.test(p.bone) ? [0.8, 0.8, 0.8] : null),
    cloth: { id: 'kit', uniforms: { kShirt: L(keeper ? kit.gk : kit.shirt), kTrim: L(keeper ? '#111111' : kit.trim), kShorts: L(keeper ? '#181818' : kit.shorts), kSocks: L(keeper ? kit.gk : kit.socks), kBoot: L(kit.boot || '#0c0c0c'), kSkin: skin, kNumCol: L(kit.num || kit.trim), kPat: keeper ? 0 : { plain: 0, stripes: 1, sash: 2, hoops: 3, halves: 4 }[kit.pattern || 'plain'], kKeeper: keeper ? 1 : 0, kNum: blank() },
      body: `
        if(arm){ float ax=abs(R.x); c= ax>0.385&&kKeeper<0.5 ? kSkin : ax>0.36&&kKeeper<0.5 ? kTrim : kShirt; }
        else if(R.y<0.10) c=kBoot; else if(R.y<0.445) c= R.y>0.40?kTrim:(R.y>0.385&&R.y<0.392?kTrim:kSocks); else if(R.y<0.56) c=kSkin; else if(R.y<0.975){ c=kShorts; if(abs(R.x)>0.165&&R.y>0.6) c=kTrim; }
        else { c=kShirt; if(kPat>0.5&&kPat<1.5) c=mix(kShirt,kTrim,step(0.0,sin(R.x*46.0+1.57))); else if(kPat<2.5&&kPat>1.5) c=mix(kShirt,kTrim,step(abs(R.y-1.24-R.x*0.95),0.05)); else if(kPat<3.5&&kPat>2.5) c=mix(kShirt,kTrim,step(0.0,sin(R.y*40.0))); else if(kPat>3.5) c=R.x>0.0?kShirt:kTrim; if(R.y>1.475) c=kTrim;
          bool bk=R.z<0.0; vec2 q=bk?vec2(0.5-R.x/0.2,(R.y-1.15)/0.24):vec2(-1.0); if(!bk&&length(vec2(R.x-0.075,(R.y-1.34)*0.85))<0.021) c=kNumCol; if(bk&&kPat>0.5&&kPat<4.5&&abs(R.x)<0.135&&R.y>1.13&&R.y<1.42) c=kShirt; if(q.x>0.0&&q.x<1.0&&q.y>0.0&&q.y<1.0){ float k=texture2D(kNum,q).r; c=mix(c,kNumCol,smoothstep(0.4,0.6,k)); } }` } };
}
let _blank; const blank = () => (_blank ||= new THREE.DataTexture(new Uint8Array([0, 0, 0, 255]), 1, 1)); const nums = new Map();
export const shirtNumber = (n) => { if (!nums.has(n)) nums.set(n, numberTexture(n)); return nums.get(n); };
/** Soldier in camouflage fatigues with a plate carrier; helmet and rifle are attached separately. */
export function soldierLook(id, { a = [0.06, 0.07, 0.035], b = [0.03, 0.036, 0.02], c = [0.13, 0.115, 0.065], vest = [0.025, 0.028, 0.022], mask = false, skin = SKINS[1], pack = false, seed = 0 } = {}) {
  const face = identity(String(id).charCodeAt(0) * 3 + seed * 11, { skin, mask: mask ? 1 : 0, maskC: vest, style: 'buzz', beard: 0.6, age: 0.6 });
  return { key: `sol${id}`, face, model: 'adventurer', drop: pack ? ['Gold'] : ['Backpack'], colors: { Skin: skin, Black: [0.02, 0.018, 0.015], Grey: [0.03, 0.03, 0.03] }, zone: (p) => (p.mat === 'Black' || p.mat === 'Grey' ? 0 : zoneOf(p)),
    paint: (p) => (p.mat === 'Hair' ? (mask ? vest : null) : p.mat === 'Skin' ? (/^(Head|Neck)/.test(p.bone) ? (mask && (p.y < 1.655 || p.z < 0.03) ? vest : null) : [0.03, 0.03, 0.028]) : null),
    cloth: { id: 'camo', uniforms: { cA: a, cB: b, cC: c, cV: vest }, head: 'float cn(vec3 p){ return sin(p.x*21.0+sin(p.y*17.0)*1.7)+sin(p.y*27.0-p.z*23.0+sin(p.x*31.0))+sin(p.z*19.0+p.x*13.0+p.y*9.0); }',
      body: `float n=cn(R),m=cn(R.zxy*1.35+3.0); c=n>0.75?cC:m>0.9?cB:cA; if(!arm&&R.y>1.08&&R.y<1.5&&abs(R.x)<0.215){ c=cV*(0.85+0.3*step(0.0,sin(R.y*95.0))); if(R.z>0.0&&R.y<1.27){ float u=fract(R.x*9.5+0.5); c=cV*(u<0.1?0.4:1.35); if(R.y>1.24) c=cV*0.6; } } if(R.y<0.14) c=vec3(0.02,0.018,0.015); if(!arm&&R.y>0.97&&R.y<1.02) c=vec3(0.02);` } };
}
