// Realistic heads. One anatomical head (MakeHuman CC0 surface, see docs/ASSETS.md) is morphed into many identities;
// skin, eyes, brows, lips, stubble and hairlines are painted per pixel in the head's own (canonical) coordinates,
// so features stay aligned whatever the face shape. Hair, beards and headscarves are real geometry shells.
import { clamp, lerp, rng, smooth, noise2 } from './math.js';

const Y0 = 1.485; let HEAD = null, pending = null, detail = 0;
/** 0 = full head (~6k triangles), 1 = light head for weak GPUs. */
export function setFaceDetail(lod) { detail = lod; }
export function loadHead() {
  return (pending ||= fetch(new URL('../../assets/models/head.bin', import.meta.url)).then((r) => { if (!r.ok) throw new Error(`head ${r.status}`); return r.arrayBuffer(); }).then((buf) => {
    let o = 4; HEAD = []; for (let l = new DataView(buf).getUint32(0, true); l--;) { const [v, n] = new Uint32Array(buf.slice(o, o + 8)); o += 8; const p = new Int16Array(buf, o, v * 4); o += v * 8; const q = new Int8Array(buf, o, v * 4); o += v * 4; const idx = new Uint16Array(buf, o, n); o += (n + (n % 2)) * 2; HEAD.push({ v, p, q, idx }); }
  }).catch((e) => { pending = null; console.warn(`[face] ${e.message}`); }));
}
export const headReady = () => !!HEAD;
export const HAIR = ['bald', 'buzz', 'crop', 'side', 'curly', 'long', 'bun', 'hijab'];

/** Random but repeatable identity. */
export function identity(seed, { female = false, ...o } = {}) {
  const r = rng(seed * 7919 + 17), s = () => r() * 2 - 1, dark = (o.skin?.[0] ?? 0.5) < 0.25 ? 1.1 : 0; return { female, seed, wide: s(), jaw: s(), nose: s(), noseW: s() + dark, lips: s() + dark, brow: s(), cheek: s(), chin: s(), age: r(), style: female ? r.pick(['long', 'bun', 'hijab', 'long', 'hijab', 'bun', 'crop']) : r.pick(['crop', 'crop', 'side', 'side', 'buzz', 'curly', 'bald']), beard: female ? 0 : r.pick([0, 0, 0.35, 0.35, 0.6, 1]), hair: [0.02, 0.014, 0.01], skin: [0.5, 0.31, 0.19], scarf: [[0.03, 0.03, 0.035], [0.5, 0.42, 0.33], [0.22, 0.05, 0.09], [0.07, 0.13, 0.2], [0.55, 0.53, 0.5]][(seed >> 1) % 5], mask: 0, ...o };
}
const G = (x, y, z, cx, cy, cz, r) => Math.exp(-((x - cx) ** 2 + (y - cy) ** 2 + (z - cz) ** 2) / (r * r));
/** Canonical point (metres, y up from 1.345 to 1.62) → this person's face. */
function morph(f, x, y, z, out) {
  const m = f.female ? 0 : 1, ax = Math.abs(x), sx = Math.sign(x), front = smooth(-0.02, 0.05, z); let X = x, Y = y, Z = z;
  const low = smooth(1.5, 1.435, y) * smooth(1.385, 1.41, y); X *= 1 + low * (0.075 * m + f.jaw * 0.055) + f.wide * 0.028; X += sx * G(ax, y, z, 0.05, 1.44, 0.02, 0.026) * 0.006 * m; // jaw width and angle
  const chin = G(ax, y, z, 0, 1.42, 0.075, 0.024); Z += chin * (0.004 * m + f.chin * 0.004); Y -= chin * (0.007 * m + f.chin * 0.003); if (ax > 0.005) X += sx * chin * 0.004 * m;
  const br = G(ax, y, z, 0.026, 1.5245, 0.078, 0.013); Z += br * (0.0042 * m + f.brow * 0.0018); Y -= br * 0.0022 * m; // brow ridge
  const ns = smooth(0.024, 0.008, ax) * smooth(1.468, 1.482, y) * smooth(1.523, 1.5, y) * smooth(0.06, 0.08, z); Z += ns * (0.0032 * m + f.nose * 0.0042) * (0.4 + smooth(1.515, 1.485, y)); X *= 1 + smooth(0.026, 0.012, ax) * G(0, y, 0, 0, 1.479, 0, 0.012) * front * (0.12 * m + f.noseW * 0.15);
  const lp = smooth(0.03, 0.02, ax) * smooth(0.0135, 0.007, Math.abs(y - 1.45)) * smooth(0.055, 0.068, z), lk = 0.2 * m - f.lips * 0.18; Y += (1.4505 - y) * lp * lk; Z -= lp * lk * 0.004;
  X += sx * G(ax, y, z, 0.047, 1.489, 0.045, 0.02) * f.cheek * 0.0035; Z += G(ax, y, z, 0.03, 1.465, 0.065, 0.017) * -0.003 * (m + f.age * 1.2 - f.wide * 0.6); // cheeks
  const nk = smooth(1.425, 1.395, y); X *= 1 + nk * (0.13 * m - (1 - m) * 0.1); Z = lerp(Z, -0.02 + (Z + 0.02) * (1 + 0.1 * m - (1 - m) * 0.14), nk); if (y < 1.385) Y -= (1.385 - y) * 0.9; // sturdier neck that reaches into the collar
  const tuck = smooth(1.402, 1.375, y); if (tuck > 0) { const dz2 = Z + 0.018, R = Math.hypot(X, dz2), lim = m ? 0.06 : 0.05; if (R > lim) { const q = lerp(1, lim / R, tuck); X *= q; Z = -0.018 + dz2 * q; } } // stay inside the collar
  out[0] = X; out[1] = Y; out[2] = Z; return out;
}
/** Hairline: > 0 on the scalp (metres above the line). */
function scalp(x, y, z, recede = 0) {
  const ax = Math.abs(x); let line; if (z > 0.012) line = lerp(1.503, 1.584 + recede, smooth(0.012, 0.062, z)) + smooth(0.02, 0.05, ax) * smooth(0.03, 0.06, z) * 0.004; else if (z > -0.03) line = 1.503 + smooth(0.066, 0.071, ax) * 0.02; else line = lerp(1.503, 1.448, smooth(-0.03, -0.062, z)); return y - line;
}
const beardZone = (x, y, z) => { const ax = Math.abs(x), side = smooth(1.512, 1.495, y) * smooth(0.0, 0.012, z) * smooth(0.045, 0.028, z) * smooth(0.05, 0.058, ax), jaw = smooth(1.472 - smooth(0.03, 0.055, ax) * 0.004 + smooth(0.045, 0.066, ax) * 0.02, 1.462, y) * smooth(0.0, 0.014, z) * smooth(1.402, 1.412, y), lip = smooth(1.4745, 1.4705, y) * smooth(1.4585, 1.4605, y) * smooth(0.031, 0.024, ax) * smooth(0.06, 0.07, z); const mouth = smooth(0.031, 0.026, ax) * smooth(1.4615, 1.4595, y) * smooth(1.4375, 1.4395, y); return clamp(Math.max(side, jaw * (1 - mouth), lip), 0, 1); };

/** Appends the head to a character: world-space vertices for a body whose skull top sits at `top`. */
/** Detail level in use: 0 = close-up heads (High / Ultra), 1 = light heads. */
export const faceDetail = () => detail;
export function buildFace(f, { top = 1.8, cz = 0.05, scale = 1.11 } = {}, lod = detail) {
  if (!HEAD) return null; const H = HEAD[lod], out = { p: [], n: [], c: [], rest: [], zone: [] }, t = [0, 0, 0], W = (x, y, z) => [x * scale, top + (y - 1.62) * scale, cz + z * scale];
  const cp = new Float32Array(H.v * 3), mp = new Float32Array(H.v * 3), nn = new Float32Array(H.v * 3); for (let i = 0; i < H.v; i++) { const x = H.p[i * 4] / 1e5, y = H.p[i * 4 + 1] / 1e5 + Y0, z = H.p[i * 4 + 2] / 1e5; cp.set([x, y, z], i * 3); morph(f, x, y, z, t); if (Math.abs(x) > 0.069 && (f.style === 'hijab' || f.style === 'long' || f.mask) && y > 1.455) t[0] = Math.sign(x) * (0.069 + (Math.abs(x) - 0.069) * 0.18) * (1 + f.wide * 0.028); /* ears lie flat under cloth or long hair */ mp.set(t, i * 3); nn.set([H.q[i * 4] / 127, H.q[i * 4 + 1] / 127, H.q[i * 4 + 2] / 127], i * 3); }
  const push = (P, N, C, R, zone) => { out.p.push(...W(...P)); out.n.push(...N); out.c.push(...C); out.rest.push(...R); out.zone.push(zone); }, col = f.skin; for (const i of H.idx) { const k = i * 3; push([mp[k], mp[k + 1], mp[k + 2]], [nn[k], nn[k + 1], nn[k + 2]], col, [cp[k], cp[k + 1], cp[k + 2]], 3); }
  // grid(u,v) → point; emits a smooth two-sided-free surface
  const grid = (U, V, fn, C, zone, flip = false) => { const P = []; for (let j = 0; j <= V; j++) for (let i = 0; i <= U; i++) P.push(fn(i / U, j / V)); const at = (i, j) => P[clamp(j, 0, V) * (U + 1) + clamp(i, 0, U)], nor = (i, j) => { const a = at(i - 1, j), b = at(i + 1, j), c = at(i, j - 1), d = at(i, j + 1), u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], v = [d[0] - c[0], d[1] - c[1], d[2] - c[2]]; let n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]]; const l = (Math.hypot(...n) || 1) * (flip ? -1 : 1); return n.map((q) => q / l); }; for (let j = 0; j < V; j++) for (let i = 0; i < U; i++) for (const [a, b] of flip ? [[i, j], [i, j + 1], [i + 1, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]] : [[i, j], [i + 1, j], [i, j + 1], [i + 1, j], [i + 1, j + 1], [i, j + 1]]) { const p = at(a, b); push(p, nor(a, b), C, p, zone); } };
  // Eyes: lit spheres painted by the shader; `rest` holds the direction from the eye centre
  const eu = lod ? 8 : 14; for (const s of [-1, 1]) { const c = morph(f, s * 0.0298, 1.5138, 0.0572, [0, 0, 0]), R = 0.0132; c[2] = 0.0572; for (let j = 0; j < eu / 2; j++) for (let i = 0; i < eu; i++) for (const [a, b] of [[i, j], [i, j + 1], [i + 1, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]]) { const th = b / (eu / 2) * 1.5, ph = a / eu * Math.PI * 2, d = [Math.sin(th) * Math.cos(ph), Math.sin(th) * Math.sin(ph), Math.cos(th)]; push([c[0] + d[0] * R, c[1] + d[1] * R, c[2] + d[2] * R], d, [1, 1, 1], d, 4); } }
  // Dark filler behind the lips
  grid(8, 4, (u, v) => morph(f, (u - 0.5) * 0.044, 1.446 + v * 0.01, 0.0625 - (u - 0.5) ** 2 * 0.05, [0, 0, 0]), [0.05, 0.012, 0.012], 0);
  if (f.mask) return out; const st = f.style, r = rng(f.seed + 5), sgn = r() < 0.5 ? -1 : 1, scarf = st === 'hijab', rec = f.female ? -0.004 : f.age * 0.008;
  const shell = (thick, C, zone, freq = 0) => { const th = new Float32Array(H.v); for (let i = 0; i < H.v; i++) th[i] = thick(cp[i * 3], cp[i * 3 + 1], cp[i * 3 + 2]); for (let q = 0; q < H.idx.length; q += 3) { const a = H.idx[q], b = H.idx[q + 1], c = H.idx[q + 2]; if (th[a] <= 0 && th[b] <= 0 && th[c] <= 0) continue; for (const i of [a, b, c]) { const k = i * 3, h = Math.max(-0.0015, th[i]); let N = [nn[k], nn[k + 1], nn[k + 2]]; if (freq) { const e = freq; N = [N[0] + (noise2(cp[k] * e, cp[k + 1] * e + 7) - 0.5) * 1.1, N[1] + (noise2(cp[k + 1] * e, cp[k + 2] * e + 3) - 0.5) * 1.1, N[2] + (noise2(cp[k + 2] * e, cp[k] * e) - 0.5) * 1.1]; const l = Math.hypot(...N); N = N.map((v) => v / l); } push([mp[k] + nn[k] * h, mp[k + 1] + nn[k + 1] * h, mp[k + 2] + nn[k + 2] * h], N, C, [cp[k], cp[k + 1], cp[k + 2]], zone); } } };
  const ear = (x, y, z) => Math.abs(x) > 0.069 && y < 1.522 && y > 1.462 && z < 0.012 && z > -0.034;
  if (scarf) { shell((x, y, z) => { const fx = x / 0.056, fy = (y - 1.4985) / 0.077, d = Math.hypot(fx, fy); return z > 0.012 && d < 0.8 && y > 1.404 ? -1 : 0.0018 + 0.0092 * (z > 0.012 ? smooth(0.95, 1.25, d) : 1); }, f.scarf, 9); grid(30, 7, (u, v) => { const a = u * Math.PI * 2, s = Math.sin(a), c = Math.cos(a), k = v ** 1.4, fold = Math.sin(a * 7 + v * 3) * 0.004 * v; const rx = lerp(0.066, 0.125, k) + fold, rz = lerp(0.068, 0.082, k) + fold; return [s * rx, lerp(1.432, 1.31, v), lerp(-0.012, 0.004, v) + c * rz]; }, f.scarf, 6, true); return out; }
  if (st !== 'bald' && st !== 'buzz') { const T = { crop: 0.0095, side: 0.013, curly: 0.02, long: 0.012, bun: 0.008 }[st]; shell((x, y, z) => { const h = scalp(x, y, z, rec); if (h <= -0.012 || ear(x, y, z)) return -1; const up = smooth(1.55, 1.615, y) * (1 - smooth(0.03, 0.07, Math.abs(x)) * 0.55), fr = smooth(0.0, 0.065, z); let k = T * smooth(-0.003, 0.03, h) * (0.5 + up * 0.55); if (st === 'crop') k += up * fr * 0.007; if (st === 'side') k += up * (0.007 + fr * 0.013) * (0.65 + 0.35 * clamp(sgn * x / 0.05, -1, 1)); if (st === 'curly') k += (noise2(x * 150 + 40, (y + z) * 150) - 0.3) * 0.012 * smooth(0, 0.012, h); return Math.max(0.0007, k * smooth(-0.001, 0.02, h)); }, f.hair, 8, st === 'curly' ? 240 : 0); }
  if (st === 'long') grid(26, 9, (u, v) => { const a = lerp(-1.95, 1.95, u), s = Math.sin(a), c = -Math.cos(a), w = Math.sin(u * 44 + v * 2) * 0.0022 * smooth(0, 0.3, v); const e = lerp(1.56, 1.315, v), R0 = 1 + smooth(0.1, 0.45, v) * 0.1 - smooth(0.6, 1, v) * 0.08; return [s * (0.0785 * R0 + w), e - Math.abs(Math.cos(a)) * 0.012 * v, -0.012 + c * (0.0935 * R0 + w) - v * (1 - Math.abs(s)) * 0.004]; }, f.hair, 5, true);
  if (st === 'long') grid(26, 9, (u, v) => { const a = lerp(-1.95, 1.95, u), s = Math.sin(a), c = -Math.cos(a); const e = lerp(1.56, 1.32, v), R0 = 1 + smooth(0.1, 0.45, v) * 0.1 - smooth(0.6, 1, v) * 0.08; return [s * 0.0735 * R0, e, -0.012 + c * 0.089 * R0]; }, f.hair.map((q) => q * 0.5), 5, false);
  if (st === 'bun') grid(14, 8, (u, v) => { const a = u * Math.PI * 2, b = v * Math.PI, R = 0.034 + Math.sin(a * 5 + b * 4) * 0.0015; return [Math.sin(b) * Math.sin(a) * R, 1.562 + Math.cos(b) * R, -0.122 + Math.sin(b) * Math.cos(a) * R * 0.85]; }, f.hair, 5);
  if (f.beard > 0.8) shell((x, y, z) => { const b = beardZone(x, y, z); return b < 0.02 ? -1 : 0.0008 + 0.0052 * smooth(0.2, 1, b) * (0.7 + noise2(x * 300, y * 300) * 0.5) + smooth(1.43, 1.41, y) * smooth(0.04, 0.07, z) * 0.006; }, f.hair.map((q) => q * 0.9), 7, 260);
  return out;
}

export const faceUniforms = (f) => ({ fHair: f.hair, fEye: [[0.06, 0.028, 0.012], [0.09, 0.05, 0.02], [0.05, 0.075, 0.04], [0.045, 0.075, 0.1]][f.skin[0] < 0.45 || f.seed % 7 < 4 ? 0 : (f.seed % 7) - 3], fMaskC: f.maskC || [0.02, 0.02, 0.02], fBeard: f.mask ? 0 : f.beard, fScalp: f.style === 'bald' ? 0.22 : f.style === 'hijab' ? 0 : 1, fRec: f.female ? -0.004 : f.age * 0.008, fFem: f.female ? 1 : 0, fAge: f.age, fMask: f.mask ? 1 : 0 });
export const faceHead = `
float fh(vec2 p){ return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float fn(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f); return mix(mix(fh(i),fh(i+vec2(1,0)),f.x),mix(fh(i+vec2(0,1)),fh(i+vec2(1,1)),f.x),f.y); }
float faceRough=0.0; vec3 faceGlow=vec3(0.0);
float faceBeard(vec3 R){ float ax=abs(R.x),y=R.y,z=R.z; float side=smoothstep(1.512,1.495,y)*smoothstep(0.0,0.012,z)*smoothstep(0.045,0.028,z)*smoothstep(0.05,0.058,ax); float jaw=smoothstep(1.474+smoothstep(0.045,0.066,ax)*0.02,1.462,y)*smoothstep(0.0,0.014,z)*smoothstep(1.398,1.412,y); float mo=smoothstep(1.4755,1.471,y)*smoothstep(1.4575,1.46,y)*smoothstep(0.033,0.025,ax)*step(0.055,z); float bz=max(max(side,jaw*(1.0-smoothstep(1.12,0.95,length(vec2(ax/0.0285,(y-1.4495)/0.0125))))),mo); return bz; }
float faceLine(vec3 R){ float ax=abs(R.x),y=R.y,z=R.z; float line=z>0.012?mix(1.503,1.584+fRec,smoothstep(0.012,0.062,z))+smoothstep(0.02,0.05,ax)*smoothstep(0.03,0.06,z)*0.004:(z>-0.03?1.503+smoothstep(0.066,0.071,ax)*0.02:mix(1.503,1.448,smoothstep(-0.03,-0.062,z))); return line; }
vec3 paintFace(vec3 c,vec3 R){
  vec3 skin=c; float ax=abs(R.x), y=R.y, z=R.z, fr=smoothstep(0.02,0.055,z); float n1=fn(R.xy*90.0+R.z*50.0), n2=fn(R.xy*620.0+R.z*300.0);
  float lum=dot(skin,vec3(0.33)); vec3 blood=skin*vec3(1.13,0.8,0.76);
  c=mix(c,blood,0.55*exp(-pow(length(vec2(ax-0.04,(y-1.487)*1.1))/0.019,2.0))*fr+0.6*exp(-pow(length(vec2(ax,y-1.482))/0.0125,2.0))*fr+0.5*step(0.07,ax)*step(z,0.02)); // cheeks, nose, ears
  c*=0.93+0.12*n1+0.05*(n2-0.5); c*=mix(1.0,0.9,fr*exp(-pow(length(vec2((ax-0.029)*0.75,y-1.504))/0.0085,2.0))*(0.5+fAge*0.7)); // under the eyes
  float ey=length(vec2((ax-0.0298)/0.0152,(y-1.5136-(ax-0.03)*0.08)/0.0066)); if(z>0.045){ c*=1.0-0.3*smoothstep(2.0,1.1,ey)*step(1.5136,y); c=mix(c,vec3(0.012,0.008,0.007),smoothstep(1.26,1.08,ey)*(y>1.5125?0.92:0.35+0.3*fFem)); }
  float fold=exp(-pow((y-1.5215-0.002*cos((ax-0.03)*90.0))/0.0009,2.0))*smoothstep(0.02,0.006,abs(ax-0.03))*fr; c*=1.0-0.32*fold;
  float wr=exp(-pow((ax-0.0235-(1.474-y)*0.42)/0.0014,2.0))*smoothstep(1.478,1.47,y)*smoothstep(1.449,1.456,y)*fr; c*=1.0-wr*(0.12+0.2*fAge); float fw=smoothstep(0.55,1.0,sin(y*820.0+sin(R.x*60.0)))*smoothstep(1.538,1.546,y)*smoothstep(1.578,1.566,y)*smoothstep(0.045,0.02,ax)*fr; c*=1.0-fw*0.13*fAge*fAge; // folds and forehead lines
  // Lips
  float lx=ax/0.0228, up=1.4508+0.0076*(1.0-lx*lx)*(1.0-0.22*exp(-pow(ax/0.0035,2.0))), dn=1.4502-0.0103*(1.0-pow(lx,2.4)); float inl=smoothstep(-0.0012,0.0006,min(up-y,y-dn))*step(lx,1.0)*step(0.055,z); vec3 lip=mix(skin*vec3(0.95,0.6,0.57),vec3(0.36,0.075,0.08),fFem*0.45)*(0.9+0.2*fn(vec2(R.x*900.0,y*160.0))); c=mix(c,lip,inl*(0.72+0.2*fFem)); float ml=exp(-pow((y-1.4508+0.0006*cos(ax*180.0))/0.0009,2.0))*step(ax,0.0245)*step(0.055,z); c*=1.0-0.75*ml;
  c*=1.0-0.7*exp(-pow(length(vec2((ax-0.0075)*0.8,(y-1.4752)*1.5))/0.0034,2.0))*step(0.06,z); // nostrils
  // Brows: individual hairs inside an arched band
  float bx=(ax-0.0135)/0.038, by=1.5262+0.0052*sin(clamp(bx,0.0,1.0)*2.2)-0.0045*smoothstep(0.6,1.0,bx), bw=mix(0.0036,0.0023,fFem)*(1.0-0.6*smoothstep(0.35,1.0,bx)); float bh=smoothstep(0.2,0.75,fn(vec2((R.x+(y-by)*0.7*sign(R.x))*1500.0,y*260.0))); float brow=smoothstep(bw*1.35,bw*0.55,abs(y-by))*smoothstep(-0.04,0.06,bx)*smoothstep(1.05,0.9,bx)*step(0.04,z); c=mix(c,fHair*0.8,brow*(0.5+0.48*bh));
  // Stubble / beard shadow
  float bz=faceBeard(R); float dots=smoothstep(0.35,0.7,fn(R.xy*1700.0+R.z*1300.0)); c=mix(c,mix(skin*0.5,fHair,0.6),bz*clamp(fBeard*1.15,0.0,0.92)*(0.5+0.5*dots)); if(fFem<0.5) c=mix(c,skin*vec3(0.8,0.83,0.87),bz*0.28*step(fBeard,0.1));
  // Scalp: cropped hair follows the same hairline as the hair geometry
  float line=faceLine(R); float hs=smoothstep(-0.0015,0.006,y-line+(fn(R.xy*500.0+R.z*400.0)-0.5)*0.005)*(1.0-step(0.0705,ax)*step(y,1.522)); c=mix(c,mix(skin*0.55,fHair,0.85),hs*fScalp*(0.8+0.2*dots));
  float shine=exp(-pow(length(vec2(ax*0.6,(y-1.52)*0.35))/0.016,2.0))*fr; faceRough=mix(0.6,0.46,shine)+0.08*n2; faceRough=mix(faceRough,0.34,inl*0.8); faceGlow=skin*vec3(0.05,0.012,0.008);
  if(fMask>0.5){ float open=smoothstep(1.0,0.93,length(vec2(ax/0.05,(y-1.5155)/0.0165)))*step(0.02,z); vec3 k=fMaskC*(0.85+0.3*step(0.0,sin(y*2600.0))); c=mix(k,c,open); faceRough=mix(0.95,faceRough,open); faceGlow*=open*0.3; }
  return c;
}
vec3 paintEye(vec3 d){ float r=length(d.xy)/max(d.z,0.05); vec3 w=vec3(0.37,0.335,0.32)*mix(1.0,0.72,smoothstep(0.3,1.1,abs(d.x))); w=mix(w,vec3(0.5,0.2,0.16),smoothstep(0.62,1.1,abs(d.x))*0.5); float a=atan(d.y,d.x); vec3 ir=fEye*(1.1+1.3*fn(vec2(a*9.0,r*9.0)))*(0.7+0.9*smoothstep(0.42,0.2,r)); vec3 c=mix(ir,w,smoothstep(0.4,0.46,r)); c*=1.0-0.75*smoothstep(0.08,0.0,abs(r-0.41)); c=mix(vec3(0.004),c,smoothstep(0.15,0.185,r)); c*=mix(0.3,1.0,smoothstep(0.4,-0.05,d.y)); faceRough=0.12; return c*(fMask>0.5?0.6:1.0); }
vec3 paintHair(vec3 c,vec3 R){ float a=atan(R.x,R.z-0.02+sign(R.z)*0.0); float s=fn(vec2(a*70.0+R.y*20.0,R.y*24.0)), t=fn(vec2(a*230.0,R.y*60.0+R.z*40.0)); faceRough=0.5+0.2*t; return c*(0.45+0.75*s+0.5*t); }
vec3 paintScalpHair(vec3 c,vec3 R){ float a=fn(vec2(atan(R.x,R.z)*95.0,R.y*70.0)); if(R.y<faceLine(R)+(a-0.45)*0.011) discard; return paintHair(c,R); }
vec3 paintBeard(vec3 c,vec3 R){ float a=fn(R.xy*560.0+R.z*330.0); if(faceBeard(R)<0.28+a*0.5) discard; return paintHair(c,R)*(0.8+0.4*a); }
vec3 paintScarf(vec3 c,vec3 R){ faceRough=0.85; float w=sin(R.x*2600.0)*sin(R.y*2600.0+R.z*2600.0); return c*(0.95+0.08*w)*(0.86+0.2*fn(vec2(atan(R.x,R.z)*8.0,R.y*30.0))); }
vec3 paintScarfEdge(vec3 c,vec3 R){ float d=length(vec2(R.x/0.056,(R.y-1.4985)/0.077)); if(R.z>0.012&&d<1.0&&R.y>1.404) discard; return paintScarf(c,R)*(R.z>0.012?0.7+0.3*smoothstep(1.0,1.08,d):1.0); }`;
