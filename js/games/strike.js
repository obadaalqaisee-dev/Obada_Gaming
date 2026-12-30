// Strike Force (3D FPS) — hold the compound against waves of combat robots.
// Desktop: mouse-look (pointer lock), WASD, click/Space to fire, R reload, 1/2/Q switch, Shift sprint.
// Touch: left stick moves, drag anywhere to look, ⚔ fires, tap the weapon panel to switch.
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { create3D, clear2D } from './three-util.js';
import { GOLD_HI, rand, roundRect } from './util.js';

const ARENA = 44;            // half size
const EYE = 1.65;
const PLAYER_R = 0.42;

const WEAPONS = [
  { key: 'rifle', rate: 0.095, dmg: 34, head: 2.4, mag: 30, reload: 1.6, spread: 0.008, bloom: 0.0055, maxSpread: 0.055, pellets: 1, recoil: 0.011, auto: true, range: 150 },
  { key: 'shotgun', rate: 0.8, dmg: 17, head: 1.6, mag: 7, reload: 2.1, spread: 0.065, bloom: 0, maxSpread: 0.065, pellets: 10, recoil: 0.055, auto: false, range: 45 },
];

const TYPES = {
  soldier: { hp: 100, speed: 3.1, range: 20, rate: [1.6, 2.8], dmg: 6, burst: 1, scale: 1, armor: 0x455a64, visor: 0xff1744, pts: 100 },
  rusher: { hp: 60, speed: 6.4, range: 1.6, rate: [0.9, 0.9], dmg: 14, burst: 0, scale: 0.9, armor: 0x5d4037, visor: 0xff9100, pts: 80 },
  heavy: { hp: 330, speed: 1.9, range: 26, rate: [2.4, 3.2], dmg: 7, burst: 4, scale: 1.4, armor: 0x263238, visor: 0xd500f9, pts: 300 },
};

// ------------------------------------------------------------------ textures

function canvasTex(w, h, draw, repeat = 1) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace; t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8;
  t.repeat.set(repeat, repeat);
  return t;
}
const speckle = (g, w, h, n, colors) => { for (let i = 0; i < n; i++) { g.fillStyle = colors[i % colors.length]; g.fillRect(Math.random() * w, Math.random() * h, Math.random() * 3 + 1, Math.random() * 3 + 1); } };

function makeTextures() {
  const floor = canvasTex(256, 256, (g, w, h) => {
    g.fillStyle = '#5b5d61'; g.fillRect(0, 0, w, h);
    speckle(g, w, h, 2500, ['#505256', '#676a6e', '#4a4c50', '#6f7276']);
    g.strokeStyle = 'rgba(0,0,0,.35)'; g.lineWidth = 3; g.strokeRect(0, 0, w, h);
    g.fillStyle = 'rgba(0,0,0,.12)'; g.beginPath(); g.ellipse(170, 90, 50, 22, 0.4, 0, 7); g.fill();
  }, 22);
  const concrete = canvasTex(256, 256, (g, w, h) => {
    g.fillStyle = '#8d8a83'; g.fillRect(0, 0, w, h);
    speckle(g, w, h, 3000, ['#7f7c75', '#9a978f', '#86837c']);
    g.fillStyle = 'rgba(0,0,0,.15)'; for (let y = 0; y < h; y += 64) g.fillRect(0, y, w, 3);
    g.fillStyle = '#c9a227'; g.fillRect(0, h - 26, w, 10); g.fillStyle = '#1a1a1a';
    for (let x = -20; x < w; x += 28) { g.beginPath(); g.moveTo(x, h - 16); g.lineTo(x + 12, h - 26); g.lineTo(x + 22, h - 26); g.lineTo(x + 10, h - 16); g.fill(); }
  });
  const crate = canvasTex(256, 256, (g, w, h) => {
    g.fillStyle = '#9a6b3c'; g.fillRect(0, 0, w, h);
    for (let y = 0; y < h; y += 32) { g.fillStyle = y % 64 ? '#8c5f33' : '#a47442'; g.fillRect(0, y, w, 30); }
    speckle(g, w, h, 900, ['#7a5129', '#b07f4b']);
    g.strokeStyle = '#5a3a1a'; g.lineWidth = 18; g.strokeRect(9, 9, w - 18, h - 18);
    g.beginPath(); g.moveTo(9, 9); g.lineTo(w - 9, h - 9); g.stroke();
  });
  const container = (color) => canvasTex(256, 128, (g, w, h) => {
    g.fillStyle = color; g.fillRect(0, 0, w, h);
    for (let x = 0; x < w; x += 12) { g.fillStyle = 'rgba(0,0,0,.18)'; g.fillRect(x, 0, 4, h); g.fillStyle = 'rgba(255,255,255,.06)'; g.fillRect(x + 5, 0, 2, h); }
    speckle(g, w, h, 500, ['rgba(80,40,20,.35)', 'rgba(0,0,0,.2)']);
  });
  const sky = canvasTex(16, 256, (g, w, h) => {
    const gr = g.createLinearGradient(0, 0, 0, h);
    gr.addColorStop(0, '#0e1630'); gr.addColorStop(0.45, '#3a3a5e'); gr.addColorStop(0.62, '#c26b4a'); gr.addColorStop(0.7, '#f0a060'); gr.addColorStop(1, '#2b2026');
    g.fillStyle = gr; g.fillRect(0, 0, w, h);
  });
  sky.wrapS = sky.wrapT = THREE.ClampToEdgeWrapping;
  const flash = canvasTex(64, 64, (g) => {
    const r = g.createRadialGradient(32, 32, 0, 32, 32, 32); r.addColorStop(0, 'rgba(255,255,230,1)'); r.addColorStop(0.3, 'rgba(255,200,80,.9)'); r.addColorStop(1, 'rgba(255,120,0,0)');
    g.fillStyle = r; g.fillRect(0, 0, 64, 64);
    g.fillStyle = 'rgba(255,240,200,.9)'; for (let i = 0; i < 6; i++) { g.save(); g.translate(32, 32); g.rotate(i * Math.PI / 3); g.fillRect(-1.5, 0, 3, 32); g.restore(); }
  });
  const med = canvasTex(64, 64, (g) => { g.fillStyle = '#f5f5f5'; g.fillRect(0, 0, 64, 64); g.fillStyle = '#e53935'; g.fillRect(24, 10, 16, 44); g.fillRect(10, 24, 44, 16); });
  const barrel = canvasTex(128, 128, (g, w, h) => {
    g.fillStyle = '#b71c1c'; g.fillRect(0, 0, w, h);
    g.fillStyle = '#7f0000'; g.fillRect(0, 20, w, 8); g.fillRect(0, 100, w, 8);
    g.fillStyle = '#ffeb3b'; g.fillRect(0, 52, w, 24); g.fillStyle = '#111'; g.font = 'bold 18px sans-serif'; g.fillText('⚠ TNT ⚠', 14, 71);
  });
  return { floor, concrete, crate, container, sky, flash, med, barrel };
}

// ------------------------------------------------------------------ game

export default {
  create(api) {
    const g = create3D(api, { fov: 72, far: 400 });
    const { scene, camera, renderer } = g;
    camera.near = 0.04; camera.updateProjectionMatrix();
    camera.rotation.order = 'YXZ';
    scene.add(camera);
    const low = api.touch;
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    const pmrem = new THREE.PMREMGenerator(renderer);
    scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
    const T = makeTextures();

    scene.fog = new THREE.Fog(0x5d4b55, 35, 150);
    const sky = new THREE.Mesh(new THREE.SphereGeometry(300, 24, 16), new THREE.MeshBasicMaterial({ map: T.sky, side: THREE.BackSide, fog: false }));
    scene.add(sky);
    scene.add(new THREE.HemisphereLight(0xffd7b0, 0x30343c, 0.9));
    const sun = new THREE.DirectionalLight(0xffc48a, 2.6);
    sun.position.set(-40, 45, -30);
    sun.castShadow = true;
    sun.shadow.mapSize.set(low ? 1024 : 2048, low ? 1024 : 2048);
    Object.assign(sun.shadow.camera, { left: -55, right: 55, top: 55, bottom: -55, near: 5, far: 160 });
    sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.03;
    scene.add(sun);
    for (const [x, z, c] of [[-38, -38, 0xffa040], [38, 38, 0xffa040], [38, -38, 0x4fc3f7], [-38, 38, 0x4fc3f7]]) {
      const l = new THREE.PointLight(c, 40, 30, 1.6); l.position.set(x, 5, z); scene.add(l);
      const post = new THREE.Mesh(new THREE.CylinderGeometry(0.12, 0.15, 5.4, 8), new THREE.MeshStandardMaterial({ color: 0x333333, metalness: 0.8, roughness: 0.4 }));
      post.position.set(x, 2.7, z); post.castShadow = true; scene.add(post);
      const bulb = new THREE.Mesh(new THREE.SphereGeometry(0.3, 12, 8), new THREE.MeshBasicMaterial({ color: c }));
      bulb.position.set(x, 5.4, z); scene.add(bulb);
    }

    // ----- level geometry
    const floor = new THREE.Mesh(new THREE.PlaneGeometry(ARENA * 2 + 20, ARENA * 2 + 20), new THREE.MeshStandardMaterial({ map: T.floor, roughness: 0.9, metalness: 0.05 }));
    floor.rotation.x = -Math.PI / 2; floor.receiveShadow = true; scene.add(floor);

    const colliders = [];     // { x0, x1, z0, z1, h, mesh }
    const solidMeshes = [floor];
    const concreteMat = new THREE.MeshStandardMaterial({ map: T.concrete, roughness: 0.85 });
    const crateMat = new THREE.MeshStandardMaterial({ map: T.crate, roughness: 0.75 });
    const containerMats = ['#2e6f9e', '#a33b2a', '#3f7d3a', '#c78a1f'].map((c) => new THREE.MeshStandardMaterial({ map: T.container(c), roughness: 0.6, metalness: 0.45 }));

    function block(x, z, w, h, d, mat, rotY = 0) {
      const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat);
      m.position.set(x, h / 2, z); m.rotation.y = rotY;
      m.castShadow = m.receiveShadow = true;
      scene.add(m); solidMeshes.push(m);
      const [hw, hd] = Math.abs(Math.sin(rotY)) > 0.5 ? [d / 2, w / 2] : [w / 2, d / 2];
      colliders.push({ x0: x - hw, x1: x + hw, z0: z - hd, z1: z + hd, h, mesh: m });
      return m;
    }
    // Perimeter
    block(0, -ARENA - 1, ARENA * 2 + 4, 5, 2, concreteMat); block(0, ARENA + 1, ARENA * 2 + 4, 5, 2, concreteMat);
    block(-ARENA - 1, 0, 2, 5, ARENA * 2 + 4, concreteMat); block(ARENA + 1, 0, 2, 5, ARENA * 2 + 4, concreteMat);
    // Containers
    block(-15, -8, 12, 2.6, 2.5, containerMats[0]); block(15, 8, 12, 2.6, 2.5, containerMats[1]);
    block(0, -24, 12, 2.6, 2.5, containerMats[2], Math.PI / 2); block(0, 22, 12, 2.6, 2.5, containerMats[3], Math.PI / 2);
    block(-30, 22, 12, 2.6, 2.5, containerMats[1]); block(30, -22, 12, 2.6, 2.5, containerMats[0]);
    block(-30, 22, 6, 2.6, 2.5, containerMats[2]).position.y = 3.9; // stacked look
    // Crate stacks
    for (const [x, z] of [[-6, -6], [6, 6], [-24, 6], [24, -6], [-20, -28], [20, 30], [-36, -10], [36, 12], [10, -34], [-10, 34]]) {
      block(x, z, 2, 2, 2, crateMat);
      if (Math.random() < 0.6) { const c = new THREE.Mesh(new THREE.BoxGeometry(1.6, 1.6, 1.6), crateMat); c.position.set(x + rand(-0.15, 0.15), 2.8, z); c.rotation.y = rand(-0.4, 0.4); c.castShadow = true; scene.add(c); solidMeshes.push(c); }
    }
    // Concrete barriers & pillars
    for (const [x, z, r] of [[8, -14, 0], [-8, 14, 0], [-34, 0, Math.PI / 2], [34, 0, Math.PI / 2], [-14, 28, 0], [14, -28, 0]]) block(x, z, 6, 1.2, 0.8, concreteMat, r);
    for (const [x, z] of [[-26, -26], [26, 26], [-26, 34], [26, -34]]) block(x, z, 2, 7, 2, concreteMat);

    // Explosive barrels
    const barrelGeo = new THREE.CylinderGeometry(0.42, 0.42, 1.2, 16);
    const barrelMat = new THREE.MeshStandardMaterial({ map: T.barrel, roughness: 0.5, metalness: 0.3 });
    let barrels = [];
    const barrelSpots = [[-3, -9], [9, 4], [-17, -4], [17, 12], [-4, 25], [3, -20], [-27, 18], [27, -18], [-33, -14], [33, 16]];

    // ----- shared enemy assets
    const box = (w, h, d) => new THREE.BoxGeometry(w, h, d);
    const G = { leg: box(0.22, 0.9, 0.24), torso: box(0.72, 0.78, 0.44), head: box(0.42, 0.36, 0.42), visor: box(0.36, 0.1, 0.06), gun: box(0.13, 0.13, 0.75), pad: box(0.28, 0.16, 0.36) };
    G.leg.translate(0, -0.45, 0);
    const visorMats = Object.fromEntries(Object.entries(TYPES).map(([k, v]) => [k, new THREE.MeshBasicMaterial({ color: v.visor })]));
    const gunMat = new THREE.MeshStandardMaterial({ color: 0x1b1b1b, metalness: 0.8, roughness: 0.35 });
    const boltGeo = new THREE.SphereGeometry(0.11, 8, 6);
    const boltMat = new THREE.MeshBasicMaterial({ color: 0xff5722, toneMapped: false });

    // ----- player weapon viewmodel
    const viewmodels = WEAPONS.map((w) => {
      const grp = new THREE.Group();
      const metal = new THREE.MeshStandardMaterial({ color: 0x2a2d31, metalness: 0.85, roughness: 0.32 });
      const dark = new THREE.MeshStandardMaterial({ color: 0x15171a, metalness: 0.6, roughness: 0.5 });
      const accent = new THREE.MeshStandardMaterial({ color: 0xc9a227, metalness: 0.9, roughness: 0.25 });
      if (w.key === 'rifle') {
        const body = new THREE.Mesh(box(0.09, 0.12, 0.55), metal); body.position.z = -0.1;
        const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.018, 0.018, 0.38, 10), dark); barrel.rotation.x = Math.PI / 2; barrel.position.set(0, 0.02, -0.55);
        const mag = new THREE.Mesh(box(0.06, 0.18, 0.09), dark); mag.position.set(0, -0.12, -0.08); mag.rotation.x = 0.2;
        const scope = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.18, 12), dark); scope.rotation.x = Math.PI / 2; scope.position.set(0, 0.1, -0.12);
        const stock = new THREE.Mesh(box(0.07, 0.11, 0.2), metal); stock.position.set(0, -0.02, 0.25);
        const rail = new THREE.Mesh(box(0.1, 0.02, 0.3), accent); rail.position.set(0, 0.065, -0.2);
        grp.add(body, barrel, mag, scope, stock, rail);
      } else {
        const wood = new THREE.MeshStandardMaterial({ color: 0x6d4422, roughness: 0.6 });
        const barrel = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.7, 12), metal); barrel.rotation.x = Math.PI / 2; barrel.position.set(0, 0.03, -0.42);
        const tube = new THREE.Mesh(new THREE.CylinderGeometry(0.025, 0.025, 0.55, 10), dark); tube.rotation.x = Math.PI / 2; tube.position.set(0, -0.03, -0.38);
        const pump = new THREE.Mesh(box(0.08, 0.07, 0.2), wood); pump.position.set(0, -0.03, -0.45);
        const body = new THREE.Mesh(box(0.09, 0.12, 0.3), metal); body.position.z = -0.02;
        const stock = new THREE.Mesh(box(0.08, 0.13, 0.32), wood); stock.position.set(0, -0.04, 0.26);
        const ring = new THREE.Mesh(box(0.1, 0.02, 0.06), accent); ring.position.set(0, 0.07, -0.6);
        grp.add(barrel, tube, pump, body, stock, ring);
      }
      grp.traverse((o) => { if (o.isMesh) { o.castShadow = false; o.renderOrder = 10; } });
      const muzzle = new THREE.Object3D(); muzzle.position.set(0, 0.03, w.key === 'rifle' ? -0.76 : -0.8); grp.add(muzzle);
      const fl = new THREE.Mesh(new THREE.PlaneGeometry(0.32, 0.32), new THREE.MeshBasicMaterial({ map: T.flash, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, toneMapped: false }));
      fl.position.copy(muzzle.position); fl.visible = false; grp.add(fl);
      grp.visible = false;
      grp.scale.setScalar(0.82);
      camera.add(grp);
      return { grp, muzzle, flash: fl };
    });
    const muzzleLight = new THREE.PointLight(0xffb74d, 0, 9, 2);
    camera.add(muzzleLight); muzzleLight.position.set(0.25, -0.15, -0.9);
    const boomLight = new THREE.PointLight(0xff7043, 0, 26, 1.5); scene.add(boomLight);

    // Sparks pool
    const SP = 900;
    const spPos = new Float32Array(SP * 3), spVel = new Float32Array(SP * 3), spLife = new Float32Array(SP), spCol = new Float32Array(SP * 3);
    const spGeo = new THREE.BufferGeometry();
    spGeo.setAttribute('position', new THREE.BufferAttribute(spPos, 3));
    spGeo.setAttribute('color', new THREE.BufferAttribute(spCol, 3));
    scene.add(new THREE.Points(spGeo, new THREE.PointsMaterial({ size: 0.09, vertexColors: true, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, toneMapped: false })));
    let spHead = 0;
    const tmpV = new THREE.Vector3(), tmpV2 = new THREE.Vector3(), col = new THREE.Color();
    function sparks(p, n, speed, color = 0xffc46b, up = 2) {
      col.set(color);
      for (let i = 0; i < n; i++) {
        const k = spHead++ % SP;
        tmpV.randomDirection().multiplyScalar(rand(0.3, 1) * speed);
        spPos.set([p.x, p.y, p.z], k * 3); spVel.set([tmpV.x, tmpV.y + up, tmpV.z], k * 3); spCol.set([col.r, col.g, col.b], k * 3); spLife[k] = rand(0.25, 0.7);
      }
    }

    const ray = new THREE.Raycaster();
    const canvas2d = api.root.querySelector('.arcade-canvas');

    // ----- state
    let waveDelay = 0, P, enemies, bolts, tracers, pickups, wave, toSpawn, spawnT, aliveCap, banner, time, dead, streak, streakT, hitmark, floaters, hurt, killFeed;
    let locked = false, mouseDown = false, sprint = false, triggerFresh = true, lookTouch = null;
    const hpMul = { easy: 0.8, normal: 1, hard: 1.25 }[api.difficulty] || 1;

    function collide(x, z, r, hMin = 0) {
      for (const c of colliders) {
        if (c.h < hMin) continue;
        const nx = Math.max(c.x0, Math.min(x, c.x1)), nz = Math.max(c.z0, Math.min(z, c.z1));
        const dx = x - nx, dz = z - nz, d2 = dx * dx + dz * dz;
        if (d2 < r * r) {
          if (d2 > 1e-8) { const d = Math.sqrt(d2); x = nx + (dx / d) * r; z = nz + (dz / d) * r; }
          else { // centre inside the box: push out along the shallowest axis
            const pen = [[x - c.x0, -1, 0], [c.x1 - x, 1, 0], [z - c.z0, 0, -1], [c.z1 - z, 0, 1]].sort((a, b) => a[0] - b[0])[0];
            x += pen[1] * (pen[0] + r); z += pen[2] * (pen[0] + r);
          }
        }
      }
      return [x, z];
    }
    const pointInSolid = (p) => colliders.some((c) => p.x > c.x0 && p.x < c.x1 && p.z > c.z0 && p.z < c.z1 && p.y < c.h);

    function placeBarrels() {
      for (const b of barrels) { scene.remove(b.mesh); const i = colliders.indexOf(b.col); if (i >= 0) colliders.splice(i, 1); const j = solidMeshes.indexOf(b.mesh); if (j >= 0) solidMeshes.splice(j, 1); }
      barrels = barrelSpots.map(([x, z]) => {
        const m = new THREE.Mesh(barrelGeo, barrelMat); m.position.set(x, 0.6, z); m.castShadow = m.receiveShadow = true;
        scene.add(m); solidMeshes.push(m);
        const c = { x0: x - 0.42, x1: x + 0.42, z0: z - 0.42, z1: z + 0.42, h: 1.2, mesh: m }; colliders.push(c);
        const b = { mesh: m, col: c, hp: 25, x, z };
        m.userData.barrel = b;
        return b;
      });
    }

    function makeEnemy(kind, x, z) {
      const Tp = TYPES[kind];
      const armor = new THREE.MeshStandardMaterial({ color: Tp.armor, metalness: 0.7, roughness: 0.35, emissive: 0x000000 });
      const grp = new THREE.Group();
      const legL = new THREE.Mesh(G.leg, armor), legR = new THREE.Mesh(G.leg, armor);
      legL.position.set(-0.17, 0.95, 0); legR.position.set(0.17, 0.95, 0);
      const torso = new THREE.Mesh(G.torso, armor); torso.position.y = 1.38;
      const head = new THREE.Mesh(G.head, armor); head.position.y = 1.97;
      const visor = new THREE.Mesh(G.visor, visorMats[kind]); visor.position.set(0, 1.99, 0.2);
      const padL = new THREE.Mesh(G.pad, armor), padR = new THREE.Mesh(G.pad, armor);
      padL.position.set(-0.48, 1.72, 0); padR.position.set(0.48, 1.72, 0);
      grp.add(legL, legR, torso, head, visor, padL, padR);
      const guns = [];
      if (kind !== 'rusher') for (const s of kind === 'heavy' ? [-1, 1] : [1]) {
        const gun = new THREE.Mesh(G.gun, gunMat); gun.position.set(0.46 * s, 1.42, 0.32); grp.add(gun); guns.push(gun);
      }
      grp.scale.setScalar(Tp.scale);
      grp.position.set(x, 0, z);
      grp.traverse((o) => { if (o.isMesh) o.castShadow = true; });
      scene.add(grp);
      const e = {
        kind, T: Tp, grp, armor, legL, legR, guns, hp: Math.round(Tp.hp * hpMul), max: Math.round(Tp.hp * hpMul),
        x, z, vx: 0, vz: 0, yaw: 0, fireT: rand(1, 2.2), burstLeft: 0, losT: 0, los: false, side: Math.random() < 0.5 ? -1 : 1, sideT: rand(1.5, 3),
        phase: Math.random() * 6, flash: 0, dying: 0, meleeT: 0, spawnFx: 0.6,
      };
      for (const m of [torso, legL, legR, padL, padR]) m.userData = { enemy: e, part: 'body' };
      for (const m of [head, visor]) m.userData = { enemy: e, part: 'head' };
      e.hitMeshes = [torso, head, visor, legL, legR, padL, padR];
      enemies.push(e);
      sparks(new THREE.Vector3(x, 1, z), 30, 4, 0x80d8ff, 3);
      return e;
    }

    const SPAWNS = [];
    for (let i = -3; i <= 3; i++) { SPAWNS.push([i * 12, -ARENA + 2], [i * 12, ARENA - 2], [-ARENA + 2, i * 12], [ARENA - 2, i * 12]); }

    function spawnOne() {
      const opts = SPAWNS.filter(([x, z]) => Math.hypot(x - P.x, z - P.z) > 22 && !pointInSolid({ x, y: 0.5, z }));
      const [x, z] = opts[Math.floor(Math.random() * opts.length)] || SPAWNS[0];
      const roll = Math.random();
      const kind = wave >= 4 && roll < 0.14 ? 'heavy' : wave >= 2 && roll < 0.42 ? 'rusher' : 'soldier';
      makeEnemy(kind, x + rand(-2, 2), z + rand(-2, 2));
    }

    function startWave() {
      wave++;
      toSpawn = Math.round((4 + wave * 2.4) * (0.75 + api.dm * 0.25));
      aliveCap = Math.min(14, 3 + wave + (api.difficulty === 'hard' ? 2 : 0));
      spawnT = 1.2;
      if (wave % 5 === 0) { const [x, z] = SPAWNS[3]; makeEnemy('heavy', x, z); toSpawn--; }
      banner = { text: api.t('strike.wave', { n: wave }), sub: wave % 5 === 0 ? api.t('strike.heavyWave') : '', t: 2.2 };
      info();
    }

    function dropPickups(n) {
      for (let i = 0; i < n; i++) {
        let x, z, tries = 0;
        do { x = rand(-ARENA + 4, ARENA - 4); z = rand(-ARENA + 4, ARENA - 4); } while (tries++ < 40 && (pointInSolid({ x, y: 0.4, z }) || Math.hypot(x - P.x, z - P.z) < 6));
        const m = new THREE.Mesh(new THREE.BoxGeometry(0.6, 0.4, 0.6), new THREE.MeshStandardMaterial({ map: T.med, roughness: 0.4, emissive: 0x330000 }));
        m.position.set(x, 0.5, z); m.castShadow = true; scene.add(m);
        pickups.push({ mesh: m, x, z });
      }
    }

    function info() {
      api.setInfo(`${api.t('strike.wave', { n: wave })} · ☠ ${P.kills}${streak > 1 ? ` · x${streak}` : ''}`);
    }

    const W = () => WEAPONS[P.weapon];
    function switchWeapon(i = (P.weapon + 1) % WEAPONS.length) {
      if (i === P.weapon || P.reloadT > 0) return;
      P.weapon = i; P.swapT = 0.35; P.spread = W().spread;
      viewmodels.forEach((v, k) => { v.grp.visible = k === i; });
      api.sfx.click();
    }
    function reload() {
      const w = W();
      if (P.reloadT > 0 || P.mag[P.weapon] >= w.mag) return;
      P.reloadT = w.reload; api.sfx.start();
    }

    function damageEnemy(e, dmg, head, point) {
      if (e.dying) return;
      e.hp -= dmg; e.flash = 0.08;
      hitmark = { t: 0.16, kill: false, head };
      floaters.push({ p: point.clone(), text: String(Math.round(dmg)), t: 0.7, head });
      if (e.hp <= 0) killEnemy(e, head);
    }

    function killEnemy(e, head) {
      e.dying = 1.6;
      hitmark = { t: 0.3, kill: true, head };
      streakT = 3; streak = Math.min(6, streak + 1);
      P.kills++;
      const pts = (e.T.pts + (head ? 50 : 0)) * Math.max(1, streak);
      api.addScore(pts);
      killFeed.unshift({ text: `${head ? api.t('strike.headshot') + ' ' : ''}+${pts}`, t: 2.2, head });
      killFeed.length = Math.min(killFeed.length, 4);
      sparks(tmpV2.set(e.x, 1.4 * e.T.scale, e.z), 50, 6, 0xffab40);
      sparks(tmpV2, 30, 3, 0x9e9e9e, 1);
      api.sfx[head ? 'win' : 'click']();
      if (head) api.vibrate(20);
      info();
    }

    function explodeBarrel(b) {
      if (b.gone) return;
      b.gone = true;
      scene.remove(b.mesh);
      colliders.splice(colliders.indexOf(b.col), 1);
      solidMeshes.splice(solidMeshes.indexOf(b.mesh), 1);
      const p = new THREE.Vector3(b.x, 0.8, b.z);
      boomLight.position.copy(p); boomLight.intensity = 400;
      sparks(p, 160, 12, 0xff9100, 4); sparks(p, 80, 5, 0x616161, 2);
      api.sfx.explosion(); api.shake(18); api.vibrate([60, 30, 90]);
      for (const e of enemies) { const d = Math.hypot(e.x - b.x, e.z - b.z); if (d < 7) damageEnemy(e, 220 * (1 - d / 7), false, tmpV.set(e.x, 1.5, e.z)); }
      const dp = Math.hypot(P.x - b.x, P.z - b.z);
      if (dp < 6) hurtPlayer(55 * (1 - dp / 6), b.x, b.z);
      for (const o of barrels) if (!o.gone && Math.hypot(o.x - b.x, o.z - b.z) < 4.5) setTimeout(() => explodeBarrel(o), 140);
    }

    function hurtPlayer(dmg, fromX, fromZ) {
      if (dead) return;
      P.hp -= dmg;
      hurt.push({ ang: Math.atan2(fromX - P.x, fromZ - P.z), t: 1.1 });
      P.hurtFlash = Math.min(1, P.hurtFlash + dmg / 30);
      api.shake(4 + dmg * 0.3); api.vibrate(40);
      streak = 0;
      if (P.hp <= 0) { P.hp = 0; dead = 2.2; api.sfx.explosion(); document.exitPointerLock?.(); }
    }

    function fire() {
      const w = W();
      P.mag[P.weapon]--;
      P.fireCd = w.rate;
      P.kick = 1;
      P.recoilPitch += w.recoil * (0.8 + Math.random() * 0.4);
      P.recoilYaw += (Math.random() - 0.5) * w.recoil * 0.6;
      P.spread = Math.min(w.maxSpread, P.spread + w.bloom);
      api.sfx.shot(w.key);
      const vm = viewmodels[P.weapon];
      vm.flash.visible = true; vm.flash.rotation.z = Math.random() * 6; vm.flash.scale.setScalar(rand(0.8, 1.3));
      muzzleLight.intensity = 22; P.flashT = 0.05;
      camera.updateMatrixWorld();
      const muzzleWorld = vm.muzzle.getWorldPosition(new THREE.Vector3());
      const fwd = camera.getWorldDirection(new THREE.Vector3());
      const right = tmpV2.set(1, 0, 0).applyQuaternion(camera.quaternion).clone();
      const up = new THREE.Vector3(0, 1, 0).applyQuaternion(camera.quaternion);
      const moving = Math.hypot(P.vx, P.vz) > 1 ? 1.6 : 1;
      const targets = [...solidMeshes, ...barrels.filter((b) => !b.gone).map((b) => b.mesh)];
      for (const e of enemies) if (!e.dying) targets.push(...e.hitMeshes);
      for (let i = 0; i < w.pellets; i++) {
        const sp = (w.pellets > 1 ? w.spread : P.spread) * moving;
        const a = Math.random() * Math.PI * 2, r = Math.sqrt(Math.random()) * sp;
        const dir = fwd.clone().addScaledVector(right, Math.cos(a) * r).addScaledVector(up, Math.sin(a) * r).normalize();
        ray.set(camera.position, dir); ray.far = w.range;
        const hit = ray.intersectObjects(targets, false)[0];
        const end = hit ? hit.point : camera.position.clone().addScaledVector(dir, w.range);
        if (i < 3) addTracer(muzzleWorld, end);
        if (!hit) continue;
        const ud = hit.object.userData;
        if (ud.enemy) {
          const falloff = w.pellets > 1 ? Math.max(0.35, 1 - hit.distance / w.range) : 1;
          damageEnemy(ud.enemy, w.dmg * falloff * (ud.part === 'head' ? w.head : 1), ud.part === 'head', hit.point);
          sparks(hit.point, 8, 3, 0xffffff, 1);
        } else if (ud.barrel) {
          ud.barrel.hp -= w.dmg;
          sparks(hit.point, 6, 2.5, 0xffeb3b);
          if (ud.barrel.hp <= 0) explodeBarrel(ud.barrel);
        } else {
          sparks(hit.point, 7, 2.5, 0xffd180, 1.5);
        }
      }
      if (P.mag[P.weapon] <= 0) setTimeout(() => { if (P && P.mag[P.weapon] <= 0) reload(); }, 180);
    }

    function addTracer(a, b) {
      const geo = new THREE.BufferGeometry().setFromPoints([a.clone(), b.clone()]);
      const line = new THREE.Line(geo, new THREE.LineBasicMaterial({ color: 0xffe082, transparent: true, opacity: 0.9, toneMapped: false }));
      scene.add(line); tracers.push({ line, t: 0.06 });
    }

    function enemyShoot(e) {
      const gun = e.guns[e.burstLeft % Math.max(1, e.guns.length)] || e.grp;
      const from = gun.getWorldPosition(new THREE.Vector3()); from.y += 0.05;
      const to = new THREE.Vector3(P.x, EYE - 0.25, P.z);
      const inacc = 0.07 / api.dm + (Math.hypot(P.vx, P.vz) > 3 ? 0.03 : 0);
      const dir = to.sub(from).normalize().add(new THREE.Vector3(rand(-inacc, inacc), rand(-inacc, inacc) * 0.6, rand(-inacc, inacc))).normalize();
      const m = new THREE.Mesh(boltGeo, boltMat); m.position.copy(from); scene.add(m);
      bolts.push({ m, v: dir.multiplyScalar(30), t: 3, dmg: e.T.dmg * api.dm, from: e });
      api.sfx.shot('enemy');
    }

    function canSee(e) {
      const from = tmpV.set(e.x, 1.9 * e.T.scale, e.z);
      const to = tmpV2.set(P.x, EYE, P.z);
      const d = from.distanceTo(to);
      ray.set(from, to.clone().sub(from).normalize()); ray.far = d;
      return ray.intersectObjects(solidMeshes, false).length === 0;
    }

    // ----- input
    const onMouseMove = (e) => {
      if (!locked || !api.playing || dead) return;
      P.yaw -= e.movementX * 0.0022; P.pitch -= e.movementY * 0.0022;
      P.pitch = Math.max(-1.45, Math.min(1.45, P.pitch));
    };
    const onMouseDown = (e) => { if (locked && e.button === 0) mouseDown = true; if (locked && e.button === 2) switchWeapon(); };
    const onMouseUp = (e) => { if (e.button === 0) { mouseDown = false; triggerFresh = true; } };
    const onLockChange = () => {
      locked = document.pointerLockElement === canvas2d;
      if (!locked) { mouseDown = false; if (api.playing && !dead) api.pause(); }
    };
    const onKey = (e) => {
      if (!api.playing) return;
      if (e.code === 'KeyR') reload();
      if (e.code === 'Digit1') switchWeapon(0);
      if (e.code === 'Digit2') switchWeapon(1);
      if (e.code === 'KeyQ') switchWeapon();
      if (e.code === 'ShiftLeft' || e.code === 'ShiftRight') sprint = e.type === 'keydown';
    };
    const onWheel = () => { if (locked) switchWeapon(); };
    document.addEventListener('mousemove', onMouseMove);
    document.addEventListener('mousedown', onMouseDown);
    document.addEventListener('mouseup', onMouseUp);
    document.addEventListener('pointerlockchange', onLockChange);
    window.addEventListener('keydown', onKey);
    window.addEventListener('keyup', onKey);
    canvas2d.addEventListener('wheel', onWheel, { passive: true });

    function weaponPanelRect() {
      const w = 170, h = 70;
      if (api.landscape) return { x: api.w - w - 128, y: api.h - h - 14, w, h }; // beside the fire button, clear of the radar
      return api.touch ? { x: api.w - w - 16, y: api.h - 250, w, h } : { x: api.w - w - 22, y: api.h - h - 22, w, h };
    }

    // ----- lifecycle
    return {
      reset() {
        for (const e of enemies || []) scene.remove(e.grp);
        for (const b of bolts || []) scene.remove(b.m);
        for (const p of pickups || []) scene.remove(p.mesh);
        for (const tr of tracers || []) scene.remove(tr.line);
        enemies = []; bolts = []; tracers = []; pickups = []; floaters = []; hurt = []; killFeed = [];
        P = {
          x: 0, z: 36, vx: 0, vz: 0, yaw: 0, pitch: 0, hp: { easy: 150, normal: 100, hard: 75 }[api.difficulty] || 100, maxHp: 0,
          weapon: 0, mag: WEAPONS.map((w) => w.mag), reloadT: 0, fireCd: 0, spread: WEAPONS[0].spread, kick: 0, recoilPitch: 0, recoilYaw: 0,
          bob: 0, flashT: 0, swapT: 0, hurtFlash: 0, kills: 0,
        };
        P.maxHp = P.hp;
        viewmodels.forEach((v, k) => { v.grp.visible = k === 0; });
        wave = 0; waveDelay = 0; time = 0; dead = 0; streak = 0; streakT = 0; hitmark = null; banner = null;
        spLife.fill(0);
        placeBarrels();
        api.setScore(0);
        startWave();
      },
      resize() { g.resize(); },
      onPause() { mouseDown = false; sprint = false; if (document.pointerLockElement) document.exitPointerLock(); },
      onPointer(type, x, y, down) {
        if (dead) return;
        if (api.touch) {
          if (type === 'down') {
            const r = weaponPanelRect();
            if (x > r.x && x < r.x + r.w && y > r.y && y < r.y + r.h) { if (P.mag[P.weapon] < W().mag && x < r.x + r.w / 2) reload(); else switchWeapon(); return; }
            lookTouch = { x, y };
          } else if (type === 'move' && lookTouch && down) {
            P.yaw -= (x - lookTouch.x) * 0.0062; P.pitch -= (y - lookTouch.y) * 0.0062;
            P.pitch = Math.max(-1.3, Math.min(1.3, P.pitch));
            lookTouch = { x, y };
          } else if (type === 'up') lookTouch = null;
          return;
        }
        if (type === 'down' && !locked) {
          const req = canvas2d.requestPointerLock?.({ unadjustedMovement: true });
          if (req?.catch) req.catch(() => canvas2d.requestPointerLock?.());
        }
      },
      update(dt) {
        time += dt;
        const w = W();
        // sparks
        for (let i = 0; i < SP; i++) {
          if (spLife[i] <= 0) { spPos[i * 3 + 1] = -99; continue; }
          spLife[i] -= dt;
          spVel[i * 3 + 1] -= 9.8 * dt;
          for (let k = 0; k < 3; k++) spPos[i * 3 + k] += spVel[i * 3 + k] * dt;
          if (spPos[i * 3 + 1] < 0.02) { spPos[i * 3 + 1] = 0.02; spVel[i * 3 + 1] *= -0.3; spVel[i * 3] *= 0.6; spVel[i * 3 + 2] *= 0.6; }
        }
        spGeo.attributes.position.needsUpdate = true;
        boomLight.intensity *= Math.pow(0.002, dt);
        for (const tr of tracers) { tr.t -= dt; tr.line.material.opacity = Math.max(0, tr.t / 0.06); if (tr.t <= 0) { scene.remove(tr.line); tr.line.geometry.dispose(); tr.line.material.dispose(); } }
        tracers = tracers.filter((tr) => tr.t > 0);
        floaters = floaters.filter((f) => (f.t -= dt) > 0);
        hurt = hurt.filter((h) => (h.t -= dt) > 0);
        killFeed = killFeed.filter((k) => (k.t -= dt) > 0);
        if (hitmark && (hitmark.t -= dt) <= 0) hitmark = null;
        if (banner && (banner.t -= dt) <= 0) banner = null;
        P.hurtFlash = Math.max(0, P.hurtFlash - dt * 1.5);

        if (dead) { dead -= dt; if (dead <= 0) api.over(); return; }

        // Movement
        const ax = api.axis();
        const spd = sprint && ax.y < 0 ? 8.6 : 5.6;
        const fx = -Math.sin(P.yaw), fz = -Math.cos(P.yaw), rx = Math.cos(P.yaw), rz = -Math.sin(P.yaw);
        const tvx = (fx * -ax.y + rx * ax.x) * spd, tvz = (fz * -ax.y + rz * ax.x) * spd;
        const acc = 1 - Math.exp(-dt * 10);
        P.vx += (tvx - P.vx) * acc; P.vz += (tvz - P.vz) * acc;
        [P.x, P.z] = collide(P.x + P.vx * dt, P.z + P.vz * dt, PLAYER_R);
        P.x = Math.max(-ARENA + 0.6, Math.min(ARENA - 0.6, P.x)); P.z = Math.max(-ARENA + 0.6, Math.min(ARENA - 0.6, P.z));
        const moveAmt = Math.min(1, Math.hypot(P.vx, P.vz) / 5.6);
        P.bob += dt * (sprint ? 13 : 9) * moveAmt;

        // Weapon
        P.fireCd -= dt; P.swapT = Math.max(0, P.swapT - dt);
        if (P.reloadT > 0) { P.reloadT -= dt; if (P.reloadT <= 0) { P.reloadT = 0; P.mag[P.weapon] = w.mag; } }
        const trigger = mouseDown || api.held('action');
        if (!trigger) triggerFresh = true;
        if (trigger && P.fireCd <= 0 && P.reloadT <= 0 && P.swapT <= 0 && P.mag[P.weapon] > 0 && (w.auto || triggerFresh)) { fire(); triggerFresh = false; }
        if (trigger && P.mag[P.weapon] <= 0 && P.reloadT <= 0) reload();
        if (!trigger) P.spread += (w.spread - P.spread) * Math.min(1, dt * 6);
        P.kick = Math.max(0, P.kick - dt * 12);
        const rec = Math.min(1, dt * 7);
        P.pitch += P.recoilPitch * rec * 1.6; P.yaw += P.recoilYaw * rec;
        P.recoilPitch -= P.recoilPitch * rec; P.recoilYaw -= P.recoilYaw * rec;
        P.pitch = Math.max(-1.45, Math.min(1.45, P.pitch));
        if (P.flashT > 0 && (P.flashT -= dt) <= 0) { viewmodels.forEach((v) => { v.flash.visible = false; }); muzzleLight.intensity = 0; }
        streakT -= dt; if (streakT <= 0 && streak) { streak = 0; info(); }

        // Waves & spawning
        if (waveDelay > 0 && (waveDelay -= dt) <= 0) startWave();
        const alive = enemies.filter((e) => !e.dying).length;
        if (toSpawn > 0) {
          spawnT -= dt;
          if (spawnT <= 0 && alive < aliveCap) { spawnOne(); toSpawn--; spawnT = Math.max(0.6, 2.4 - wave * 0.15) / api.dm; }
        } else if (toSpawn === 0 && !alive && !enemies.length) {
          api.addScore(200 * wave);
          banner = { text: api.t('strike.cleared'), sub: `+${200 * wave}`, t: 2.6 };
          P.mag = WEAPONS.map((x) => x.mag);
          dropPickups(api.difficulty === 'easy' ? 3 : 2);
          waveDelay = 2.6; // next wave after a short breather (game time, so pausing is safe)
          toSpawn = -1;
        }

        // Enemies
        for (const e of enemies) {
          if (e.dying) {
            e.dying -= dt;
            const k = Math.min(1, (1.6 - e.dying) * 3);
            e.grp.rotation.x = -k * 1.45; e.grp.position.y = -k * 0.2;
            if (e.dying < 0.5) e.grp.position.y -= (0.5 - e.dying) * 1.6;
            continue;
          }
          e.flash = Math.max(0, e.flash - dt);
          e.armor.emissive.setHex(e.flash > 0 ? 0xffffff : 0x000000);
          e.armor.emissiveIntensity = e.flash > 0 ? 0.8 : 0;
          const dx = P.x - e.x, dz = P.z - e.z, dist = Math.hypot(dx, dz) || 1;
          e.losT -= dt;
          if (e.losT <= 0) { e.los = canSee(e); e.losT = rand(0.2, 0.35); }
          let mx = 0, mz = 0;
          const T0 = e.T;
          if (e.kind === 'rusher') { mx = dx / dist; mz = dz / dist; }
          else if (!e.los || dist > T0.range) { mx = dx / dist; mz = dz / dist; }
          else {
            e.sideT -= dt; if (e.sideT <= 0) { e.side *= -1; e.sideT = rand(1.2, 2.8); }
            mx = (-dz / dist) * e.side; mz = (dx / dist) * e.side;
            if (dist < 7) { mx -= dx / dist; mz -= dz / dist; }
            if (dist > 14) { mx += dx / dist * 0.5; mz += dz / dist * 0.5; }
          }
          const sp = T0.speed * (0.85 + api.dm * 0.15);
          const ml = Math.hypot(mx, mz) || 1;
          e.vx += ((mx / ml) * sp - e.vx) * Math.min(1, dt * 5); e.vz += ((mz / ml) * sp - e.vz) * Math.min(1, dt * 5);
          let nx = e.x + e.vx * dt, nz = e.z + e.vz * dt;
          const [cx, cz] = collide(nx, nz, 0.45 * T0.scale);
          if (Math.hypot(cx - nx, cz - nz) > 0.001) { e.side *= -1; } // blocked: change strafe side
          e.x = Math.max(-ARENA + 1, Math.min(ARENA - 1, cx)); e.z = Math.max(-ARENA + 1, Math.min(ARENA - 1, cz));
          for (const o of enemies) {
            if (o === e || o.dying) continue;
            const ox = e.x - o.x, oz = e.z - o.z, d = Math.hypot(ox, oz), min = 0.9;
            if (d > 0 && d < min) { e.x += (ox / d) * (min - d) * 0.5; e.z += (oz / d) * (min - d) * 0.5; }
          }
          e.yaw = Math.atan2(dx, dz);
          e.grp.position.set(e.x, 0, e.z);
          e.grp.rotation.y = e.yaw;
          const walk = Math.hypot(e.vx, e.vz);
          e.phase += dt * walk * 2.4;
          e.legL.rotation.x = Math.sin(e.phase) * 0.6 * Math.min(1, walk);
          e.legR.rotation.x = -e.legL.rotation.x;
          // Attacks
          if (e.kind === 'rusher') {
            e.meleeT -= dt;
            if (dist < T0.range && e.meleeT <= 0) { hurtPlayer(T0.dmg * api.dm, e.x, e.z); e.meleeT = T0.rate[0]; api.sfx.hit(); }
          } else if (e.los && dist < T0.range + 6) {
            e.fireT -= dt;
            if (e.fireT <= 0) {
              if (e.burstLeft <= 0) e.burstLeft = Math.max(1, T0.burst);
              enemyShoot(e); e.burstLeft--;
              e.fireT = e.burstLeft > 0 ? 0.14 : rand(...T0.rate) / api.dm;
            }
          }
        }
        enemies = enemies.filter((e) => { if (e.dying !== 0 && e.dying <= 0) { scene.remove(e.grp); e.armor.dispose(); return false; } return true; });

        // Enemy bolts
        for (const b of bolts) {
          b.t -= dt;
          b.m.position.addScaledVector(b.v, dt);
          const p = b.m.position;
          if (p.y < 0 || pointInSolid(p)) { b.t = 0; sparks(p, 5, 2, 0xff7043); continue; }
          const dx = p.x - P.x, dz = p.z - P.z, dy = p.y - (EYE - 0.5);
          if (dx * dx + dz * dz < 0.3 && Math.abs(dy) < 0.95) { b.t = 0; hurtPlayer(b.dmg, b.from.x, b.from.z); }
        }
        bolts = bolts.filter((b) => { if (b.t <= 0) { scene.remove(b.m); return false; } return true; });

        // Pickups
        for (const pk of pickups) {
          pk.mesh.rotation.y += dt * 2; pk.mesh.position.y = 0.5 + Math.sin(time * 3 + pk.x) * 0.12;
          if (Math.hypot(pk.x - P.x, pk.z - P.z) < 1.1 && P.hp < P.maxHp) {
            P.hp = Math.min(P.maxHp, P.hp + 40); pk.taken = true; scene.remove(pk.mesh);
            api.toast(api.t('strike.med'), 900); api.sfx.win();
          }
        }
        pickups = pickups.filter((pk) => !pk.taken);
      },
      render(ctx) {
        // Camera & viewmodel
        const bobX = Math.sin(P.bob) * 0.025, bobY = Math.abs(Math.cos(P.bob)) * 0.03;
        camera.position.set(P.x, (dead ? Math.max(0.35, EYE - (2.2 - dead) * 1.2) : EYE) + bobY * 0.6, P.z);
        camera.rotation.set(P.pitch, P.yaw, dead ? (2.2 - dead) * 0.5 : 0);
        const vm = viewmodels[P.weapon].grp;
        const reloadK = P.reloadT > 0 ? Math.sin((1 - P.reloadT / W().reload) * Math.PI) : 0;
        const swapK = P.swapT > 0 ? P.swapT / 0.35 : 0;
        vm.position.set(0.24 + bobX, -0.23 - bobY * 0.5 - reloadK * 0.12 - swapK * 0.3, -0.42 + P.kick * 0.06);
        vm.rotation.set(P.kick * 0.12 - reloadK * 0.9, bobX * 0.6, reloadK * 0.4);
        if (!dead) camera.fov = 72 + (sprint ? 6 : 0); camera.updateProjectionMatrix();
        renderer.render(scene, camera);
        clear2D(ctx, api);

        const W2 = api.w, H2 = api.h, cx = W2 / 2, cy = H2 / 2;
        // Hurt vignette
        if (P.hurtFlash > 0) {
          const vg = ctx.createRadialGradient(cx, cy, Math.min(W2, H2) * 0.25, cx, cy, Math.max(W2, H2) * 0.7);
          vg.addColorStop(0, 'rgba(255,0,0,0)'); vg.addColorStop(1, `rgba(200,0,0,${P.hurtFlash * 0.6})`);
          ctx.fillStyle = vg; ctx.fillRect(0, 0, W2, H2);
        }
        if (P.hp < P.maxHp * 0.3 && !dead) { ctx.fillStyle = `rgba(120,0,0,${0.12 + Math.sin(time * 6) * 0.06})`; ctx.fillRect(0, 0, W2, H2); }
        // Damage direction arcs
        for (const h of hurt) {
          const rel = h.ang - Math.atan2(-Math.sin(P.yaw), -Math.cos(P.yaw));
          ctx.strokeStyle = `rgba(255,40,40,${Math.min(1, h.t)})`; ctx.lineWidth = 7; ctx.lineCap = 'round';
          ctx.beginPath(); ctx.arc(cx, cy, 90, -Math.PI / 2 - rel - 0.35, -Math.PI / 2 - rel + 0.35); ctx.stroke();
        }
        // Crosshair
        if (!dead) {
          const gap = 6 + (W().pellets > 1 ? 18 : P.spread * 420) + P.kick * 6;
          ctx.strokeStyle = 'rgba(255,255,255,.9)'; ctx.lineWidth = 2; ctx.lineCap = 'butt';
          ctx.beginPath();
          ctx.moveTo(cx - gap - 9, cy); ctx.lineTo(cx - gap, cy); ctx.moveTo(cx + gap, cy); ctx.lineTo(cx + gap + 9, cy);
          ctx.moveTo(cx, cy - gap - 9); ctx.lineTo(cx, cy - gap); ctx.moveTo(cx, cy + gap); ctx.lineTo(cx, cy + gap + 9);
          ctx.stroke();
          ctx.fillStyle = '#fff'; ctx.fillRect(cx - 1, cy - 1, 2, 2);
          if (hitmark) {
            ctx.strokeStyle = hitmark.kill ? '#ff1744' : hitmark.head ? GOLD_HI : '#fff'; ctx.lineWidth = hitmark.kill ? 3 : 2;
            const s = hitmark.kill ? 14 : 10;
            ctx.beginPath(); ctx.moveTo(cx - s, cy - s); ctx.lineTo(cx - 4, cy - 4); ctx.moveTo(cx + s, cy - s); ctx.lineTo(cx + 4, cy - 4);
            ctx.moveTo(cx - s, cy + s); ctx.lineTo(cx - 4, cy + 4); ctx.moveTo(cx + s, cy + s); ctx.lineTo(cx + 4, cy + 4); ctx.stroke();
          }
        }
        // Damage numbers
        ctx.textAlign = 'center'; ctx.font = '700 15px Orbitron, sans-serif';
        for (const f of floaters) {
          const v = tmpV.copy(f.p).project(camera);
          if (v.z > 1) continue;
          const sx = (v.x * 0.5 + 0.5) * W2, sy = (-v.y * 0.5 + 0.5) * H2 - (0.7 - f.t) * 40;
          ctx.globalAlpha = Math.min(1, f.t * 2.5);
          ctx.fillStyle = f.head ? GOLD_HI : '#fff'; ctx.fillText(f.text, sx, sy);
        }
        ctx.globalAlpha = 1;
        // Health
        const hb = api.touch ? { x: 16, y: 74 } : { x: 22, y: H2 - 62 };
        ctx.fillStyle = 'rgba(0,0,0,.55)'; roundRect(ctx, hb.x, hb.y, 230, 40, 10); ctx.fill();
        ctx.fillStyle = '#ef5350'; ctx.font = '700 20px sans-serif'; ctx.textAlign = 'left'; ctx.fillText('✚', hb.x + 12, hb.y + 27);
        ctx.fillStyle = '#333'; roundRect(ctx, hb.x + 40, hb.y + 15, 130, 10, 5); ctx.fill();
        const hk = P.hp / P.maxHp;
        ctx.fillStyle = hk > 0.5 ? '#66bb6a' : hk > 0.25 ? '#ffa726' : '#ef5350';
        roundRect(ctx, hb.x + 40, hb.y + 15, Math.max(6, 130 * hk), 10, 5); ctx.fill();
        ctx.fillStyle = '#fff'; ctx.font = '700 16px Orbitron, sans-serif'; ctx.fillText(String(Math.ceil(P.hp)), hb.x + 180, hb.y + 27);
        // Weapon / ammo
        const r = weaponPanelRect();
        ctx.fillStyle = 'rgba(0,0,0,.55)'; roundRect(ctx, r.x, r.y, r.w, r.h, 12); ctx.fill();
        ctx.strokeStyle = 'rgba(212,175,55,.6)'; ctx.lineWidth = 1.5; ctx.stroke();
        ctx.fillStyle = GOLD_HI; ctx.font = '600 11px Orbitron, Cairo, sans-serif'; ctx.textAlign = 'left';
        ctx.fillText(api.t(`strike.${W().key}`), r.x + 14, r.y + 20);
        ctx.fillStyle = P.mag[P.weapon] <= W().mag * 0.25 ? '#ff5252' : '#fff'; ctx.font = '700 28px Orbitron, sans-serif';
        ctx.fillText(String(P.mag[P.weapon]), r.x + 14, r.y + 54);
        ctx.fillStyle = '#aaa'; ctx.font = '600 14px Orbitron, sans-serif'; ctx.fillText(`/ ${W().mag}`, r.x + 62, r.y + 54);
        ctx.textAlign = 'right'; ctx.fillStyle = '#888'; ctx.font = '600 10px Orbitron, sans-serif';
        ctx.fillText(api.touch ? '⟳ ⇄' : 'R · Q', r.x + r.w - 12, r.y + 20);
        if (P.reloadT > 0) {
          const k = 1 - P.reloadT / W().reload;
          ctx.strokeStyle = GOLD_HI; ctx.lineWidth = 4;
          ctx.beginPath(); ctx.arc(cx, cy + 46, 16, -Math.PI / 2, -Math.PI / 2 + k * Math.PI * 2); ctx.stroke();
          ctx.fillStyle = '#fff'; ctx.font = '600 12px Orbitron, Cairo, sans-serif'; ctx.textAlign = 'center'; ctx.fillText(api.t('strike.reloading'), cx, cy + 82);
        }
        // Radar
        const rr = 54, rx0 = W2 - rr - 16, ry0 = api.touch ? 140 : 136;
        ctx.fillStyle = 'rgba(0,0,0,.5)'; ctx.beginPath(); ctx.arc(rx0, ry0, rr, 0, Math.PI * 2); ctx.fill();
        ctx.strokeStyle = 'rgba(100,255,160,.35)'; ctx.lineWidth = 1; ctx.beginPath(); ctx.arc(rx0, ry0, rr, 0, Math.PI * 2); ctx.arc(rx0, ry0, rr / 2, 0, Math.PI * 2); ctx.stroke();
        const sweep = (time * 2) % (Math.PI * 2);
        ctx.fillStyle = 'rgba(100,255,160,.12)'; ctx.beginPath(); ctx.moveTo(rx0, ry0); ctx.arc(rx0, ry0, rr, sweep, sweep + 0.6); ctx.fill();
        for (const e of enemies) {
          if (e.dying) continue;
          const dx = e.x - P.x, dz = e.z - P.z;
          const ca = Math.cos(P.yaw), sa = Math.sin(P.yaw);
          const lx = dx * ca - dz * sa, lz = dx * sa + dz * ca; // rotate into view space (forward = -z)
          const s = rr / 40;
          let px = lx * s, py = lz * s; const l = Math.hypot(px, py); if (l > rr - 4) { px *= (rr - 4) / l; py *= (rr - 4) / l; }
          ctx.fillStyle = e.kind === 'heavy' ? '#d500f9' : '#ff1744';
          ctx.beginPath(); ctx.arc(rx0 + px, ry0 + py, e.kind === 'heavy' ? 4.5 : 3, 0, Math.PI * 2); ctx.fill();
        }
        ctx.fillStyle = '#69f0ae'; ctx.beginPath(); ctx.moveTo(rx0, ry0 - 6); ctx.lineTo(rx0 + 4, ry0 + 4); ctx.lineTo(rx0 - 4, ry0 + 4); ctx.fill();
        // Kill feed
        ctx.textAlign = 'center';
        killFeed.forEach((k, i) => {
          ctx.globalAlpha = Math.min(1, k.t * 2);
          ctx.font = `800 ${i ? 16 : 20}px Orbitron, Cairo, sans-serif`;
          ctx.fillStyle = k.head ? GOLD_HI : '#fff';
          ctx.fillText(k.text, cx, cy - 70 - i * 24);
        });
        ctx.globalAlpha = 1;
        if (banner) {
          const by = Math.max(H2 * 0.3, 140); // below the score plate on short screens
          ctx.globalAlpha = Math.min(1, banner.t * 2);
          ctx.font = `800 ${Math.min(46, W2 / 11)}px Cinzel, Cairo, serif`; ctx.fillStyle = '#000'; ctx.fillText(banner.text, cx + 2, by + 2);
          ctx.fillStyle = GOLD_HI; ctx.fillText(banner.text, cx, by);
          if (banner.sub) { ctx.font = '600 16px Orbitron, Cairo, sans-serif'; ctx.fillStyle = '#fff'; ctx.fillText(banner.sub, cx, by + 32); }
          ctx.globalAlpha = 1;
        }
        if (!api.touch && !locked && api.playing && !dead) {
          ctx.fillStyle = 'rgba(0,0,0,.6)'; roundRect(ctx, cx - 170, cy + 100, 340, 44, 12); ctx.fill();
          ctx.fillStyle = '#fff'; ctx.font = '700 15px Orbitron, Cairo, sans-serif'; ctx.fillText(api.t('strike.clickLock'), cx, cy + 128);
        }
        if (dead) { ctx.fillStyle = `rgba(80,0,0,${Math.min(0.6, (2.2 - dead) * 0.4)})`; ctx.fillRect(0, 0, W2, H2); }
      },
      _aim() { // test helper: face the nearest live robot
        let b = null, bd = 1e9; for (const e of enemies) { if (e.dying) continue; const d = Math.hypot(e.x - P.x, e.z - P.z); if (d < bd) { bd = d; b = e; } }
        if (b) { P.yaw = Math.atan2(-(b.x - P.x), -(b.z - P.z)); P.pitch = Math.atan2(1.4 * b.T.scale - EYE, bd); }
      },
      _dbg() { return { hp: Math.round(P.hp), wave, toSpawn, alive: enemies.length, kills: P.kills, mag: P.mag[P.weapon], x: +P.x.toFixed(1), z: +P.z.toFixed(1), near: enemies.map((e) => Math.round(Math.hypot(e.x - P.x, e.z - P.z))).join(',') }; },
      destroy() {
        document.removeEventListener('mousemove', onMouseMove);
        document.removeEventListener('mousedown', onMouseDown);
        document.removeEventListener('mouseup', onMouseUp);
        document.removeEventListener('pointerlockchange', onLockChange);
        window.removeEventListener('keydown', onKey);
        window.removeEventListener('keyup', onKey);
        canvas2d.removeEventListener('wheel', onWheel);
        if (document.pointerLockElement) document.exitPointerLock();
        for (const t of Object.values(T)) t.dispose?.();
        pmrem.dispose();
        g.dispose();
      },
    };
  },
};
