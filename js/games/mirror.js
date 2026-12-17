// Prism Path — rotate mirrors to bend a beam of light into the crystal before time runs out.
// Every level is generated from a real solution path, then the mirrors are scrambled.
import { GOLD, GOLD_HI, Particles, Floaters, roundRect, darkBackdrop, randInt } from './util.js';

const DIRS = [[1, 0], [0, 1], [-1, 0], [0, -1]]; // right, down, left, up
// '/' mirror: right→up, up→right, left→down, down→left. '\' mirror: right→down, down→right, left→up, up→left.
const reflect = (m, [dx, dy]) => (m === '/' ? [-dy, -dx] : [dy, dx]);

export function buildLevel(level, rnd = Math.random) {
  const n = Math.min(9, 5 + Math.floor((level - 1) / 2));
  for (let attempt = 0; attempt < 200; attempt++) {
    const grid = Array.from({ length: n }, () => new Array(n).fill(null)); // null | 'wall' | {m:'/'|'\\', want}
    // Source on the left edge, beam travelling right.
    const sy = Math.floor(rnd() * n);
    let x = 0, y = sy, d = [1, 0];
    const visited = new Set([`${x},${y}`]);
    const turnsWanted = Math.min(2 + level, 9);
    let turns = 0, steps = 0;
    let ok = false;
    while (steps++ < n * n * 2) {
      const turnHere = turns < turnsWanted && rnd() < 0.45 && !(x === 0 && y === sy);
      if (turnHere) {
        const m = rnd() < 0.5 ? '/' : '\\';
        const nd = reflect(m, d);
        const nx = x + nd[0], ny = y + nd[1];
        if (nx >= 0 && ny >= 0 && nx < n && ny < n && !visited.has(`${nx},${ny}`)) {
          grid[y][x] = { m, want: m };
          d = nd; turns++;
        }
      }
      const nx = x + d[0], ny = y + d[1];
      if (nx < 0 || ny < 0 || nx >= n || ny >= n || visited.has(`${nx},${ny}`)) break;
      x = nx; y = ny; visited.add(`${x},${y}`);
      if (turns >= turnsWanted && rnd() < 0.3) { ok = true; break; }
    }
    if (!ok && turns < Math.min(3, turnsWanted)) continue;
    if (grid[y][x]) continue;
    const target = { x, y };
    // Decoy mirrors and walls off the solution path.
    const decoys = Math.floor(n * n * (0.08 + Math.min(0.12, level * 0.012)));
    const walls = Math.floor(n * n * Math.min(0.12, level * 0.015));
    let placed = 0, guard = 0;
    while (placed < decoys + walls && guard++ < 500) {
      const cx = Math.floor(rnd() * n), cy = Math.floor(rnd() * n);
      if (visited.has(`${cx},${cy}`) || grid[cy][cx]) continue;
      grid[cy][cx] = placed < decoys ? { m: rnd() < 0.5 ? '/' : '\\', want: null } : 'wall';
      placed++;
    }
    // Scramble every mirror; make sure at least one path mirror starts wrong.
    let wrong = 0;
    for (const row of grid) for (const c of row) if (c && c !== 'wall') {
      c.m = rnd() < 0.5 ? '/' : '\\';
      if (c.want && c.m !== c.want) wrong++;
    }
    if (!wrong) {
      outer: for (const row of grid) for (const c of row) if (c && c.want) { c.m = c.m === '/' ? '\\' : '/'; break outer; }
    }
    const L = { n, grid, source: { x: 0, y: sy }, target, turns };
    // Decoys can occasionally open a second route — keep flipping until the board starts unsolved.
    const pathMirrors = grid.flat().filter((c) => c && c !== 'wall' && c.want);
    for (let k = 0; k < 30 && trace(L).hit; k++) {
      const c = pathMirrors[Math.floor(rnd() * pathMirrors.length)];
      c.m = c.m === '/' ? '\\' : '/';
    }
    if (trace(L).hit) continue;
    return L;
  }
  // Fallback: trivially solvable straight line with one mirror pair.
  const grid = Array.from({ length: 5 }, () => new Array(5).fill(null));
  grid[2][2] = { m: '/', want: '\\' };
  return { n: 5, grid, source: { x: 0, y: 2 }, target: { x: 2, y: 4 }, turns: 1 };
}

/** Traces the beam. Returns the list of cells visited and whether it reached the target. */
export function trace(L) {
  const { n, grid, source, target } = L;
  let x = source.x, y = source.y, d = [1, 0];
  const path = [{ x, y }];
  const seen = new Set();
  for (let i = 0; i < n * n * 4; i++) {
    const c = grid[y][x];
    if (c && c !== 'wall') d = reflect(c.m, d);
    if (x === target.x && y === target.y) return { path, hit: true };
    const key = `${x},${y},${d}`;
    if (seen.has(key)) break;
    seen.add(key);
    const nx = x + d[0], ny = y + d[1];
    if (nx < 0 || ny < 0 || nx >= n || ny >= n) { path.push({ x: nx, y: ny, out: true }); break; }
    if (grid[ny][nx] === 'wall') { path.push({ x: nx, y: ny, wall: true }); break; }
    x = nx; y = ny; path.push({ x, y });
  }
  return { path, hit: false };
}

export default {
  create(api) {
    let level, L, B, timeLeft, timeMax, beam, solved, time, cursor, moves, kbd;
    const parts = new Particles();
    const floats = new Floaters();

    function layout() {
      if (!L) return;
      const s = api.safe;
      const availW = api.w - s.left - s.right - 20, availH = api.h - s.top - 46 - s.bottom;
      const cell = Math.floor(Math.min(availW / L.n, availH / L.n, 84));
      const size = cell * L.n;
      B = { cell, size, x: Math.floor((api.w - size) / 2), y: Math.floor(s.top + 40 + (availH - size) / 2) };
    }

    function newLevel() {
      L = buildLevel(level);
      timeMax = timeLeft = Math.round((30 + L.n * 5 + L.turns * 4) / api.dm);
      solved = 0; moves = 0; cursor = { x: 1, y: L.source.y };
      layout();
      beam = trace(L);
      if (beam.hit) { // extremely unlikely, but never start solved
        for (const row of L.grid) for (const c of row) if (c && c.want) { c.m = c.m === '/' ? '\\' : '/'; break; }
        beam = trace(L);
      }
      api.toast(api.t('mirror.level', { n: level }), 1000);
      api.setInfo(`${api.t('mirror.levelShort', { n: level })} · ${L.n}×${L.n}`);
    }

    function rotate(x, y) {
      const c = L.grid[y]?.[x];
      if (!c || c === 'wall' || solved) return;
      c.m = c.m === '/' ? '\\' : '/';
      c.spin = 1; moves++;
      api.sfx.click();
      beam = trace(L);
      if (beam.hit) {
        solved = 1.6;
        const bonus = 100 * level + Math.ceil(timeLeft) * 5;
        api.addScore(bonus);
        const tx = B.x + (L.target.x + 0.5) * B.cell, ty = B.y + (L.target.y + 0.5) * B.cell;
        parts.burst(tx, ty, '#40c4ff', 40, 260, 0.9, 4);
        parts.burst(tx, ty, GOLD_HI, 20, 200, 0.8, 3);
        floats.add(tx, ty - 20, `+${bonus}`);
        api.sfx.win();
      }
    }

    return {
      reset() { level = 1; time = 0; kbd = false; parts.clear(); floats.clear(); api.setScore(0); newLevel(); },
      resize() { layout(); },
      onPointer(type, x, y) {
        if (type !== 'down') return;
        const cx = Math.floor((x - B.x) / B.cell), cy = Math.floor((y - B.y) / B.cell);
        if (cx >= 0 && cy >= 0 && cx < L.n && cy < L.n) { kbd = false; cursor = { x: cx, y: cy }; rotate(cx, cy); }
      },
      onPress(a) {
        kbd = true;
        if (a === 'left') cursor.x = Math.max(0, cursor.x - 1);
        if (a === 'right') cursor.x = Math.min(L.n - 1, cursor.x + 1);
        if (a === 'up') cursor.y = Math.max(0, cursor.y - 1);
        if (a === 'down') cursor.y = Math.min(L.n - 1, cursor.y + 1);
        if (a === 'action') rotate(cursor.x, cursor.y);
      },
      update(dt) {
        time += dt;
        parts.update(dt); floats.update(dt);
        for (const row of L.grid) for (const c of row) if (c && c.spin) c.spin = Math.max(0, c.spin - dt * 6);
        if (solved) { solved -= dt; if (solved <= 0) { level++; newLevel(); } return; }
        timeLeft -= dt;
        if (timeLeft <= 0) { timeLeft = 0; api.over(); }
      },
      render(ctx) {
        darkBackdrop(ctx, api.w, api.h, '#050b18', '#020308');
        const { x: bx, y: by, cell, size } = B;
        // Timer
        const s = api.safe, bw = Math.min(api.w - 40, 520), tx = (api.w - bw) / 2, ty = s.top + 14;
        ctx.fillStyle = '#1a2233'; roundRect(ctx, tx, ty, bw, 10, 5); ctx.fill();
        ctx.fillStyle = timeLeft / timeMax > 0.3 ? '#40c4ff' : '#ff5252';
        roundRect(ctx, tx, ty, Math.max(10, (bw * timeLeft) / timeMax), 10, 5); ctx.fill();
        // Board
        ctx.fillStyle = '#0a1324'; roundRect(ctx, bx - 8, by - 8, size + 16, size + 16, 14); ctx.fill();
        ctx.strokeStyle = 'rgba(64,196,255,.35)'; ctx.lineWidth = 2; ctx.stroke();
        for (let y = 0; y < L.n; y++) for (let x = 0; x < L.n; x++) {
          const c = L.grid[y][x];
          const px = bx + x * cell, py = by + y * cell;
          ctx.fillStyle = (x + y) % 2 ? '#0e1a30' : '#0c1729';
          ctx.fillRect(px, py, cell, cell);
          if (c === 'wall') {
            ctx.fillStyle = '#2b3446'; roundRect(ctx, px + 3, py + 3, cell - 6, cell - 6, 6); ctx.fill();
            ctx.fillStyle = '#3a455b'; ctx.fillRect(px + 6, py + 6, cell - 12, 4);
          }
        }
        // Beam
        const pts = beam.path.map((p) => [bx + (p.x + 0.5) * cell, by + (p.y + 0.5) * cell]);
        pts[0] = [bx - 6, pts[0][1]];
        const last = beam.path[beam.path.length - 1];
        if (last.out || last.wall) {
          const prev = pts[pts.length - 2];
          const lp = pts[pts.length - 1];
          pts[pts.length - 1] = [(prev[0] + lp[0]) / 2, (prev[1] + lp[1]) / 2];
        }
        const glow = solved ? '#ffffff' : '#40c4ff';
        ctx.save();
        ctx.lineJoin = 'round'; ctx.lineCap = 'round';
        for (const [w, a] of [[12, 0.15], [6, 0.35], [2.5, 1]]) {
          ctx.strokeStyle = glow; ctx.globalAlpha = a * (0.85 + Math.sin(time * 10) * 0.15); ctx.lineWidth = w * (cell / 60 + 0.4);
          ctx.beginPath(); pts.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y))); ctx.stroke();
        }
        ctx.restore();
        // Source
        const sx = bx - 6, sy = by + (L.source.y + 0.5) * cell;
        ctx.fillStyle = GOLD; roundRect(ctx, sx - cell * 0.34, sy - cell * 0.22, cell * 0.4, cell * 0.44, 6); ctx.fill();
        ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(sx + 2, sy, cell * 0.08, 0, 7); ctx.fill();
        // Mirrors
        for (let y = 0; y < L.n; y++) for (let x = 0; x < L.n; x++) {
          const c = L.grid[y][x];
          if (!c || c === 'wall') continue;
          const cx = bx + (x + 0.5) * cell, cy = by + (y + 0.5) * cell;
          ctx.save(); ctx.translate(cx, cy);
          ctx.rotate((c.m === '/' ? -Math.PI / 4 : Math.PI / 4) + (c.spin || 0) * Math.PI / 2);
          ctx.fillStyle = 'rgba(212,175,55,.15)'; ctx.beginPath(); ctx.arc(0, 0, cell * 0.42, 0, 7); ctx.fill();
          const g = ctx.createLinearGradient(-cell * 0.4, 0, cell * 0.4, 0);
          g.addColorStop(0, '#9fb3c8'); g.addColorStop(0.5, '#ffffff'); g.addColorStop(1, '#9fb3c8');
          ctx.fillStyle = g; roundRect(ctx, -cell * 0.4, -cell * 0.06, cell * 0.8, cell * 0.12, 3); ctx.fill();
          ctx.fillStyle = GOLD; ctx.fillRect(-cell * 0.4, cell * 0.06, cell * 0.8, 2);
          ctx.restore();
        }
        // Crystal target
        const kx = bx + (L.target.x + 0.5) * cell, ky = by + (L.target.y + 0.5) * cell;
        const pulse = 1 + Math.sin(time * 4) * 0.08;
        ctx.save();
        ctx.translate(kx, ky); ctx.scale(pulse, pulse);
        ctx.shadowColor = solved ? '#fff' : '#e040fb'; ctx.shadowBlur = solved ? 40 : 18;
        ctx.fillStyle = solved ? '#ffffff' : '#e040fb';
        const r = cell * 0.32;
        ctx.beginPath(); ctx.moveTo(0, -r); ctx.lineTo(r * 0.7, 0); ctx.lineTo(0, r); ctx.lineTo(-r * 0.7, 0); ctx.closePath(); ctx.fill();
        ctx.fillStyle = 'rgba(255,255,255,.6)';
        ctx.beginPath(); ctx.moveTo(0, -r); ctx.lineTo(r * 0.25, 0); ctx.lineTo(0, r * 0.4); ctx.closePath(); ctx.fill();
        ctx.restore();
        if (kbd) {
          ctx.strokeStyle = GOLD_HI; ctx.lineWidth = 3;
          roundRect(ctx, bx + cursor.x * cell + 2, by + cursor.y * cell + 2, cell - 4, cell - 4, 8); ctx.stroke();
        }
        parts.render(ctx); floats.render(ctx, 'bold 20px Orbitron, sans-serif');
      },
    };
  },
};
