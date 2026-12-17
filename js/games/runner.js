// Crown Runner — one-button endless runner across night-time castle rooftops.
import { GOLD, GOLD_HI, Particles, Floaters, rand, randInt } from './util.js';

const WORLD_H = 540;
const GRAVITY = 2300;
const JUMP_V = 820;

export default {
  create(api) {
    let scale, viewW, P, plats, coins, spikes, camX, speed, dist, coinCount, time, genX, stars, towers, dead, jumpHeld;
    const parts = new Particles();
    const floats = new Floaters();

    function layout() {
      scale = api.h / WORLD_H;
      viewW = api.w / scale;
    }

    function addPlatform(x, w, y) {
      plats.push({ x, w, y });
      // Spikes and coins on the platform.
      if (w > 380 && Math.random() < Math.min(0.75, 0.25 + dist / 30000)) {
        const sx = x + rand(140, w - 120);
        spikes.push({ x: sx, y, w: randInt(1, dist > 8000 ? 3 : 2) * 26 });
      }
      if (Math.random() < 0.7) {
        const n = randInt(3, 6), cx = x + rand(60, Math.max(70, w - n * 40)), arc = Math.random() < 0.5;
        for (let i = 0; i < n; i++) coins.push({ x: cx + i * 40, y: y - 46 - (arc ? Math.sin((i / (n - 1)) * Math.PI) * 70 : 0), got: false });
      }
    }

    function generate(untilX) {
      while (genX < untilX) {
        const last = plats[plats.length - 1];
        const gap = rand(110, 150 + Math.min(120, speed * 0.18));
        const y = Math.max(300, Math.min(470, last.y + randInt(-1, 1) * rand(40, 85)));
        const w = rand(300, 900);
        const x = last.x + last.w + gap;
        addPlatform(x, w, y);
        genX = x + w;
      }
    }

    function jump() {
      if (dead) return;
      if (P.ground || P.coyote > 0) { P.vy = -JUMP_V; P.ground = false; P.coyote = 0; P.jumps = 1; api.sfx.click(); parts.burst(P.x, P.y, '#888', 6, 80, 0.3); }
      else if (P.jumps < 2) { P.vy = -JUMP_V * 0.88; P.jumps = 2; api.sfx.click(); parts.burst(P.x, P.y - 10, GOLD_HI, 10, 120, 0.4); P.spin = 1; }
      else P.buffer = 0.12; // pressed slightly early: jump on landing
    }

    function die() {
      if (dead) return;
      dead = 1; api.shake(12); api.vibrate([90]); api.sfx.hit();
      parts.burst(P.x, P.y - 20, GOLD, 26, 260, 0.8, 4);
    }

    return {
      reset() {
        layout();
        plats = []; coins = []; spikes = [];
        P = { x: 160, y: 420, vy: 0, ground: true, jumps: 0, coyote: 0, buffer: 0, spin: 0, run: 0 };
        speed = 360 * api.dm; dist = 0; coinCount = 0; time = 0; camX = 0; dead = 0; jumpHeld = false;
        plats.push({ x: -200, w: 1300, y: 420 });
        genX = 1100;
        generate(2600);
        stars = Array.from({ length: 70 }, () => ({ x: Math.random(), y: Math.random() * 0.6, s: Math.random() * 1.6 + 0.4 }));
        towers = Array.from({ length: 14 }, (_, i) => ({ x: i * 160 + rand(-40, 40), h: rand(120, 260), w: rand(50, 90), roof: Math.random() < 0.6 }));
        parts.clear(); floats.clear();
        api.setScore(0);
        api.setInfo(`🪙 0`);
      },
      resize() { layout(); },
      onPress(a) { if (a === 'action' || a === 'up') { jumpHeld = true; jump(); } },
      onPointer(type) { if (type === 'down') { jumpHeld = true; jump(); } if (type === 'up') jumpHeld = false; },
      update(dt) {
        time += dt;
        parts.update(dt, 900); floats.update(dt);
        if (dead) { dead -= dt * 1.2; P.vy += GRAVITY * dt; P.y += P.vy * dt; if (dead <= 0) api.over(); return; }
        if (!api.held('action') && !api.held('up') && jumpHeld && !api.touch) jumpHeld = false;

        speed = Math.min(780 * api.dm, (360 + time * 9) * api.dm);
        const dx = speed * dt;
        P.x += dx; dist += dx; camX = P.x - 160;
        P.run += dt * speed * 0.04;

        // Variable jump height: releasing early cuts the jump short.
        const holding = jumpHeld || api.held('action') || api.held('up');
        P.vy += GRAVITY * dt * (P.vy < 0 && !holding ? 2.2 : 1);
        const prevY = P.y;
        P.y += P.vy * dt;
        P.spin = Math.max(0, P.spin - dt * 3);
        P.coyote = Math.max(0, P.coyote - dt);
        P.buffer = Math.max(0, P.buffer - dt);

        const wasGround = P.ground;
        P.ground = false;
        for (const p of plats) {
          if (P.x + 14 < p.x || P.x - 14 > p.x + p.w) continue;
          if (P.vy >= 0 && prevY <= p.y + 1 && P.y >= p.y) {
            P.y = p.y; P.vy = 0; P.ground = true; P.jumps = 0;
            if (!wasGround) parts.burst(P.x, P.y, '#555', 5, 60, 0.25);
            if (P.buffer > 0) { P.buffer = 0; jump(); }
          } else if (P.y > p.y + 6 && P.x + 14 > p.x && P.x + 14 - dx <= p.x + 1) {
            die(); // ran into the side of a higher rooftop
          }
        }
        if (wasGround && !P.ground && P.vy >= 0) P.coyote = 0.09;

        for (const s of spikes) {
          if (P.x + 11 > s.x && P.x - 11 < s.x + s.w && P.y > s.y - 20 && P.y - 40 < s.y) die();
        }
        for (const c of coins) {
          if (!c.got && Math.abs(c.x - P.x) < 24 && Math.abs(c.y - (P.y - 22)) < 30) {
            c.got = true; coinCount++;
            api.sfx.click();
            parts.burst(c.x, c.y, GOLD_HI, 8, 110, 0.35);
            floats.add(c.x, c.y - 10, '+10');
            api.setInfo(`🪙 ${coinCount}`);
          }
        }
        if (P.y > WORLD_H + 120) { dead = 0.01; api.sfx.hit(); }

        api.setScore(Math.floor(dist / 10) + coinCount * 10);

        // Recycle off-screen objects and extend the world.
        const left = camX - 200;
        plats = plats.filter((p) => p.x + p.w > left);
        coins = coins.filter((c) => c.x > left && !c.got);
        spikes = spikes.filter((s) => s.x + s.w > left);
        generate(camX + viewW + 800);
      },
      render(ctx) {
        const W = api.w, H = api.h;
        // Sky
        const g = ctx.createLinearGradient(0, 0, 0, H);
        g.addColorStop(0, '#0b1026'); g.addColorStop(0.7, '#241b3a'); g.addColorStop(1, '#3a2340');
        ctx.fillStyle = g; ctx.fillRect(-20, -20, W + 40, H + 40);
        for (const s of stars) {
          ctx.globalAlpha = 0.4 + 0.6 * Math.abs(Math.sin(time * s.s + s.x * 20));
          ctx.fillStyle = '#fff';
          ctx.fillRect(((s.x * W - camX * 0.05 * scale) % W + W) % W, s.y * H, s.s, s.s);
        }
        ctx.globalAlpha = 1;
        // Moon
        ctx.save(); ctx.shadowColor = '#fff7d6'; ctx.shadowBlur = 40;
        ctx.fillStyle = '#fff3c4'; ctx.beginPath(); ctx.arc(W * 0.8, H * 0.2, Math.min(W, H) * 0.07, 0, Math.PI * 2); ctx.fill();
        ctx.restore();

        ctx.save();
        ctx.scale(scale, scale);
        // Far castle silhouettes (parallax)
        const span = 160 * towers.length;
        ctx.fillStyle = '#17112a';
        for (const t of towers) {
          let x = ((t.x - camX * 0.3) % span + span) % span - 100;
          for (; x < viewW + 100; x += span) {
            ctx.fillRect(x, WORLD_H - t.h, t.w, t.h);
            if (t.roof) { ctx.beginPath(); ctx.moveTo(x - 6, WORLD_H - t.h); ctx.lineTo(x + t.w / 2, WORLD_H - t.h - 50); ctx.lineTo(x + t.w + 6, WORLD_H - t.h); ctx.fill(); }
            ctx.fillStyle = 'rgba(243,211,107,.25)'; ctx.fillRect(x + t.w / 2 - 4, WORLD_H - t.h + 30, 8, 12); ctx.fillStyle = '#17112a';
          }
        }
        ctx.translate(-camX, 0);
        // Rooftops
        for (const p of plats) {
          ctx.fillStyle = '#0d0a14'; ctx.fillRect(p.x, p.y, p.w, WORLD_H - p.y + 200);
          ctx.fillStyle = '#2b2238'; ctx.fillRect(p.x, p.y, p.w, 10);
          ctx.fillStyle = GOLD; ctx.fillRect(p.x, p.y, p.w, 3);
          ctx.fillStyle = 'rgba(243,211,107,.18)';
          for (let wx = p.x + 40; wx < p.x + p.w - 30; wx += 90) ctx.fillRect(wx, p.y + 40, 14, 20);
        }
        // Spikes
        ctx.fillStyle = '#cfd8dc';
        for (const s of spikes) {
          for (let x = s.x; x < s.x + s.w; x += 26) { ctx.beginPath(); ctx.moveTo(x, s.y); ctx.lineTo(x + 13, s.y - 24); ctx.lineTo(x + 26, s.y); ctx.fill(); }
        }
        // Coins
        for (const c of coins) {
          const w = Math.abs(Math.cos(time * 4 + c.x * 0.01)) * 10 + 2;
          ctx.fillStyle = GOLD_HI;
          ctx.beginPath(); ctx.ellipse(c.x, c.y, w, 12, 0, 0, Math.PI * 2); ctx.fill();
          ctx.strokeStyle = '#8a6c14'; ctx.lineWidth = 2; ctx.stroke();
        }
        // Runner
        {
          ctx.save();
          ctx.translate(P.x, P.y - 22);
          ctx.rotate(P.spin * Math.PI * 2);
          const leg = P.ground ? Math.sin(P.run) * 8 : 4;
          ctx.strokeStyle = '#1a1a1a'; ctx.lineWidth = 6; ctx.lineCap = 'round';
          ctx.beginPath(); ctx.moveTo(-4, 10); ctx.lineTo(-4 - leg, 22); ctx.moveTo(4, 10); ctx.lineTo(4 + leg, 22); ctx.stroke();
          ctx.fillStyle = GOLD; ctx.fillRect(-12, -12, 24, 24);
          ctx.fillStyle = '#7a1212'; ctx.fillRect(-14, -6, 6, 20); // cape
          ctx.fillStyle = '#1a1a1a'; ctx.fillRect(2, -6, 8, 5);   // visor
          ctx.fillStyle = GOLD_HI;
          ctx.beginPath(); ctx.moveTo(-10, -12); ctx.lineTo(-10, -20); ctx.lineTo(-5, -15); ctx.lineTo(0, -22); ctx.lineTo(5, -15); ctx.lineTo(10, -20); ctx.lineTo(10, -12); ctx.fill();
          ctx.restore();
        }
        parts.render(ctx); floats.render(ctx);
        ctx.restore();

        // Distance
        ctx.fillStyle = 'rgba(255,255,255,.7)';
        ctx.font = '600 13px Orbitron, sans-serif'; ctx.textAlign = 'left'; ctx.textBaseline = 'top';
        if (time < 3) {
          ctx.textAlign = 'center'; ctx.font = '600 16px Orbitron, Cairo, sans-serif';
          ctx.globalAlpha = Math.min(1, 3 - time);
          ctx.fillText(api.t(api.touch ? 'runner.tap' : 'runner.space'), W / 2, H * 0.3);
          ctx.globalAlpha = 1;
        }
      },
    };
  },
};
