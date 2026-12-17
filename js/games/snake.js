// Royal Snake — classic grid snake with golden apples and rising speed.
import { GOLD, GOLD_HI, Particles, Floaters, roundRect, darkBackdrop, randInt } from './util.js';

const N = 20;
const DIRS = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] };

export default {
  create(api) {
    let snake, dir, queue, food, gold, stepT, stepInterval, eaten, dying, board, time;
    const parts = new Particles();
    const floats = new Floaters();

    function layout() {
      const s = api.safe;
      const availW = api.w - s.left - s.right;
      const availH = api.h - s.top - s.bottom;
      const cell = Math.max(8, Math.floor(Math.min(availW, availH) / N));
      const size = cell * N;
      board = { cell, size, x: Math.floor((api.w - size) / 2), y: Math.floor(s.top + (availH - size) / 2) };
    }

    function freeCell() {
      for (let tries = 0; tries < 500; tries++) {
        const c = { x: randInt(0, N - 1), y: randInt(0, N - 1) };
        if (!snake.some((p) => p.x === c.x && p.y === c.y) && !(food && food.x === c.x && food.y === c.y)) return c;
      }
      return { x: 0, y: 0 };
    }

    function info() { api.setInfo(`${api.t('snake.length')} ${snake.length}`); }

    return {
      reset() {
        layout();
        snake = [{ x: 6, y: 10 }, { x: 5, y: 10 }, { x: 4, y: 10 }];
        dir = 'right'; queue = []; food = null; food = freeCell(); gold = null;
        stepT = 0; stepInterval = ({ easy: 0.17, normal: 0.13, hard: 0.1 }[api.difficulty] ?? 0.13); eaten = 0; dying = 0; time = 0;
        parts.clear(); floats.clear();
        api.setScore(0); info();
      },
      resize() { layout(); },
      onPress(a) {
        if (!DIRS[a]) return;
        const last = queue.length ? queue[queue.length - 1] : dir;
        const [lx, ly] = DIRS[last], [nx, ny] = DIRS[a];
        if (lx + nx === 0 && ly + ny === 0) return; // no reversing into yourself
        if (a !== last && queue.length < 3) queue.push(a);
      },
      update(dt) {
        time += dt;
        parts.update(dt); floats.update(dt);
        if (dying) { dying -= dt; if (dying <= 0) api.over(); return; }
        if (gold) { gold.t -= dt; if (gold.t <= 0) gold = null; }
        stepT += dt;
        while (stepT >= stepInterval && !dying) {
          stepT -= stepInterval;
          if (queue.length) dir = queue.shift();
          const [dx, dy] = DIRS[dir];
          const head = { x: snake[0].x + dx, y: snake[0].y + dy };
          const willEat = head.x === food.x && head.y === food.y;
          const body = willEat ? snake : snake.slice(0, -1);
          if (head.x < 0 || head.y < 0 || head.x >= N || head.y >= N || body.some((p) => p.x === head.x && p.y === head.y)) {
            dying = 0.7; api.shake(10); api.vibrate([80]); api.sfx.hit();
            parts.burst(board.x + (snake[0].x + 0.5) * board.cell, board.y + (snake[0].y + 0.5) * board.cell, '#e53935', 30, 220);
            return;
          }
          snake.unshift(head);
          const cx = board.x + (head.x + 0.5) * board.cell, cy = board.y + (head.y + 0.5) * board.cell;
          if (willEat) {
            eaten++;
            api.addScore(10); api.sfx.click();
            parts.burst(cx, cy, '#ff5252', 12, 140);
            floats.add(cx, cy - 10, '+10');
            food = freeCell();
            stepInterval = Math.max(({ easy: 0.085, normal: 0.06, hard: 0.045 }[api.difficulty] ?? 0.06), stepInterval - 0.0025);
            if (eaten % 5 === 0) { gold = { ...freeCell(), t: 6 }; api.toast(api.t('snake.gold')); }
            info();
          } else snake.pop();
          if (gold && head.x === gold.x && head.y === gold.y) {
            api.addScore(50); api.sfx.win();
            parts.burst(cx, cy, GOLD_HI, 26, 200);
            floats.add(cx, cy - 10, '+50');
            snake.push({ ...snake[snake.length - 1] }, { ...snake[snake.length - 1] });
            gold = null; info();
          }
        }
      },
      render(ctx) {
        darkBackdrop(ctx, api.w, api.h);
        const { x, y, cell, size } = board;
        // Board
        ctx.fillStyle = '#12100b';
        roundRect(ctx, x - 6, y - 6, size + 12, size + 12, 12); ctx.fill();
        ctx.strokeStyle = 'rgba(212,175,55,.6)'; ctx.lineWidth = 2; ctx.stroke();
        for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
          if ((i + j) % 2) { ctx.fillStyle = 'rgba(255,255,255,.025)'; ctx.fillRect(x + i * cell, y + j * cell, cell, cell); }
        }
        // Food
        const pulse = 1 + Math.sin(time * 6) * 0.08;
        const fx = x + (food.x + 0.5) * cell, fy = y + (food.y + 0.5) * cell;
        ctx.fillStyle = '#e53935';
        ctx.beginPath(); ctx.arc(fx, fy, cell * 0.36 * pulse, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = '#4caf50'; ctx.fillRect(fx - 1, fy - cell * 0.45, cell * 0.12, cell * 0.2);
        if (gold) {
          const gx = x + (gold.x + 0.5) * cell, gy = y + (gold.y + 0.5) * cell;
          ctx.save();
          ctx.shadowColor = GOLD_HI; ctx.shadowBlur = 16;
          ctx.globalAlpha = gold.t < 2 ? 0.5 + 0.5 * Math.sin(time * 20) : 1;
          ctx.fillStyle = GOLD_HI;
          ctx.beginPath(); ctx.arc(gx, gy, cell * 0.42 * pulse, 0, Math.PI * 2); ctx.fill();
          ctx.restore();
        }
        // Snake
        const n = snake.length;
        snake.forEach((p, i) => {
          const k = 1 - i / Math.max(n, 8) * 0.6;
          ctx.fillStyle = i === 0 ? GOLD_HI : `rgba(${Math.round(212 * k + 30)}, ${Math.round(175 * k + 20)}, ${Math.round(55 * k)}, 1)`;
          const pad = i === 0 ? 1 : 2;
          roundRect(ctx, x + p.x * cell + pad, y + p.y * cell + pad, cell - pad * 2, cell - pad * 2, cell * 0.3);
          ctx.fill();
        });
        // Eyes
        const h = snake[0], [dx, dy] = DIRS[dir];
        const hx = x + (h.x + 0.5) * cell, hy = y + (h.y + 0.5) * cell;
        ctx.fillStyle = '#111';
        for (const s of [-1, 1]) {
          const ex = hx + dx * cell * 0.15 + (dy ? s * cell * 0.2 : 0);
          const ey = hy + dy * cell * 0.15 + (dx ? s * cell * 0.2 : 0);
          ctx.beginPath(); ctx.arc(ex, ey, cell * 0.09, 0, Math.PI * 2); ctx.fill();
        }
        if (dying) { ctx.fillStyle = `rgba(229,57,53,${dying * 0.3})`; ctx.fillRect(x, y, size, size); }
        parts.render(ctx);
        floats.render(ctx);
      },
    };
  },
};
