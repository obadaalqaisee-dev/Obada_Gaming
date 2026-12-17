// Crown Breaker — brick breaker with procedural levels and power-ups.
import { GOLD, GOLD_HI, Particles, Floaters, roundRect, darkBackdrop, clamp, rand, pick } from './util.js';

const COLS = 10;
const HP_COLORS = ['', '#3fa7ff', '#9c6bff', '#ff6b6b'];
const POWERS = {
  W: { color: '#4caf50', key: 'breaker.pWide' },
  M: { color: '#ff9800', key: 'breaker.pMulti' },
  S: { color: '#3fa7ff', key: 'breaker.pSlow' },
  L: { color: '#e53935', key: 'breaker.pLife' },
};

function pattern(level, rows) {
  const kind = level % 5;
  const grid = [];
  for (let r = 0; r < rows; r++) {
    const row = [];
    for (let c = 0; c < COLS; c++) {
      let on = true;
      if (kind === 1) on = (r + c) % 2 === 0;
      else if (kind === 2) on = c >= Math.abs(rows - 1 - r) * 0.8 && c < COLS - Math.abs(rows - 1 - r) * 0.8;
      else if (kind === 3) on = Math.abs(c - 4.5) + Math.abs(r - (rows - 1) / 2) <= rows * 0.75;
      else if (kind === 4) on = c !== 4 && c !== 5 || r % 2 === 0;
      const base = 1 + Math.floor(level / 3);
      const hp = Math.min(3, Math.max(1, base - (r > rows / 2 ? 1 : 0)));
      row.push(on ? hp : 0);
    }
    grid.push(row);
  }
  return grid;
}

export default {
  create(api) {
    let F, paddle, balls, bricks, drops, lives, level, wide, slow, time, clearing, pointerX;
    const parts = new Particles();
    const floats = new Floaters();

    function layout() {
      const s = api.safe;
      const w = Math.min(api.w - s.left - s.right, 680);
      const h = api.h - s.top - Math.max(s.bottom, 16);
      F = { x: (api.w - w) / 2, y: s.top + 4, w, h };
      F.unit = w / 680;
    }

    function speed() { return (430 + level * 22) * api.dm * F.unit * (slow > 0 ? 0.65 : 1); }

    function newBall(stuck = true) {
      return { x: paddle.x, y: paddle.y - 12 * F.unit, vx: 0, vy: 0, r: 7 * F.unit, stuck };
    }

    function buildLevel() {
      const rows = Math.min(9, 5 + Math.floor(level / 2));
      const grid = pattern(level, rows);
      const gap = 4 * F.unit;
      const bw = (F.w - gap * (COLS + 1)) / COLS;
      const bh = 20 * F.unit;
      bricks = [];
      grid.forEach((row, r) => row.forEach((hp, c) => {
        if (hp) bricks.push({ x: F.x + gap + c * (bw + gap), y: F.y + 40 * F.unit + r * (bh + gap), w: bw, h: bh, hp, max: hp });
      }));
      balls = [newBall()];
      drops = [];
      api.toast(api.t('breaker.level', { n: level }));
      info();
    }

    function info() { api.setInfo(`${api.t('breaker.levelShort', { n: level })} · ${'❤'.repeat(Math.max(0, lives))}`); }

    function launch() {
      for (const b of balls) if (b.stuck) {
        b.stuck = false;
        const a = rand(-0.35, 0.35);
        const s = speed();
        b.vx = Math.sin(a) * s; b.vy = -Math.cos(a) * s;
      }
    }

    function hitBrick(br, ball) {
      br.hp--;
      api.sfx.click();
      if (br.hp <= 0) {
        const pts = 10 * br.max;
        api.addScore(pts);
        floats.add(br.x + br.w / 2, br.y, `+${pts}`);
        parts.burst(br.x + br.w / 2, br.y + br.h / 2, HP_COLORS[br.max], 12, 160);
        if (Math.random() < 0.13) drops.push({ x: br.x + br.w / 2, y: br.y + br.h / 2, type: pick(Object.keys(POWERS)) });
      } else {
        parts.burst(ball.x, ball.y, '#fff', 5, 90, 0.3, 2);
      }
    }

    return {
      reset() {
        layout();
        level = 1; lives = ({ easy: 5, normal: 3, hard: 2 }[api.difficulty] ?? 3); wide = 0; slow = 0; time = 0; clearing = 0; pointerX = null;
        paddle = { x: F.x + F.w / 2, y: F.y + F.h - 30 * F.unit, w: 110 * F.unit, h: 14 * F.unit };
        parts.clear(); floats.clear();
        api.setScore(0);
        buildLevel();
      },
      resize() {
        if (!paddle) return layout();
        const old = F; layout();
        const sx = (v) => F.x + ((v - old.x) / old.w) * F.w;
        const sy = (v) => F.y + ((v - old.y) / old.h) * F.h;
        paddle.x = sx(paddle.x); paddle.y = F.y + F.h - 30 * F.unit;
        for (const b of bricks) { b.x = sx(b.x); b.y = sy(b.y); }
        for (const b of balls) { b.x = sx(b.x); b.y = sy(b.y); }
      },
      onPress(a) { if (a === 'action' || a === 'up') launch(); },
      onPointer(type, x) {
        if (type === 'down') { pointerX = x; launch(); }
        else if (type === 'move') pointerX = x;
      },
      update(dt) {
        time += dt;
        parts.update(dt, 300); floats.update(dt);
        wide = Math.max(0, wide - dt); slow = Math.max(0, slow - dt);
        paddle.w = (wide > 0 ? 170 : 110) * F.unit;

        // Paddle movement: keyboard/gamepad axis or pointer.
        const ax = api.axis().x;
        if (ax) { paddle.x += ax * 620 * F.unit * dt; pointerX = null; }
        else if (pointerX != null) paddle.x += (pointerX - paddle.x) * Math.min(1, dt * 18);
        paddle.x = clamp(paddle.x, F.x + paddle.w / 2, F.x + F.w - paddle.w / 2);

        if (clearing) {
          clearing -= dt;
          if (clearing <= 0) { level++; buildLevel(); }
          return;
        }

        // Balls (sub-stepped so fast balls never tunnel through bricks).
        for (const b of balls) {
          if (b.stuck) { b.x = paddle.x; b.y = paddle.y - paddle.h / 2 - b.r; continue; }
          const s = speed(), cur = Math.hypot(b.vx, b.vy) || 1;
          b.vx *= s / cur; b.vy *= s / cur;
          const steps = Math.ceil((s * dt) / (b.r * 0.8));
          const sdt = dt / steps;
          for (let i = 0; i < steps; i++) {
            b.x += b.vx * sdt; b.y += b.vy * sdt;
            if (b.x - b.r < F.x) { b.x = F.x + b.r; b.vx = Math.abs(b.vx); }
            if (b.x + b.r > F.x + F.w) { b.x = F.x + F.w - b.r; b.vx = -Math.abs(b.vx); }
            if (b.y - b.r < F.y) { b.y = F.y + b.r; b.vy = Math.abs(b.vy); }
            // Paddle
            if (b.vy > 0 && b.y + b.r >= paddle.y - paddle.h / 2 && b.y - b.r <= paddle.y + paddle.h / 2 &&
                b.x >= paddle.x - paddle.w / 2 - b.r && b.x <= paddle.x + paddle.w / 2 + b.r) {
              const rel = clamp((b.x - paddle.x) / (paddle.w / 2), -1, 1);
              const ang = rel * 1.05;
              b.vx = Math.sin(ang) * s; b.vy = -Math.cos(ang) * s;
              b.y = paddle.y - paddle.h / 2 - b.r;
              api.sfx.click();
            }
            // Bricks
            for (const br of bricks) {
              if (br.hp <= 0) continue;
              const nx = clamp(b.x, br.x, br.x + br.w), ny = clamp(b.y, br.y, br.y + br.h);
              const dx = b.x - nx, dy = b.y - ny;
              if (dx * dx + dy * dy > b.r * b.r) continue;
              const overlapX = Math.min(b.x + b.r - br.x, br.x + br.w - (b.x - b.r));
              const overlapY = Math.min(b.y + b.r - br.y, br.y + br.h - (b.y - b.r));
              if (overlapX < overlapY) { b.vx = b.x < br.x + br.w / 2 ? -Math.abs(b.vx) : Math.abs(b.vx); }
              else { b.vy = b.y < br.y + br.h / 2 ? -Math.abs(b.vy) : Math.abs(b.vy); }
              hitBrick(br, b);
              break;
            }
          }
          if (b.y - b.r > F.y + F.h + 20) b.dead = true;
        }
        bricks = bricks.filter((br) => br.hp > 0);
        balls = balls.filter((b) => !b.dead);

        if (!balls.length) {
          lives--;
          api.shake(10); api.vibrate([70]); api.sfx.hit();
          info();
          if (lives <= 0) { api.over(); return; }
          balls = [newBall()];
          wide = slow = 0;
        }

        // Power-ups
        for (const d of drops) {
          d.y += 160 * F.unit * dt;
          if (Math.abs(d.x - paddle.x) < paddle.w / 2 + 10 && Math.abs(d.y - paddle.y) < 14 * F.unit) {
            d.taken = true;
            api.toast(api.t(POWERS[d.type].key), 1000);
            api.sfx.start();
            if (d.type === 'W') wide = 12;
            if (d.type === 'S') slow = 9;
            if (d.type === 'L') { lives = Math.min(5, lives + 1); info(); }
            if (d.type === 'M') {
              const src = balls.find((b) => !b.stuck) || balls[0];
              for (const a of [-0.5, 0.5]) {
                const nb = { ...src, stuck: false };
                const s = speed();
                nb.vx = Math.sin(a) * s; nb.vy = -Math.cos(a) * s;
                balls.push(nb);
              }
            }
          }
        }
        drops = drops.filter((d) => !d.taken && d.y < F.y + F.h + 30);

        if (!bricks.length) {
          const bonus = 100 * level;
          api.addScore(bonus);
          floats.add(F.x + F.w / 2, F.y + F.h / 2, `+${bonus}`);
          api.sfx.win();
          clearing = 1.4;
        }
      },
      render(ctx) {
        darkBackdrop(ctx, api.w, api.h, '#0b0d16', '#050505');
        // Field
        ctx.fillStyle = 'rgba(255,255,255,.02)';
        roundRect(ctx, F.x - 4, F.y - 4, F.w + 8, F.h + 8, 10); ctx.fill();
        ctx.strokeStyle = 'rgba(212,175,55,.45)'; ctx.lineWidth = 2; ctx.stroke();
        // Bricks
        for (const br of bricks) {
          const c = HP_COLORS[br.hp];
          const g = ctx.createLinearGradient(0, br.y, 0, br.y + br.h);
          g.addColorStop(0, c); g.addColorStop(1, 'rgba(0,0,0,.35)');
          ctx.fillStyle = c; roundRect(ctx, br.x, br.y, br.w, br.h, 4 * F.unit); ctx.fill();
          ctx.fillStyle = g; ctx.fill();
          ctx.fillStyle = 'rgba(255,255,255,.25)'; ctx.fillRect(br.x + 3, br.y + 2, br.w - 6, 2);
        }
        // Drops
        ctx.font = `bold ${12 * F.unit + 4}px Orbitron, sans-serif`; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
        for (const d of drops) {
          ctx.fillStyle = POWERS[d.type].color;
          roundRect(ctx, d.x - 16 * F.unit, d.y - 9 * F.unit, 32 * F.unit, 18 * F.unit, 9 * F.unit); ctx.fill();
          ctx.fillStyle = '#fff'; ctx.fillText(d.type, d.x, d.y + 1);
        }
        // Paddle
        const pg = ctx.createLinearGradient(0, paddle.y - paddle.h / 2, 0, paddle.y + paddle.h / 2);
        pg.addColorStop(0, GOLD_HI); pg.addColorStop(1, '#8a6c14');
        ctx.fillStyle = pg;
        ctx.save(); ctx.shadowColor = GOLD; ctx.shadowBlur = 14;
        roundRect(ctx, paddle.x - paddle.w / 2, paddle.y - paddle.h / 2, paddle.w, paddle.h, paddle.h / 2); ctx.fill();
        ctx.restore();
        // Balls
        for (const b of balls) {
          ctx.save(); ctx.shadowColor = '#fff'; ctx.shadowBlur = 12;
          ctx.fillStyle = slow > 0 ? '#9fd0ff' : '#fff';
          ctx.beginPath(); ctx.arc(b.x, b.y, b.r, 0, Math.PI * 2); ctx.fill();
          ctx.restore();
        }
        if (balls.some((b) => b.stuck) && !clearing) {
          ctx.fillStyle = `rgba(255,255,255,${0.5 + Math.sin(time * 4) * 0.3})`;
          ctx.font = '600 15px Orbitron, Cairo, sans-serif';
          ctx.fillText(api.t(api.touch ? 'breaker.tap' : 'breaker.space'), F.x + F.w / 2, paddle.y - 60 * F.unit);
        }
        parts.render(ctx); floats.render(ctx);
      },
    };
  },
};
