// Orbit Hop — you circle a planet; tap to fling yourself off on a tangent and get caught by the
// next planet's gravity. Climb as high as you can through the galaxy.
import { GOLD_HI, Particles, Floaters, rand, randInt, pick } from './util.js';

const PALETTES = [
  ['#ff8a65', '#bf360c'], ['#4fc3f7', '#01579b'], ['#aed581', '#33691e'], ['#ce93d8', '#4a148c'],
  ['#ffd54f', '#e65100'], ['#80cbc4', '#004d40'], ['#f48fb1', '#880e4f'],
];

export default {
  create(api) {
    let planets, P, camY, camTarget, stars, bg, time, hops, dead, trail, starCount, scale;
    const parts = new Particles();
    const floats = new Floaters();

    const W = () => api.w / scale;
    function layout() { scale = Math.min(1.4, Math.max(0.65, Math.min(api.w / 480, api.h / 800))); }

    function addPlanet(y) {
      const last = planets[planets.length - 1];
      const r = rand(22, 38) * (hops > 25 ? 0.85 : 1);
      const margin = r + 60;
      let x = rand(margin, W() - margin);
      if (last && Math.abs(x - last.x) < 60) x = x < W() / 2 ? x + 90 : x - 90;
      const moving = planets.length > 6 && Math.random() < Math.min(0.5, 0.1 + planets.length * 0.015);
      const p = {
        x, y, r, orbit: r + rand(34, 46), col: pick(PALETTES), ring: Math.random() < 0.35,
        spin: (Math.random() < 0.5 ? -1 : 1) * rand(1.6, 2.4) * (1 + Math.min(0.8, planets.length * 0.02)) * api.dm,
        move: moving ? { amp: rand(40, Math.max(60, W() / 2 - margin)), speed: rand(0.6, 1.3), base: W() / 2, ph: rand(0, 6) } : null,
        id: planets.length,
      };
      if (p.move) p.x = p.move.base;
      planets.push(p);
      // A few collectible stars between planets.
      if (last && Math.random() < 0.7) {
        const n = randInt(1, 3);
        for (let i = 1; i <= n; i++) {
          const k = i / (n + 1);
          stars.push({ x: last.x + (p.x - last.x) * k + rand(-30, 30), y: last.y + (p.y - last.y) * k, got: false });
        }
      }
    }

    function capture(p) {
      P.on = p; P.angle = Math.atan2(P.y - p.y, P.x - p.x);
      // Orbit direction follows the incoming velocity so captures feel natural.
      const cross = (P.x - p.x) * P.vy - (P.y - p.y) * P.vx;
      p.spin = Math.abs(p.spin) * (cross >= 0 ? 1 : -1);
      if (p.id > P.best) {
        const gained = p.id - P.best;
        P.best = p.id; hops += gained;
        api.addScore(10 * gained * (gained > 1 ? 2 : 1));
        if (gained > 1) { api.toast(api.t('orbit.skip', { n: gained }), 900); }
        floats.add(p.x, p.y - p.orbit - 10, `+${10 * gained * (gained > 1 ? 2 : 1)}`);
        api.sfx.click();
        api.setInfo(`🪐 ${hops} · ⭐ ${starCount}`);
      }
      parts.burst(P.x, P.y, p.col[0], 10, 100, 0.4);
    }

    function launch() {
      if (!P.on || dead) return;
      const p = P.on;
      const sp = p.spin * p.orbit;
      P.vx = -Math.sin(P.angle) * sp; P.vy = Math.cos(P.angle) * sp;
      const boost = 430 / Math.max(1, Math.hypot(P.vx, P.vy));
      P.vx *= boost; P.vy *= boost;
      P.on = null; P.free = 0;
      P.leftId = p.id;
      api.sfx.start();
    }

    return {
      reset() {
        layout();
        planets = []; stars = []; trail = []; hops = 0; time = 0; dead = 0; starCount = 0;
        const H = api.h / scale;
        planets.push({ x: W() / 2, y: H * 0.72, r: 34, orbit: 78, col: PALETTES[1], ring: true, spin: 1.8, move: null, id: 0 });
        for (let i = 1; i < 8; i++) addPlanet(planets[i - 1].y - rand(190, 240));
        P = { x: 0, y: 0, vx: 0, vy: 0, on: planets[0], angle: -Math.PI / 2, best: 0, free: 0, leftId: -1 };
        camY = camTarget = planets[0].y - H * 0.7;
        bg = Array.from({ length: 90 }, () => ({ x: Math.random(), y: Math.random(), s: Math.random() * 1.8 + 0.3, d: Math.random() * 0.5 + 0.1 }));
        parts.clear(); floats.clear();
        api.setScore(0); api.setInfo('🪐 0 · ⭐ 0');
      },
      resize() { layout(); },
      onPress(a) { if (a === 'action' || a === 'up') launch(); },
      onPointer(type) { if (type === 'down') launch(); },
      update(dt) {
        time += dt;
        parts.update(dt); floats.update(dt);
        const H = api.h / scale;
        for (const p of planets) if (p.move) p.x = p.move.base + Math.sin(time * p.move.speed + p.move.ph) * p.move.amp;

        if (dead) { dead -= dt; P.x += P.vx * dt; P.y += P.vy * dt; if (dead <= 0) api.over(); return; }

        if (P.on) {
          const p = P.on;
          P.angle += p.spin * dt;
          P.x = p.x + Math.cos(P.angle) * p.orbit;
          P.y = p.y + Math.sin(P.angle) * p.orbit;
          P.vx = P.vy = 0;
        } else {
          P.free += dt;
          // Gentle gravity from nearby planets bends the flight path.
          for (const p of planets) {
            const dx = p.x - P.x, dy = p.y - P.y, d2 = dx * dx + dy * dy, d = Math.sqrt(d2);
            if (d < p.orbit * 2.6) { const f = 90000 / Math.max(d2, 400); P.vx += (dx / d) * f * dt; P.vy += (dy / d) * f * dt; }
          }
          P.x += P.vx * dt; P.y += P.vy * dt;
          for (const p of planets) {
            if (p.id === P.leftId && P.free < 0.35) continue;
            const d = Math.hypot(P.x - p.x, P.y - p.y);
            if (d < p.r + 4) { dead = 1; api.shake(10); api.sfx.hit(); api.vibrate([80]); parts.burst(P.x, P.y, '#fff', 20, 200); break; }
            if (d <= p.orbit) { capture(p); break; }
          }
          // Lost in space.
          if (!P.on && !dead && (P.x < -60 || P.x > W() + 60 || P.y > camY + H + 60 || P.y < camY - H * 0.6 || P.free > 4)) {
            dead = 0.8; api.sfx.hit(); api.vibrate([80]);
          }
        }
        // Stars
        for (const s of stars) {
          if (!s.got && Math.hypot(s.x - P.x, s.y - P.y) < 22) {
            s.got = true; starCount++; api.addScore(5);
            parts.burst(s.x, s.y, GOLD_HI, 10, 120, 0.4); floats.add(s.x, s.y, '+5');
            api.setInfo(`🪐 ${hops} · ⭐ ${starCount}`);
          }
        }
        trail.push({ x: P.x, y: P.y });
        if (trail.length > 26) trail.shift();

        // Camera follows the highest reached planet.
        const anchor = P.on ? P.on.y : Math.min(P.y, planets[P.best].y);
        camTarget = Math.min(camTarget, anchor - H * 0.68);
        camY += (camTarget - camY) * Math.min(1, dt * 3);
        while (planets[planets.length - 1].y > camY - H) addPlanet(planets[planets.length - 1].y - rand(180, 250) - Math.min(60, hops * 1.5));
        stars = stars.filter((s) => !s.got && s.y < camY + H + 100);
      },
      render(ctx) {
        const w = api.w, h = api.h;
        const g = ctx.createLinearGradient(0, 0, 0, h);
        const k = Math.min(1, hops / 60);
        g.addColorStop(0, `hsl(${250 + k * 60}, 60%, 8%)`); g.addColorStop(1, `hsl(${230 + k * 60}, 55%, 14%)`);
        ctx.fillStyle = g; ctx.fillRect(-20, -20, w + 40, h + 40);
        for (const s of bg) {
          const y = ((s.y * h - camY * scale * s.d) % h + h) % h;
          ctx.globalAlpha = 0.3 + 0.7 * Math.abs(Math.sin(time * s.s + s.x * 30));
          ctx.fillStyle = '#fff'; ctx.fillRect(s.x * w, y, s.s, s.s);
        }
        ctx.globalAlpha = 1;

        ctx.save();
        ctx.scale(scale, scale);
        ctx.translate(0, -camY);
        // Orbits & planets
        for (const p of planets) {
          if (p.y < camY - 200 || p.y > camY + h / scale + 200) continue;
          ctx.setLineDash([4, 8]);
          ctx.strokeStyle = P.on === p ? 'rgba(243,211,107,.5)' : 'rgba(255,255,255,.14)';
          ctx.lineWidth = 1.5;
          ctx.beginPath(); ctx.arc(p.x, p.y, p.orbit, 0, Math.PI * 2); ctx.stroke();
          ctx.setLineDash([]);
          const pg = ctx.createRadialGradient(p.x - p.r * 0.4, p.y - p.r * 0.4, p.r * 0.1, p.x, p.y, p.r);
          pg.addColorStop(0, p.col[0]); pg.addColorStop(1, p.col[1]);
          ctx.save(); ctx.shadowColor = p.col[0]; ctx.shadowBlur = 24;
          ctx.fillStyle = pg; ctx.beginPath(); ctx.arc(p.x, p.y, p.r, 0, Math.PI * 2); ctx.fill();
          ctx.restore();
          if (p.ring) {
            ctx.strokeStyle = 'rgba(255,255,255,.45)'; ctx.lineWidth = 3;
            ctx.beginPath(); ctx.ellipse(p.x, p.y, p.r * 1.6, p.r * 0.38, -0.35, 0, Math.PI * 2); ctx.stroke();
          }
          ctx.fillStyle = 'rgba(0,0,0,.15)';
          ctx.beginPath(); ctx.arc(p.x + p.r * 0.3, p.y + p.r * 0.2, p.r * 0.22, 0, Math.PI * 2); ctx.fill();
        }
        // Collectible stars
        for (const s of stars) {
          ctx.save(); ctx.translate(s.x, s.y); ctx.rotate(time * 2);
          ctx.fillStyle = GOLD_HI; ctx.shadowColor = GOLD_HI; ctx.shadowBlur = 10;
          ctx.beginPath();
          for (let i = 0; i < 10; i++) { const rr = i % 2 ? 4 : 9; const a = (i / 10) * Math.PI * 2; ctx.lineTo(Math.cos(a) * rr, Math.sin(a) * rr); }
          ctx.closePath(); ctx.fill(); ctx.restore();
        }
        // Trail + ship
        trail.forEach((t, i) => { ctx.globalAlpha = i / trail.length * 0.6; ctx.fillStyle = '#80d8ff'; ctx.beginPath(); ctx.arc(t.x, t.y, 2 + i / trail.length * 4, 0, 7); ctx.fill(); });
        ctx.globalAlpha = 1;
        if (!dead || dead > 0.5) {
          ctx.save(); ctx.shadowColor = '#fff'; ctx.shadowBlur = 18;
          ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(P.x, P.y, 8, 0, 7); ctx.fill();
          ctx.fillStyle = GOLD_HI; ctx.beginPath(); ctx.arc(P.x, P.y, 4, 0, 7); ctx.fill();
          ctx.restore();
        }
        parts.render(ctx); floats.render(ctx);
        ctx.restore();
        if (time < 3 && hops === 0) {
          ctx.globalAlpha = Math.min(1, 3 - time);
          ctx.font = '700 16px Orbitron, Cairo, sans-serif'; ctx.textAlign = 'center'; ctx.fillStyle = '#fff';
          ctx.fillText(api.t(api.touch ? 'orbit.tap' : 'orbit.space'), w / 2, h * 0.3);
          ctx.globalAlpha = 1;
        }
      },
    };
  },
};
