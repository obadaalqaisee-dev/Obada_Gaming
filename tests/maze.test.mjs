import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  TOTAL_STAGES, OPEN, WALL, stageSize, generateMaze, distanceMap, shortestPathLength,
  tornadoCount, tornadoSpawns, parTime, starsFor, formatTime, difficultyOf,
} from '../js/maze.js';

test('stage sizes are odd and grow', () => {
  assert.equal(stageSize(1), 9);
  assert.equal(stageSize(50), 59);
  for (let s = 1; s <= TOTAL_STAGES; s++) assert.equal(stageSize(s) % 2, 1);
});

test('every stage is solvable, bordered and deterministic', () => {
  for (let s = 1; s <= TOTAL_STAGES; s++) {
    const m = generateMaze(s);
    const { grid, size, start, goal } = m;
    assert.equal(grid[start.r][start.c], OPEN);
    assert.equal(grid[goal.r][goal.c], OPEN);
    for (let i = 0; i < size; i++) {
      assert.equal(grid[0][i], WALL); assert.equal(grid[size - 1][i], WALL);
      assert.equal(grid[i][0], WALL); assert.equal(grid[i][size - 1], WALL);
    }
    assert.ok(shortestPathLength(grid, start, goal) > 0, `stage ${s} solvable`);
    // all open cells connected
    const dist = distanceMap(grid, start);
    for (let r = 0; r < size; r++) for (let c = 0; c < size; c++) {
      if (grid[r][c] === OPEN) assert.notEqual(dist[r][c], -1);
    }
    assert.deepEqual(generateMaze(s).grid, grid, 'same seed → same maze');
  }
});

test('tornadoes: none on easy, more on hard, spawned on open cells away from start', () => {
  assert.equal(tornadoCount(1), 0);
  assert.equal(tornadoCount(10), 0);
  assert.equal(tornadoCount(11), 1);
  assert.equal(tornadoCount(50), 6);
  for (const s of [11, 25, 40, 50]) {
    const m = generateMaze(s);
    const spawns = tornadoSpawns(m, tornadoCount(s));
    assert.equal(spawns.length, tornadoCount(s));
    for (const p of spawns) {
      assert.equal(m.grid[p.r][p.c], OPEN);
      assert.ok(!(p.r === 1 && p.c === 1));
    }
  }
});

test('scoring helpers', () => {
  assert.equal(starsFor(10, 10), 3);
  assert.equal(starsFor(15, 10), 2);
  assert.equal(starsFor(30, 10), 1);
  assert.ok(parTime(20, 3.5, 1) > 20 / 3.5);
  assert.equal(formatTime(5.25), '5.3s');
  assert.equal(formatTime(75), '1:15.0');
  assert.equal(difficultyOf(10), 'easy');
  assert.equal(difficultyOf(11), 'medium');
  assert.equal(difficultyOf(31), 'hard');
});

test('prism path: every generated level is solvable and starts unsolved', async () => {
  const { buildLevel, trace } = await import('../js/games/mirror.js');
  for (let level = 1; level <= 40; level++) {
    for (let k = 0; k < 10; k++) {
      const L = buildLevel(level);
      assert.equal(trace(L).hit, false, `level ${level} must not start solved`);
      for (const row of L.grid) for (const c of row) if (c && c !== 'wall' && c.want) c.m = c.want;
      assert.equal(trace(L).hit, true, `level ${level} must be solvable`);
    }
  }
});
