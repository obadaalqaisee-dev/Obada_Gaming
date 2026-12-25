// Reusable instanced scenery: trees, crowds, ad boards, buildings, lamps, rocks.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { canvasTexture, foliage, facade, surface, material } from './textures.js';
import { rng, noise2, clamp } from './math.js';

const M = new THREE.Matrix4(), Q = new THREE.Quaternion(), E = new THREE.Euler(), V = new THREE.Vector3(), S = new THREE.Vector3(), C = new THREE.Color();
/** list: [{ x,y,z, s|sx/sy/sz, ry, rx?, rz?, color? }] → InstancedMesh */
export function instances(geo, mat, list, { shadow = true, receive = false } = {}) {
  const m = new THREE.InstancedMesh(geo, mat, Math.max(1, list.length)); m.count = list.length;
  list.forEach((o, i) => { E.set(o.rx || 0, o.ry || 0, o.rz || 0); M.compose(V.set(o.x, o.y || 0, o.z), Q.setFromEuler(E), S.set(o.sx ?? o.s ?? 1, o.sy ?? o.s ?? 1, o.sz ?? o.s ?? 1)); m.setMatrixAt(i, M); if (o.color != null) m.setColorAt(i, C.set(o.color)); });
  m.castShadow = shadow; m.receiveShadow = receive; m.computeBoundingSphere(); return m;
}
/** Splits a long instance list into spatial chunks so frustum culling works. */
export function chunked(geo, mat, list, size = 160, opt) { const g = new THREE.Group(), map = new Map(); for (const o of list) { const k = `${Math.floor(o.x / size)},${Math.floor(o.z / size)}`; if (!map.has(k)) map.set(k, []); map.get(k).push(o); } for (const l of map.values()) g.add(instances(geo, mat, l, opt)); return g; }

function cards(n, w, h, y) { const parts = []; for (let i = 0; i < n; i++) { const p = new THREE.PlaneGeometry(w, h); p.translate(0, y, 0); p.rotateY((i / n) * Math.PI); parts.push(p); } const g = mergeGeometries(parts), P = g.attributes.position, N = g.attributes.normal; for (let i = 0; i < P.count; i++) { V.set(P.getX(i) * 0.9, (P.getY(i) - y) * 0.7 + h * 0.35, P.getZ(i) * 0.9).normalize(); N.setXYZ(i, V.x, V.y, V.z); } return g; }
/** Trees: alpha-tested foliage cards with spherical normals + trunk; sways in the vertex shader. */
export function trees(list, kind = 'oak') {
  const g = new THREE.Group(), t = foliage(kind), leaf = new THREE.MeshStandardMaterial({ map: t, alphaTest: 0.45, side: THREE.DoubleSide, roughness: 0.95 }); leaf.userData.env = 0.6;
  leaf.onBeforeCompile = (s) => { s.uniforms.uT = trees.time; s.vertexShader = `uniform float uT;\n${s.vertexShader}`.replace('#include <begin_vertex>', '#include <begin_vertex>\n#ifdef USE_INSTANCING\nfloat ph=instanceMatrix[3].x*0.3+instanceMatrix[3].z*0.2; transformed.x+=sin(uT*1.3+ph)*0.035*max(position.y-1.0,0.0); transformed.z+=cos(uT*1.1+ph)*0.025*max(position.y-1.0,0.0);\n#endif'); s.fragmentShader = s.fragmentShader.replace('#include <normal_fragment_begin>', '#include <normal_fragment_begin>\nnormal=normalize(vNormal);'); };
  const geo = kind === 'palm' ? (() => { const a = []; for (let i = 0; i < 3; i++) { const p = new THREE.PlaneGeometry(5.4, 5.4); p.translate(0, 6.6, 0); p.rotateY(i * Math.PI / 3); a.push(p); } return mergeGeometries(a); })() : kind === 'pine' ? cards(4, 4.6, 8.4, 5) : (() => { const a = cards(4, 5.8, 5.4, 5), b = new THREE.PlaneGeometry(5, 5); b.rotateX(-Math.PI / 2); b.translate(0, 5, 0); return mergeGeometries([a, b]); })();
  const trunk = new THREE.CylinderGeometry(kind === 'palm' ? 0.13 : 0.14, kind === 'palm' ? 0.2 : 0.26, kind === 'palm' ? 6.4 : 4, 7); trunk.translate(0, kind === 'palm' ? 3.2 : 1.9, 0);
  g.add(chunked(geo, leaf, list.map((o) => ({ ...o, color: o.color ?? new THREE.Color().setHSL(0.25, 0.1, 0.72 + ((o.x * 13.7) % 1) * 0.2) }))), chunked(trunk, new THREE.MeshStandardMaterial({ color: kind === 'palm' ? 0x8a7452 : 0x4a3828, roughness: 0.95 }), list.map((o) => ({ ...o, color: null })))); return g;
}
trees.time = { value: 0 };

export function rocks(list, tone) { const g = new THREE.IcosahedronGeometry(1, 2), P = g.attributes.position; for (let i = 0; i < P.count; i++) { V.fromBufferAttribute(P, i); const k = 0.72 + noise2(V.x * 1.7 + 5, V.z * 1.7 + V.y * 2.3) * 0.6; P.setXYZ(i, V.x * k, V.y * k * 0.75, V.z * k); } g.computeVertexNormals(); return chunked(g, material(surface.rock(...(tone || [])), { repeat: [2, 1] }), list, 200, { receive: true }); }

/** Animated seated crowd: camera-independent cards with per-person colours; `excite` 0..1 makes them jump. */
export function crowd(list) {
  const tex = canvasTexture(64, 96, (g) => { g.clearRect(0, 0, 64, 96); g.fillStyle = '#fff'; g.beginPath(); g.roundRect(12, 34, 40, 62, 12); g.fill(); g.fillStyle = '#c08a60'; g.beginPath(); g.arc(32, 21, 12, 0, 7); g.fill(); g.fillStyle = '#2a1c12'; g.beginPath(); g.arc(32, 17, 12.5, Math.PI, 0); g.fill(); g.fillStyle = 'rgba(0,0,0,.25)'; g.fillRect(30, 40, 3, 50); });
  const m = new THREE.MeshLambertMaterial({ map: tex, alphaTest: 0.5, side: THREE.DoubleSide }), u = { uT: { value: 0 }, uEx: { value: 0.1 } }; m.onBeforeCompile = (s) => { Object.assign(s.uniforms, u); s.vertexShader = `uniform float uT,uEx;\n${s.vertexShader}`.replace('#include <begin_vertex>', '#include <begin_vertex>\n#ifdef USE_INSTANCING\nfloat ph=fract(sin(dot(instanceMatrix[3].xyz,vec3(12.9,78.2,37.7)))*4375.5); transformed.y+=max(0.0,sin(uT*(6.0+ph*4.0)+ph*40.0))*uEx*0.42*step(ph,0.25+uEx); transformed.x+=sin(uT*2.0+ph*30.0)*0.05;\n#endif'); s.fragmentShader = s.fragmentShader.replace('#include <color_fragment>', '#ifdef USE_COLOR\nif(diffuseColor.r>0.92&&diffuseColor.b>0.92) diffuseColor.rgb*=vColor; else if(diffuseColor.a>0.0) diffuseColor.rgb*=0.55+0.6*fract(vColor.r*7.0+vColor.g*3.0);\n#endif'); };
  const geo = new THREE.PlaneGeometry(0.58, 0.88); geo.translate(0, 0.42, 0); const g = chunked(geo, m, list, 60, { shadow: false }); g.userData = { u, update(dt, ex) { u.uT.value += dt; u.uEx.value += (ex - u.uEx.value) * Math.min(1, dt * 3); } }; return g;
}

export const SPONSORS = [['OBADA GAMING', '#d4af37', '#0a0a0a'], ['TORNADO', '#ffffff', '#0b4fae'], ['CROWN ENERGY', '#111111', '#ffd21f'], ['AL QAISEE', '#ffffff', '#8c1022'], ['FALCON TYRES', '#ffdd00', '#141414'], ['ROYAL TELECOM', '#ffffff', '#0d7a5f'], ['NOVA FUEL', '#ffffff', '#e0451f'], ['ATLAS AIR', '#0b2a55', '#eef3f8']];
export const boardTexture = (i, w = 1024, h = 128) => canvasTexture(w, h, (g) => { const [n, fg, bg] = SPONSORS[i % SPONSORS.length]; g.fillStyle = bg; g.fillRect(0, 0, w, h); g.fillStyle = 'rgba(255,255,255,.09)'; g.beginPath(); g.moveTo(0, h); g.lineTo(w * 0.24, 0); g.lineTo(w * 0.34, 0); g.lineTo(w * 0.1, h); g.fill(); g.fillStyle = fg; g.font = `800 ${h * 0.6}px Orbitron, "Arial Black", sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(n, w / 2, h * 0.54, w * 0.9); });

/** Buildings merged by facade style. list: [{ x,z,y,w,d,h,ry,style,seed,base }] */
export function buildings(list, { night = 0, glow = 0.85 } = {}) {
  const g = new THREE.Group(), by = new Map(), mats = []; for (const b of list) { const k = `${b.style}|${b.seed}|${b.base}`; if (!by.has(k)) by.set(k, []); by.get(k).push(b); }
  for (const l of by.values()) {
    const f = facade(l[0].style, l[0].seed, l[0].base), gl = l[0].style === 'glass', m = new THREE.MeshStandardMaterial({ map: f.map, roughnessMap: f.roughnessMap, roughness: 1, metalness: gl ? 0.35 : 0.05, emissive: 0xffffff, emissiveMap: f.emissiveMap, emissiveIntensity: night * glow }); mats.push(m); const wall = [], roof = [];
    for (const b of l) { const bay = { glass: 26, office: 24, stone: 21, shop: 18, industrial: 26 }[b.style], fl = 27, box = new THREE.BoxGeometry(b.w, b.h, b.d), uv = box.attributes.uv, idx = box.index.array; for (let q = 0; q < 24; q++) { const face = Math.floor(q / 4), wide = face < 2 ? b.d : b.w; uv.setXY(q, uv.getX(q) * Math.max(0.25, Math.round(wide / bay * 4) / 4) + (b.seed * 0.13), uv.getY(q) * Math.max(0.125, Math.round(b.h / fl * 8) / 8)); }
      box.setIndex([...idx].filter((_, i) => { const face = Math.floor(i / 6); return face !== 2 && face !== 3; })); E.set(0, b.ry || 0, 0); M.compose(V.set(b.x, (b.y || 0) + b.h / 2, b.z), Q.setFromEuler(E), S.set(1, 1, 1)); box.applyMatrix4(M); wall.push(box);
      const cap = new THREE.BoxGeometry(b.w + 0.5, 0.9, b.d + 0.5); cap.translate(0, b.h / 2 + 0.2, 0); cap.applyMatrix4(M); roof.push(cap); const r = rng(b.seed * 31 + Math.round(b.x)); for (let k = 0; k < (b.h > 14 ? 3 : 1); k++) { const u = new THREE.BoxGeometry(2 + r() * 2.5, 1.2 + r() * 1.6, 2 + r() * 2.5); u.translate((r() - 0.5) * b.w * 0.6, b.h / 2 + 1.2, (r() - 0.5) * b.d * 0.6); u.applyMatrix4(M); roof.push(u); } }
    const a = new THREE.Mesh(mergeGeometries(wall), m), c = new THREE.Mesh(mergeGeometries(roof), new THREE.MeshStandardMaterial({ color: new THREE.Color(...l[0].base.map((v) => v / 255 * 0.45)), roughness: 0.9 })); a.castShadow = a.receiveShadow = c.castShadow = c.receiveShadow = true; g.add(a, c);
  } g.userData.setNight = (n) => mats.forEach((m) => { m.emissiveIntensity = n * glow; }); return g;
}

/** Street lamps: pole + arm + glowing head + soft halo (additive sprite cards). */
export function lamps(list, { night = 1, h = 8, color = 0xffd9a0 } = {}) {
  const g = new THREE.Group(), pole = new THREE.CylinderGeometry(0.07, 0.12, h, 7); pole.translate(0, h / 2, 0); const arm = new THREE.CylinderGeometry(0.045, 0.05, 2.4, 6); arm.rotateZ(Math.PI / 2); arm.translate(1.1, h - 0.05, 0); const hd = new THREE.BoxGeometry(0.9, 0.1, 0.32); hd.translate(2.2, h - 0.1, 0);
  g.add(chunked(mergeGeometries([pole, arm]), new THREE.MeshStandardMaterial({ color: 0x3b3f45, metalness: 0.7, roughness: 0.5 }), list, 200)); const hm = new THREE.MeshStandardMaterial({ color: 0xffffff, emissive: color, emissiveIntensity: night * 7 }); g.add(chunked(hd, hm, list, 200, { shadow: false }));
  const tex = canvasTexture(64, 64, (c) => { const q = c.createRadialGradient(32, 32, 1, 32, 32, 32); q.addColorStop(0, 'rgba(255,255,255,.9)'); q.addColorStop(0.2, 'rgba(255,255,255,.28)'); q.addColorStop(1, 'rgba(255,255,255,0)'); c.fillStyle = q; c.fillRect(0, 0, 64, 64); }); const pos = []; for (const o of list) { const a = o.ry || 0; pos.push(o.x + Math.cos(a) * 2.2, (o.y || 0) + h - 0.2, o.z - Math.sin(a) * 2.2); } const pg = new THREE.BufferGeometry(); pg.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); const pm = new THREE.PointsMaterial({ map: tex, color, size: 3.6, transparent: true, fog: false, opacity: night * 0.45, blending: THREE.AdditiveBlending, depthWrite: false }), pts = new THREE.Points(pg, pm); pm.onBeforeCompile = (s) => { s.vertexShader = s.vertexShader.replace('void main() {', 'varying float vFd; void main() {').replace('#include <project_vertex>', '#include <project_vertex>\nvFd=smoothstep(170.0,25.0,-mvPosition.z);'); s.fragmentShader = s.fragmentShader.replace('void main() {', 'varying float vFd; void main() {').replace('#include <opaque_fragment>', '#include <opaque_fragment>\ngl_FragColor.rgb*=vFd;'); }; pts.visible = night > 0.05; g.add(pts);
  g.userData.setNight = (n) => { hm.emissiveIntensity = n * 7; pm.opacity = n * 0.45; pts.visible = n > 0.05; }; return g;
}
export const box = (w, h, d, x = 0, y = 0, z = 0, ry = 0) => { const g = new THREE.BoxGeometry(w, h, d); if (ry) g.rotateY(ry); g.translate(x, y, z); return g; };
/** Merge boxes [w,h,d,x,y,z,ry?] into one mesh. UVs are scaled to world size when `uv` (metres per tile) is set. */
export function boxes(list, mat, { uv = 0, shadow = true } = {}) { const gs = list.map((b) => { const g = new THREE.BoxGeometry(b[0], b[1], b[2]); if (uv) { const U = g.attributes.uv; for (let i = 0; i < 24; i++) { const f = Math.floor(i / 4), w = f < 2 ? b[2] : b[0], h = f === 2 || f === 3 ? b[2] : b[1]; U.setXY(i, U.getX(i) * w / uv, U.getY(i) * h / uv); } } if (b[6]) g.rotateY(b[6]); g.translate(b[3], b[4], b[5]); return g; }); const m = new THREE.Mesh(mergeGeometries(gs), mat); m.castShadow = shadow; m.receiveShadow = true; return m; }
export { clamp };
