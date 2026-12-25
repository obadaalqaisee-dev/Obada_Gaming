// Sky dome (gradient, sun, moon, stars, moving clouds), weather particles and time-of-day lighting presets.
import * as THREE from 'three';
import { lerp, clamp } from './math.js';

export const TIMES = {
  day: { sun: [0.45, 0.72, 0.3], top: 0x1f57ad, hor: 0x9fc2de, sunCol: 0xfff1d8, sunI: 3.4, env: 'park', envI: 0.75, fog: 0xa3c0d8, cloud: 0.45, night: 0, exposure: 0.95 },
  morning: { sun: [0.75, 0.32, 0.35], top: 0x4a7ec0, hor: 0xf3d3b0, sunCol: 0xffd9a8, sunI: 3, env: 'dawn', envI: 0.8, fog: 0xe0ccb8, cloud: 0.5, night: 0, exposure: 1 },
  sunset: { sun: [0.72, 0.17, -0.55], top: 0x33457f, hor: 0xff9a5a, sunCol: 0xffa466, sunI: 3.3, env: 'sunset', envI: 0.85, fog: 0xd99a78, cloud: 0.55, night: 0.05, exposure: 1.02 },
  night: { sun: [-0.35, 0.7, 0.4], top: 0x05081a, hor: 0x1c2747, sunCol: 0x9db8ff, sunI: 0.55, env: 'night', envI: 0.45, fog: 0x121a30, cloud: 0.4, night: 1, exposure: 1.15 },
  overcast: { sun: [0.3, 0.8, 0.4], top: 0x5d6b7c, hor: 0xa8b4bf, sunCol: 0xdfe8f2, sunI: 1.5, env: 'park', envI: 0.65, fog: 0x9eabb6, cloud: 0.92, night: 0, exposure: 0.95 },
  snow: { sun: [0.5, 0.4, 0.5], top: 0x7f97b4, hor: 0xdbe5ee, sunCol: 0xf2f4ff, sunI: 2.1, env: 'sky', envI: 0.8, fog: 0xd2dde8, cloud: 0.85, night: 0, exposure: 0.92 },
};

export const skyGain = (night) => lerp(0.8, 1, night);
export class Sky {
  constructor(scene, radius = 1800) {
    this.u = { uTop: { value: new THREE.Color() }, uHor: { value: new THREE.Color() }, uSun: { value: new THREE.Vector3(0, 1, 0) }, uSunCol: { value: new THREE.Color() }, uCloud: { value: 0.5 }, uNight: { value: 0 }, uTime: { value: 0 }, uFlash: { value: 0 }, uMoon: { value: 0 }, uGain: { value: 1 } };
    this.mesh = new THREE.Mesh(new THREE.SphereGeometry(radius, 32, 20), new THREE.ShaderMaterial({
      side: THREE.BackSide, depthWrite: false, fog: false, uniforms: this.u,
      vertexShader: 'varying vec3 vD; void main(){ vD=normalize(position); vec4 p=projectionMatrix*modelViewMatrix*vec4(position,1.0); gl_Position=p.xyww; }',
      fragmentShader: `
        uniform vec3 uTop,uHor,uSun,uSunCol; uniform float uCloud,uNight,uTime,uFlash,uMoon,uGain; varying vec3 vD;
        float h(vec2 p){ p=fract(p*vec2(123.34,456.21)); p+=dot(p,p+45.32); return fract(p.x*p.y); }
        float n(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f); return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
        float fb(vec2 p){ float s=0.0,a=0.5; for(int i=0;i<5;i++){ s+=a*n(p); p=p*2.03+7.1; a*=0.5; } return s; }
        void main(){
          vec3 d=normalize(vD); float y=max(d.y,0.0); vec3 c=mix(uHor,uTop,pow(clamp(y*1.3,0.0,1.0),0.42));
          float s=max(dot(d,normalize(uSun)),0.0);
          c+=uSunCol*(pow(s,8.0)*0.1+pow(s,80.0)*0.3)*(1.0-uNight*0.85);
          c+=uSunCol*smoothstep(mix(0.9993,0.9997,uMoon),0.99985,s)*mix(14.0,2.0,uMoon);
          if(uNight>0.01&&d.y>0.0){ vec2 g=d.xz/(d.y+0.35)*150.0; float k=h(floor(g)); float tw=0.6+0.4*sin(uTime*2.0+k*80.0); c+=vec3(0.85,0.9,1.0)*step(0.9965,k)*smoothstep(0.42,0.0,length(fract(g)-0.5))*tw*uNight*smoothstep(0.02,0.3,d.y); }
          if(d.y>0.005){ vec2 q=d.xz/(d.y+0.12)*1.15+uTime*0.006; float f=fb(q); float e=1.0-uCloud*0.75; float a=smoothstep(e-0.12,e+0.24,f+0.14)*smoothstep(0.0,0.16,d.y);
            float lit=clamp((f-fb(q+normalize(uSun).xz*0.14))*3.0+0.62,0.0,1.0); vec3 cc=mix(uTop*0.4+uHor*0.28,uHor*0.45+uSunCol*0.42,lit)*(1.0-uNight*0.6); c=mix(c,cc,a*0.92); }
          c*=uGain; c+=vec3(0.6,0.65,0.8)*uFlash;
          gl_FragColor=vec4(c,1.0);
          #include <tonemapping_fragment>
          #include <colorspace_fragment>
        }`,
    }));
    this.mesh.frustumCulled = false; this.mesh.renderOrder = -10; scene.add(this.mesh); this.scene = scene; this.flashT = 0;
  }
  set(t) { const u = this.u; u.uTop.value.set(t.top); u.uHor.value.set(t.hor); u.uSun.value.set(...t.sun).normalize(); u.uSunCol.value.set(t.sunCol); u.uCloud.value = t.cloud; u.uNight.value = t.night; u.uMoon.value = t.night > 0.5 ? 1 : 0; u.uGain.value = skyGain(t.night); }
  update(dt, cam) { this.u.uTime.value += dt; this.mesh.position.copy(cam.position); this.flashT = Math.max(0, this.flashT - dt); this.u.uFlash.value = this.flashT > 0 ? this.flashT * 3 * (Math.sin(this.flashT * 60) > 0 ? 1 : 0.3) : 0; }
  flash() { this.flashT = 0.4; }
}

/** Applies a TIMES preset to renderer, sun, ambient, fog and environment map. */
export async function applyTime(ctx, name, { rain = 0, fog = [120, 900], range = 60 } = {}) {
  const { renderer: R, assets } = ctx, t = { ...TIMES[name] };
  if (rain) { t.cloud = 0.95; t.sunI *= 0.45; t.envI *= 0.8; if (t.night < 0.5) { t.top = new THREE.Color(t.top).lerp(new THREE.Color(0x4a5562), 0.75).getHex(); t.hor = new THREE.Color(t.hor).lerp(new THREE.Color(0x87929c), 0.75).getHex(); t.fog = new THREE.Color(t.fog).lerp(new THREE.Color(0x87929c), 0.75).getHex(); } }
  const s = R.scene; s.environment = await assets.env(t.env); if (R.dead) return t;
  R.envIntensity = t.envI; setEnvIntensity(s, t.envI);
  s.fog = new THREE.Fog(new THREE.Color(t.fog).multiplyScalar(skyGain(t.night)), fog[0], fog[1] * (rain ? 0.65 : 1)); s.background = null;
  if (!R.sun) R.addSun({ range }); R.sun.color.set(t.sunCol); R.sun.intensity = t.sunI; R.sunDir.set(...t.sun).normalize(); if (R.sunRange !== range) { R.sunRange = range; R._sunShadow(); }
  if (!R.hemi) { R.hemi = new THREE.HemisphereLight(0xffffff, 0x444444, 0.5); s.add(R.hemi); }
  R.hemi.color.set(t.top).lerp(new THREE.Color(0xffffff), 0.7); R.hemi.groundColor.set(t.hor).multiplyScalar(0.35); R.hemi.intensity = lerp(0.7, 0.4, t.night);
  R.gl.toneMappingExposure = t.exposure;
  if (!ctx.sky) ctx.sky = new Sky(s); ctx.sky.set(t); return t;
}
export function setEnvIntensity(root, v) { root.traverse((o) => { for (const m of o.material ? (Array.isArray(o.material) ? o.material : [o.material]) : []) if ('envMapIntensity' in m) m.envMapIntensity = (m.userData.env ?? 1) * v; }); }

/** Rain or snow that follows the camera. Rain uses stretched line segments, snow uses soft points. */
export class Weather {
  constructor(scene, kind, amount = 1) {
    this.kind = kind; const n = Math.round((kind === 'rain' ? 2600 : 2400) * amount), rain = kind === 'rain', B = this.box = 44, H = 26;
    const p = new Float32Array(n * (rain ? 6 : 3)), e = new Float32Array(n * (rain ? 2 : 1));
    for (let i = 0; i < n; i++) { const x = Math.random() * B, y = Math.random() * H, z = Math.random() * B; if (rain) { p.set([x, y, z, x, y, z], i * 6); e[i * 2 + 1] = 1; } else { p.set([x, y, z], i * 3); e[i] = Math.random(); } }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(p, 3)); g.setAttribute('aEnd', new THREE.BufferAttribute(e, 1));
    this.u = { uT: { value: 0 }, uCam: { value: new THREE.Vector3() }, uWind: { value: new THREE.Vector2(rain ? 3 : 1.4, rain ? 1.2 : 0.8) }, uCol: { value: new THREE.Color(rain ? 0xaebfd0 : 0xffffff) } };
    const m = new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: this.u,
      vertexShader: `attribute float aEnd; uniform float uT; uniform vec3 uCam; uniform vec2 uWind; varying float vA;
        void main(){ vec3 q=position; float sp=${rain ? '30.0' : '2.2'}; q.y-=uT*sp; q.xz+=uWind*uT${rain ? '' : '+vec2(sin(uT*0.9+aEnd*30.0),cos(uT*0.7+aEnd*20.0))*0.7'};
        vec3 b=vec3(${B}.0,${H}.0,${B}.0); q=mod(q-uCam+b*0.5,b)-b*0.5+uCam; ${rain ? 'q+=aEnd*vec3(uWind.x,-30.0,uWind.y)*0.022;' : ''}
        vec4 v=viewMatrix*vec4(q,1.0); vA=smoothstep(22.0,6.0,-v.z)*smoothstep(0.4,1.6,-v.z); gl_Position=projectionMatrix*v; ${rain ? '' : 'gl_PointSize=(26.0+aEnd*30.0)/max(-v.z,0.5);'} }`,
      fragmentShader: `uniform vec3 uCol; varying float vA; void main(){ float a=${rain ? '0.34' : 'smoothstep(0.5,0.1,length(gl_PointCoord-0.5))*0.85'}*vA; if(a<0.01) discard; gl_FragColor=vec4(uCol,a); }` });
    this.mesh = rain ? new THREE.LineSegments(g, m) : new THREE.Points(g, m); this.mesh.frustumCulled = false; this.mesh.renderOrder = 20; scene.add(this.mesh);
  }
  update(dt, cam) { this.u.uT.value = (this.u.uT.value + dt) % 1000; this.u.uCam.value.copy(cam.position); }
  dispose() { this.mesh.removeFromParent(); this.mesh.geometry.dispose(); this.mesh.material.dispose(); }
}

/** Continuous day / night: hour 0..24 → blended preset (used by the open world). */
export function timeAt(hour) {
  const keys = [[0, 'night'], [5, 'night'], [6.8, 'morning'], [9, 'day'], [16.5, 'day'], [18.6, 'sunset'], [20.2, 'night'], [24, 'night']];
  let i = 0; while (i < keys.length - 2 && hour >= keys[i + 1][0]) i++;
  const [h0, a] = keys[i], [h1, b] = keys[i + 1], k = clamp((hour - h0) / (h1 - h0), 0, 1), A = TIMES[a], B = TIMES[b], C = (x, y) => new THREE.Color(x).lerp(new THREE.Color(y), k).getHex(), o = {};
  for (const key of ['top', 'hor', 'sunCol', 'fog']) o[key] = C(A[key], B[key]);
  for (const key of ['sunI', 'envI', 'cloud', 'night', 'exposure']) o[key] = lerp(A[key], B[key], k);
  const day = (hour - 6) / 13.5, up = Math.sin(clamp(day, 0, 1) * Math.PI); o.moon = !(hour > 5.9 && hour < 19.6);
  o.sun = o.moon ? [-0.35, 0.7, 0.4] : [Math.cos(day * Math.PI) * 0.8, 0.08 + up * 0.75, 0.35]; const edge = Math.min(Math.abs(hour - 5.9), Math.abs(hour - 19.6)); o.sunI *= clamp(edge / 0.5, 0.05, 1); o.env = k < 0.5 ? A.env : B.env; return o;
}
