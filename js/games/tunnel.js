// Hyper Tunnel (3D) — race down a neon tube. Rotate around the walls to slip through the gaps
// in the barriers and grab the gems. The camera rolls with you so "down" is always your lane.
import { create3D, clear2D } from './three-util.js';
import { rand, randInt } from './util.js';

const R = 5;          // tube radius
const SLOTS = 12;     // lanes around the tube
const STEP = (Math.PI * 2) / SLOTS;
const SEG = 4;        // spacing of the glowing tube rings

export default {
  create(api) {
    const g = create3D(api, { fov: 75, far: 260 });
    const { THREE, scene, camera, renderer } = g;
    scene.background = new THREE.Color(0x05010d);
    scene.fog = new THREE.Fog(0x05010d, 20, 150);
    scene.add(new THREE.AmbientLight(0xffffff, 0.5));
    const headLight = new THREE.PointLight(0xffffff, 60, 40, 1.6);
    scene.add(headLight);

    // Tube rings.
    const ringGeo = new THREE.TorusGeometry(R, 0.06, 6, 48);
    const tubeRings = [];
    for (let i = 0; i < 40; i++) {
      const m = new THREE.Mesh(ringGeo, new THREE.MeshBasicMaterial({ color: 0xffffff }));
      m.position.z = -i * SEG;
      scene.add(m);
      tubeRings.push(m);
    }
    // Lane lines along the tube.
    const lines = new THREE.Group();
    const lineGeo = new THREE.BoxGeometry(0.04, 0.04, 400);
    const lineMat = new THREE.MeshBasicMaterial({ color: 0x3a1f6e });
    for (let i = 0; i < SLOTS; i++) {
      const a = i * STEP + STEP / 2;
      const l = new THREE.Mesh(lineGeo, lineMat);
      l.position.set(Math.cos(a) * R, Math.sin(a) * R, -180);
      lines.add(l);
    }
    scene.add(lines);

    // Ship.
    const ship = new THREE.Group();
    const shipMat = new THREE.MeshStandardMaterial({ color: 0xd4af37, emissive: 0x6b4e00, metalness: 0.7, roughness: 0.25, flatShading: true });
    const hull = new THREE.Mesh(new THREE.ConeGeometry(0.42, 1.6, 4), shipMat);
    hull.rotation.x = -Math.PI / 2;
    const wings = new THREE.Mesh(new THREE.BoxGeometry(1.4, 0.06, 0.5), shipMat);
    wings.position.z = 0.35;
    const flame = new THREE.Mesh(new THREE.ConeGeometry(0.2, 0.8, 8), new THREE.MeshBasicMaterial({ color: 0x40c4ff, transparent: true, opacity: 0.8 }));
    flame.rotation.x = Math.PI / 2; flame.position.z = 1.1;
    ship.add(hull, wings, flame);
    scene.add(ship);

    const blockGeo = new THREE.BoxGeometry(2 * R * Math.sin(STEP / 2) * 0.96, 1.3, 0.9);
    const blockMats = [0xff2d75, 0x00e5ff, 0xb388ff, 0xffd54a].map((c) => new THREE.MeshStandardMaterial({ color: c, emissive: c, emissiveIntensity: 0.55, roughness: 0.4 }));
    const gemGeo = new THREE.OctahedronGeometry(0.42, 0);
    const gemMat = new THREE.MeshStandardMaterial({ color: 0x69f0ae, emissive: 0x00c853, emissiveIntensity: 0.9 });

    let spinOff = 0, angle, target, speed, dist, walls, gems, nextZ, time, dead, held, hue, gemsGot, lastFree;

    const slotOf = (a) => ((Math.round((a - STEP / 2) / STEP) % SLOTS) + SLOTS) % SLOTS;
    const slotAngle = (s) => s * STEP + STEP / 2;

    function clearWorld() {
      for (const w of walls || []) scene.remove(w.group);
      for (const gm of gems || []) scene.remove(gm.mesh);
    }

    function addWall(z) {
      // Pick an open window that is reachable from the last one.
      const width = Math.max(({ easy: 3, normal: 2, hard: 2 }[api.difficulty] ?? 2), ({ easy: 6, normal: 5, hard: 4 }[api.difficulty] ?? 5) - Math.floor(dist / 900));
      const start = (lastFree + randInt(-3, 3) + SLOTS) % SLOTS;
      const free = new Set();
      for (let i = 0; i < width; i++) free.add((start + i) % SLOTS);
      if (Math.random() < 0.25) { const extra = (start + SLOTS / 2) % SLOTS; free.add(extra); free.add((extra + 1) % SLOTS); }
      lastFree = start;
      const group = new THREE.Group();
      const mat = blockMats[randInt(0, blockMats.length - 1)];
      const filled = [];
      for (let s = 0; s < SLOTS; s++) {
        if (free.has(s)) continue;
        const a = slotAngle(s);
        const b = new THREE.Mesh(blockGeo, mat);
        const rr = R - 0.65;
        b.position.set(Math.cos(a) * rr, Math.sin(a) * rr, 0);
        b.rotation.z = a + Math.PI / 2;
        group.add(b);
        filled.push(s);
      }
      group.position.z = z;
      // Later on, some walls spin slowly.
      const spin = dist > 1500 && Math.random() < 0.35 ? rand(-0.6, 0.6) : 0;
      scene.add(group);
      walls.push({ group, filled: new Set(filled), spin, rot: 0, z });
      // Gem in the window.
      if (Math.random() < 0.55) {
        const s = [...free][randInt(0, free.size - 1)];
        const a = slotAngle(s);
        const m = new THREE.Mesh(gemGeo, gemMat);
        m.position.set(Math.cos(a) * (R - 1), Math.sin(a) * (R - 1), z + 6);
        scene.add(m);
        gems.push({ mesh: m, slot: s });
      }
    }

    return {
      reset() {
        clearWorld();
        walls = []; gems = [];
        angle = -Math.PI / 2; target = angle; spinOff = 0; speed = 26; dist = 0; time = 0; dead = 0; held = 0; hue = 0; gemsGot = 0;
        lastFree = slotOf(angle) - 2;
        nextZ = -50;
        while (nextZ > -200) { addWall(nextZ); nextZ -= rand(16, 24); }
        ship.visible = true;
        api.setScore(0); api.setInfo('💎 0');
      },
      resize() { g.resize(); },
      onPointer(type, x) {
        if (type === 'down') held = x < api.w / 2 ? -1 : 1;
        if (type === 'up') held = 0;
      },
      update(dt) {
        time += dt;
        if (dead) { dead -= dt; spinOff += dt * 12; if (dead <= 0) api.over(); return; }
        const ax = api.axis().x || held;
        // Left on screen = counter-clockwise in tube space (camera is rolled with the ship).
        angle += ax * dt * 4.2;
        speed = Math.min(70 * api.dm, (26 + time * 0.7) * api.dm);
        const dz = speed * dt;
        dist += dz;
        hue = (hue + dt * 0.05) % 1;

        // Move world towards the camera.
        for (const r of tubeRings) {
          r.position.z += dz;
          if (r.position.z > 6) r.position.z -= tubeRings.length * SEG;
          const k = ((-r.position.z / (tubeRings.length * SEG)) + hue) % 1;
          r.material.color.setHSL(0.75 + k * 0.35, 1, 0.55);
        }
        const mySlot = slotOf(angle);
        for (const w of walls) {
          w.z += dz; w.group.position.z = w.z;
          if (w.spin) { w.rot += w.spin * dt; w.group.rotation.z = w.rot; }
          if (!w.passed && w.z > -0.5) {
            w.passed = true;
            // Account for spinning walls when testing the ship's lane.
            const rel = slotOf(angle - w.rot);
            if (w.filled.has(rel)) { dead = 1; api.shake(14); api.vibrate([100]); api.sfx.hit(); }
            else { api.addScore(10); }
          }
        }
        for (const gm of gems) {
          gm.mesh.position.z += dz; gm.mesh.rotation.y += dt * 3;
          if (!gm.got && Math.abs(gm.mesh.position.z) < 0.9 && gm.slot === mySlot) {
            gm.got = true; gemsGot++; scene.remove(gm.mesh);
            api.addScore(50); api.sfx.click(); api.setInfo(`💎 ${gemsGot}`);
          }
        }
        walls = walls.filter((w) => { if (w.z > 10) { scene.remove(w.group); return false; } return true; });
        gems = gems.filter((gm) => { if (gm.got || gm.mesh.position.z > 10) { scene.remove(gm.mesh); return false; } return true; });
        nextZ += dz;
        while (nextZ > -200) { addWall(nextZ); nextZ -= Math.max(11, rand(16, 24) - dist / 600); }
        api.setScore(Math.max(api.score, Math.floor(dist / 2) + gemsGot * 50));
      },
      render(ctx) {
        const sx = Math.cos(angle) * (R - 1.1), sy = Math.sin(angle) * (R - 1.1);
        ship.position.set(sx, sy, -3);
        // Local -y (the ship's belly) faces the tube wall; the nose points down the tube (-z).
        ship.rotation.set(0, 0, angle + Math.PI / 2 + spinOff);
        // Camera sits towards the centre, behind the ship, rolled so the ship's wall is "down".
        camera.position.set(Math.cos(angle) * (R - 3.4), Math.sin(angle) * (R - 3.4), 4.5);
        camera.up.set(-Math.cos(angle), -Math.sin(angle), 0);
        camera.lookAt(Math.cos(angle) * (R - 2.6), Math.sin(angle) * (R - 2.6), -30);
        headLight.position.set(sx * 0.6, sy * 0.6, -6);
        flame.scale.setScalar(0.8 + Math.random() * 0.4);
        renderer.render(scene, camera);
        clear2D(ctx, api);
        if (time < 3.5) {
          ctx.globalAlpha = Math.min(1, 3.5 - time);
          ctx.font = '700 17px Orbitron, Cairo, sans-serif'; ctx.textAlign = 'center';
          ctx.fillStyle = '#fff';
          ctx.fillText(api.t(api.touch ? 'tunnel.tap' : 'tunnel.keysShort'), api.w / 2, api.h * 0.3);
          ctx.globalAlpha = 1;
        }
        if (api.touch) {
          ctx.fillStyle = 'rgba(255,255,255,.06)';
          ctx.fillRect(0, api.h - 120, api.w / 2 - 2, 120); ctx.fillRect(api.w / 2 + 2, api.h - 120, api.w / 2, 120);
          ctx.fillStyle = 'rgba(255,255,255,.4)'; ctx.font = '28px sans-serif';
          ctx.fillText('⟲', api.w / 4, api.h - 50); ctx.fillText('⟳', (api.w * 3) / 4, api.h - 50);
        }
      },
      destroy() { clearWorld(); g.dispose(); },
    };
  },
};
