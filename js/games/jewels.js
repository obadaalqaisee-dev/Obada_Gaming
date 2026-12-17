// Royal Jewels — swap neighbouring gems to line up 3+. Matching 4+ forges a Crown gem that blasts
// its whole row and column. Cascades multiply your score. Race the clock: big matches add time.
import { GOLD_HI, Particles, Floaters, roundRect, darkBackdrop } from './util.js';

const N = 8;
const TYPES = 6;
const COLORS = [['#ff5c7a', '#b0123a'], ['#4fc3f7', '#0b5fa5'], ['#69f0ae', '#0a8a4a'], ['#ffd54a', '#c77800'], ['#ce93d8', '#6a1b9a'], ['#ff9e57', '#c43d00']];
const CROWN = 9; // special gem type

export function findMatches(grid) {
  const hit = new Set();
  const runs = [];
  for (let r = 0; r < N; r++) for (let c = 0; c < N;) {
    const t = grid[r][c]?.t; let k = c + 1;
    while (k < N && t != null && t !== CROWN && grid[r][k]?.t === t) k++;
    if (k - c >= 3) { const cells = []; for (let i = c; i < k; i++) { hit.add(r * N + i); cells.push([r, i]); } runs.push(cells); }
    c = k;
  }
  for (let c = 0; c < N; c++) for (let r = 0; r < N;) {
    const t = grid[r][c]?.t; let k = r + 1;
    while (k < N && t != null && t !== CROWN && grid[k][c]?.t === t) k++;
    if (k - r >= 3) { const cells = []; for (let i = r; i < k; i++) { hit.add(i * N + c); cells.push([i, c]); } runs.push(cells); }
    r = k;
  }
  return { hit, runs };
}

export function hasMove(grid) {
  const test = (r1, c1, r2, c2) => {
    const a = grid[r1][c1], b = grid[r2][c2];
    if (a.t === CROWN || b.t === CROWN) return true;
    grid[r1][c1] = b; grid[r2][c2] = a;
    const ok = findMatches(grid).hit.size > 0;
    grid[r1][c1] = a; grid[r2][c2] = b;
    return ok;
  };
  for (let r = 0; r < N; r++) for (let c = 0; c < N; c++) {
    if (c + 1 < N && test(r, c, r, c + 1)) return true;
    if (r + 1 < N && test(r, c, r + 1, c)) return true;
  }
  return false;
}

export function freshBoard(rnd = Math.random) {
  for (;;) {
    const grid = Array.from({ length: N }, () => new Array(N));
    for (let r = 0; r < N; r++) for (let c = 0; c < N; c++) {
      let t;
      do { t = Math.floor(rnd() * TYPES); } while (
        (c >= 2 && grid[r][c - 1].t === t && grid[r][c - 2].t === t) ||
        (r >= 2 && grid[r - 1][c].t === t && grid[r - 2][c].t === t));
      grid[r][c] = { t, y: 0, s: 1, pop: 0 };
    }
    if (hasMove(grid)) return grid;
  }
}

function drawGem(ctx, t, x, y, size, time) {
  const r = size * 0.4;
  ctx.save(); ctx.translate(x, y);
  if (t === CROWN) {
    ctx.rotate(Math.sin(time * 3) * 0.08);
    ctx.shadowColor = GOLD_HI; ctx.shadowBlur = 18;
    const g = ctx.createLinearGradient(0, -r, 0, r); g.addColorStop(0, '#fff3c4'); g.addColorStop(1, '#c79a1a');
    ctx.fillStyle = g;
    ctx.beginPath(); ctx.moveTo(-r, r * 0.6); ctx.lineTo(-r, -r * 0.4); ctx.lineTo(-r * 0.5, 0); ctx.lineTo(0, -r * 0.8); ctx.lineTo(r * 0.5, 0); ctx.lineTo(r, -r * 0.4); ctx.lineTo(r, r * 0.6); ctx.closePath(); ctx.fill();
    ctx.restore(); return;
  }
  const [hi, lo] = COLORS[t];
  const g = ctx.createRadialGradient(-r * 0.35, -r * 0.4, r * 0.1, 0, 0, r * 1.1);
  g.addColorStop(0, '#ffffff'); g.addColorStop(0.25, hi); g.addColorStop(1, lo);
  ctx.fillStyle = g;
  ctx.beginPath();
  if (t === 0) { ctx.moveTo(0, -r); ctx.lineTo(r * 0.85, 0); ctx.lineTo(0, r); ctx.lineTo(-r * 0.85, 0); }                       // diamond
  else if (t === 1) { ctx.arc(0, 0, r * 0.88, 0, Math.PI * 2); }                                                                     // orb
  else if (t === 2) { for (let i = 0; i < 6; i++) { const a = (i / 6) * Math.PI * 2 + Math.PI / 6; ctx.lineTo(Math.cos(a) * r * 0.92, Math.sin(a) * r * 0.92); } } // hexagon
  else if (t === 3) { for (let i = 0; i < 10; i++) { const a = (i / 10) * Math.PI * 2 - Math.PI / 2, rr = i % 2 ? r * 0.45 : r; ctx.lineTo(Math.cos(a) * rr, Math.sin(a) * rr); } } // star
  else if (t === 4) { ctx.moveTo(0, -r); ctx.lineTo(r * 0.95, r * 0.75); ctx.lineTo(-r * 0.95, r * 0.75); }                       // triangle
  else { roundRect(ctx, -r * 0.8, -r * 0.8, r * 1.6, r * 1.6, r * 0.3); }                                                            // square
  ctx.closePath(); ctx.fill();
  ctx.fillStyle = 'rgba(255,255,255,.35)';
  ctx.beginPath(); ctx.ellipse(-r * 0.25, -r * 0.35, r * 0.28, r * 0.14, -0.6, 0, Math.PI * 2); ctx.fill();
  ctx.restore();
}

export default {
  create(api) {
    let grid, B, state, swap, sel, cursor, kbd, combo, timeLeft, time, drag, clearT, overT, moves;
    const parts = new Particles();
    const floats = new Floaters();

    function layout() {
      const s = api.safe;
      const avail = Math.min(api.w - s.left - s.right - 16, api.h - s.top - 50 - s.bottom);
      const cell = Math.floor(Math.min(avail / N, 76));
      B = { cell, size: cell * N, x: Math.floor((api.w - cell * N) / 2), y: Math.floor(s.top + 44 + (api.h - s.top - 50 - s.bottom - cell * N) / 2) };
    }
    const cellAt = (x, y) => {
      const c = Math.floor((x - B.x) / B.cell), r = Math.floor((y - B.y) / B.cell);
      return r >= 0 && c >= 0 && r < N && c < N ? [r, c] : null;
    };
    const center = (r, c) => [B.x + (c + 0.5) * B.cell, B.y + (r + 0.5) * B.cell];

    function trySwap(a, b) {
      if (state !== 'idle') return;
      if (Math.abs(a[0] - b[0]) + Math.abs(a[1] - b[1]) !== 1) return;
      state = 'swapping'; swap = { a, b, t: 0, back: false };
      sel = null; api.sfx.click();
    }

    function doSwap(a, b) { const g = grid[a[0]][a[1]]; grid[a[0]][a[1]] = grid[b[0]][b[1]]; grid[b[0]][b[1]] = g; }

    function blast(cells, crowns) {
      // Crown gems clear their full row and column.
      const all = new Set(cells);
      const queue = [...crowns];
      while (queue.length) {
        const [r, c] = queue.pop();
        for (let i = 0; i < N; i++) for (const k of [r * N + i, i * N + c]) {
          if (!all.has(k)) { all.add(k); const g = grid[Math.floor(k / N)][k % N]; if (g?.t === CROWN) queue.push([Math.floor(k / N), k % N]); }
        }
        api.shake(8);
      }
      return all;
    }

    function resolve(swapCells) {
      const { hit, runs } = findMatches(grid);
      let crownHits = [];
      // A crown that was swapped detonates even without a match.
      for (const [r, c] of swapCells || []) if (grid[r][c]?.t === CROWN) { hit.add(r * N + c); crownHits.push([r, c]); }
      for (const k of hit) { const r = Math.floor(k / N), c = k % N; if (grid[r][c]?.t === CROWN && !crownHits.some(([a, b]) => a === r && b === c)) crownHits.push([r, c]); }
      if (!hit.size) return false;
      combo++;
      const cleared = blast(hit, crownHits);
      // Runs of 4+ forge a crown at the swapped cell (or the run's middle).
      const forge = [];
      for (const run of runs) if (run.length >= 4) {
        const at = run.find(([r, c]) => swapCells?.some(([a, b]) => a === r && b === c)) || run[Math.floor(run.length / 2)];
        forge.push(at);
        timeLeft = Math.min(90, timeLeft + (run.length - 2));
        floats.add(...center(...at), `+${run.length - 2}s`, '#80d8ff');
      }
      const pts = cleared.size * 10 * combo;
      api.addScore(pts);
      let sx = 0, sy = 0;
      for (const k of cleared) {
        const r = Math.floor(k / N), c = k % N, [x, y] = center(r, c);
        sx += x; sy += y;
        const t = grid[r][c]?.t;
        parts.burst(x, y, t === CROWN || t == null ? GOLD_HI : COLORS[t][0], 6, 160, 0.5, 4);
        grid[r][c] = null;
      }
      for (const [r, c] of forge) grid[r][c] = { t: CROWN, y: 0, s: 0.2, pop: 0 };
      floats.add(sx / cleared.size, sy / cleared.size, combo > 1 ? `+${pts} x${combo}` : `+${pts}`);
      if (combo > 1) api.toast(api.t('jewels.combo', { n: combo }), 700);
      api.sfx[combo > 2 ? 'win' : 'click']();
      state = 'clearing'; clearT = 0.18;
      return true;
    }

    function gravity() {
      for (let c = 0; c < N; c++) {
        let write = N - 1;
        for (let r = N - 1; r >= 0; r--) {
          if (grid[r][c]) { const g = grid[r][c]; if (write !== r) { g.y -= write - r; grid[write][c] = g; grid[r][c] = null; } write--; }
        }
        for (let r = write, k = 1; r >= 0; r--, k++) grid[r][c] = { t: Math.floor(Math.random() * TYPES), y: -(write + 1) - 0.5, s: 1, pop: 0 };
      }
      state = 'falling';
    }

    return {
      reset() {
        layout(); grid = freshBoard(); state = 'idle'; sel = null; kbd = false; cursor = [3, 3];
        combo = 0; timeLeft = ({ easy: 90, normal: 60, hard: 45 }[api.difficulty] ?? 60); time = 0; drag = null; moves = 0; overT = 0;
        parts.clear(); floats.clear(); api.setScore(0); api.setInfo('');
      },
      resize() { layout(); },
      onPointer(type, x, y) {
        const cell = cellAt(x, y);
        if (type === 'down') {
          kbd = false;
          if (!cell) { sel = null; return; }
          if (sel && Math.abs(sel[0] - cell[0]) + Math.abs(sel[1] - cell[1]) === 1) { trySwap(sel, cell); drag = null; return; }
          sel = cell; drag = { x, y, cell };
        } else if (type === 'move' && drag) {
          const dx = x - drag.x, dy = y - drag.y;
          if (Math.hypot(dx, dy) > B.cell * 0.35) {
            const [r, c] = drag.cell;
            const to = Math.abs(dx) > Math.abs(dy) ? [r, c + Math.sign(dx)] : [r + Math.sign(dy), c];
            drag = null;
            if (to[0] >= 0 && to[1] >= 0 && to[0] < N && to[1] < N) trySwap([r, c], to);
          }
        } else if (type === 'up') drag = null;
      },
      onPress(a) {
        kbd = true;
        const d = { up: [-1, 0], down: [1, 0], left: [0, -1], right: [0, 1] }[a];
        if (d) {
          const next = [Math.max(0, Math.min(N - 1, cursor[0] + d[0])), Math.max(0, Math.min(N - 1, cursor[1] + d[1]))];
          if (sel) { trySwap(sel, next); sel = null; } else cursor = next;
        }
        if (a === 'action') sel = sel ? null : [...cursor];
      },
      update(dt) {
        time += dt; parts.update(dt, 400); floats.update(dt);
        if (overT) { overT -= dt; if (overT <= 0) api.over(); return; }
        for (const row of grid) for (const g of row) if (g) { g.s += (1 - g.s) * Math.min(1, dt * 10); }
        if (state === 'swapping') {
          swap.t += dt / 0.16;
          if (swap.t >= 1) {
            if (swap.back) state = 'idle';
            else {
              doSwap(swap.a, swap.b);
              combo = 0;
              if (resolve([swap.a, swap.b])) moves++;
              else { doSwap(swap.a, swap.b); swap = { a: swap.a, b: swap.b, t: 0, back: true }; api.sfx.hit(); }
            }
          }
        } else if (state === 'clearing') {
          clearT -= dt; if (clearT <= 0) gravity();
        } else if (state === 'falling') {
          let moving = false;
          for (const row of grid) for (const g of row) if (g.y < 0) { g.y = Math.min(0, g.y + dt * 14); moving = true; }
          if (!moving) {
            if (!resolve(null)) {
              state = 'idle';
              if (!hasMove(grid)) { grid = freshBoard(); api.toast(api.t('jewels.shuffle'), 900); }
            }
          }
        }
        if (state === 'idle' || state === 'swapping') timeLeft -= dt;
        if (timeLeft <= 0 && state === 'idle') { timeLeft = 0; overT = 0.6; }
        api.setInfo(`⏱ ${Math.ceil(Math.max(0, timeLeft))}s`);
      },
      render(ctx) {
        darkBackdrop(ctx, api.w, api.h, '#160a22', '#07040c');
        const { x: bx, y: by, cell, size } = B;
        // time bar
        const s = api.safe, bw = Math.min(api.w - 40, 520), tx = (api.w - bw) / 2, ty = s.top + 14;
        ctx.fillStyle = '#2a1a36'; roundRect(ctx, tx, ty, bw, 10, 5); ctx.fill();
        ctx.fillStyle = timeLeft > 15 ? '#e040fb' : '#ff5252';
        roundRect(ctx, tx, ty, Math.max(10, (bw * Math.min(60, timeLeft)) / 60), 10, 5); ctx.fill();
        // board
        ctx.fillStyle = 'rgba(255,255,255,.04)'; roundRect(ctx, bx - 8, by - 8, size + 16, size + 16, 16); ctx.fill();
        ctx.strokeStyle = 'rgba(212,175,55,.5)'; ctx.lineWidth = 2; ctx.stroke();
        for (let r = 0; r < N; r++) for (let c = 0; c < N; c++) {
          ctx.fillStyle = (r + c) % 2 ? 'rgba(255,255,255,.035)' : 'rgba(255,255,255,.015)';
          ctx.fillRect(bx + c * cell, by + r * cell, cell, cell);
        }
        ctx.save(); ctx.beginPath(); ctx.rect(bx, by, size, size); ctx.clip();
        for (let r = 0; r < N; r++) for (let c = 0; c < N; c++) {
          const g = grid[r][c]; if (!g) continue;
          let [x, y] = center(r, c);
          y += g.y * cell;
          if (state === 'swapping') {
            const k = swap.back ? 1 - swap.t : swap.t, e = k * k * (3 - 2 * k);
            const isA = r === swap.a[0] && c === swap.a[1], isB = r === swap.b[0] && c === swap.b[1];
            if (isA || isB) {
              const [ox, oy] = center(...(isA ? swap.b : swap.a));
              const [hx, hy] = center(r, c);
              x = hx + (ox - hx) * e; y = hy + (oy - hy) * e;
            }
          }
          const selected = sel && sel[0] === r && sel[1] === c;
          const bob = selected ? Math.sin(time * 10) * 0.06 : 0;
          ctx.save(); ctx.translate(x, y); ctx.scale(g.s + bob, g.s + bob); drawGem(ctx, g.t, 0, 0, cell, time); ctx.restore();
          if (selected) { ctx.strokeStyle = '#fff'; ctx.lineWidth = 2.5; roundRect(ctx, bx + c * cell + 3, by + r * cell + 3, cell - 6, cell - 6, 10); ctx.stroke(); }
        }
        ctx.restore();
        if (kbd) { ctx.strokeStyle = GOLD_HI; ctx.lineWidth = 3; roundRect(ctx, bx + cursor[1] * cell + 1, by + cursor[0] * cell + 1, cell - 2, cell - 2, 10); ctx.stroke(); }
        parts.render(ctx); floats.render(ctx, 'bold 18px Orbitron, sans-serif');
      },
    };
  },
};
