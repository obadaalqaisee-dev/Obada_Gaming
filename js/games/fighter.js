// Shadow Fighter — top-down arena survival. Swing your sword at waves of shadow creatures.
import { GOLD, GOLD_HI, Particles, Floaters, clamp, rand, pick } from './util.js';

const TYPES = {
  grunt:  { r: 14, speed: 85,  hp: 1, pts: 10, color: '#3a2350', eye: '#ff3b3b' },
  runner: { r: 10, speed: 165, hp: 1, pts: 15, color: '#24324f', eye: '#40c4ff' },
  brute:  { r: 24, speed: 55,  hp: 4, pts: 40, color: '#1d1d1d', eye: '#ff9100' },
  boss:   { r: 40, speed: 48,  hp: 22, pts: 300, color: '#120818', eye: '#ff1744' },
};
const SWING_TIME = 0.18, SWING_CD = 0.32, SWING_R = 74, SWING_ARC = Math.PI * 0.75;

export default {
  create(api) {
    let A, P, enemies, hearts, wave, waveLeft, spawnT, banner, combo, comboT, time;
    const parts = new Particles();
    const floats = new Floaters();

    function layout() {
      const s = api.safe;
      A = { x: s.left + 4, y: s.top, w: api.w - s.left - s.right - 8, h: api.h - s.top - s.bottom };
    }

    function info() { api.setInfo(`${api.t('fighter.wave', { n: wave })} · ${'❤'.repeat(P.hp)}${combo > 1 ? ` · x${combo}` : ''}`); }

    function startWave() {
      wave++;
      const boss = wave % 5 === 0;
      waveLeft = boss ? 1 + wave : 4 + wave * 2;
      spawnT = 1.2;
      banner = { text: boss ? api.t('fighter.boss') : api.t('fighter.wave', { n: wave }), t: 1.8 };
      if (boss) spawn('boss');
      api.sfx.start();
      info();
    }

    function spawn(kind) {
      const T = TYPES[kind];
      const side = Math.floor(Math.random() * 4);
      let x, y;
      if (side === 0) { x = rand(A.x, A.x + A.w); y = A.y - T.r; }
      else if (side === 1) { x = A.x + A.w + T.r; y = rand(A.y, A.y + A.h); }
      else if (side === 2) { x = rand(A.x, A.x + A.w); y = A.y + A.h + T.r; }
      else { x = A.x - T.r; y = rand(A.y, A.y + A.h); }
      const scale = 1 + Math.min(0.6, wave * 0.03);
      enemies.push({ kind, ...T, x, y, vx: 0, vy: 0, hp: T.hp + (kind === 'boss' ? wave : 0), max: T.hp + (kind === 'boss' ? wave : 0), speed: T.speed * scale * api.dm, hitT: 0, wob: Math.random() * 6 });
    }

    function swing() {
      if (P.cd > 0) return;
      P.swing = SWING_TIME; P.cd = SWING_CD; P.hitSet = new Set();
      api.sfx.click();
    }

    function hurt() {
      if (P.inv > 0) return;
      P.hp--; P.inv = 1.1;
      combo = 1; comboT = 0;
      api.shake(12); api.vibrate([70]); api.sfx.hit();
      parts.burst(P.x, P.y, '#e53935', 18, 200);
      info();
      if (P.hp <= 0) { P.dead = 0.9; }
    }

    return {
      reset() {
        layout();
        P = { x: A.x + A.w / 2, y: A.y + A.h / 2, r: 15, fx: 1, fy: 0, hp: ({ easy: 7, normal: 5, hard: 3 }[api.difficulty] ?? 5), inv: 0, swing: 0, cd: 0, hitSet: null, dead: 0, step: 0 };
        enemies = []; hearts = []; wave = 0; combo = 1; comboT = 0; time = 0; banner = null;
        parts.clear(); floats.clear();
        api.setScore(0);
        startWave();
      },
      resize() {
        const old = A; layout();
        if (!P || !old) return;
        P.x = A.x + ((P.x - old.x) / old.w) * A.w; P.y = A.y + ((P.y - old.y) / old.h) * A.h;
      },
      onPress(a) { if (a === 'action') swing(); },
      onPointer(type, x, y) {
        // On desktop, clicking the arena swings toward the cursor.
        if (type === 'down' && !api.touch) {
          const dx = x - P.x, dy = y - P.y, l = Math.hypot(dx, dy) || 1;
          P.fx = dx / l; P.fy = dy / l; swing();
        }
      },
      update(dt) {
        time += dt;
        parts.update(dt); floats.update(dt);
        if (banner) { banner.t -= dt; if (banner.t <= 0) banner = null; }
        if (P.dead) { P.dead -= dt; if (P.dead <= 0) api.over(); return; }

        // Player
        const ax = api.axis();
        const mv = Math.hypot(ax.x, ax.y);
        if (mv > 0.1) { P.fx = ax.x / mv; P.fy = ax.y / mv; P.step += dt * 12; }
        P.x = clamp(P.x + ax.x * 230 * dt, A.x + P.r, A.x + A.w - P.r);
        P.y = clamp(P.y + ax.y * 230 * dt, A.y + P.r, A.y + A.h - P.r);
        P.inv = Math.max(0, P.inv - dt); P.cd = Math.max(0, P.cd - dt);
        if (api.held('action') && P.cd <= 0) swing();
        comboT -= dt; if (comboT <= 0 && combo > 1) { combo = 1; info(); }

        // Sword hits
        if (P.swing > 0) {
          P.swing -= dt;
          const facing = Math.atan2(P.fy, P.fx);
          for (const e of enemies) {
            if (P.hitSet.has(e)) continue;
            const dx = e.x - P.x, dy = e.y - P.y, d = Math.hypot(dx, dy);
            if (d > SWING_R + e.r) continue;
            let da = Math.atan2(dy, dx) - facing;
            da = Math.atan2(Math.sin(da), Math.cos(da));
            if (Math.abs(da) > SWING_ARC / 2 && d > e.r + P.r) continue;
            P.hitSet.add(e);
            e.hp--; e.hitT = 0.12;
            const kb = e.kind === 'boss' ? 90 : e.kind === 'brute' ? 200 : 380;
            e.vx += (dx / (d || 1)) * kb; e.vy += (dy / (d || 1)) * kb;
            parts.burst(e.x, e.y, '#b388ff', 8, 150, 0.4);
            if (e.hp <= 0) {
              e.dead = true;
              comboT = 1.6; combo = Math.min(5, combo + 1);
              const pts = e.pts * (combo > 1 ? combo - 1 : 1);
              api.addScore(pts);
              floats.add(e.x, e.y - e.r, `+${pts}`);
              parts.burst(e.x, e.y, '#2a1838', 22, 220, 0.7, 5);
              parts.burst(e.x, e.y, e.eye, 6, 120, 0.5, 3);
              if (e.kind === 'boss') { api.shake(16); api.toast(api.t('fighter.bossDown')); hearts.push({ x: e.x, y: e.y, t: 12 }); }
              else if (Math.random() < 0.07 && P.hp < 5) hearts.push({ x: e.x, y: e.y, t: 9 });
              info();
            } else api.shake(3);
          }
        }

        // Spawning
        if (waveLeft > 0) {
          spawnT -= dt;
          if (spawnT <= 0) {
            const roll = Math.random();
            const kind = wave >= 4 && roll < 0.16 ? 'brute' : wave >= 2 && roll < 0.45 ? 'runner' : 'grunt';
            spawn(kind); waveLeft--;
            spawnT = (Math.max(0.25, 1.1 - wave * 0.06) * rand(0.6, 1.3)) / api.dm;
          }
        } else if (!enemies.length && !banner) {
          api.addScore(50 * wave);
          floats.add(P.x, P.y - 30, `+${50 * wave}`);
          startWave();
        }

        // Enemies
        for (const e of enemies) {
          if (e.dead) continue;
          e.hitT = Math.max(0, e.hitT - dt);
          e.wob += dt * 5;
          const dx = P.x - e.x, dy = P.y - e.y, d = Math.hypot(dx, dy) || 1;
          e.vx += ((dx / d) * e.speed - e.vx) * Math.min(1, dt * 4);
          e.vy += ((dy / d) * e.speed - e.vy) * Math.min(1, dt * 4);
          e.x += e.vx * dt; e.y += e.vy * dt;
          if (d < e.r + P.r - 2) hurt();
        }
        // Soft separation so the horde doesn't stack into one blob.
        for (let i = 0; i < enemies.length; i++) for (let j = i + 1; j < enemies.length; j++) {
          const a = enemies[i], b = enemies[j];
          const dx = b.x - a.x, dy = b.y - a.y, d = Math.hypot(dx, dy), min = a.r + b.r;
          if (d > 0 && d < min) {
            const push = (min - d) / 2;
            a.x -= (dx / d) * push; a.y -= (dy / d) * push; b.x += (dx / d) * push; b.y += (dy / d) * push;
          }
        }
        enemies = enemies.filter((e) => !e.dead);

        // Hearts
        for (const h of hearts) {
          h.t -= dt;
          if (Math.hypot(h.x - P.x, h.y - P.y) < P.r + 14) {
            h.t = 0; P.hp = Math.min(5, P.hp + 1); api.sfx.win(); floats.add(h.x, h.y, '❤', '#ff5252'); info();
          }
        }
        hearts = hearts.filter((h) => h.t > 0);
      },
      render(ctx) {
        // Arena floor
        ctx.fillStyle = '#0c0a10'; ctx.fillRect(-20, -20, api.w + 40, api.h + 40);
        ctx.save();
        ctx.beginPath(); ctx.rect(A.x, A.y, A.w, A.h); ctx.clip();
        const tile = 48;
        for (let x = A.x; x < A.x + A.w; x += tile) for (let y = A.y; y < A.y + A.h; y += tile) {
          ctx.fillStyle = ((x - A.x) / tile + (y - A.y) / tile) % 2 ? '#15121b' : '#121017';
          ctx.fillRect(x, y, tile, tile);
        }
        const vg = ctx.createRadialGradient(P.x, P.y, 40, P.x, P.y, Math.max(A.w, A.h) * 0.7);
        vg.addColorStop(0, 'rgba(212,175,55,.08)'); vg.addColorStop(1, 'rgba(0,0,0,.6)');
        ctx.fillStyle = vg; ctx.fillRect(A.x, A.y, A.w, A.h);

        // Hearts
        ctx.font = '22px sans-serif'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
        for (const h of hearts) { ctx.globalAlpha = h.t < 2 ? 0.4 + 0.6 * Math.abs(Math.sin(time * 8)) : 1; ctx.fillText('❤️', h.x, h.y + Math.sin(time * 4) * 3); }
        ctx.globalAlpha = 1;

        // Enemies
        for (const e of enemies) {
          const s = 1 + Math.sin(e.wob) * 0.06;
          ctx.fillStyle = 'rgba(0,0,0,.35)';
          ctx.beginPath(); ctx.ellipse(e.x, e.y + e.r * 0.8, e.r, e.r * 0.35, 0, 0, Math.PI * 2); ctx.fill();
          ctx.fillStyle = e.hitT > 0 ? '#fff' : e.color;
          ctx.beginPath(); ctx.ellipse(e.x, e.y, e.r * s, e.r / s, 0, 0, Math.PI * 2); ctx.fill();
          ctx.strokeStyle = 'rgba(179,136,255,.35)'; ctx.lineWidth = 2; ctx.stroke();
          const ang = Math.atan2(P.y - e.y, P.x - e.x);
          ctx.save(); ctx.shadowColor = e.eye; ctx.shadowBlur = 10; ctx.fillStyle = e.eye;
          for (const side of [-1, 1]) {
            const ex = e.x + Math.cos(ang) * e.r * 0.35 + Math.cos(ang + Math.PI / 2) * side * e.r * 0.32;
            const ey = e.y + Math.sin(ang) * e.r * 0.35 + Math.sin(ang + Math.PI / 2) * side * e.r * 0.32;
            ctx.beginPath(); ctx.arc(ex, ey, Math.max(2, e.r * 0.13), 0, Math.PI * 2); ctx.fill();
          }
          ctx.restore();
          if (e.max > 1) {
            ctx.fillStyle = '#000'; ctx.fillRect(e.x - e.r, e.y - e.r - 10, e.r * 2, 4);
            ctx.fillStyle = e.kind === 'boss' ? '#ff1744' : '#ff9100'; ctx.fillRect(e.x - e.r, e.y - e.r - 10, (e.r * 2 * e.hp) / e.max, 4);
          }
        }

        // Player
        if (!(P.inv > 0 && Math.floor(P.inv * 14) % 2)) {
          const facing = Math.atan2(P.fy, P.fx);
          ctx.fillStyle = 'rgba(0,0,0,.4)';
          ctx.beginPath(); ctx.ellipse(P.x, P.y + P.r * 0.8, P.r, P.r * 0.35, 0, 0, Math.PI * 2); ctx.fill();
          // sword swing arc
          if (P.swing > 0) {
            const k = 1 - P.swing / SWING_TIME;
            const start = facing - SWING_ARC / 2, cur = start + SWING_ARC * k;
            ctx.save();
            ctx.globalAlpha = 0.55 * (1 - k * 0.5);
            ctx.fillStyle = GOLD_HI;
            ctx.beginPath(); ctx.moveTo(P.x, P.y); ctx.arc(P.x, P.y, SWING_R, start, cur); ctx.closePath(); ctx.fill();
            ctx.restore();
            ctx.strokeStyle = '#fff'; ctx.lineWidth = 4; ctx.lineCap = 'round';
            ctx.beginPath(); ctx.moveTo(P.x + Math.cos(cur) * P.r, P.y + Math.sin(cur) * P.r); ctx.lineTo(P.x + Math.cos(cur) * SWING_R, P.y + Math.sin(cur) * SWING_R); ctx.stroke();
          } else {
            ctx.strokeStyle = '#cfd8dc'; ctx.lineWidth = 3; ctx.lineCap = 'round';
            const sa = facing + 0.9;
            ctx.beginPath(); ctx.moveTo(P.x + Math.cos(sa) * P.r, P.y + Math.sin(sa) * P.r); ctx.lineTo(P.x + Math.cos(sa - 0.5) * (P.r + 26), P.y + Math.sin(sa - 0.5) * (P.r + 26)); ctx.stroke();
          }
          const bob = Math.sin(P.step) * 1.5;
          const g = ctx.createRadialGradient(P.x - 4, P.y - 5 + bob, 2, P.x, P.y + bob, P.r);
          g.addColorStop(0, GOLD_HI); g.addColorStop(1, '#8a6c14');
          ctx.fillStyle = g;
          ctx.beginPath(); ctx.arc(P.x, P.y + bob, P.r, 0, Math.PI * 2); ctx.fill();
          ctx.fillStyle = '#1a1a1a'; // visor
          ctx.beginPath(); ctx.arc(P.x + P.fx * 6, P.y + P.fy * 6 + bob, 6, 0, Math.PI * 2); ctx.fill();
          ctx.fillStyle = GOLD; // crown
          ctx.beginPath();
          const cx = P.x, cy = P.y - P.r + bob;
          ctx.moveTo(cx - 9, cy + 2); ctx.lineTo(cx - 9, cy - 6); ctx.lineTo(cx - 4, cy - 1); ctx.lineTo(cx, cy - 8); ctx.lineTo(cx + 4, cy - 1); ctx.lineTo(cx + 9, cy - 6); ctx.lineTo(cx + 9, cy + 2); ctx.closePath(); ctx.fill();
        }
        parts.render(ctx); floats.render(ctx);
        ctx.restore();

        ctx.strokeStyle = 'rgba(212,175,55,.5)'; ctx.lineWidth = 2; ctx.strokeRect(A.x, A.y, A.w, A.h);

        if (banner) {
          ctx.globalAlpha = Math.min(1, banner.t * 2);
          ctx.font = `800 ${Math.min(44, api.w / 12)}px Cinzel, Cairo, serif`; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
          ctx.fillStyle = '#000'; ctx.fillText(banner.text, api.w / 2 + 2, A.y + A.h * 0.3 + 2);
          ctx.fillStyle = GOLD_HI; ctx.fillText(banner.text, api.w / 2, A.y + A.h * 0.3);
          ctx.globalAlpha = 1;
        }
      },
    };
  },
};
