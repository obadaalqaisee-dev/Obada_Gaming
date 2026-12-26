// Tornado Maze — 3D engine (three.js). Loaded lazily by app.js the first time the player hits "Play".
import * as THREE from 'three';
import { capturePointer } from './dom.js';
import { FrameScaler } from './engine/quality.js';
import {
  WALL, OPEN, generateMaze, shortestPathLength, parTime, tornadoCount, tornadoSpeed,
  tornadoSpawns, openNeighbours,
} from './maze.js';

const CELL = 4;
const WALL_H = 2.6;              // lower than a cell so walls never hide the ball from the camera
const PLAYER_R = 0.8;
const PLAYER_SPEED = 14;         // world units / second (≈ the old 0.25 per frame at 60 fps)
const TORNADO_R = 0.95;
const HIT_PENALTY = 5;           // seconds
const INVULNERABLE = 2;          // seconds after a hit
const STUN = 0.6;                // seconds the ball is spun around after a hit

const cellX = (c) => c * CELL + CELL / 2;
const cellZ = (r) => r * CELL + CELL / 2;

export function webglAvailable() {
  try {
    const c = document.createElement('canvas');
    const gl = c.getContext('webgl2') || c.getContext('webgl');
    gl?.getExtension('WEBGL_lose_context')?.loseContext(); // browsers allow only a few live contexts
    return !!gl;
  } catch { return false; }
}

function makeTileTexture() {
  const s = 128;
  const cv = document.createElement('canvas');
  cv.width = cv.height = s;
  const g = cv.getContext('2d');
  g.fillStyle = '#e9e4d8';
  g.fillRect(0, 0, s, s);
  g.fillStyle = '#ddd6c6';
  g.fillRect(6, 6, s - 12, s - 12);
  g.strokeStyle = 'rgba(0,0,0,0.06)';
  g.lineWidth = 2;
  g.strokeRect(6, 6, s - 12, s - 12);
  const tex = new THREE.CanvasTexture(cv);
  tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = 4;
  return tex;
}

function makeBallTexture() {
  const cv = document.createElement('canvas');
  cv.width = 128; cv.height = 64;
  const g = cv.getContext('2d');
  g.fillStyle = '#1e88ff';
  g.fillRect(0, 0, 128, 64);
  g.fillStyle = '#ffffff';
  g.fillRect(0, 27, 128, 10);           // equator band makes the rolling visible
  g.fillStyle = '#ffd54a';
  g.beginPath(); g.arc(32, 14, 7, 0, Math.PI * 2); g.fill();
  g.beginPath(); g.arc(96, 50, 7, 0, Math.PI * 2); g.fill();
  const tex = new THREE.CanvasTexture(cv);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function disposeTree(obj) {
  obj.traverse((o) => {
    if (o.geometry) o.geometry.dispose();
    const mats = Array.isArray(o.material) ? o.material : o.material ? [o.material] : [];
    for (const m of mats) {
      for (const v of Object.values(m)) if (v && v.isTexture) v.dispose();
      m.dispose();
    }
  });
}

export class TornadoMazeGame {
  /**
   * @param {HTMLElement} container element the canvas is inserted into
   * @param {object} opts { minimap: HTMLCanvasElement, pad: {up,down,left,right: HTMLElement}, callbacks }
   */
  constructor(container, { minimap, pad, onTime, onWin, onHit, onFirstMove, onPauseRequest } = {}) {
    this.container = container;
    this.cb = { onTime, onWin, onHit, onFirstMove, onPauseRequest };
    this.minimapCanvas = minimap;
    this.showMinimap = true;

    const lowPower = matchMedia('(pointer: coarse)').matches && Math.min(screen.width, screen.height) < 820;
    this.renderer = new THREE.WebGLRenderer({ antialias: !lowPower || devicePixelRatio < 2, powerPreference: 'high-performance' });
    this.scaler = new FrameScaler(this.renderer, lowPower ? 1.5 : 2);
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.domElement.className = 'game-canvas';
    this.renderer.domElement.setAttribute('aria-hidden', 'true');
    container.prepend(this.renderer.domElement);

    this.scene = new THREE.Scene();
    const sky = new THREE.Color(0xdce9f5);
    this.scene.background = sky;
    this.scene.fog = new THREE.Fog(sky, 40, 110);

    this.camera = new THREE.PerspectiveCamera(50, 1, 0.1, 400);
    this.lookTarget = new THREE.Vector3();

    this.scene.add(new THREE.HemisphereLight(0xffffff, 0xb9a98a, 1.6));
    this.sun = new THREE.DirectionalLight(0xfff4e0, 2.4);
    this.sun.castShadow = true;
    this.sun.shadow.mapSize.set(lowPower ? 1024 : 2048, lowPower ? 1024 : 2048);
    const sc = this.sun.shadow.camera;
    sc.left = sc.bottom = -34; sc.right = sc.top = 34; sc.near = 1; sc.far = 80;
    this.sun.shadow.bias = -0.0005;
    this.sun.shadow.normalBias = 0.04;
    this.scene.add(this.sun, this.sun.target);

    const ground = new THREE.Mesh(new THREE.PlaneGeometry(1000, 1000), new THREE.MeshStandardMaterial({ color: 0xc9d6b8, roughness: 1 }));
    ground.rotation.x = -Math.PI / 2;
    ground.position.y = -0.02;
    ground.receiveShadow = true;
    this.scene.add(ground);

    // Player ball — persistent across stages.
    this.player = new THREE.Mesh(
      new THREE.SphereGeometry(PLAYER_R, 40, 24),
      new THREE.MeshStandardMaterial({ map: makeBallTexture(), roughness: 0.35, metalness: 0.1, emissive: 0x0a2a55, emissiveIntensity: 0.35 }),
    );
    this.player.castShadow = true;
    this.scene.add(this.player);

    this.tileTex = makeTileTexture();
    this.stageGroup = null;
    this.keys = new Set();
    this.padState = { up: false, down: false, left: false, right: false };
    this.running = false;
    this.paused = false;
    this.clock = new THREE.Clock(false);
    this._tmpQ = new THREE.Quaternion();
    this._tmpV = new THREE.Vector3();

    this._bindInput(pad);
    this._onResize = () => this.resize();
    window.addEventListener('resize', this._onResize);
    this.resize();
  }

  // ---------- public API ----------

  start(stage) {
    this.stage = stage;
    this._buildStage(stage);
    this._resetRun();
    this.running = true;
    this.paused = false;
    this.clock.start();
    this.renderer.setAnimationLoop(() => this._frame());
  }

  restart() { this.start(this.stage); }

  pause() {
    if (!this.running || this.paused) return;
    this.paused = true;
    this._releaseInput();
    this.renderer.setAnimationLoop(null);
  }

  resume() {
    if (!this.running || !this.paused) return;
    this.paused = false;
    this.clock.getDelta(); // discard the time spent paused
    this.renderer.setAnimationLoop(() => this._frame());
  }

  stop() {
    this.running = false;
    this.paused = false;
    this._releaseInput();
    this.renderer.setAnimationLoop(null);
  }

  _releaseInput() { this.keys.clear(); for (const dir of Object.keys(this.padState)) this.padState[dir] = false; }

  setMinimap(on) {
    this.showMinimap = on;
    if (this.minimapCanvas) this.minimapCanvas.hidden = !on;
  }

  get elapsed() { return this.time; }

  resize() {
    const w = this.container.clientWidth || innerWidth;
    const h = this.container.clientHeight || innerHeight;
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    if (!this.running || this.paused) this._render();
  }

  // ---------- stage construction ----------

  _buildStage(stage) {
    if (this.stageGroup) {
      this.scene.remove(this.stageGroup);
      disposeTree(this.stageGroup);
    }
    const group = new THREE.Group();
    this.stageGroup = group;

    const maze = generateMaze(stage);
    this.maze = maze;
    const { grid, size, start, goal } = maze;
    const span = size * CELL;

    // Floor: one mesh, tiled texture.
    const tex = this.tileTex.clone();
    tex.needsUpdate = true;
    tex.repeat.set(size, size);
    const floor = new THREE.Mesh(new THREE.PlaneGeometry(span, span), new THREE.MeshStandardMaterial({ map: tex, roughness: 0.9 }));
    floor.rotation.x = -Math.PI / 2;
    floor.position.set(span / 2, 0, span / 2);
    floor.receiveShadow = true;
    group.add(floor);

    // Walls: a single InstancedMesh (one draw call instead of thousands of meshes).
    let wallCount = 0;
    for (const row of grid) for (const v of row) if (v === WALL) wallCount++;
    const hue = 0.08 + (stage / 50) * 0.55; // walls slowly shift colour as stages progress
    const wallMat = new THREE.MeshStandardMaterial({ color: new THREE.Color().setHSL(hue, 0.18, 0.42), roughness: 0.8 });
    const walls = new THREE.InstancedMesh(new THREE.BoxGeometry(CELL, WALL_H, CELL), wallMat, wallCount);
    walls.castShadow = walls.receiveShadow = true;
    const m = new THREE.Matrix4();
    const tint = new THREE.Color();
    let i = 0;
    for (let r = 0; r < size; r++) {
      for (let c = 0; c < size; c++) {
        if (grid[r][c] !== WALL) continue;
        m.makeTranslation(cellX(c), WALL_H / 2, cellZ(r));
        walls.setMatrixAt(i, m);
        const shade = 0.9 + ((r * 31 + c * 17) % 7) / 35; // subtle per-block variation
        walls.setColorAt(i, tint.setRGB(shade, shade, shade));
        i++;
      }
    }
    walls.instanceMatrix.needsUpdate = true;
    group.add(walls);

    // Wall caps: a thin gold trim that reads well from above.
    const caps = new THREE.InstancedMesh(new THREE.BoxGeometry(CELL, 0.12, CELL), new THREE.MeshStandardMaterial({ color: 0xb8994a, roughness: 0.55, metalness: 0.25 }), wallCount);
    i = 0;
    for (let r = 0; r < size; r++) for (let c = 0; c < size; c++) {
      if (grid[r][c] !== WALL) continue;
      m.makeTranslation(cellX(c), WALL_H + 0.06, cellZ(r));
      caps.setMatrixAt(i++, m);
    }
    caps.instanceMatrix.needsUpdate = true;
    group.add(caps);

    // Start pad.
    const startPad = new THREE.Mesh(new THREE.PlaneGeometry(CELL * 0.9, CELL * 0.9), new THREE.MeshStandardMaterial({ color: 0x7fb8ff, roughness: 0.6 }));
    startPad.rotation.x = -Math.PI / 2;
    startPad.position.set(cellX(start.c), 0.01, cellZ(start.r));
    group.add(startPad);

    // Goal: gold tile + light beam + spinning ring.
    const goalGroup = new THREE.Group();
    goalGroup.position.set(cellX(goal.c), 0, cellZ(goal.r));
    const goalTile = new THREE.Mesh(new THREE.PlaneGeometry(CELL * 0.92, CELL * 0.92), new THREE.MeshStandardMaterial({ color: 0xffc400, emissive: 0xffa000, emissiveIntensity: 0.6, roughness: 0.3, metalness: 0.4 }));
    goalTile.rotation.x = -Math.PI / 2;
    goalTile.position.y = 0.02;
    const beam = new THREE.Mesh(
      new THREE.CylinderGeometry(1.3, 1.6, 14, 32, 1, true),
      new THREE.MeshBasicMaterial({ color: 0xffd54a, transparent: true, opacity: 0.22, side: THREE.DoubleSide, depthWrite: false, blending: THREE.AdditiveBlending, fog: false }),
    );
    beam.position.y = 7;
    const ring = new THREE.Mesh(new THREE.TorusGeometry(1.5, 0.12, 12, 48), new THREE.MeshStandardMaterial({ color: 0xffd54a, emissive: 0xffb300, emissiveIntensity: 1 }));
    ring.rotation.x = Math.PI / 2;
    ring.position.y = 1.2;
    goalGroup.add(goalTile, beam, ring);
    group.add(goalGroup);
    this.goal = { group: goalGroup, beam, ring, x: cellX(goal.c), z: cellZ(goal.r) };

    // Tornadoes.
    this.tornadoes = [];
    const count = tornadoCount(stage);
    if (count) {
      const funnelPts = [];
      for (let k = 0; k <= 12; k++) {
        const y = (k / 12) * 3.4;
        funnelPts.push(new THREE.Vector2(0.18 + Math.pow(k / 12, 1.6) * 1.45, y));
      }
      const funnelGeo = new THREE.LatheGeometry(funnelPts, 28);
      const funnelMat = new THREE.MeshStandardMaterial({ color: 0x8e9aa8, transparent: true, opacity: 0.62, side: THREE.DoubleSide, depthWrite: false, roughness: 1 });
      const ringGeo = new THREE.TorusGeometry(1, 0.07, 6, 28);
      const ringMat = new THREE.MeshStandardMaterial({ color: 0x5f6b78, transparent: true, opacity: 0.75 });
      const speed = tornadoSpeed(stage);
      for (const cell of tornadoSpawns(maze, count)) {
        const tg = new THREE.Group();
        const funnel = new THREE.Mesh(funnelGeo, funnelMat);
        funnel.castShadow = true;
        tg.add(funnel);
        const rings = [];
        for (let k = 0; k < 3; k++) {
          const rr = new THREE.Mesh(ringGeo, ringMat);
          rr.rotation.x = Math.PI / 2;
          rr.position.y = 0.7 + k * 1.0;
          rr.scale.setScalar(0.45 + k * 0.42);
          tg.add(rr);
          rings.push(rr);
        }
        tg.position.set(cellX(cell.c), 0, cellZ(cell.r));
        group.add(tg);
        this.tornadoes.push({ mesh: tg, rings, from: cell, to: cell, prev: null, t: 1, speed: speed * (0.85 + maze.rand() * 0.3), phase: maze.rand() * 6 });
      }
    }

    this.scene.add(group);

    // Scoring.
    this.pathCells = shortestPathLength(grid, start, goal);
    this.par = parTime(this.pathCells, PLAYER_SPEED / CELL, stage);

    this._buildMinimap();
  }

  _resetRun() {
    const { start } = this.maze;
    this.player.position.set(cellX(start.c), PLAYER_R, cellZ(start.r));
    this.player.quaternion.identity();
    this.time = 0;
    this.moved = false;
    this.invuln = 0;
    this.stun = 0;
    this.shake = 0;
    this.won = false;
    this.keys.clear();
    // Camera starts high above the whole maze and swoops down to the ball.
    const span = this.maze.size * CELL;
    this.camera.position.set(span / 2, span * 0.95 + 20, span * 0.9 + 10);
    this.lookTarget.set(span / 2, 0, span / 2);
    this.camera.lookAt(this.lookTarget);
    this.clock.getDelta();
    this.cb.onTime?.(0);
  }

  // ---------- input ----------

  _bindInput(pad) {
    const map = {
      ArrowUp: 'up', KeyW: 'up', ArrowDown: 'down', KeyS: 'down',
      ArrowLeft: 'left', KeyA: 'left', ArrowRight: 'right', KeyD: 'right',
    };
    window.addEventListener('keydown', (e) => {
      if (!this.running || this.paused) return;
      const dir = map[e.code];
      if (dir) { this.keys.add(dir); e.preventDefault(); }
    });
    window.addEventListener('keyup', (e) => { const dir = map[e.code]; if (dir) this.keys.delete(dir); });
    window.addEventListener('blur', () => { this.keys.clear(); for (const k in this.padState) this.padState[k] = false; });

    if (pad) {
      for (const [dir, el] of Object.entries(pad)) {
        if (!el) continue;
        const on = (e) => { e.preventDefault(); capturePointer(el, e.pointerId); this.padState[dir] = true; el.classList.add('is-pressed'); navigator.vibrate?.(8); };
        const off = () => { this.padState[dir] = false; el.classList.remove('is-pressed'); };
        el.addEventListener('pointerdown', on);
        el.addEventListener('pointerup', off);
        el.addEventListener('pointercancel', off);
        el.addEventListener('lostpointercapture', off);
        el.addEventListener('contextmenu', (e) => e.preventDefault());
      }
    }
    this._gpStartWasDown = false;
  }

  _readInput() {
    let x = 0, z = 0;
    const k = this.keys, p = this.padState;
    if (k.has('left') || p.left) x -= 1;
    if (k.has('right') || p.right) x += 1;
    if (k.has('up') || p.up) z -= 1;
    if (k.has('down') || p.down) z += 1;

    const pads = navigator.getGamepads ? navigator.getGamepads() : [];
    for (const gp of pads) {
      if (!gp) continue;
      const ax = gp.axes[0] || 0, az = gp.axes[1] || 0;
      if (Math.hypot(ax, az) > 0.25) { x += ax; z += az; }
      const b = gp.buttons;
      if (b[12]?.pressed) z -= 1;
      if (b[13]?.pressed) z += 1;
      if (b[14]?.pressed) x -= 1;
      if (b[15]?.pressed) x += 1;
      const startDown = !!b[9]?.pressed;
      if (startDown && !this._gpStartWasDown) this.cb.onPauseRequest?.();
      this._gpStartWasDown = startDown;
      break;
    }

    const len = Math.hypot(x, z);
    if (len > 1) { x /= len; z /= len; } // no faster diagonals
    return { x, z };
  }

  // ---------- physics ----------

  _isWallCell(r, c) {
    const g = this.maze.grid;
    return r < 0 || c < 0 || r >= g.length || c >= g.length || g[r][c] === WALL;
  }

  /** Circle (ball) vs axis-aligned wall cells. */
  _collides(x, z) {
    const R = PLAYER_R * 0.98;
    const c0 = Math.floor((x - R) / CELL), c1 = Math.floor((x + R) / CELL);
    const r0 = Math.floor((z - R) / CELL), r1 = Math.floor((z + R) / CELL);
    for (let r = r0; r <= r1; r++) {
      for (let c = c0; c <= c1; c++) {
        if (!this._isWallCell(r, c)) continue;
        const nx = Math.max(c * CELL, Math.min(x, (c + 1) * CELL));
        const nz = Math.max(r * CELL, Math.min(z, (r + 1) * CELL));
        if ((x - nx) ** 2 + (z - nz) ** 2 < R * R) return true;
      }
    }
    return false;
  }

  _movePlayer(input, dt) {
    const pos = this.player.position;
    const step = PLAYER_SPEED * dt;
    const startX = pos.x, startZ = pos.z;
    let dx = input.x * step, dz = input.z * step;

    // Lane assist: when pushing along one axis into an open corridor, ease the ball onto
    // the corridor's centre line so turning into side passages doesn't snag on corners.
    const col = Math.floor(pos.x / CELL), row = Math.floor(pos.z / CELL);
    if (dz !== 0 && Math.abs(input.x) < 0.3) {
      const nextRow = row + Math.sign(dz);
      if (!this._isWallCell(nextRow, col)) {
        const off = cellX(col) - pos.x;
        dx += Math.sign(off) * Math.min(Math.abs(off), step * 0.8);
      }
    } else if (dx !== 0 && Math.abs(input.z) < 0.3) {
      const nextCol = col + Math.sign(dx);
      if (!this._isWallCell(row, nextCol)) {
        const off = cellZ(row) - pos.z;
        dz += Math.sign(off) * Math.min(Math.abs(off), step * 0.8);
      }
    }

    if (dx && !this._collides(pos.x + dx, pos.z)) pos.x += dx;
    if (dz && !this._collides(pos.x, pos.z + dz)) pos.z += dz;

    // Roll the ball by the distance actually travelled.
    const mx = pos.x - startX, mz = pos.z - startZ;
    const dist = Math.hypot(mx, mz);
    if (dist > 1e-5) {
      this._tmpV.set(mz, 0, -mx).normalize();
      this._tmpQ.setFromAxisAngle(this._tmpV, dist / PLAYER_R);
      this.player.quaternion.premultiply(this._tmpQ);
    }
    return dist;
  }

  _updateTornadoes(dt) {
    const grid = this.maze.grid;
    const pr = Math.floor(this.player.position.z / CELL);
    const pc = Math.floor(this.player.position.x / CELL);
    for (const tn of this.tornadoes) {
      tn.t += dt * tn.speed;
      while (tn.t >= 1) {
        tn.t -= 1;
        const here = tn.to;
        let options = openNeighbours(grid, here.r, here.c).filter((n) => !tn.prev || n.r !== tn.prev.r || n.c !== tn.prev.c);
        if (!options.length) options = openNeighbours(grid, here.r, here.c);
        let next;
        // Mild homing on later stages: sometimes take the branch that heads toward the ball.
        if (this.stage > 30 && options.length > 1 && this.maze.rand() < 0.35) {
          next = options.reduce((a, b) => (Math.abs(a.r - pr) + Math.abs(a.c - pc) <= Math.abs(b.r - pr) + Math.abs(b.c - pc) ? a : b));
        } else {
          next = options[Math.floor(this.maze.rand() * options.length)];
        }
        tn.prev = here; tn.from = here; tn.to = next;
      }
      const x = cellX(tn.from.c) + (cellX(tn.to.c) - cellX(tn.from.c)) * tn.t;
      const z = cellZ(tn.from.r) + (cellZ(tn.to.r) - cellZ(tn.from.r)) * tn.t;
      tn.phase += dt;
      tn.mesh.position.set(x + Math.sin(tn.phase * 3.1) * 0.25, 0, z + Math.cos(tn.phase * 2.7) * 0.25);
      tn.mesh.rotation.y += dt * 9;
      tn.rings.forEach((rg, k) => { rg.rotation.z += dt * (4 + k * 2); rg.position.x = Math.sin(tn.phase * 4 + k) * 0.15; });

      if (this.invuln <= 0) {
        const d = Math.hypot(tn.mesh.position.x - this.player.position.x, tn.mesh.position.z - this.player.position.z);
        if (d < PLAYER_R + TORNADO_R) this._hit();
      }
    }
  }

  _hit() {
    this.time += HIT_PENALTY;
    this.invuln = INVULNERABLE;
    this.stun = STUN;
    this.shake = 0.45;
    navigator.vibrate?.([60, 40, 60]);
    this.cb.onHit?.();
  }

  // ---------- frame ----------

  _frame() {
    const dt = Math.min(this.clock.getDelta(), 0.05); // clamp so a hitch can't tunnel through walls
    const input = this._readInput();

    if (!this.won) {
      if (this.stun > 0) {
        this.stun -= dt;
        this.player.rotateY(dt * 20);
      } else if (input.x || input.z) {
        const moved = this._movePlayer(input, dt);
        if (moved > 0 && !this.moved) { this.moved = true; this.cb.onFirstMove?.(); }
      }
      if (this.moved) this.time += dt; // the clock starts on the first move
      this.invuln = Math.max(0, this.invuln - dt);
      this.player.visible = this.invuln <= 0 || Math.floor(this.invuln * 12) % 2 === 0;
      if (this.tornadoes.length) this._updateTornadoes(dt);

      const d = Math.hypot(this.player.position.x - this.goal.x, this.player.position.z - this.goal.z);
      if (d < CELL * 0.5) this._win();
      this.cb.onTime?.(this.time);
    }

    // Goal animation.
    const now = performance.now() / 1000;
    this.goal.ring.rotation.z += dt * 1.5;
    this.goal.ring.position.y = 1.2 + Math.sin(now * 2.5) * 0.35;
    this.goal.beam.material.opacity = 0.16 + Math.sin(now * 3) * 0.06;

    this._updateCamera(dt);
    this._render();
    if (this.showMinimap) this._drawMinimap();
  }

  _win() {
    this.won = true;
    this.player.visible = true;
    const result = { stage: this.stage, time: this.time, par: this.par };
    this.cb.onWin?.(result);
  }

  _updateCamera(dt) {
    const p = this.player.position;
    const portrait = this.camera.aspect < 1;
    const height = portrait ? 40 : 26;
    const back = portrait ? 14 : 17;
    const k = 1 - Math.exp(-dt * (this.moved ? 6 : 2.6));
    this.camera.position.x += (p.x - this.camera.position.x) * k;
    this.camera.position.y += (height - this.camera.position.y) * k;
    this.camera.position.z += (p.z + back - this.camera.position.z) * k;
    this.lookTarget.lerp(p, k);
    this.camera.lookAt(this.lookTarget);
    if (this.shake > 0) {
      this.shake -= dt;
      const s = this.shake * 0.8;
      this.camera.position.x += (Math.random() - 0.5) * s;
      this.camera.position.z += (Math.random() - 0.5) * s;
    }
    // Keep the shadow-casting light (and its small shadow frustum) centred on the ball.
    this.sun.position.set(p.x + 10, 34, p.z + 8);
    this.sun.target.position.copy(p);
  }

  _render() { if (this.running && !this.paused) this.scaler.tick(); this.renderer.render(this.scene, this.camera); }

  // ---------- minimap ----------

  _buildMinimap() {
    const cv = this.minimapCanvas;
    if (!cv) return;
    const { grid, size, goal } = this.maze;
    const px = Math.max(2, Math.floor(160 / size));
    const dim = px * size;
    const dpr = Math.min(devicePixelRatio || 1, 2);
    cv.width = dim * dpr; cv.height = dim * dpr;
    cv.style.width = `${dim}px`; cv.style.height = `${dim}px`;
    const bg = document.createElement('canvas');
    bg.width = cv.width; bg.height = cv.height;
    const g = bg.getContext('2d');
    g.scale(dpr, dpr);
    g.fillStyle = 'rgba(20,20,20,0.85)';
    g.fillRect(0, 0, dim, dim);
    g.fillStyle = '#e9e4d8';
    for (let r = 0; r < size; r++) for (let c = 0; c < size; c++) if (grid[r][c] === OPEN) g.fillRect(c * px, r * px, px, px);
    g.fillStyle = '#ffc400';
    g.fillRect(goal.c * px, goal.r * px, px, px);
    this.mm = { bg, px, dpr, ctx: cv.getContext('2d') };
    this.setMinimap(this.showMinimap);
  }

  _drawMinimap() {
    if (!this.mm) return;
    const { bg, px, dpr, ctx } = this.mm;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.drawImage(bg, 0, 0);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const s = px / CELL;
    ctx.fillStyle = '#8e9aa8';
    for (const tn of this.tornadoes) {
      ctx.beginPath(); ctx.arc(tn.mesh.position.x * s, tn.mesh.position.z * s, Math.max(2, px * 0.6), 0, Math.PI * 2); ctx.fill();
    }
    ctx.fillStyle = '#1e88ff';
    ctx.strokeStyle = '#fff';
    ctx.lineWidth = 1;
    ctx.beginPath(); ctx.arc(this.player.position.x * s, this.player.position.z * s, Math.max(2.5, px * 0.6), 0, Math.PI * 2); ctx.fill(); ctx.stroke();
  }
}
