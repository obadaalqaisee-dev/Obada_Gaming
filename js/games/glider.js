// Sky Glider (3D) — fly a golden glider through rings over a sunset archipelago.
// Rings refill energy and build combos; islands and the sea end the flight.
import { create3D, clear2D } from './three-util.js';
import { GOLD_HI, roundRect, rand, clamp } from './util.js';

export default {
  create(api) {
    const g = create3D(api, { fov: 62, far: 420 });
    const { THREE, scene, camera, renderer } = g;

    const sky = new THREE.Color(0xf4a46b);
    scene.background = sky;
    scene.fog = new THREE.Fog(sky, 60, 320);
    scene.add(new THREE.HemisphereLight(0xffe3c2, 0x2a4a6a, 1.5));
    const sun = new THREE.DirectionalLight(0xfff0d0, 2.2);
    sun.position.set(-40, 60, -80);
    scene.add(sun);

    // Sun disc on the horizon.
    const sunDisc = new THREE.Mesh(new THREE.CircleGeometry(26, 40), new THREE.MeshBasicMaterial({ color: 0xffe08a, fog: false }));
    scene.add(sunDisc);

    // Ocean: flat-shaded wavy plane that follows the glider.
    const oceanGeo = new THREE.PlaneGeometry(500, 500, 60, 60);
    oceanGeo.rotateX(-Math.PI / 2);
    const base = oceanGeo.attributes.position.array.slice();
    const ocean = new THREE.Mesh(oceanGeo, new THREE.MeshStandardMaterial({ color: 0x1d6f9a, roughness: 0.35, metalness: 0.2, flatShading: true }));
    scene.add(ocean);

    // Glider model.
    const glider = new THREE.Group();
    const gold = new THREE.MeshStandardMaterial({ color: 0xd4af37, metalness: 0.6, roughness: 0.3, flatShading: true });
    const red = new THREE.MeshStandardMaterial({ color: 0x9b1c1c, roughness: 0.6, flatShading: true });
    const body = new THREE.Mesh(new THREE.ConeGeometry(0.45, 2.6, 6), gold);
    body.rotation.x = -Math.PI / 2;
    const wing = new THREE.Mesh(new THREE.BoxGeometry(4.6, 0.08, 0.9), gold);
    wing.position.z = 0.2;
    const tail = new THREE.Mesh(new THREE.BoxGeometry(1.4, 0.06, 0.4), red);
    tail.position.z = 1.15;
    const fin = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.6, 0.5), red);
    fin.position.set(0, 0.3, 1.1);
    glider.add(body, wing, tail, fin);
    scene.add(glider);

    const islandMat = new THREE.MeshStandardMaterial({ color: 0x8a6a4a, flatShading: true, roughness: 1 });
    const grassMat = new THREE.MeshStandardMaterial({ color: 0x4f9a4a, flatShading: true, roughness: 1 });
    const ringMat = new THREE.MeshStandardMaterial({ color: 0xffc400, emissive: 0xffa000, emissiveIntensity: 0.9, metalness: 0.4, roughness: 0.3 });
    const ringGeo = new THREE.TorusGeometry(2.6, 0.22, 10, 36);
    const cloudMat = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 1, transparent: true, opacity: 0.9, flatShading: true });
    const cloudGeo = new THREE.IcosahedronGeometry(1, 0);

    let P, rings, islands, clouds, pathX, pathY, nextRingZ, nextIslandZ, energy, combo, time, dead, speed, passed, msg;

    function clearWorld() {
      for (const o of [...(rings || []), ...(islands || []), ...(clouds || [])]) scene.remove(o.mesh);
    }

    function addRing(z) {
      pathX = clamp(pathX + rand(-9, 9), -24, 24);
      pathY = clamp(pathY + rand(-4, 4), 5, 20);
      const m = new THREE.Mesh(ringGeo, ringMat);
      m.position.set(pathX, pathY, z);
      scene.add(m);
      rings.push({ mesh: m, done: false });
    }

    function addIsland(z) {
      const grp = new THREE.Group();
      const h = rand(8, 26), r = rand(4, 9);
      const rock = new THREE.Mesh(new THREE.CylinderGeometry(r * 0.6, r, h, 7), islandMat);
      rock.position.y = h / 2 - 2;
      const top = new THREE.Mesh(new THREE.ConeGeometry(r * 0.75, r * 0.6, 7), grassMat);
      top.position.y = h - 2 + r * 0.25;
      grp.add(rock, top);
      // Keep islands off the ring path so a perfect line is always possible.
      let x = rand(-40, 40);
      if (Math.abs(x - pathX) < r + 6) x += x < pathX ? -(r + 8) : r + 8;
      grp.position.set(x, 0, z);
      scene.add(grp);
      islands.push({ mesh: grp, r: r * 0.8, h: h - 2 });
    }

    function addCloud(z) {
      const grp = new THREE.Group();
      for (let i = 0; i < 4; i++) {
        const c = new THREE.Mesh(cloudGeo, cloudMat);
        c.scale.setScalar(rand(2, 4));
        c.position.set(i * 2.6 + rand(-1, 1), rand(-0.6, 0.6), rand(-1, 1));
        grp.add(c);
      }
      grp.position.set(rand(-70, 70), rand(26, 40), z);
      scene.add(grp);
      clouds.push({ mesh: grp });
    }

    return {
      reset() {
        clearWorld();
        rings = []; islands = []; clouds = [];
        P = { x: 0, y: 10, vx: 0, vy: 0, z: 0, roll: 0, pitch: 0 };
        pathX = 0; pathY = 10; nextRingZ = -40; nextIslandZ = -60;
        energy = 1; combo = 0; time = 0; dead = 0; speed = 30; passed = 0; msg = 0;
        for (let i = 0; i < 8; i++) { addRing(nextRingZ); nextRingZ -= rand(26, 34); }
        while (nextIslandZ > -300) { addIsland(nextIslandZ); nextIslandZ -= rand(18, 32); }
        for (let i = 0; i < 12; i++) addCloud(-i * 30);
        glider.visible = true;
        api.setScore(0); api.setInfo('');
      },
      resize() { g.resize(); },
      update(dt) {
        time += dt;
        if (dead) {
          dead -= dt;
          glider.rotation.z += dt * 8; P.y -= dt * 12; glider.position.y = Math.max(-1, P.y);
          if (dead <= 0) api.over();
          return;
        }
        const ax = api.axis();
        P.vx += (ax.x * 26 - P.vx) * Math.min(1, dt * 4);
        P.vy += (-ax.y * 18 - P.vy) * Math.min(1, dt * 4);
        P.x = clamp(P.x + P.vx * dt, -45, 45);
        P.y = clamp(P.y + P.vy * dt, 0, 34);
        speed = Math.min(62 * api.dm, (30 + time * 0.55 + combo * 0.6) * (0.85 + api.dm * 0.15));
        P.z -= speed * dt;
        energy -= dt * (0.055 + time * 0.0004) * api.dm;

        glider.position.set(P.x, P.y, P.z);
        glider.rotation.z += (-P.vx * 0.035 - glider.rotation.z) * Math.min(1, dt * 6);
        glider.rotation.x += (P.vy * 0.025 - glider.rotation.x) * Math.min(1, dt * 6);

        // Rings
        for (const r of rings) {
          if (r.done || r.mesh.position.z < P.z) continue;
          r.mesh.rotation.z += dt;
          if (P.z <= r.mesh.position.z + 0.5) {
            r.done = true;
            const d = Math.hypot(P.x - r.mesh.position.x, P.y - r.mesh.position.y);
            if (d < 2.6) {
              combo++; passed++;
              energy = Math.min(1, energy + 0.22);
              const pts = 10 * Math.min(10, combo);
              api.addScore(pts);
              api.sfx.click();
              r.mesh.material = r.mesh.material.clone(); r.mesh.material.emissive.setHex(0xffffff);
              msg = 0.8;
              if (combo % 10 === 0) api.toast(`Combo x${combo}!`, 900);
            } else { combo = 0; }
          }
        }
        // Islands & sea
        for (const is of islands) {
          const p = is.mesh.position;
          if (Math.abs(p.z - P.z) < is.r && Math.hypot(p.x - P.x, p.z - P.z) < is.r + 0.8 && P.y < is.h + 1) { dead = 1.2; }
        }
        if (P.y <= 0.6 || energy <= 0) dead = 1.2;
        if (dead) { api.shake(12); api.vibrate([90]); api.sfx.hit(); }

        // Recycle world ahead of the glider.
        while (nextRingZ > P.z - 260) { addRing(nextRingZ); nextRingZ -= rand(24, 34) + speed * 0.1; }
        while (nextIslandZ > P.z - 300) { addIsland(nextIslandZ); nextIslandZ -= rand(14, 30); }
        for (const list of [rings, islands, clouds]) {
          for (const o of list) if (o.mesh.position.z > P.z + 30) { scene.remove(o.mesh); o.gone = true; o.mesh.traverse((m) => { if (m.geometry && m.geometry !== ringGeo && m.geometry !== cloudGeo) m.geometry.dispose(); if (m.material && m.material !== ringMat && m.material !== cloudMat && m.material !== islandMat && m.material !== grassMat) m.material.dispose(); }); }
        }
        rings = rings.filter((o) => !o.gone); islands = islands.filter((o) => !o.gone); clouds = clouds.filter((o) => !o.gone);
        while (clouds.length < 12) addCloud(P.z - 300 + rand(-20, 20));

        // Ocean follows, with rolling waves.
        ocean.position.set(Math.round(P.x / 8) * 8, 0, Math.round(P.z / 8) * 8);
        const pos = oceanGeo.attributes.position.array;
        for (let i = 0; i < pos.length; i += 3) {
          const wx = base[i] + ocean.position.x, wz = base[i + 2] + ocean.position.z;
          pos[i + 1] = Math.sin(wx * 0.08 + time * 1.4) * 0.6 + Math.cos(wz * 0.06 + time) * 0.6;
        }
        oceanGeo.attributes.position.needsUpdate = true;
        oceanGeo.computeVertexNormals();

        sunDisc.position.set(P.x - 60, 24, P.z - 360);
        api.setInfo(`${passed} 💍 · x${combo}`);
        msg = Math.max(0, msg - dt);
      },
      render(ctx) {
        camera.position.set(P.x * 0.85, P.y + 4.2, P.z + 11);
        camera.lookAt(P.x, P.y + 1, P.z - 12);
        renderer.render(scene, camera);
        clear2D(ctx, api);
        // Energy bar
        const w = Math.min(260, api.w - 40), x = (api.w - w) / 2, y = api.safe.top + 14;
        ctx.fillStyle = 'rgba(0,0,0,.45)'; roundRect(ctx, x, y, w, 12, 6); ctx.fill();
        ctx.fillStyle = energy > 0.3 ? GOLD_HI : '#ff5252';
        roundRect(ctx, x, y, Math.max(12, w * clamp(energy, 0, 1)), 12, 6); ctx.fill();
        ctx.font = '600 11px Orbitron, Cairo, sans-serif'; ctx.textAlign = 'center'; ctx.fillStyle = '#fff';
        ctx.fillText('⚡', x - 12, y + 10);
        if (time < 3.5) {
          ctx.globalAlpha = Math.min(1, 3.5 - time);
          ctx.font = '700 17px Orbitron, Cairo, sans-serif';
          ctx.fillStyle = '#000'; ctx.fillText(api.t('glider.hint'), api.w / 2 + 1, api.h * 0.32 + 1);
          ctx.fillStyle = '#fff'; ctx.fillText(api.t('glider.hint'), api.w / 2, api.h * 0.32);
          ctx.globalAlpha = 1;
        }
      },
      destroy() { clearWorld(); g.dispose(); },
    };
  },
};
