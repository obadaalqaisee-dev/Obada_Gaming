// Pure maze logic — no DOM, no three.js. Covered by tests/maze.test.mjs.

export const TOTAL_STAGES = 50;
export const WALL = 1;
export const OPEN = 0;

/** Small, fast, seedable PRNG so each stage always produces the same maze. */
export function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Grid size (always odd) — 9 for stage 1, 59 for stage 50. */
export function stageSize(stage) {
  return 9 + Math.floor(stage / 2) * 2;
}

export function difficultyOf(stage) {
  return stage <= 10 ? 'easy' : stage <= 30 ? 'medium' : 'hard';
}

/** Number of roaming tornadoes on a stage (none on easy stages). */
export function tornadoCount(stage) {
  if (stage <= 10) return 0;
  if (stage <= 30) return 1 + Math.floor((stage - 11) / 7); // 1..3
  return 3 + Math.floor((stage - 31) / 5);                   // 3..6
}

/** Tornado speed in cells per second. */
export function tornadoSpeed(stage) {
  return stage <= 30 ? 1.6 : 1.6 + (stage - 30) * 0.03; // 1.6 .. 2.2
}

/**
 * Builds a maze with an iterative recursive-backtracker (no stack overflow on big grids).
 * From medium difficulty on, a few extra walls are removed ("braiding") so there are
 * alternative routes around the tornadoes.
 */
export function generateMaze(stage, seed = stage * 7919 + 17) {
  const rand = mulberry32(seed);
  const size = stageSize(stage);
  const grid = Array.from({ length: size }, () => new Array(size).fill(WALL));
  const dirs = [[-2, 0], [2, 0], [0, -2], [0, 2]];

  const stack = [[1, 1]];
  grid[1][1] = OPEN;
  while (stack.length) {
    const [r, c] = stack[stack.length - 1];
    const options = [];
    for (const [dr, dc] of dirs) {
      const nr = r + dr, nc = c + dc;
      if (nr > 0 && nr < size - 1 && nc > 0 && nc < size - 1 && grid[nr][nc] === WALL) {
        options.push([nr, nc, dr, dc]);
      }
    }
    if (!options.length) { stack.pop(); continue; }
    const [nr, nc, dr, dc] = options[Math.floor(rand() * options.length)];
    grid[r + dr / 2][c + dc / 2] = OPEN;
    grid[nr][nc] = OPEN;
    stack.push([nr, nc]);
  }

  if (stage > 10) {
    const braid = stage <= 30 ? 0.06 : 0.1;
    for (let r = 1; r < size - 1; r++) {
      for (let c = 1; c < size - 1; c++) {
        if (grid[r][c] !== WALL) continue;
        const horizontal = grid[r][c - 1] === OPEN && grid[r][c + 1] === OPEN && grid[r - 1][c] === WALL && grid[r + 1][c] === WALL;
        const vertical = grid[r - 1][c] === OPEN && grid[r + 1][c] === OPEN && grid[r][c - 1] === WALL && grid[r][c + 1] === WALL;
        if ((horizontal || vertical) && rand() < braid) grid[r][c] = OPEN;
      }
    }
  }

  return {
    grid,
    size,
    start: { r: 1, c: 1 },
    goal: { r: size - 2, c: size - 2 },
    rand,
  };
}

/** BFS distances (in cells) from a start cell. Walls and unreachable cells are -1. */
export function distanceMap(grid, start) {
  const size = grid.length;
  const dist = Array.from({ length: size }, () => new Array(size).fill(-1));
  const queue = [[start.r, start.c]];
  dist[start.r][start.c] = 0;
  for (let i = 0; i < queue.length; i++) {
    const [r, c] = queue[i];
    for (const [dr, dc] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
      const nr = r + dr, nc = c + dc;
      if (grid[nr]?.[nc] === OPEN && dist[nr][nc] === -1) {
        dist[nr][nc] = dist[r][c] + 1;
        queue.push([nr, nc]);
      }
    }
  }
  return dist;
}

export function shortestPathLength(grid, start, goal) {
  return distanceMap(grid, start)[goal.r][goal.c];
}

/** Par time in seconds for 3 stars, given the player's speed in cells/second. */
export function parTime(pathCells, cellsPerSecond, stage) {
  const hazard = 1 + tornadoCount(stage) * 0.06;
  return Math.ceil((pathCells / cellsPerSecond) * 1.35 * hazard + 2);
}

export function starsFor(time, par) {
  if (time <= par) return 3;
  if (time <= par * 1.6) return 2;
  return 1;
}

/** Picks spawn cells for tornadoes: open, far from the start, not on the goal. */
export function tornadoSpawns(maze, count) {
  const { grid, start, goal, rand } = maze;
  const dist = distanceMap(grid, start);
  const minDist = Math.max(6, Math.floor(maze.size / 2));
  const candidates = [];
  for (let r = 1; r < maze.size - 1; r++) {
    for (let c = 1; c < maze.size - 1; c++) {
      if (dist[r][c] >= minDist && !(r === goal.r && c === goal.c)) candidates.push({ r, c });
    }
  }
  const picks = [];
  while (picks.length < count && candidates.length) {
    picks.push(candidates.splice(Math.floor(rand() * candidates.length), 1)[0]);
  }
  return picks;
}

/** Open neighbouring cells of (r, c). */
export function openNeighbours(grid, r, c) {
  const out = [];
  for (const [dr, dc] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
    if (grid[r + dr]?.[c + dc] === OPEN) out.push({ r: r + dr, c: c + dc });
  }
  return out;
}

export function formatTime(seconds) {
  if (seconds == null || !isFinite(seconds)) return '—';
  if (seconds < 60) return `${seconds.toFixed(1)}s`;
  const m = Math.floor(seconds / 60);
  const s = (seconds - m * 60).toFixed(1).padStart(4, '0');
  return `${m}:${s}`;
}
