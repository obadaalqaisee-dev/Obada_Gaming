// Royal Racer (3D) — 3-lap circuit race against five AI drivers at sunset.
// Arcade-sim handling: engine curve with gears, speed-sensitive steering, tyre grip & drifting,
// nitro, off-road drag, guardrail impacts, slipstream-free but fair AI that brakes for corners.
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { create3D, clear2D } from './three-util.js';
import { GOLD_HI, roundRect, rand } from './util.js';

const ROAD_W = 15;
const HALF = ROAD_W / 2;
const WALL = HALF + 5.2;
const N = 900;            // track samples
const LAPS = 3;
const CAR_R = 1.9;
const GEARS = 6;

// Smooth closed circuit built from a few harmonics: fast sweepers plus a couple of tighter corners,
// and no kinks anywhere (max ~13° of heading change per 10 m).
function trackPoints() {
  const pts = [];
  const K = 24;
  for (let i = 0; i < K; i++) {
    const a = (i / K) * Math.PI * 2;
    const r = 210 + 55 * Math.sin(2 * a + 0.6) + 28 * Math.sin(3 * a + 2.1) + 14 * Math.sin(5 * a + 0.3);
    pts.push(new THREE.Vector3(Math.cos(a) * r * 1.3, 0, Math.sin(a) * r));
  }
  return pts;
}

function canvasTex(w, h, draw) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8;
  return t;
}

function makeCar(color, { lights = true } = {}) {
  const car = new THREE.Group();
  const paint = new THREE.MeshPhysicalMaterial({ color, metalness: 0.55, roughness: 0.28, clearcoat: 1, clearcoatRoughness: 0.08 });
  const glass = new THREE.MeshPhysicalMaterial({ color: 0x0b0f17, metalness: 0.9, roughness: 0.05 });
  const black = new THREE.MeshStandardMaterial({ color: 0x111111, roughness: 0.6 });
  const chrome = new THREE.MeshStandardMaterial({ color: 0xcfd8dc, metalness: 1, roughness: 0.2 });
  const tail = new THREE.MeshStandardMaterial({ color: 0x550000, emissive: 0xff1744, emissiveIntensity: 0.6 });
  const head = new THREE.MeshStandardMaterial({ color: 0xffffff, emissive: 0xfff8e1, emissiveIntensity: lights ? 1.5 : 0.4 });
  const add = (geo, mat, x, y, z, rx = 0) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); m.rotation.x = rx; m.castShadow = true; car.add(m); return m; };
  add(new THREE.BoxGeometry(2.05, 0.5, 4.5), paint, 0, 0.58, 0);                    // chassis
  add(new THREE.BoxGeometry(1.9, 0.28, 1.5), paint, 0, 0.92, 1.35, -0.12);          // hood slope
  add(new THREE.BoxGeometry(1.7, 0.52, 1.9), glass, 0, 1.08, -0.25);               // cabin glass
  add(new THREE.BoxGeometry(1.72, 0.08, 1.6), paint, 0, 1.36, -0.3);               // roof
  add(new THREE.BoxGeometry(2.1, 0.12, 0.5), black, 0, 0.42, 2.25);                // front splitter
  add(new THREE.BoxGeometry(2.0, 0.08, 0.42), paint, 0, 1.28, -2.05);              // spoiler
  add(new THREE.BoxGeometry(0.08, 0.32, 0.18), black, -0.75, 1.1, -2.05);
  add(new THREE.BoxGeometry(0.08, 0.32, 0.18), black, 0.75, 1.1, -2.05);
  add(new THREE.BoxGeometry(0.45, 0.12, 0.05), head, -0.68, 0.72, 2.26);
  add(new THREE.BoxGeometry(0.45, 0.12, 0.05), head, 0.68, 0.72, 2.26);
  const tl = add(new THREE.BoxGeometry(1.8, 0.1, 0.05), tail, 0, 0.78, -2.26);
  add(new THREE.CylinderGeometry(0.07, 0.07, 0.2, 8), chrome, -0.45, 0.4, -2.3, Math.PI / 2);
  add(new THREE.CylinderGeometry(0.07, 0.07, 0.2, 8), chrome, 0.45, 0.4, -2.3, Math.PI / 2);
  const wheelGeo = new THREE.CylinderGeometry(0.42, 0.42, 0.34, 20); wheelGeo.rotateZ(Math.PI / 2);
  const rimGeo = new THREE.CylinderGeometry(0.26, 0.26, 0.36, 10); rimGeo.rotateZ(Math.PI / 2);
  const wheels = [];
  for (const [x, z, front] of [[-0.98, 1.45, true], [0.98, 1.45, true], [-0.98, -1.45, false], [0.98, -1.45, false]]) {
    const pivot = new THREE.Group(); pivot.position.set(x, 0.42, z);
    const spin = new THREE.Group();
    const w = new THREE.Mesh(wheelGeo, black); w.castShadow = true;
    const r = new THREE.Mesh(rimGeo, chrome);
    spin.add(w, r); pivot.add(spin); car.add(pivot);
    wheels.push({ pivot, spin, front });
  }
  const flameMat = new THREE.MeshBasicMaterial({ color: 0x40c4ff, transparent: true, opacity: 0.85, blending: THREE.AdditiveBlending, depthWrite: false, toneMapped: false });
  const flames = [-0.45, 0.45].map((x) => { const f = new THREE.Mesh(new THREE.ConeGeometry(0.12, 0.9, 10), flameMat); f.rotation.x = -Math.PI / 2; f.position.set(x, 0.4, -2.75); f.visible = false; car.add(f); return f; });
  return { car, wheels, tail: tl, flames, paint };
}

export default {
  create(api) {
    const g = create3D(api, { fov: 62, far: 1400 });
    const { scene, camera, renderer } = g;
    const low = api.touch;
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    const pmrem = new THREE.PMREMGenerator(renderer);
    scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;

    // ---- sky, light, fog
    const skyTex = canvasTex(16, 512, (c, w, h) => {
      const gr = c.createLinearGradient(0, 0, 0, h);
      gr.addColorStop(0, '#101a3a'); gr.addColorStop(0.4, '#36406e'); gr.addColorStop(0.56, '#d9774e'); gr.addColorStop(0.62, '#ffb36b'); gr.addColorStop(0.7, '#8f5a5a'); gr.addColorStop(1, '#2c2a30');
      c.fillStyle = gr; c.fillRect(0, 0, w, h);
    });
    skyTex.wrapS = skyTex.wrapT = THREE.ClampToEdgeWrapping;
    scene.add(new THREE.Mesh(new THREE.SphereGeometry(1200, 32, 16), new THREE.MeshBasicMaterial({ map: skyTex, side: THREE.BackSide, fog: false })));
    const sunDisc = new THREE.Mesh(new THREE.CircleGeometry(60, 40), new THREE.MeshBasicMaterial({ color: 0xffd28a, fog: false, toneMapped: false }));
    sunDisc.position.set(-700, 90, -800); sunDisc.lookAt(0, 0, 0); scene.add(sunDisc);
    scene.fog = new THREE.Fog(0xb0786a, 120, 900);
    scene.add(new THREE.HemisphereLight(0xffd9b8, 0x3a4a3a, 1.1));
    const sun = new THREE.DirectionalLight(0xffc08a, 2.8);
    sun.castShadow = true;
    sun.shadow.mapSize.set(low ? 1024 : 2048, low ? 1024 : 2048);
    Object.assign(sun.shadow.camera, { left: -70, right: 70, top: 70, bottom: -70, near: 10, far: 300 });
    sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.04;
    scene.add(sun, sun.target);

    // ---- track
    const curve = new THREE.CatmullRomCurve3(trackPoints(), true, 'centripetal');
    const S = []; // samples
    let total = 0;
    for (let i = 0; i < N; i++) {
      const p = curve.getPointAt(i / N);
      const t = curve.getTangentAt(i / N);
      const n = new THREE.Vector3(-t.z, 0, t.x).normalize(); // left normal
      if (i) total += p.distanceTo(S[i - 1].p);
      S.push({ p, t, n, d: total });
    }
    total += S[N - 1].p.distanceTo(S[0].p);
    // curvature per sample (angle change ahead)
    for (let i = 0; i < N; i++) {
      const a = S[i].t, b = S[(i + 6) % N].t;
      S[i].k = Math.acos(Math.min(1, a.dot(b)));
    }

    const asphalt = canvasTex(256, 512, (c, w, h) => {
      c.fillStyle = '#3b3d41'; c.fillRect(0, 0, w, h);
      for (let i = 0; i < 9000; i++) { c.fillStyle = ['#34363a', '#45474c', '#2f3134', '#4c4e53'][i % 4]; c.fillRect(Math.random() * w, Math.random() * h, 1.5, 1.5); }
      c.fillStyle = 'rgba(0,0,0,.18)'; c.fillRect(w * 0.22, 0, w * 0.12, h); c.fillRect(w * 0.66, 0, w * 0.12, h); // rubbered racing lines
      c.fillStyle = '#e8e8e8'; c.fillRect(6, 0, 7, h); c.fillRect(w - 13, 0, 7, h);
      c.fillStyle = '#f5f5f5'; c.fillRect(w / 2 - 3, 0, 6, h * 0.45);
    });
    asphalt.repeat.set(1, 1);
    const curbTex = canvasTex(64, 64, (c) => { c.fillStyle = '#e53935'; c.fillRect(0, 0, 64, 32); c.fillStyle = '#fafafa'; c.fillRect(0, 32, 64, 32); });

    function ribbon(offA, offB, y, mat, vScale) {
      const pos = [], uv = [], idx = [];
      for (let i = 0; i <= N; i++) {
        const s = S[i % N], v = (i === N ? total : s.d) / vScale;
        const a = s.p.clone().addScaledVector(s.n, offA), b = s.p.clone().addScaledVector(s.n, offB);
        pos.push(a.x, y, a.z, b.x, y, b.z); uv.push(0, v, 1, v);
        if (i < N) { const k = i * 2; idx.push(k, k + 2, k + 1, k + 1, k + 2, k + 3); }
      }
      const geo = new THREE.BufferGeometry();
      geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
      geo.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
      geo.setIndex(idx); geo.computeVertexNormals();
      const m = new THREE.Mesh(geo, mat); m.receiveShadow = true; scene.add(m);
      return m;
    }
    ribbon(HALF, -HALF, 0.02, new THREE.MeshStandardMaterial({ map: asphalt, roughness: 0.85, metalness: 0.05 }), 22);
    ribbon(HALF + 1.4, HALF, 0.04, new THREE.MeshStandardMaterial({ map: curbTex, roughness: 0.7 }), 4);
    ribbon(-HALF, -HALF - 1.4, 0.04, new THREE.MeshStandardMaterial({ map: curbTex, roughness: 0.7 }), 4);
    ribbon(HALF + 5.2, HALF + 1.4, 0.03, new THREE.MeshStandardMaterial({ color: 0x8c7a5a, roughness: 1 }), 10); // gravel run-off
    ribbon(-HALF - 1.4, -HALF - 5.2, 0.03, new THREE.MeshStandardMaterial({ color: 0x8c7a5a, roughness: 1 }), 10);

    // Guardrails (vertical ribbons)
    const railMat = new THREE.MeshStandardMaterial({ color: 0xb0bec5, metalness: 0.9, roughness: 0.3, side: THREE.DoubleSide });
    for (const side of [1, -1]) {
      const pos = [], idx = [];
      for (let i = 0; i <= N; i++) {
        const s = S[i % N], p = s.p.clone().addScaledVector(s.n, side * (WALL + 0.3));
        pos.push(p.x, 0.35, p.z, p.x, 1.05, p.z);
        if (i < N) { const k = i * 2; idx.push(k, k + 2, k + 1, k + 1, k + 2, k + 3); }
      }
      const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); geo.setIndex(idx); geo.computeVertexNormals();
      const m = new THREE.Mesh(geo, railMat); m.castShadow = true; scene.add(m);
    }
    // Ground
    const grassTex = canvasTex(256, 256, (c, w, h) => {
      c.fillStyle = '#4c7a36'; c.fillRect(0, 0, w, h);
      for (let i = 0; i < 6000; i++) { c.fillStyle = ['#43702f', '#578a3e', '#3f6a2b', '#628f45'][i % 4]; c.fillRect(Math.random() * w, Math.random() * h, 2, 2); }
    });
    grassTex.repeat.set(120, 120);
    const ground = new THREE.Mesh(new THREE.PlaneGeometry(2400, 2400), new THREE.MeshStandardMaterial({ map: grassTex, roughness: 1 }));
    ground.rotation.x = -Math.PI / 2; ground.receiveShadow = true; scene.add(ground);

    // Start/finish line + gantry
    const s0 = S[0];
    const checker = canvasTex(64, 16, (c) => { for (let x = 0; x < 16; x++) for (let y = 0; y < 4; y++) { c.fillStyle = (x + y) % 2 ? '#111' : '#fff'; c.fillRect(x * 4, y * 4, 4, 4); } });
    const line = new THREE.Mesh(new THREE.PlaneGeometry(ROAD_W, 2.4), new THREE.MeshStandardMaterial({ map: checker, roughness: 0.8 }));
    line.rotation.x = -Math.PI / 2; line.rotation.z = Math.atan2(s0.t.x, s0.t.z); line.position.copy(s0.p).setY(0.05);
    scene.add(line);
    const banner = canvasTex(512, 64, (c, w, h) => {
      c.fillStyle = '#111'; c.fillRect(0, 0, w, h); c.fillStyle = '#d4af37'; c.fillRect(0, 0, w, 4); c.fillRect(0, h - 4, w, 4);
      c.fillStyle = '#f3d36b'; c.font = 'bold 40px Cinzel, serif'; c.textAlign = 'center'; c.fillText('ROYAL GRAND PRIX', w / 2, 46);
    });
    const gantry = new THREE.Group();
    const steel = new THREE.MeshStandardMaterial({ color: 0x37474f, metalness: 0.8, roughness: 0.35 });
    for (const sd of [1, -1]) { const p = new THREE.Mesh(new THREE.BoxGeometry(0.6, 8, 0.6), steel); p.position.set(sd * (HALF + 2), 4, 0); p.castShadow = true; gantry.add(p); }
    const beam = new THREE.Mesh(new THREE.BoxGeometry(ROAD_W + 5, 1.6, 0.5), [steel, steel, steel, steel, new THREE.MeshStandardMaterial({ map: banner, emissive: 0x332200, emissiveMap: banner }), new THREE.MeshStandardMaterial({ map: banner })]);
    beam.position.y = 8; gantry.add(beam);
    const startLights = [];
    for (let i = 0; i < 5; i++) { const l = new THREE.Mesh(new THREE.SphereGeometry(0.28, 12, 8), new THREE.MeshStandardMaterial({ color: 0x220000, emissive: 0x000000 })); l.position.set(-2.4 + i * 1.2, 6.7, 0.3); gantry.add(l); startLights.push(l); }
    gantry.position.copy(s0.p); gantry.rotation.y = Math.atan2(s0.t.x, s0.t.z);
    scene.add(gantry);

    // Scenery: trees, lamps, grandstand, mountains
    const near = (x, z, minD) => { for (let i = 0; i < N; i += 6) { const p = S[i].p; if ((p.x - x) ** 2 + (p.z - z) ** 2 < minD * minD) return true; } return false; };
    const trunkGeo = new THREE.CylinderGeometry(0.25, 0.35, 2.4, 6); trunkGeo.translate(0, 1.2, 0);
    const crownGeo = new THREE.ConeGeometry(2.2, 6, 7); crownGeo.translate(0, 5, 0);
    const trees = low ? 260 : 520;
    const trunkI = new THREE.InstancedMesh(trunkGeo, new THREE.MeshStandardMaterial({ color: 0x5d4037, roughness: 1 }), trees);
    const crownI = new THREE.InstancedMesh(crownGeo, new THREE.MeshStandardMaterial({ color: 0x2e6b2e, roughness: 0.9, flatShading: true }), trees);
    trunkI.castShadow = crownI.castShadow = true;
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), sc = new THREE.Vector3(), ps = new THREE.Vector3();
    const tint = new THREE.Color();
    for (let i = 0, made = 0; made < trees && i < trees * 8; i++) {
      const x = rand(-520, 520), z = rand(-420, 420);
      if (near(x, z, WALL + 9)) continue;
      const s = rand(0.7, 1.5);
      m4.compose(ps.set(x, 0, z), q.setFromAxisAngle(sc.set(0, 1, 0), rand(0, 6)), sc.set(s, s * rand(0.8, 1.3), s));
      trunkI.setMatrixAt(made, m4); crownI.setMatrixAt(made, m4);
      crownI.setColorAt(made, tint.setHSL(0.27 + rand(-0.04, 0.05), 0.5, 0.22 + rand(0, 0.1)));
      made++;
      trunkI.count = crownI.count = made;
    }
    scene.add(trunkI, crownI);
    const lampCount = Math.floor(N / 30);
    const poleI = new THREE.InstancedMesh(new THREE.CylinderGeometry(0.12, 0.16, 9, 6).translate(0, 4.5, 0), steel, lampCount);
    const bulbI = new THREE.InstancedMesh(new THREE.BoxGeometry(1.4, 0.25, 0.5), new THREE.MeshBasicMaterial({ color: 0xfff1c4, toneMapped: false }), lampCount);
    for (let i = 0; i < lampCount; i++) {
      const s = S[i * 30], side = i % 2 ? 1 : -1, p = s.p.clone().addScaledVector(s.n, side * (WALL + 1.5));
      m4.makeTranslation(p.x, 0, p.z); poleI.setMatrixAt(i, m4);
      const b = s.p.clone().addScaledVector(s.n, side * (WALL - 0.2)); m4.makeTranslation(b.x, 9, b.z); bulbI.setMatrixAt(i, m4);
    }
    scene.add(poleI, bulbI);
    const stand = new THREE.Group();
    const standMat = new THREE.MeshStandardMaterial({ color: 0x546e7a, roughness: 0.8 });
    const crowd = canvasTex(256, 64, (c, w, h) => { c.fillStyle = '#263238'; c.fillRect(0, 0, w, h); for (let i = 0; i < 700; i++) { c.fillStyle = `hsl(${Math.random() * 360},60%,${40 + Math.random() * 30}%)`; c.fillRect(Math.random() * w, Math.random() * h, 3, 4); } });
    crowd.repeat.set(4, 1);
    for (let r = 0; r < 5; r++) { const step = new THREE.Mesh(new THREE.BoxGeometry(60, 1, 2.2), [standMat, standMat, new THREE.MeshStandardMaterial({ map: crowd }), standMat, new THREE.MeshStandardMaterial({ map: crowd }), standMat]); step.position.set(0, 0.5 + r * 1, -r * 2.2); stand.add(step); }
    const sAt = S[Math.floor(N * 0.03)];
    stand.position.copy(sAt.p).addScaledVector(sAt.n, WALL + 6); stand.rotation.y = Math.atan2(sAt.t.x, sAt.t.z) + Math.PI / 2;
    stand.traverse((o) => { if (o.isMesh) o.castShadow = o.receiveShadow = true; });
    scene.add(stand);
    const mountainMat = new THREE.MeshStandardMaterial({ color: 0x5a4e6e, flatShading: true, roughness: 1 });
    for (let i = 0; i < 26; i++) {
      const a = (i / 26) * Math.PI * 2, r = rand(780, 950), h = rand(90, 220);
      const mtn = new THREE.Mesh(new THREE.ConeGeometry(rand(120, 220), h, 6), mountainMat);
      mtn.position.set(Math.cos(a) * r, h / 2 - 5, Math.sin(a) * r); scene.add(mtn);
    }

    // ---- tyre smoke
    const SM = 400;
    const smPos = new Float32Array(SM * 3), smVel = new Float32Array(SM * 3), smLife = new Float32Array(SM);
    const smGeo = new THREE.BufferGeometry(); smGeo.setAttribute('position', new THREE.BufferAttribute(smPos, 3));
    const puff = canvasTex(64, 64, (c) => { const r = c.createRadialGradient(32, 32, 0, 32, 32, 32); r.addColorStop(0, 'rgba(235,235,235,.6)'); r.addColorStop(1, 'rgba(235,235,235,0)'); c.fillStyle = r; c.fillRect(0, 0, 64, 64); });
    scene.add(new THREE.Points(smGeo, new THREE.PointsMaterial({ map: puff, size: 3.2, transparent: true, depthWrite: false, opacity: 0.55 })));
    let smHead = 0;
    function smoke(x, z, vx, vz) { const k = smHead++ % SM; smPos.set([x, 0.5, z], k * 3); smVel.set([vx * 0.2 + rand(-0.5, 0.5), rand(0.8, 1.6), vz * 0.2 + rand(-0.5, 0.5)], k * 3); smLife[k] = rand(0.8, 1.4); }

    // ---- cars
    const COLORS = [0xd4af37, 0xc62828, 0x1565c0, 0x2e7d32, 0x6a1b9a, 0xef6c00];
    const NAMES = ['YOU', 'Falcon', 'Viper', 'Storm', 'Blaze', 'Nova'];
    let cars, me, time, countdown, finishT, raceTime, lapStart, bestLap, engine, driftScore, driftChain, shake, msgs, results, wrongWay;
    const skill = { easy: 0.86, normal: 0.96, hard: 1.04 }[api.difficulty] || 0.96;

    function nearestIdx(car) {
      let best = car.idx, bd = Infinity;
      for (let o = -40; o <= 40; o++) {
        const i = (car.idx + o + N) % N, p = S[i].p;
        const d = (p.x - car.x) ** 2 + (p.z - car.z) ** 2;
        if (d < bd) { bd = d; best = i; }
      }
      return best;
    }

    function spawnCars() {
      cars?.forEach((c) => { scene.remove(c.mesh.car); });
      cars = [];
      for (let i = 0; i < 6; i++) {
        const row = Math.floor(i / 2), col = i % 2;
        const si = (N - 6 - row * 7) % N, s = S[si];
        const lat = col ? -3.4 : 3.4;
        const mesh = makeCar(COLORS[i], { lights: i === 0 });
        scene.add(mesh.car);
        const c = {
          name: NAMES[i], ai: i > 0, mesh, x: s.p.x + s.n.x * lat, z: s.p.z + s.n.z * lat, h: Math.atan2(s.t.x, s.t.z),
          vx: 0, vz: 0, steer: 0, speed: 0, slip: 0, idx: si, lap: 0, half: false, prog: 0, finished: 0, place: i + 1,
          lane: lat * 0.6, skill: skill * rand(0.95, 1.04) * (1 + (i - 3) * 0.012), nitro: 1, wheelSpin: 0, gear: 1, rpm: 0, offroad: false,
        };
        cars.push(c);
      }
      // Player starts at the back of the grid for a proper race.
      const back = cars[5]; [cars[0].x, back.x] = [back.x, cars[0].x]; [cars[0].z, back.z] = [back.z, cars[0].z]; [cars[0].idx, back.idx] = [back.idx, cars[0].idx];
      me = cars[0];
    }

    function stepCar(c, inp, dt) {
      const fx = Math.sin(c.h), fz = Math.cos(c.h), rx = -Math.cos(c.h), rz = Math.sin(c.h);
      let vF = c.vx * fx + c.vz * fz, vR = c.vx * rx + c.vz * rz;
      const nitro = inp.nitro && c.nitro > 0.02 && vF > 5;
      const vmax = (c.offroad ? 34 : 74) * (nitro ? 1.24 : 1) * (c.ai ? c.skill : 1);
      if (inp.throttle > 0) {
        const k = Math.max(0, 1 - vF / vmax);
        vF += (16 + (nitro ? 14 : 0)) * inp.throttle * Math.pow(k, 0.7) * dt;
      } else if (inp.throttle < 0) {
        if (vF > 0.5) vF -= 34 * -inp.throttle * dt; else vF = Math.max(-11, vF - 9 * -inp.throttle * dt);
      } else vF -= Math.sign(vF) * Math.min(Math.abs(vF), 3.2 * dt);
      vF -= vF * Math.abs(vF) * 0.00035 * dt;
      if (c.offroad) vF -= vF * 0.9 * dt;
      if (nitro) c.nitro = Math.max(0, c.nitro - dt * 0.28);
      // Steering: bicycle model with speed-sensitive lock.
      c.steer += (inp.steer - c.steer) * Math.min(1, dt * 7);
      const lock = 0.62 / (1 + Math.abs(vF) / 20);
      const yaw = (c.steer * lock * vF) / 2.9 * (inp.handbrake ? 1.45 : 1);
      c.h -= yaw * dt;
      // Grip: lateral velocity decays; handbrake / high slip angle → drift.
      const grip = inp.handbrake ? 1.6 : (Math.abs(vR) > 6 ? 4.5 : 9) * (c.offroad ? 0.7 : 1);
      vR *= Math.exp(-grip * dt);
      vR += -c.steer * vF * 0.06 * dt * (inp.handbrake ? 6 : 1); // a bit of slide-out
      const nfx = Math.sin(c.h), nfz = Math.cos(c.h), nrx = -Math.cos(c.h), nrz = Math.sin(c.h);
      c.vx = nfx * vF + nrx * vR; c.vz = nfz * vF + nrz * vR;
      c.x += c.vx * dt; c.z += c.vz * dt;
      c.speed = vF; c.slip = vR; c.nitroOn = nitro;
      c.gear = Math.max(1, Math.min(GEARS, 1 + Math.floor(Math.max(0, vF) / (vmax / GEARS))));
      const gearSpan = vmax / GEARS;
      c.rpm = Math.min(1, 0.25 + ((Math.max(0, vF) - (c.gear - 1) * gearSpan) / gearSpan) * 0.75);
      // Track relation
      c.idx = nearestIdx(c);
      const s = S[c.idx];
      const lat = (c.x - s.p.x) * s.n.x + (c.z - s.p.z) * s.n.z;
      c.lat = lat;
      c.offroad = Math.abs(lat) > HALF + 1.2;
      if (Math.abs(lat) > WALL - 1) {
        const over = Math.abs(lat) - (WALL - 1), sg = Math.sign(lat);
        c.x -= s.n.x * sg * over; c.z -= s.n.z * sg * over;
        const vn = c.vx * s.n.x + c.vz * s.n.z;
        if (vn * sg > 0) { c.vx -= s.n.x * vn * 1.3; c.vz -= s.n.z * vn * 1.3; c.vx *= 0.86; c.vz *= 0.86; }
        if (c === me && Math.abs(vn) > 4) { shake = Math.min(1.2, shake + Math.abs(vn) * 0.05); api.sfx.hit(); api.vibrate(40); }
      }
      // Lap counting (needs the half-way checkpoint so you can't cheat backwards).
      if (c.idx > N * 0.45 && c.idx < N * 0.55) c.half = true;
      if (c.prevIdx != null && c.prevIdx > N * 0.9 && c.idx < N * 0.1 && c.half) {
        c.lap++; c.half = false;
        if (c === me) onLap();
        if (c.lap >= LAPS && !c.finished) c.finished = raceTime;
      }
      if (c.prevIdx != null && c.prevIdx < N * 0.1 && c.idx > N * 0.9 && c.lap > 0 && !c.half) c.lap--; // reversed over the line
      c.prevIdx = c.idx;
      c.prog = c.lap * N + c.idx + (c.idx > N * 0.9 && !c.half && c.lap === 0 ? -N : 0);
    }

    function aiInput(c) {
      const look = Math.floor(14 + Math.max(0, c.speed) * 0.45);
      const ti = (c.idx + look) % N, s = S[ti];
      const lane = c.lane + Math.sin(time * 0.3 + c.skill * 10) * 1.2;
      const tx = s.p.x + s.n.x * lane, tz = s.p.z + s.n.z * lane;
      const want = Math.atan2(tx - c.x, tz - c.z);
      let d = want - c.h; d = Math.atan2(Math.sin(d), Math.cos(d));
      let curv = 0; for (let k = 0; k < 70; k += 5) curv = Math.max(curv, S[(c.idx + k) % N].k);
      // Mild rubber-banding keeps races close on every difficulty.
      const gap = (me.prog - c.prog) / N;
      const band = Math.max(-0.08, Math.min(0.1, gap * 0.12));
      const target = Math.max(16, (74 - curv * 165) * c.skill * (1 + band));
      const throttle = c.speed < target ? 1 : c.speed > target + 4 ? -0.7 : 0.2;
      return { throttle, steer: -Math.max(-1, Math.min(1, d * 2.4)), handbrake: false, nitro: gap > 0.15 && curv < 0.08 };
    }

    function onLap() {
      const lt = raceTime - lapStart; lapStart = raceTime;
      if (me.lap <= LAPS) {
        if (!bestLap || lt < bestLap) bestLap = lt;
        msgs.push({ text: me.lap >= LAPS ? api.t('racer.finish') : me.lap === LAPS - 1 ? api.t('racer.finalLap') : api.t('racer.lap', { n: me.lap + 1, of: LAPS }), sub: fmt(lt), t: 2.4 });
        api.sfx.win();
      }
    }

    const fmt = (s) => `${Math.floor(s / 60)}:${(s % 60).toFixed(2).padStart(5, '0')}`;
    const ord = (n) => api.t(`racer.p${n}`);

    function finish() {
      const place = me.place;
      const bonus = [0, 6000, 4000, 2800, 1800, 1100, 600][place];
      const timeBonus = Math.max(0, Math.round((LAPS * total / 45 - raceTime) * 25));
      api.addScore(bonus + timeBonus);
      results = { place, time: raceTime, t: 4 };
      engine?.set(0.2, 0);
    }

    return {
      reset() {
        spawnCars();
        this._camInit = false;
        time = 0; countdown = 4.2; finishT = 0; raceTime = 0; lapStart = 0; bestLap = 0; driftScore = 0; driftChain = 0; shake = 0; msgs = []; results = null; wrongWay = 0;
        smLife.fill(0);
        startLights.forEach((l) => { l.material.emissive.setHex(0x000000); });
        api.setScore(0);
        engine?.stop(); engine = api.sfx.engine();
      },
      resize() { g.resize(); },
      onPause() { engine?.set(0, 0); },
      onResume() {},
      update(dt) {
        time += dt;
        for (let i = 0; i < SM; i++) { if (smLife[i] <= 0) { smPos[i * 3 + 1] = -50; continue; } smLife[i] -= dt; for (let k = 0; k < 3; k++) smPos[i * 3 + k] += smVel[i * 3 + k] * dt; }
        smGeo.attributes.position.needsUpdate = true;
        msgs = msgs.filter((m) => (m.t -= dt) > 0);
        shake = Math.max(0, shake - dt * 2);

        const racing = countdown <= 0 && !results;
        if (countdown > 0) {
          countdown -= dt;
          const lit = Math.min(5, Math.floor((4.2 - countdown) / 0.7));
          startLights.forEach((l, i) => l.material.emissive.setHex(countdown <= 0 ? 0x00e676 : i < lit ? 0xff1744 : 0x000000));
          if (countdown <= 0) { msgs.push({ text: api.t('racer.go'), t: 1.2 }); api.sfx.start(); startLights.forEach((l) => l.material.emissive.setHex(0x00e676)); }
        }
        if (racing) raceTime += dt;

        // Player input
        const ax = api.axis();
        const gas = api.touch ? !api.held('down') : api.held('up');
        const inp = countdown > 0 || results ? { throttle: 0, steer: 0, handbrake: false, nitro: false }
          : { throttle: gas ? 1 : api.held('down') ? -1 : 0, steer: ax.x, handbrake: api.held('down') && Math.abs(ax.x) > 0.3 && me.speed > 14, nitro: api.held('action') };
        if (countdown > 0 && (api.held('up') || api.touch)) engine?.set(0.35 + Math.random() * 0.25, 0.6); // revving on the grid
        for (const c of cars) {
          if (countdown > 0) { c.prevIdx = c.idx; continue; }
          stepCar(c, c === me ? inp : c.finished ? { throttle: 0.2, steer: aiInput(c).steer, nitro: false } : aiInput(c), dt);
        }
        // Car-to-car contact
        for (let i = 0; i < cars.length; i++) for (let j = i + 1; j < cars.length; j++) {
          const a = cars[i], b = cars[j], dx = b.x - a.x, dz = b.z - a.z, d = Math.hypot(dx, dz);
          if (d > 0 && d < CAR_R * 2) {
            const nx = dx / d, nz = dz / d, push = (CAR_R * 2 - d) / 2;
            a.x -= nx * push; a.z -= nz * push; b.x += nx * push; b.z += nz * push;
            const rv = (b.vx - a.vx) * nx + (b.vz - a.vz) * nz;
            if (rv < 0) { const imp = -rv * 0.6; a.vx -= nx * imp; a.vz -= nz * imp; b.vx += nx * imp; b.vz += nz * imp; }
            if ((a === me || b === me) && Math.abs(rv) > 3) { shake = Math.min(1, shake + 0.4); api.sfx.hit(); }
          }
        }
        // Positions
        const order = [...cars].sort((a, b) => (a.finished && b.finished ? a.finished - b.finished : a.finished ? -1 : b.finished ? 1 : b.prog - a.prog));
        order.forEach((c, i) => { c.place = i + 1; });

        // Drift scoring & nitro refill
        if (racing) {
          const drifting = Math.abs(me.slip) > 4.5 && me.speed > 16 && !me.offroad;
          if (drifting) { driftChain += dt * Math.abs(me.slip) * 6; me.nitro = Math.min(1, me.nitro + dt * 0.12); if (Math.random() < 0.7) { const rx = -Math.sin(me.h) * 1.6; smoke(me.x + rx, me.z - Math.cos(me.h) * 1.6, me.vx, me.vz); } }
          else if (driftChain > 0) { const pts = Math.round(driftChain); if (pts > 20) { api.addScore(pts); msgs.push({ text: `${api.t('racer.drift')} +${pts}`, t: 1.2, small: true }); } driftChain = 0; }
          me.nitro = Math.min(1, me.nitro + dt * 0.02);
          for (const c of cars) if (c.ai && Math.abs(c.slip) > 6) smoke(c.x, c.z, c.vx, c.vz);
          // Wrong way detector
          const dot = Math.sin(me.h) * S[me.idx].t.x + Math.cos(me.h) * S[me.idx].t.z;
          wrongWay = dot < -0.3 && Math.abs(me.speed) > 3 ? wrongWay + dt : 0;
          if (me.finished) finish();
        }
        if (results) { results.t -= dt; if (results.t <= 0) { engine?.stop(); api.over(); } }

        api.setInfo(`${api.t('racer.lapShort')} ${Math.min(LAPS, me.lap + 1)}/${LAPS} · ${ord(me.place)}`);
        engine?.set(countdown > 0 ? 0.3 : me.rpm, inp.throttle > 0 ? 1 : 0.2);
      },
      render(ctx) {
        // Car meshes
        for (const c of cars) {
          const m = c.mesh;
          m.car.position.set(c.x, 0, c.z);
          m.car.rotation.y = c.h;
          m.car.rotation.z = -(c.slip || 0) * 0.008 + (c.steer || 0) * Math.min(1, Math.abs(c.speed || 0) / 40) * 0.04;
          c.wheelSpin += (c.speed || 0) * 0.016 / 0.42;
          for (const w of m.wheels) { w.spin.rotation.x = c.wheelSpin; if (w.front) w.pivot.rotation.y = -(c.steer || 0) * 0.5; }
          m.tail.material.emissiveIntensity = c === me && api.held('down') ? 3 : 0.6;
          m.flames.forEach((f) => { f.visible = !!c.nitroOn; f.scale.set(1, 0.7 + Math.random() * 0.6, 1); });
        }
        // Chase camera with speed FOV, drift swing and impact shake.
        const sp = Math.max(0, me.speed || 0);
        const back = 8.5 + sp * 0.03, up = 3.2 + sp * 0.01;
        const velAng = Math.hypot(me.vx, me.vz) > 4 ? Math.atan2(me.vx, me.vz) : me.h;
        let da = velAng - me.h; da = Math.atan2(Math.sin(da), Math.cos(da));
        const camAng = me.h + da * 0.45;
        const tx = me.x - Math.sin(camAng) * back, tz = me.z - Math.cos(camAng) * back;
        const k = this._camInit ? 1 - Math.exp(-0.016 * 8) : 1; this._camInit = true;
        camera.position.x += (tx - camera.position.x) * k;
        camera.position.z += (tz - camera.position.z) * k;
        camera.position.y += (up - camera.position.y) * k;
        if (shake > 0 || me.nitroOn) { const s = shake * 0.4 + (me.nitroOn ? 0.06 : 0); camera.position.x += rand(-s, s); camera.position.y += rand(-s, s) * 0.5; }
        camera.lookAt(me.x + Math.sin(me.h) * 6, 1.3, me.z + Math.cos(me.h) * 6);
        const fov = 62 + sp * 0.22 + (me.nitroOn ? 8 : 0);
        camera.fov += (fov - camera.fov) * 0.08; camera.updateProjectionMatrix();
        sun.position.set(me.x - 60, 90, me.z - 50); sun.target.position.set(me.x, 0, me.z);
        renderer.render(scene, camera);
        clear2D(ctx, api);

        const W2 = api.w, H2 = api.h;
        // Speed lines
        if (me.nitroOn || sp > 60) {
          ctx.strokeStyle = `rgba(255,255,255,${me.nitroOn ? 0.25 : 0.1})`; ctx.lineWidth = 2;
          for (let i = 0; i < 26; i++) {
            const a = Math.random() * Math.PI * 2, r1 = Math.max(W2, H2) * rand(0.3, 0.45), r2 = r1 + rand(40, 120);
            ctx.beginPath(); ctx.moveTo(W2 / 2 + Math.cos(a) * r1, H2 / 2 + Math.sin(a) * r1); ctx.lineTo(W2 / 2 + Math.cos(a) * r2, H2 / 2 + Math.sin(a) * r2); ctx.stroke();
          }
        }
        // Speedometer
        const R = api.touch ? 62 : 78, land = api.landscape, gx = land ? W2 - R - 140 : W2 - R - (api.touch ? 18 : 28), gy = land ? H2 - R - 32 : api.touch ? H2 - R - 230 : H2 - R - 26;
        ctx.fillStyle = 'rgba(0,0,0,.6)'; ctx.beginPath(); ctx.arc(gx, gy, R, 0, Math.PI * 2); ctx.fill();
        ctx.strokeStyle = 'rgba(212,175,55,.7)'; ctx.lineWidth = 2; ctx.stroke();
        const a0 = Math.PI * 0.75, a1 = Math.PI * 2.25, kmh = Math.round(sp * 3.6), maxK = 340;
        for (let v = 0; v <= maxK; v += 20) {
          const a = a0 + (a1 - a0) * (v / maxK), big = v % 60 === 0;
          ctx.strokeStyle = v > 260 ? '#ff5252' : '#ccc'; ctx.lineWidth = big ? 2.5 : 1;
          ctx.beginPath(); ctx.moveTo(gx + Math.cos(a) * (R - 6), gy + Math.sin(a) * (R - 6)); ctx.lineTo(gx + Math.cos(a) * (R - (big ? 16 : 11)), gy + Math.sin(a) * (R - (big ? 16 : 11))); ctx.stroke();
        }
        const na = a0 + (a1 - a0) * Math.min(1, kmh / maxK);
        ctx.strokeStyle = '#ff3d00'; ctx.lineWidth = 3; ctx.beginPath(); ctx.moveTo(gx, gy); ctx.lineTo(gx + Math.cos(na) * (R - 14), gy + Math.sin(na) * (R - 14)); ctx.stroke();
        ctx.fillStyle = '#111'; ctx.beginPath(); ctx.arc(gx, gy, 6, 0, 7); ctx.fill();
        ctx.textAlign = 'center'; ctx.fillStyle = '#fff'; ctx.font = `700 ${R * 0.34}px Orbitron, sans-serif`; ctx.fillText(String(kmh), gx, gy + R * 0.42);
        ctx.font = '600 10px Orbitron, sans-serif'; ctx.fillStyle = '#aaa'; ctx.fillText('KM/H', gx, gy + R * 0.62);
        ctx.fillStyle = GOLD_HI; ctx.font = `700 ${R * 0.24}px Orbitron, sans-serif`; ctx.fillText(me.speed < -0.5 ? 'R' : String(me.gear || 1), gx, gy - R * 0.3);
        // Nitro bar
        const nb = { x: gx - R, y: gy + R + 10, w: R * 2 };
        ctx.fillStyle = 'rgba(0,0,0,.6)'; roundRect(ctx, nb.x, nb.y, nb.w, 12, 6); ctx.fill();
        ctx.fillStyle = me.nitroOn ? '#80d8ff' : '#40c4ff'; roundRect(ctx, nb.x, nb.y, Math.max(8, nb.w * me.nitro), 12, 6); ctx.fill();
        ctx.fillStyle = '#fff'; ctx.font = '700 9px Orbitron, sans-serif'; ctx.fillText('NITRO', gx, nb.y + 9.5);
        // Position & lap panel
        const px = api.touch ? 14 : 22, py = api.touch ? 74 : 80;
        ctx.fillStyle = 'rgba(0,0,0,.55)'; roundRect(ctx, px, py, 190, 104, 12); ctx.fill();
        ctx.textAlign = 'left'; ctx.fillStyle = GOLD_HI; ctx.font = '800 34px Orbitron, sans-serif'; ctx.fillText(String(me.place), px + 14, py + 42);
        ctx.font = '600 14px Orbitron, sans-serif'; ctx.fillStyle = '#ddd'; ctx.fillText(`/ ${cars.length}`, px + 46, py + 42);
        ctx.fillStyle = '#fff'; ctx.font = '600 12px Orbitron, Cairo, sans-serif';
        ctx.fillText(`${api.t('racer.lapShort')} ${Math.min(LAPS, me.lap + 1)}/${LAPS}`, px + 100, py + 30);
        ctx.fillStyle = '#bbb'; ctx.font = '500 12px Orbitron, sans-serif';
        ctx.fillText(`⏱ ${fmt(raceTime)}`, px + 14, py + 68);
        ctx.fillText(`★ ${bestLap ? fmt(bestLap) : '--:--'}`, px + 14, py + 90);
        // Minimap
        const mm = 120, mx0 = land ? px + 200 : px, my0 = land ? py : py + 116;
        ctx.fillStyle = 'rgba(0,0,0,.45)'; roundRect(ctx, mx0, my0, mm, mm * 0.8, 10); ctx.fill();
        let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
        for (let i = 0; i < N; i += 10) { const p = S[i].p; minX = Math.min(minX, p.x); maxX = Math.max(maxX, p.x); minZ = Math.min(minZ, p.z); maxZ = Math.max(maxZ, p.z); }
        const ms = Math.min((mm - 16) / (maxX - minX), (mm * 0.8 - 16) / (maxZ - minZ));
        const mapX = (x) => mx0 + 8 + (x - minX) * ms, mapY = (z) => my0 + 8 + (z - minZ) * ms;
        ctx.strokeStyle = 'rgba(255,255,255,.6)'; ctx.lineWidth = 3; ctx.beginPath();
        for (let i = 0; i <= N; i += 6) { const p = S[i % N].p; i ? ctx.lineTo(mapX(p.x), mapY(p.z)) : ctx.moveTo(mapX(p.x), mapY(p.z)); }
        ctx.stroke();
        for (const c of cars) { ctx.fillStyle = c === me ? GOLD_HI : '#' + COLORS[cars.indexOf(c)].toString(16).padStart(6, '0'); ctx.beginPath(); ctx.arc(mapX(c.x), mapY(c.z), c === me ? 4.5 : 3, 0, 7); ctx.fill(); }
        // Countdown, messages, wrong way, results
        ctx.textAlign = 'center';
        if (countdown > 0) {
          const n = Math.ceil(countdown - 0.7);
          if (n >= 1 && n <= 3) {
            const f = (countdown - 0.7) % 1;
            ctx.font = `900 ${110 + f * 60}px Orbitron, sans-serif`; ctx.globalAlpha = Math.min(1, f * 3);
            ctx.fillStyle = '#000'; ctx.fillText(String(n), W2 / 2 + 4, H2 * 0.42 + 4); ctx.fillStyle = GOLD_HI; ctx.fillText(String(n), W2 / 2, H2 * 0.42);
            ctx.globalAlpha = 1;
          } else if (countdown > 3.1) {
            ctx.font = '700 18px Orbitron, Cairo, sans-serif'; ctx.fillStyle = '#fff'; ctx.fillText(api.t(api.touch ? 'racer.hintTouch' : 'racer.hintKeys'), W2 / 2, H2 * 0.3);
          }
        }
        msgs.forEach((m, i) => {
          ctx.globalAlpha = Math.min(1, m.t * 2);
          ctx.font = m.small ? '800 20px Orbitron, Cairo, sans-serif' : '900 48px Orbitron, Cairo, sans-serif';
          ctx.fillStyle = '#000'; ctx.fillText(m.text, W2 / 2 + 3, H2 * 0.28 + i * 40 + 3);
          ctx.fillStyle = m.small ? '#80d8ff' : GOLD_HI; ctx.fillText(m.text, W2 / 2, H2 * 0.28 + i * 40);
          if (m.sub) { ctx.font = '600 16px Orbitron, sans-serif'; ctx.fillStyle = '#fff'; ctx.fillText(m.sub, W2 / 2, H2 * 0.28 + i * 40 + 30); }
        });
        ctx.globalAlpha = 1;
        if (driftChain > 20) { ctx.font = '800 22px Orbitron, Cairo, sans-serif'; ctx.fillStyle = '#80d8ff'; ctx.fillText(`${api.t('racer.drift')} ${Math.round(driftChain)}`, W2 / 2, H2 * 0.7); }
        if (wrongWay > 1) { ctx.font = '900 34px Orbitron, Cairo, sans-serif'; ctx.fillStyle = Math.floor(time * 4) % 2 ? '#ff1744' : '#fff'; ctx.fillText(api.t('racer.wrongWay'), W2 / 2, H2 * 0.4); }
        if (results) {
          ctx.fillStyle = 'rgba(0,0,0,.55)'; ctx.fillRect(0, H2 * 0.3, W2, 150);
          ctx.font = '900 54px Orbitron, Cairo, sans-serif'; ctx.fillStyle = results.place === 1 ? GOLD_HI : '#fff';
          ctx.fillText(results.place === 1 ? api.t('racer.win') : ord(results.place), W2 / 2, H2 * 0.3 + 70);
          ctx.font = '600 18px Orbitron, sans-serif'; ctx.fillStyle = '#ddd'; ctx.fillText(`${fmt(results.time)}  ·  ★ ${fmt(bestLap)}`, W2 / 2, H2 * 0.3 + 115);
        }
      },
      _steer() { return aiInput(me).steer; /* test autopilot: + = steer right, like the player input */ },
      _dbg() { return { cd: +countdown.toFixed(2), sp: +me.speed.toFixed(1), idx: me.idx, lap: me.lap, half: me.half, place: me.place, lat: +(me.lat || 0).toFixed(1), ai: cars.slice(1).map((c) => `${c.lap}:${c.idx}:${c.speed.toFixed(0)}`) }; },
      destroy() { engine?.stop(); pmrem.dispose(); g.dispose(); },
    };
  },
};
