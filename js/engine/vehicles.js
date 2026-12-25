// Procedural vehicles. Bodies are lofted from cross-sections along the car, wheel arches are cut per pixel,
// and paint / glass / lights use physically based materials. One generator covers supercars to vans.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { canvasTexture } from './textures.js';
import { clamp, lerp, smooth } from './math.js';

// Profiles (metres, z forward). body: [z, halfWidth, bottom, belt(top of shell)], cabin: [z, halfWidthBase, halfWidthRoof, roofY]
export const BODIES = {
  hyper: { L: 4.55, wheelbase: [1.38, -1.32], track: 0.84, wheel: 0.345, tyre: 0.29, seats: 'mid',
    body: [[-2.24, 0.8, 0.42, 0.86], [-2.12, 0.94, 0.3, 0.97], [-1.6, 1.0, 0.2, 1.0], [-1.0, 1.0, 0.16, 0.93], [-0.3, 0.945, 0.15, 0.84], [0.5, 0.94, 0.15, 0.78], [1.1, 0.975, 0.16, 0.8], [1.6, 0.965, 0.16, 0.7], [2.0, 0.9, 0.17, 0.54], [2.28, 0.72, 0.2, 0.4]],
    cabin: [[-1.95, 0.5, 0.34, 0.98], [-1.3, 0.66, 0.46, 1.06], [-0.55, 0.76, 0.52, 1.13], [0.05, 0.78, 0.53, 1.12], [0.55, 0.77, 0.5, 0.96], [1.18, 0.7, 0.5, 0.74]], roof: [-0.75, 0.2], wing: 'big', nose: 'vents' },
  gt: { L: 4.6, wheelbase: [1.42, -1.33], track: 0.82, wheel: 0.345, tyre: 0.27,
    body: [[-2.28, 0.78, 0.4, 0.82], [-2.16, 0.9, 0.3, 0.92], [-1.6, 0.97, 0.2, 0.96], [-0.9, 0.95, 0.17, 0.9], [0.1, 0.91, 0.16, 0.85], [0.9, 0.93, 0.17, 0.86], [1.5, 0.95, 0.18, 0.82], [1.95, 0.9, 0.18, 0.72], [2.22, 0.78, 0.2, 0.58], [2.32, 0.66, 0.24, 0.48]],
    cabin: [[-1.98, 0.62, 0.48, 0.9], [-1.4, 0.7, 0.5, 1.08], [-0.7, 0.76, 0.54, 1.24], [-0.05, 0.77, 0.55, 1.25], [0.4, 0.76, 0.52, 1.1], [1.0, 0.72, 0.52, 0.83]], roof: [-0.85, 0.1], wing: 'duck' },
  muscle: { L: 4.8, wheelbase: [1.5, -1.38], track: 0.82, wheel: 0.355, tyre: 0.28,
    body: [[-2.4, 0.84, 0.42, 0.9], [-2.3, 0.93, 0.3, 0.98], [-1.6, 0.97, 0.2, 1.0], [-0.8, 0.95, 0.18, 0.95], [0.2, 0.93, 0.18, 0.93], [1.0, 0.94, 0.18, 0.95], [1.7, 0.95, 0.19, 0.93], [2.15, 0.92, 0.2, 0.86], [2.36, 0.86, 0.24, 0.76]],
    cabin: [[-1.72, 0.7, 0.55, 0.98], [-1.15, 0.75, 0.56, 1.22], [-0.6, 0.78, 0.58, 1.33], [0.0, 0.78, 0.58, 1.33], [0.42, 0.77, 0.56, 1.17], [0.85, 0.75, 0.56, 0.93]], roof: [-0.85, 0.08], wing: 'lip', stripes: true, nose: 'grille' },
  rally: { L: 4.2, wheelbase: [1.32, -1.25], track: 0.8, wheel: 0.335, tyre: 0.24,
    body: [[-2.05, 0.82, 0.42, 0.95], [-1.95, 0.91, 0.32, 1.02], [-1.4, 0.95, 0.24, 1.03], [-0.6, 0.91, 0.22, 0.98], [0.3, 0.9, 0.22, 0.95], [1.1, 0.93, 0.22, 0.94], [1.65, 0.92, 0.23, 0.88], [1.95, 0.84, 0.25, 0.76], [2.1, 0.72, 0.28, 0.62]],
    cabin: [[-1.95, 0.7, 0.56, 1.02], [-1.72, 0.74, 0.58, 1.34], [-1.0, 0.77, 0.6, 1.45], [0.0, 0.78, 0.6, 1.46], [0.5, 0.77, 0.57, 1.24], [1.05, 0.73, 0.56, 0.92]], roof: [-1.7, 0.12], wing: 'roof', nose: 'grille' },
  sedan: { L: 4.7, wheelbase: [1.42, -1.38], track: 0.78, wheel: 0.33, tyre: 0.22,
    body: [[-2.32, 0.78, 0.42, 0.92], [-2.22, 0.87, 0.32, 1.0], [-1.6, 0.91, 0.24, 1.02], [-0.7, 0.9, 0.22, 0.98], [0.3, 0.9, 0.22, 0.96], [1.1, 0.9, 0.22, 0.95], [1.75, 0.89, 0.23, 0.88], [2.15, 0.84, 0.25, 0.77], [2.32, 0.74, 0.28, 0.64]],
    cabin: [[-1.85, 0.68, 0.54, 1.0], [-1.3, 0.74, 0.58, 1.32], [-0.7, 0.76, 0.6, 1.45], [0.15, 0.77, 0.6, 1.46], [0.6, 0.76, 0.58, 1.26], [1.12, 0.73, 0.56, 0.94]], roof: [-1.05, 0.28], nose: 'grille' },
  suv: { L: 4.75, wheelbase: [1.45, -1.4], track: 0.82, wheel: 0.385, tyre: 0.26,
    body: [[-2.32, 0.86, 0.5, 1.12], [-2.24, 0.94, 0.4, 1.18], [-1.5, 0.97, 0.34, 1.18], [-0.6, 0.95, 0.32, 1.14], [0.4, 0.95, 0.32, 1.13], [1.2, 0.96, 0.32, 1.13], [1.85, 0.95, 0.34, 1.08], [2.2, 0.9, 0.37, 0.98], [2.34, 0.82, 0.42, 0.86]],
    cabin: [[-2.25, 0.78, 0.64, 1.18], [-2.05, 0.8, 0.66, 1.62], [-1.2, 0.82, 0.68, 1.74], [0.1, 0.82, 0.68, 1.75], [0.62, 0.81, 0.65, 1.5], [1.12, 0.78, 0.64, 1.12]], roof: [-2.0, 0.24], nose: 'grille' },
  van: { L: 5.2, wheelbase: [1.6, -1.6], track: 0.82, wheel: 0.36, tyre: 0.24,
    body: [[-2.56, 0.9, 0.42, 1.2], [-2.5, 0.96, 0.34, 1.24], [-1.5, 0.98, 0.3, 1.24], [0, 0.98, 0.3, 1.22], [1.2, 0.97, 0.3, 1.18], [2.0, 0.95, 0.32, 1.08], [2.4, 0.9, 0.36, 0.94], [2.55, 0.8, 0.42, 0.8]],
    cabin: [[-2.54, 0.92, 0.84, 1.24], [-2.48, 0.94, 0.86, 2.1], [-1.0, 0.94, 0.86, 2.18], [0.7, 0.93, 0.84, 2.16], [1.3, 0.9, 0.78, 1.9], [2.05, 0.84, 0.72, 1.12]], roof: [-2.45, 0.85], solid: -0.1, nose: 'grille' },
};

const sample = (rows, z) => { if (z <= rows[0][0]) return rows[0].slice(1); for (let i = 0; i < rows.length - 1; i++) if (z <= rows[i + 1][0]) { const p0 = rows[Math.max(0, i - 1)], p1 = rows[i], p2 = rows[i + 1], p3 = rows[Math.min(rows.length - 1, i + 2)], t = (z - p1[0]) / (p2[0] - p1[0]); return p1.slice(1).map((_, k) => { const a = p0[k + 1], b = p1[k + 1], c = p2[k + 1], d = p3[k + 1], v = 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t); return clamp(v, Math.min(b, c) - 0.02, Math.max(b, c) + 0.02); }); } return rows[rows.length - 1].slice(1); };

/** Lofts rings of points into a closed smooth surface. ring(z) → [[x,y],…] (same count each). */
function loft(zs, ring, caps = true) {
  const P = [], U = [], I = []; const R = zs.map(ring), n = R[0].length; const L = zs[zs.length - 1] - zs[0];
  zs.forEach((z, i) => R[i].forEach(([x, y], k) => { P.push(x, y, z); U.push((z - zs[0]) / L, k / (n - 1)); }));
  for (let i = 0; i < zs.length - 1; i++) for (let k = 0; k < n - 1; k++) { const a = i * n + k, b = a + 1, c = a + n, d = c + 1; I.push(a, b, c, b, d, c); }
  if (caps) for (const [i, flip] of [[0, false], [zs.length - 1, true]]) { const c = P.length / 3; let sx = 0, sy = 0; R[i].forEach(([x, y]) => { sx += x / n; sy += y / n; }); P.push(sx, sy, zs[i] + (flip ? 0.02 : -0.02)); U.push(flip ? 1 : 0, 0.5); for (let k = 0; k < n - 1; k++) flip ? I.push(c, i * n + k, i * n + k + 1) : I.push(c, i * n + k + 1, i * n + k); }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(U, 2)); for (let i = 0; i < I.length; i += 3) { const t = I[i + 1]; I[i + 1] = I[i + 2]; I[i + 2] = t; } g.setIndex(I); g.computeVertexNormals(); return g;
}
const range = (a, b, n) => Array.from({ length: n + 1 }, (_, i) => a + (b - a) * i / n);

const geoCache = new Map();
function bodyGeometry(type) {
  if (geoCache.has(type)) return geoCache.get(type);
  const B = BODIES[type], z0 = B.body[0][0], z1 = B.body[B.body.length - 1][0];
  // Shell: rounded section with a shoulder line, tumblehome and fender bulges over the wheels.
  const ring = (z) => {
    const [hw, bot, top] = sample(B.body, z); let w = hw, f = 0; for (const wz of B.wheelbase) f = Math.max(f, Math.exp(-(((z - wz) / 0.42) ** 2))); w += f * 0.045; const t = top + f * 0.035, h = t - bot, crown = 0.05 + h * 0.03;
    const half = [[0, bot], [w * 0.8, bot], [w * 0.93, bot + h * 0.05], [w * 0.975, bot + h * 0.16], [w * 0.965, bot + h * 0.38], [w * 0.985, bot + h * 0.56], [w, bot + h * 0.7], [w * 0.985, bot + h * 0.82], [w * 0.93, bot + h * 0.92], [w * 0.8, bot + h * 0.985 + f * 0.02], [w * 0.55, t + crown * 0.5], [w * 0.28, t + crown * 0.85], [0, t + crown]];
    return [...half.map(([x, y]) => [-x, y]), ...half.slice(0, -1).reverse()];
  };
  const shell = loft(range(z0, z1, 44), ring);
  const c = B.cabin, belt = (z) => sample(B.body, z)[2] - 0.03;
  const cab = (inset) => (z) => { const [bw, rw, ry] = sample(c, z), by = Math.min(belt(z), ry - 0.02), h = ry - by, a = bw - inset, b = rw - inset; const half = [[a, by], [lerp(a, b, 0.45) + 0.012, by + h * 0.45], [lerp(a, b, 0.82) + 0.012, by + h * 0.82], [b * 0.93, by + h * 0.955], [b * 0.6, ry - inset + 0.012], [0, ry - inset + 0.022]]; return [...half.map(([x, y]) => [-x, y]), ...half.slice(0, -1).reverse()]; };
  const cz0 = c[0][0], cz1 = c[c.length - 1][0], glass = loft(range(cz0, cz1, 26), cab(0), true);
  // Roof skin and pillars in body colour, slightly proud of the glass.
  const band = (za, zb, k0, k1, off = 0.009) => { const r = cab(-off); return loft(range(za, zb, 12), (z) => { const q = r(z), o = []; for (let i = 0; i <= 8; i++) { const u = lerp(k0, k1, i / 8), k = Math.min(q.length - 2, Math.floor(u)), t = u - k; o.push([lerp(q[k][0], q[k + 1][0], t), lerp(q[k][1], q[k + 1][1], t)]); } return o; }, false); };
  const parts = [band(B.roof[0], B.roof[1], 2.25, 7.75)];
  const pillar = (za, w) => { parts.push(band(za, za + w, 0, 2.6), band(za, za + w, 7.4, 10)); };
  pillar(lerp(B.roof[0], B.roof[1], 0.52), 0.07); pillar(B.roof[0] - 0.12, 0.2);
  // A and C pillars follow the edge of the windscreen / rear window.
  parts.push(band(B.roof[1], cz1 - 0.04, 2.15, 2.9), band(B.roof[1], cz1 - 0.04, 7.1, 7.85), band(cz0 + 0.04, B.roof[0], 1.9, 2.9), band(cz0 + 0.04, B.roof[0], 7.1, 8.1));
  if (B.solid !== undefined) parts.push(band(cz0 + 0.03, B.solid, 0, 10));
  const res = { shell, glass, roof: mergeGeometries(parts) }; geoCache.set(type, res); return res;
}

const matCache = {};
const shared = (k, f) => (matCache[k] ||= f());
export function clearVehicles() { for (const k of Object.keys(matCache)) { matCache[k].map?.dispose?.(); matCache[k].dispose(); delete matCache[k]; } for (const g of geoCache.values()) Object.values(g).forEach((x) => x.dispose()); geoCache.clear(); }

function wheelGeo(r, w, spokes = 10, style = 0) {
  const key = `wh${r}${w}${spokes}${style}`; if (geoCache.has(key)) return geoCache.get(key);
  const prof = [[r * 0.7, -w / 2], [r * 0.9, -w / 2], [r * 0.985, -w * 0.38], [r, -w * 0.25], [r, w * 0.25], [r * 0.985, w * 0.38], [r * 0.9, w / 2], [r * 0.7, w / 2]].map(([x, y]) => new THREE.Vector2(x, y)); const tyre = new THREE.LatheGeometry(prof, 30); tyre.rotateZ(-Math.PI / 2);
  const rim = []; const barrel = new THREE.LatheGeometry([[r * 0.66, -w * 0.45], [r * 0.6, 0], [r * 0.68, w * 0.47], [r * 0.73, w * 0.5], [r * 0.7, w * 0.42]].map(([x, y]) => new THREE.Vector2(x, y)), 28); barrel.rotateZ(-Math.PI / 2); rim.push(barrel);
  for (let i = 0; i < spokes; i++) { const s = new THREE.BoxGeometry(w * 0.1, r * 0.6, r * (spokes > 7 ? 0.075 : 0.16)); s.translate(0, r * 0.38, 0); s.rotateZ(-0.12); s.rotateX(style ? 0.18 : 0); s.translate(w * 0.36, 0, 0); s.rotateX((i / spokes) * Math.PI * 2 + (style && i % 2 ? 0.16 : 0)); rim.push(s); }
  const hub = new THREE.CylinderGeometry(r * 0.13, r * 0.17, w * 0.18, 12); hub.rotateZ(-Math.PI / 2); hub.translate(w * 0.4, 0, 0); rim.push(hub);
  const res = { tyre, rim: mergeGeometries(rim.map((g) => { const q = g.index ? g.toNonIndexed() : g; q.deleteAttribute('uv'); return q; })), disc: (() => { const d = new THREE.CylinderGeometry(r * 0.52, r * 0.52, 0.03, 20); d.rotateZ(Math.PI / 2); return d; })() }; geoCache.set(key, res); return res;
}

/**
 * createVehicle({ type, color, … }) → { group, wheels, setSteer, setBrake, setLights, setNitro, roll… }
 * lod: 'full' for the player / rivals, 'lite' for traffic (fewer parts, cheaper paint).
 */
export function createVehicle({ type = 'gt', color = 0xc01020, accent = 0x111111, lod = 'full', spokes = 10, rim = 0xb8bec6, taxi = false, police = false, number = null } = {}) {
  const B = BODIES[type], G = bodyGeometry(type), full = lod === 'full', group = new THREE.Group(), body = new THREE.Group(); group.add(body);
  const z0 = B.body[0][0], z1 = B.body[B.body.length - 1][0];
  const paint = full ? new THREE.MeshPhysicalMaterial({ color, metalness: 0.3, roughness: 0.38, clearcoat: 1, clearcoatRoughness: 0.04 }) : new THREE.MeshStandardMaterial({ color, metalness: 0.35, roughness: 0.3 });
  const deco = { stripe: B.stripes && full ? 1 : police ? 2 : 0 };
  const uni = { uA: { value: new THREE.Vector4(B.wheelbase[0], B.wheelbase[1], B.wheel * 1.14, B.wheel) }, uAcc: { value: new THREE.Color(accent) }, uDirt: { value: 0 }, uHead: { value: 1 }, uTail: { value: 1 }, uDmg: { value: 0 } };
  const N = sample(B.body, z1 - 0.16), T = sample(B.body, z0 + 0.12), nh = N[2] - N[1], th = T[2] - T[1], f3 = (v) => `(${v.toFixed(3)})`, tall = B.nose === 'grille';
  const tailShape = type === 'muscle' ? 'fx>0.28&&fx<0.8&&fract((fx-0.28)/0.173)<0.84&&abs(vP.y-ty)<0.065' : type === 'van' || type === 'suv' || type === 'rally' ? 'fx>0.66&&abs(vP.y-ty-0.03)<0.15' : 'abs(vP.y-ty-fx*0.02)<0.028||(fx>0.55&&abs(vP.y-ty-0.01)<0.05)';
  paint.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, uni);
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vP; uniform float uDmg;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvP=position; if(uDmg>0.01){ float dn=sin(position.x*5.0+position.z*3.0)*sin(position.z*4.3+position.y*6.0+1.7); transformed-=normal*uDmg*0.085*max(0.0,dn+0.25)*smoothstep(0.3,1.6,abs(position.z))*smoothstep(0.98,0.8,position.y); }');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vP; uniform vec4 uA; uniform vec3 uAcc; uniform float uDirt,uHead,uTail;')
      .replace('#include <color_fragment>', `#include <color_fragment>
        if(abs(vP.x)>0.55){ float a=min(length(vec2(vP.z-uA.x,vP.y-uA.w)),length(vec2(vP.z-uA.y,vP.y-uA.w))); if(a<uA.z) discard; diffuseColor.rgb*=smoothstep(uA.z,uA.z+0.03,a)*0.6+0.4; }
        ${deco.stripe === 1 ? 'if(abs(abs(vP.x)-0.2)<0.11) diffuseColor.rgb=uAcc;' : ''}
        ${deco.stripe === 2 ? 'if(abs(vP.x)>0.6&&abs(vP.z)<1.05) diffuseColor.rgb=vec3(0.85);' : ''}
        ${full || deco.stripe === 2 ? `float sd=abs(vP.x)>0.62?1.0:0.0; float ln=min(abs(vP.z-(${(B.roof[1] + 0.62).toFixed(2)})),abs(vP.z-(${(lerp(B.roof[0], B.roof[1], 0.52) - (B.solid === undefined && B.L > 4.65 ? 0 : 0.35)).toFixed(2)}))); if(sd>0.5&&vP.y>0.3) diffuseColor.rgb*=0.25+0.75*smoothstep(0.004,0.011,ln);` : ''}
        diffuseColor.rgb=mix(diffuseColor.rgb,vec3(0.16,0.13,0.1),uDirt*smoothstep(0.8,0.2,vP.y)*0.7);
        float lampF=0.0,lampR=0.0,gloss=0.0; float fx=abs(vP.x);
        if(vP.z>${f3(z1 - 0.62)}){ float w=${f3(N[0])},b=${f3(N[1])},h=${f3(nh)}; float hy=b+h*${tall ? '0.8' : '0.86'}+(fx-w*0.75)*0.16; float d=abs(vP.y-hy);
          if(fx>w*${tall ? '0.56' : '0.5'}&&fx<w*1.16&&d<${tall ? '0.062' : '0.05'}){ gloss=1.0; diffuseColor.rgb=vec3(0.02); if(d<0.014||(fract(fx*9.0)<0.62&&vP.y<hy-0.016&&vP.y>hy-0.044)) lampF=1.0; }
          if(vP.z>${f3(z1 - 0.34)}){ float gy=vP.y-b; bool g=${tall ? 'fx<w*0.5&&gy>h*0.42&&gy<h*0.86' : 'false'}; bool lo=fx<w*0.62-gy*0.4&&gy>h*0.06&&gy<h*${tall ? '0.32' : '0.5'}; bool si=fx>w*0.7&&fx<w*1.02&&gy>h*0.08&&gy<h*0.42&&vP.z>${f3(z1 - 0.26)}; if(g||lo||si){ gloss=1.0; float m=step(0.35,fract(vP.y*42.0))*step(0.2,fract(vP.x*26.0)); diffuseColor.rgb=mix(vec3(0.05),vec3(0.004),m); } } }
        if(vP.z<${f3(z0 + 0.2)}){ float ty=${f3(T[1] + th * 0.72)}; if(${tailShape}){ gloss=1.0; lampR=1.0; diffuseColor.rgb=vec3(0.12,0.004,0.006); } if(vP.y<${f3(T[1] + 0.1)}) { diffuseColor.rgb=vec3(0.012); gloss=1.0; } }`)
      .replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\ntotalEmissiveRadiance+=lampF*uHead*vec3(0.92,0.97,1.0)+lampR*uTail*vec3(1.0,0.03,0.04);')
      .replace('#include <metalnessmap_fragment>', '#include <metalnessmap_fragment>\nif(gloss>0.5) metalnessFactor=0.0;');
  };
  paint.customProgramCacheKey = () => `paint${lod}${type}${deco.stripe}`;
  const glass = shared('glass', () => new THREE.MeshPhysicalMaterial({ color: 0x07090c, metalness: 0.6, roughness: 0.04, clearcoat: 1, clearcoatRoughness: 0.02 })), dark = shared('dark', () => new THREE.MeshStandardMaterial({ color: 0x0b0b0c, roughness: 0.55, metalness: 0.3 })), chrome = shared(`rim${rim}`, () => new THREE.MeshStandardMaterial({ color: rim, metalness: 0.95, roughness: 0.24 })), rubber = shared('rubber', () => new THREE.MeshStandardMaterial({ color: 0x0d0d0e, roughness: 0.92 }));
  const add = (g, m, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0, p = body) => { const o = new THREE.Mesh(g, m); o.position.set(x, y, z); o.rotation.set(rx, ry, rz); o.castShadow = true; p.add(o); return o; };
  const owned = [];
  const box = (w, h, d, r = 0.02) => (full ? new RoundedBoxGeometry(w, h, d, 2, Math.min(r, w / 2.1, h / 2.1, d / 2.1)) : new THREE.BoxGeometry(w, h, d));
  const shell = add(G.shell, paint); shell.receiveShadow = true; add(G.glass, glass); add(G.roof, paint);
  add(new THREE.BoxGeometry(B.track * 1.5, 0.3, B.L * 0.84), dark, 0, 0.36, 0); // underbody / arch liner
  const F = sample(B.body, z1 - 0.12), Rr = sample(B.body, z0 + 0.06);
  // Front: headlights wrapped on the fender, grille / intakes, splitter
  if (full) { add(box(B.body[0][1] * 2.1, 0.025, 0.36, 0.01), dark, 0, F[1] - 0.03, z1 - 0.14); for (const s of [-1, 1]) { add(box(0.05, 0.07, B.L * 0.4, 0.02), dark, s * (sample(B.body, 0)[0] - 0.02), sample(B.body, 0)[1] + 0.02, 0.02); const mz = c1(B) - 0.35, M = sample(B.body, mz); const mir = add(box(0.17, 0.11, 0.09, 0.035), paint, s * (M[0] + 0.05), M[2] + 0.1, mz); mir.castShadow = false; add(box(0.12, 0.025, 0.04, 0.01), dark, s * (M[0] - 0.05), M[2] + 0.06, mz); } }
  // Rear: light bar, diffuser, exhausts, plate
  const tz = z0 + 0.02;
  if (full) { for (const s of [-1, 1]) { const e = add(new THREE.CylinderGeometry(0.052, 0.052, 0.12, 14, 1, true), chrome, s * (type === 'hyper' ? 0.14 : 0.48), Rr[1] + (type === 'hyper' ? 0.16 : 0.03), tz - 0.05, Math.PI / 2); e.material.side = THREE.DoubleSide; } for (let i = -2; i <= 2; i++) add(box(0.018, 0.13, 0.22, 0.005), dark, i * 0.17, Rr[1] - 0.01, tz + 0.05); }
  const rearTop = sample(B.body, z0 + 0.25)[2]; let wing = null;
  if (full || B.wing === 'roof') { if (B.wing === 'big') { wing = add(box(1.72, 0.03, 0.34, 0.012), dark, 0, rearTop + 0.27, z0 + 0.2, -0.12); for (const s of [-1, 1]) { add(box(0.025, 0.28, 0.16, 0.008), dark, s * 0.55, rearTop + 0.13, z0 + 0.24); add(box(0.02, 0.14, 0.36, 0.006), paint, s * 0.86, rearTop + 0.27, z0 + 0.2); } } else if (B.wing === 'duck') add(box(1.45, 0.05, 0.2, 0.02), paint, 0, rearTop + 0.08, z0 + 0.16, 0.35); else if (B.wing === 'lip') add(box(1.6, 0.045, 0.16, 0.02), paint, 0, rearTop + 0.09, z0 + 0.14, 0.12); else if (B.wing === 'roof') add(box(1.15, 0.035, 0.26, 0.015), paint, 0, sample(B.cabin, B.roof[0])[2] + 0.03, B.roof[0] - 0.1, 0.06); }
  if (full && B.nose === 'vents') for (const s of [-1, 1]) { add(box(0.04, 0.2, 0.42, 0.015), dark, s * (sample(B.body, -0.72)[0] + 0.02), 0.6, -0.72); }
  if (full) { const inT = shared('plate', () => new THREE.MeshStandardMaterial({ roughness: 0.5, map: canvasTexture(128, 32, (g) => { g.fillStyle = '#e8e8e8'; g.fillRect(0, 0, 128, 32); g.fillStyle = '#111'; g.font = 'bold 24px monospace'; g.textAlign = 'center'; g.fillText('OBADA', 64, 25); }) })); add(new THREE.PlaneGeometry(0.44, 0.11), inT, 0, T[1] + th * 0.4, tz - 0.055, 0, Math.PI); }
  if (taxi) { const t = shared('taxi', () => new THREE.MeshStandardMaterial({ emissive: 0xffffff, emissiveIntensity: 0.6, map: canvasTexture(64, 24, (g) => { g.fillStyle = '#ffd21f'; g.fillRect(0, 0, 64, 24); g.fillStyle = '#111'; g.font = 'bold 18px sans-serif'; g.textAlign = 'center'; g.fillText('TAXI', 32, 18); }) })); add(new THREE.BoxGeometry(0.5, 0.16, 0.18), t, 0, sample(B.cabin, -0.3)[2] + 0.09, -0.3); }
  let bar = null; if (police) { const y = sample(B.cabin, -0.3)[2] + 0.08; bar = [0x2050ff, 0xff1020].map((c, i) => add(new THREE.BoxGeometry(0.42, 0.1, 0.2), new THREE.MeshStandardMaterial({ color: c, emissive: c, emissiveIntensity: 1 }), i ? 0.24 : -0.24, y, -0.3)); }
  if (number != null && full) { const m = new THREE.MeshStandardMaterial({ transparent: true, roughness: 0.4, map: canvasTexture(128, 128, (g) => { g.clearRect(0, 0, 128, 128); g.fillStyle = '#fff'; g.beginPath(); g.arc(64, 64, 60, 0, 7); g.fill(); g.fillStyle = '#111'; g.font = '800 72px Orbitron, Impact, sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(number, 64, 70); }) }); for (const s of [-1, 1]) { const o = add(new THREE.PlaneGeometry(0.36, 0.36), m, s * (sample(B.body, -0.15)[0] + 0.012), 0.62, 0.15, 0, s * Math.PI / 2); o.castShadow = false; } }
  if (!full) { // traffic: fold the small static parts into single meshes (fewer draw calls)
    for (const m of [dark, paint]) { const l = body.children.filter((o) => o.isMesh && o.material === m && o !== shell); if (l.length < 2) continue; const g = mergeGeometries(l.map((o) => { o.updateMatrix(); const q = (o.geometry.index ? o.geometry.toNonIndexed() : o.geometry.clone()).applyMatrix4(o.matrix); for (const k of Object.keys(q.attributes)) if (k !== 'position' && k !== 'normal') q.deleteAttribute(k); return q; })); l.forEach((o) => o.removeFromParent()); const o = new THREE.Mesh(g, m); o.castShadow = m === paint; body.add(o); owned.push(g); }
  }
  // Wheels
  const wg = wheelGeo(B.wheel, B.tyre, spokes, type === 'hyper' || type === 'muscle' ? 1 : 0), wheels = []; const cal = full ? shared('caliper', () => new THREE.MeshStandardMaterial({ color: 0xd01818, roughness: 0.4, metalness: 0.4 })) : null, disc = full ? shared('disc', () => new THREE.MeshStandardMaterial({ color: 0x6e7175, metalness: 0.9, roughness: 0.35 })) : null;
  for (const [i, wz] of [B.wheelbase[0], B.wheelbase[1]].entries()) for (const s of [-1, 1]) { const pivot = new THREE.Group(), spin = new THREE.Group(); pivot.position.set(s * B.track, B.wheel, wz); const t = new THREE.Mesh(wg.tyre, rubber), r = new THREE.Mesh(wg.rim, chrome); t.castShadow = true; if (s < 0) { r.scale.x = -1; r.material = shared(`rimB${rim}`, () => { const m = chrome.clone(); m.side = THREE.BackSide; return m; }); r.material.side = THREE.DoubleSide; } spin.add(t, r); if (full) { spin.add(new THREE.Mesh(wg.disc, disc)); const k = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.15, 0.09), cal); k.position.set(s * 0.02, B.wheel * 0.05, (i ? 1 : -1) * B.wheel * 0.42); pivot.add(k); } pivot.add(spin); group.add(pivot); wheels.push({ pivot, spin, front: i === 0, side: s, x: s * B.track, z: wz, y: B.wheel }); }
  const v = { group, body, wheels, paint, bar, spec: B, type, uni, length: B.L, width: B.body[3][1] * 2, exhaust: [[-0.48, Rr[1] + 0.05, z0 - 0.1], [0.48, Rr[1] + 0.05, z0 - 0.1]],
    setSteer(a) { for (const w of wheels) if (w.front) w.pivot.rotation.y = a; }, spin(d) { for (const w of wheels) w.spin.rotation.x += d / B.wheel; }, setBrake(on) { uni.uTail.value = on ? 6 : v._night ? 1.8 : 1.1; }, setNight(n) { v._night = n; uni.uHead.value = n ? 7 : 1.1; uni.uTail.value = n ? 1.8 : 1.1; }, siren(t) { if (bar) { bar[0].material.emissiveIntensity = Math.sin(t * 16) > 0 ? 9 : 0.3; bar[1].material.emissiveIntensity = Math.sin(t * 16) > 0 ? 0.3 : 9; } },
    dispose() { group.removeFromParent(); paint.dispose(); owned.forEach((g) => g.dispose()); } };
  v.setNight(false); return v;
}
const c1 = (B) => B.cabin[B.cabin.length - 1][0];
