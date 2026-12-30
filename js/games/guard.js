// Planet Guard (3D) — meteors rain in from deep space. Tap/click them to fire your planet's laser.
// Space (or the action button) auto-targets the closest threat. Big rocks split; golden comets heal.
import { create3D, clear2D } from './three-util.js';
import { GOLD_HI, rand } from './util.js';

const PLANET_R = 4;

function planetTexture(THREE) {
  const c = document.createElement('canvas'); c.width = 512; c.height = 256;
  const g = c.getContext('2d');
  const sea = g.createLinearGradient(0, 0, 0, 256); sea.addColorStop(0, '#1f5f9e'); sea.addColorStop(0.5, '#2c86c9'); sea.addColorStop(1, '#1f5f9e');
  g.fillStyle = sea; g.fillRect(0, 0, 512, 256);
  for (let i = 0; i < 26; i++) {
    const x = Math.random() * 512, y = 40 + Math.random() * 176, r = 10 + Math.random() * 40;
    g.fillStyle = Math.random() < 0.7 ? '#4f9a4a' : '#c2a56b';
    g.beginPath();
    for (let k = 0; k < 9; k++) { const a = (k / 9) * Math.PI * 2, rr = r * (0.6 + Math.random() * 0.5); g.lineTo(x + Math.cos(a) * rr * 1.4, y + Math.sin(a) * rr * 0.7); }
    g.fill();
  }
  g.fillStyle = 'rgba(255,255,255,.9)'; g.fillRect(0, 0, 512, 14); g.fillRect(0, 242, 512, 14);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t;
}

export default {
  create(api) {
    const g = create3D(api, { fov: 55, far: 300 });
    const { THREE, scene, camera, renderer } = g;
    scene.background = new THREE.Color(0x030212);
    scene.add(new THREE.AmbientLight(0x8899ff, 0.35));
    const sunL = new THREE.DirectionalLight(0xfff2dd, 3); sunL.position.set(-20, 12, 18); scene.add(sunL);

    // Stars
    const starGeo = new THREE.BufferGeometry();
    const sp = new Float32Array(1800 * 3);
    for (let i = 0; i < 1800; i++) { const v = new THREE.Vector3().randomDirection().multiplyScalar(rand(90, 160)); sp.set([v.x, v.y, v.z], i * 3); }
    starGeo.setAttribute('position', new THREE.BufferAttribute(sp, 3));
    scene.add(new THREE.Points(starGeo, new THREE.PointsMaterial({ color: 0xffffff, size: 0.5, sizeAttenuation: true })));

    // Planet + atmosphere + shield
    const planet = new THREE.Mesh(new THREE.SphereGeometry(PLANET_R, 48, 32), new THREE.MeshStandardMaterial({ map: planetTexture(THREE), roughness: 0.8 }));
    scene.add(planet);
    const atmo = new THREE.Mesh(new THREE.SphereGeometry(PLANET_R * 1.18, 48, 32), new THREE.MeshBasicMaterial({ color: 0x4fc3f7, transparent: true, opacity: 0.22, side: THREE.BackSide, blending: THREE.AdditiveBlending, depthWrite: false, toneMapped: false }));
    scene.add(atmo);
    const ring = new THREE.Mesh(new THREE.TorusGeometry(PLANET_R * 1.9, 0.05, 8, 120), new THREE.MeshBasicMaterial({ color: 0xd4af37, transparent: true, opacity: 0.6 }));
    ring.rotation.x = Math.PI / 2.4;
    scene.add(ring);
    const turret = new THREE.Mesh(new THREE.OctahedronGeometry(0.35), new THREE.MeshStandardMaterial({ color: 0xffd54a, emissive: 0xffa000, emissiveIntensity: 1 }));
    scene.add(turret);

    const rockGeo = new THREE.DodecahedronGeometry(1, 0);
    const rockMat = new THREE.MeshStandardMaterial({ color: 0x8d6e63, flatShading: true, roughness: 1, emissive: 0x3e1a00 });
    const cometMat = new THREE.MeshStandardMaterial({ color: 0xffd54a, emissive: 0xffb300, emissiveIntensity: 1.2, flatShading: true });
    const trailMat = new THREE.MeshBasicMaterial({ color: 0xff7043, transparent: true, opacity: 0.5, blending: THREE.AdditiveBlending, depthWrite: false });
    const trailGeo = new THREE.ConeGeometry(0.9, 4, 10, 1, true); trailGeo.translate(0, -2, 0); trailGeo.rotateX(Math.PI / 2);
    const laserMat = new THREE.LineBasicMaterial({ color: 0x80d8ff, transparent: true });
    const sparkGeo = new THREE.BufferGeometry();
    const SPARKS = 600;
    const sparkPos = new Float32Array(SPARKS * 3), sparkVel = new Float32Array(SPARKS * 3), sparkLife = new Float32Array(SPARKS);
    sparkGeo.setAttribute('position', new THREE.BufferAttribute(sparkPos, 3));
    const sparks = new THREE.Points(sparkGeo, new THREE.PointsMaterial({ color: 0xffcc80, size: 0.28, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false }));
    scene.add(sparks);
    let sparkHead = 0;

    const ray = new THREE.Raycaster();
    const ndc = new THREE.Vector2();
    const tmp = new THREE.Vector3();

    let meteors, lasers, hp, wave, toSpawn, spawnT, time, combo, comboT, cd, dead, banner, aim, flash;

    function burst(p, n, speed) {
      for (let i = 0; i < n; i++) {
        const k = sparkHead++ % SPARKS;
        const v = tmp.randomDirection().multiplyScalar(rand(0.3, 1) * speed);
        sparkPos.set([p.x, p.y, p.z], k * 3); sparkVel.set([v.x, v.y, v.z], k * 3); sparkLife[k] = rand(0.4, 0.9);
      }
    }

    function spawnMeteor(kind = Math.random() < Math.min(0.35, wave * 0.04) ? 'big' : 'small', from) {
      const dir = from ? from.clone() : new THREE.Vector3(rand(-1, 1), rand(-0.8, 0.8), rand(0.15, 1)).normalize();
      const pos = from ? from.clone() : dir.clone().multiplyScalar(rand(36, 46));
      const size = kind === 'big' ? 1.5 : kind === 'comet' ? 0.7 : rand(0.6, 0.9);
      const m = new THREE.Mesh(rockGeo, kind === 'comet' ? cometMat : rockMat);
      m.scale.setScalar(size); m.position.copy(pos);
      const trail = new THREE.Mesh(trailGeo, trailMat);
      trail.scale.setScalar(size * 0.8);
      scene.add(m, trail);
      const speed = (kind === 'big' ? 2.6 : kind === 'comet' ? 6 : 3.6) * (1 + wave * 0.07) * api.dm;
      const vel = pos.clone().negate().normalize().multiplyScalar(speed);
      meteors.push({ m, trail, kind, size, vel, spin: tmp.randomDirection().clone().multiplyScalar(rand(1, 3)), hp: kind === 'big' ? 2 : 1 });
    }

    function removeMeteor(mt) { scene.remove(mt.m, mt.trail); mt.dead = true; }

    function fireAt(mt) {
      const start = turret.position.clone();
      const line = new THREE.Line(new THREE.BufferGeometry().setFromPoints([start, mt.m.position.clone()]), laserMat.clone());
      scene.add(line); lasers.push({ line, life: 0.12 });
      api.sfx.click();
      mt.hp--;
      if (mt.hp > 0) { burst(mt.m.position, 12, 6); mt.vel.multiplyScalar(0.7); return; }
      removeMeteor(mt);
      burst(mt.m.position, mt.kind === 'big' ? 50 : 26, mt.kind === 'big' ? 10 : 7);
      comboT = 1.2; combo = Math.min(8, combo + 1);
      const base = mt.kind === 'big' ? 25 : mt.kind === 'comet' ? 100 : 10;
      api.addScore(base * combo);
      if (mt.kind === 'comet') { hp = Math.min(5, hp + 1); api.toast(api.t('guard.heal'), 900); api.sfx.win(); }
      if (mt.kind === 'big') for (let i = 0; i < 2; i++) spawnMeteor('small', mt.m.position.clone().add(tmp.randomDirection().multiplyScalar(1.4)));
      info();
    }

    function info() { api.setInfo(`${api.t('guard.wave', { n: wave })} · ${'❤'.repeat(Math.max(0, hp))}${combo > 1 ? ` · x${combo}` : ''}`); }

    function startWave() {
      wave++; toSpawn = 5 + wave * 3; spawnT = 1;
      banner = { text: api.t('guard.wave', { n: wave }), t: 1.6 };
      if (wave > 1) api.addScore(50 * (wave - 1));
      info();
    }

    function targetAt(x, y) {
      ndc.set((x / api.w) * 2 - 1, -(y / api.h) * 2 + 1);
      ray.setFromCamera(ndc, camera);
      let best = null, bestD = Infinity;
      for (const mt of meteors) {
        if (mt.dead) continue;
        const d = ray.ray.distanceToPoint(mt.m.position);
        const reach = mt.size * 1.7 + 0.6; // generous hitbox, friendly on touch
        if (d < reach) { const z = camera.position.distanceTo(mt.m.position); if (z < bestD) { bestD = z; best = mt; } }
      }
      return best;
    }

    return {
      reset() {
        for (const mt of meteors || []) removeMeteor(mt);
        for (const l of lasers || []) scene.remove(l.line);
        meteors = []; lasers = []; hp = ({ easy: 7, normal: 5, hard: 3 }[api.difficulty] ?? 5); wave = 0; time = 0; combo = 1; comboT = 0; cd = 0; dead = 0; flash = 0; aim = null;
        sparkLife.fill(0);
        api.setScore(0);
        startWave();
      },
      resize() { g.resize(); },
      onPointer(type, x, y) {
        if (type === 'move') aim = { x, y };
        if (type !== 'down' || dead) return;
        aim = { x, y };
        const mt = targetAt(x, y);
        if (mt && cd <= 0) { fireAt(mt); cd = 0.08; }
      },
      onPress(a) {
        if (a !== 'action' || dead || cd > 0) return;
        // Auto-target: the meteor closest to the planet.
        let best = null;
        for (const mt of meteors) if (!mt.dead && (!best || mt.m.position.lengthSq() < best.m.position.lengthSq())) best = mt;
        if (best) { fireAt(best); cd = 0.22; }
      },
      update(dt) {
        time += dt; cd = Math.max(0, cd - dt); flash = Math.max(0, flash - dt * 2);
        comboT -= dt; if (comboT <= 0 && combo > 1) { combo = 1; info(); }
        if (api.held('action') && cd <= 0 && !dead) this.onPress('action');
        if (banner) { banner.t -= dt; if (banner.t <= 0) banner = null; }

        planet.rotation.y += dt * 0.15;
        ring.rotation.z += dt * 0.3;
        const ta = time * 0.8;
        turret.position.set(Math.cos(ta) * PLANET_R * 1.25, Math.sin(ta * 0.7) * 1.2, Math.sin(ta) * PLANET_R * 1.25 + 1);
        turret.rotation.y += dt * 3;

        if (dead) { dead -= dt; planet.scale.multiplyScalar(1 - dt * 0.6); if (dead <= 0) api.over(); }
        else {
          if (toSpawn > 0) {
            spawnT -= dt;
            if (spawnT <= 0) {
              spawnMeteor(Math.random() < 0.05 ? 'comet' : undefined); toSpawn--;
              spawnT = (Math.max(0.28, 1.25 - wave * 0.08) * rand(0.6, 1.3)) / api.dm;
            }
          } else if (!meteors.length && !banner) startWave();
        }

        for (const mt of meteors) {
          if (mt.dead) continue;
          mt.m.position.addScaledVector(mt.vel, dt);
          mt.m.rotation.x += mt.spin.x * dt; mt.m.rotation.y += mt.spin.y * dt;
          mt.trail.position.copy(mt.m.position);
          mt.trail.lookAt(tmp.copy(mt.m.position).sub(mt.vel));
          mt.trail.material.opacity = 0.35 + Math.random() * 0.2;
          if (mt.m.position.length() < PLANET_R + mt.size * 0.6 && !dead) {
            removeMeteor(mt); burst(mt.m.position, 40, 8);
            if (mt.kind !== 'comet') {
              hp--; flash = 1; combo = 1; api.shake(14); api.vibrate([90]); api.sfx.hit(); info();
              if (hp <= 0) { dead = 1.6; burst(planet.position, 200, 14); }
            }
          }
        }
        meteors = meteors.filter((mt) => !mt.dead);
        for (const l of lasers) { l.life -= dt; l.line.material.opacity = Math.max(0, l.life / 0.12); if (l.life <= 0) { scene.remove(l.line); l.line.geometry.dispose(); l.line.material.dispose(); } }
        lasers = lasers.filter((l) => l.life > 0);
        for (let i = 0; i < SPARKS; i++) {
          if (sparkLife[i] <= 0) { sparkPos[i * 3 + 1] = 9999; continue; }
          sparkLife[i] -= dt;
          for (let k = 0; k < 3; k++) { sparkPos[i * 3 + k] += sparkVel[i * 3 + k] * dt; sparkVel[i * 3 + k] *= 0.96; }
        }
        sparkGeo.attributes.position.needsUpdate = true;
        atmo.material.color.setHSL(flash > 0 ? 0 : 0.55, 0.9, 0.6);
        atmo.material.opacity = 0.22 + flash * 0.4;
      },
      render(ctx) {
        const portrait = api.h > api.w;
        camera.position.set(Math.sin(time * 0.1) * 3, 4 + Math.sin(time * 0.13) * 1.5, portrait ? 34 : 24);
        camera.lookAt(0, 0, 0);
        renderer.render(scene, camera);
        clear2D(ctx, api);
        if (aim && !api.touch) {
          ctx.strokeStyle = 'rgba(128,216,255,.9)'; ctx.lineWidth = 2;
          ctx.beginPath(); ctx.arc(aim.x, aim.y, 14, 0, Math.PI * 2); ctx.moveTo(aim.x - 22, aim.y); ctx.lineTo(aim.x - 8, aim.y); ctx.moveTo(aim.x + 8, aim.y); ctx.lineTo(aim.x + 22, aim.y); ctx.moveTo(aim.x, aim.y - 22); ctx.lineTo(aim.x, aim.y - 8); ctx.moveTo(aim.x, aim.y + 8); ctx.lineTo(aim.x, aim.y + 22); ctx.stroke();
        }
        if (flash > 0) { ctx.fillStyle = `rgba(255,40,40,${flash * 0.25})`; ctx.fillRect(0, 0, api.w, api.h); }
        if (banner) {
          ctx.globalAlpha = Math.min(1, banner.t * 2);
          ctx.font = `800 ${Math.min(42, api.w / 11)}px Cinzel, Cairo, serif`; ctx.textAlign = 'center';
          ctx.fillStyle = GOLD_HI; ctx.fillText(banner.text, api.w / 2, Math.max(api.h * 0.24, 140));
          ctx.globalAlpha = 1;
        }
        if (time < 4 && wave === 1) {
          ctx.globalAlpha = Math.min(1, 4 - time); ctx.font = '600 15px Orbitron, Cairo, sans-serif'; ctx.textAlign = 'center'; ctx.fillStyle = '#fff';
          ctx.fillText(api.t(api.touch ? 'guard.tap' : 'guard.click'), api.w / 2, Math.max(api.h * 0.32, 176));
          ctx.globalAlpha = 1;
        }
      },
      destroy() { g.dispose(); },
    };
  },
};
