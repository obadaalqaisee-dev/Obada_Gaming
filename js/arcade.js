// Shared shell for the 2D canvas games: loop, HUD, pause / game-over panels, unified input
// (keyboard, gamepad, virtual joystick, D-pad, action button, swipe, pointer) and score saving.
import { t } from './i18n.js';
import { store } from './storage.js';
import { sfx } from './audio.js';
import { api } from './api.js';
import { drawThumb } from './thumbs.js';
import { capturePointer, esc } from './dom.js';

const KEYMAP = {
  ArrowUp: 'up', KeyW: 'up', ArrowDown: 'down', KeyS: 'down',
  ArrowLeft: 'left', KeyA: 'left', ArrowRight: 'right', KeyD: 'right',
  Space: 'action', Enter: 'action', KeyJ: 'action', KeyX: 'action', KeyK: 'action',
};
const isTouch = () => matchMedia('(pointer: coarse)').matches;

export const DIFFICULTIES = { easy: 0.75, normal: 1, hard: 1.35 };
export const SCORE_MULT = { easy: 0.75, normal: 1, hard: 1.5 };

export class Arcade {
  constructor(root, { onExit, onScore, onFinish, onStart } = {}) {
    this.onStart = onStart;
    this.root = root;
    this.onExit = onExit;
    this.onScore = onScore;
    this.onFinish = onFinish;
    this.difficulty = 'normal';
    this.raw = 0;
    const q = (s) => root.querySelector(s);
    this.el = {
      canvas: q('.arcade-canvas'), title: q('[data-a="title"]'), score: q('[data-a="score"]'), info: q('[data-a="info"]'),
      start: q('[data-a="start"]'), startTitle: q('[data-a="startTitle"]'), startDesc: q('[data-a="startDesc"]'),
      startHow: q('[data-a="startHow"]'), startBest: q('[data-a="startBest"]'), playBtn: q('[data-a="play"]'),
      pause: q('[data-a="pausePanel"]'), over: q('[data-a="overPanel"]'), overScore: q('[data-a="overScore"]'),
      overBest: q('[data-a="overBest"]'), overRecord: q('[data-a="overRecord"]'), overRank: q('[data-a="overRank"]'), overGlobal: q('[data-a="overGlobal"]'),
      joy: q('[data-a="joy"]'), knob: q('[data-a="knob"]'), dpad: q('[data-a="dpad"]'), actionBtn: q('[data-a="action"]'),
      toast: q('[data-a="toast"]'), error: q('[data-a="error"]'), errorText: q('[data-a="errorText"]'),
      diff: q('[data-a="diff"]'), overDiff: q('[data-a="overDiff"]'), fsBtn: q('[data-a="fullscreen"]'),
    };
    this.ctx = this.el.canvas.getContext('2d');
    this.state = 'closed'; // closed | loading | ready | playing | paused | over
    this.held = new Set();
    this.joy = { x: 0, y: 0, id: null };
    this.score = 0;
    this._raf = 0;
    this._last = 0;
    this._shake = 0;
    this._bind();
  }

  // ------------------------------------------------------------------ lifecycle

  async open(entry) {
    const run = this._run = {}; // identifies this launch; a newer open() or close() replaces it
    this.entry = entry;
    this.state = 'loading';
    this.root.hidden = false;
    this.root.dataset.game = entry.id;
    this._hidePanels();
    this.el.title.textContent = t(entry.titleKey);
    this.el.score.textContent = '0';
    this.el.info.textContent = '';
    this._layoutControls(entry.controls || {});
    this.resize();
    try {
      const mod = await import(`./games/${entry.id}.js`);
      if (this._run !== run) return;
      this.game = mod.default.create(this._api());
      this.game.resize?.(this.w, this.h);
      this.game.reset();
      this._renderOnce();
      this._showStart();
    } catch (err) {
      if (this._run !== run) return;
      console.error(err);
      this.state = 'error';
      this.el.errorText.textContent = t(err.code === 'webgl' ? 'error.webgl' : 'error.load');
      this.el.error.hidden = false;
    }
  }

  close() {
    if (this.state === 'closed') return;
    this.state = 'closed';
    this._run = null;
    cancelAnimationFrame(this._raf);
    const { game } = this;
    this.game = null;
    try { game?.onPause?.(); game?.destroy?.(); } catch (err) { console.error(err); }
    if (document.fullscreenElement === this.root) document.exitFullscreen?.().catch(() => {});
    this.held.clear();
    this._resetJoy();
    this.root.hidden = true;
    this._hidePanels();
  }

  start() {
    if (!this.game) return;
    this._hidePanels();
    this.score = 0; this.raw = 0;
    this.el.score.textContent = '0';
    this.root.dataset.difficulty = this.difficulty;
    this.game.reset();
    this.state = 'playing';
    store.notePlay(this.entry.id);
    api.notePlay(this.entry.id);
    this.onStart?.(this.entry.id);
    sfx.start();
    this._loop();
  }

  pause() {
    if (this.state !== 'playing') return;
    this.state = 'paused';
    cancelAnimationFrame(this._raf);
    this.held.clear();
    this._resetJoy();
    this.game?.onPause?.();
    this.el.pause.hidden = false;
    this.el.pause.querySelector('button')?.focus();
  }

  resume() {
    if (this.state !== 'paused') return;
    this.el.pause.hidden = true;
    this.state = 'playing';
    this.game?.onResume?.();
    this._loop();
  }

  togglePause() { if (this.state === 'playing') this.pause(); else if (this.state === 'paused') this.resume(); }

  gameOver() {
    if (this.state !== 'playing') return;
    this.state = 'over';
    cancelAnimationFrame(this._raf);
    this.game?.onPause?.();
    this._renderOnce();
    const id = this.entry.id;
    this.el.overDiff.textContent = `${t(`diff.${this.difficulty}`)} · ×${SCORE_MULT[this.difficulty]}`;
    const prevBest = store.bestScore(id);
    const rank = store.addScore(id, this.score);
    const record = this.score > 0 && (prevBest == null || this.score > prevBest);
    this.el.overScore.textContent = this.score.toLocaleString();
    this.el.overBest.textContent = t('arc.best', { n: (store.bestScore(id) ?? 0).toLocaleString() });
    this.el.overRecord.hidden = !record;
    this.el.overRank.textContent = rank > 0 && rank <= 10 ? t('arc.rank', { n: rank }) : '';
    this.el.overGlobal.textContent = '';
    if (this.score > 0 && api.online) {
      const runEntry = this.entry;
      api.submitScore(id, this.score).then((r) => {
        if (r && this.entry === runEntry && this.state === 'over') this.el.overGlobal.textContent = t('arc.globalRank', { n: r.rank });
        this.onScore?.(id, this.score, record, r); // once: after the server has stored it
      });
    }
    this.onFinish?.(id, this.score, { record, difficulty: this.difficulty });
    this.el.over.hidden = false;
    this.el.over.querySelector('button')?.focus();
    record ? sfx.win() : sfx.hit();
  }

  resize() {
    const dpr = Math.min(devicePixelRatio || 1, isTouch() ? 1.5 : 2);
    this.w = this.root.clientWidth || innerWidth;
    this.h = this.root.clientHeight || innerHeight;
    this.dpr = dpr;
    this.el.canvas.width = Math.round(this.w * dpr);
    this.el.canvas.height = Math.round(this.h * dpr);
    this.game?.resize?.(this.w, this.h);
    if (this.state !== 'playing') this._renderOnce();
  }

  // ------------------------------------------------------------------ API given to games

  _api() {
    const self = this;
    return {
      get w() { return self.w; },
      get h() { return self.h; },
      get touch() { return isTouch(); },
      /** Phone held sideways: little height, controls in both bottom corners. */
      get landscape() { return isTouch() && self.h < 500 && self.w > self.h; },
      /** Screen insets the game should keep clear (HUD on top, touch controls at the bottom). */
      get safe() { return self._safe(); },
      get lang() { return document.documentElement.lang; },
      get dpr() { return self.dpr; },
      /** Container for games that add their own (e.g. WebGL) canvas underneath the 2D overlay canvas. */
      root: self.root,
      // A trailing mark (! ? …) belongs to the Arabic sentence although the canvas itself is left-to-right.
      t: (key, vars) => { const s = t(key, vars); return document.documentElement.lang === 'ar' && /[!?؟.…]$/.test(s) ? `${s}\u200f` : s; },
      sfx,
      held: (a) => self.held.has(a) || self._gpHeld(a),
      axis: () => self._axis(),
      // Games work with raw points; the shown/saved score includes the difficulty multiplier.
      setScore(n) { self.raw = Math.max(0, n); self.score = Math.floor(self.raw * SCORE_MULT[self.difficulty]); self.el.score.textContent = self.score.toLocaleString(); },
      addScore(n) { this.setScore(self.raw + n); },
      get score() { return self.raw; },
      /** 'easy' | 'normal' | 'hard' */
      get difficulty() { return self.difficulty; },
      /** Intensity multiplier: 0.75 easy, 1 normal, 1.35 hard. */
      get dm() { return DIFFICULTIES[self.difficulty]; },
      pause: () => self.pause(),
      get playing() { return self.state === 'playing'; },
      setInfo(text) { self.el.info.textContent = text; },
      toast: (text, ms = 1400) => self._toast(text, ms),
      shake: (s = 8) => { self._shake = Math.max(self._shake, s); },
      vibrate: (p) => navigator.vibrate?.(p),
      over: () => self.gameOver(),
    };
  }

  _safe() {
    const touch = isTouch();
    const c = this.entry?.controls || {};
    const landscapeSmall = this.h < 500 && this.w > this.h;
    let bottom = 16;
    if (touch && !landscapeSmall && (c.pad || c.action)) bottom = c.pad === 'dpad' ? 200 : 170;
    return { top: 76, bottom, left: 12, right: 12 };
  }

  // ------------------------------------------------------------------ loop

  _loop() {
    cancelAnimationFrame(this._raf);
    this._last = performance.now();
    const frame = (now) => {
      if (this.state !== 'playing') return;
      const dt = Math.min((now - this._last) / 1000, 0.05);
      this._last = now;
      this._pollGamepad();
      this.game.update(dt);
      if (this.state === 'playing' || this.state === 'over') this._draw(dt);
      if (this.state === 'playing') this._raf = requestAnimationFrame(frame);
    };
    this._raf = requestAnimationFrame(frame);
  }

  _draw(dt = 0) {
    const { ctx } = this;
    ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    ctx.direction = 'ltr'; // numbers & HUD layouts stay left-to-right in Arabic too
    if (this._shake > 0.2) {
      ctx.translate((Math.random() - 0.5) * this._shake, (Math.random() - 0.5) * this._shake);
      this._shake *= Math.pow(0.002, dt);
    } else this._shake = 0;
    this.game.render(ctx);
  }

  _renderOnce() { if (this.game) this._draw(0); }

  // ------------------------------------------------------------------ panels

  _hidePanels() {
    for (const k of ['start', 'pause', 'over', 'error']) this.el[k].hidden = true;
  }

  _showStart() {
    const e = this.entry;
    this.state = 'ready';
    this.el.startTitle.textContent = t(e.titleKey);
    const tag = this.root.querySelector('[data-a="startTag"]');
    tag.textContent = e.tagline ? t(e.tagline) : t(e.descKey);
    this.root.querySelector('[data-a="startFeats"]').innerHTML = (e.features || []).map((k) => `<li>${esc(t(k))}</li>`).join('');
    requestAnimationFrame(() => this.state === 'ready' && drawThumb(this.root.querySelector('[data-a="startCover"]'), e.id, 1.5));
    this.el.startDesc.textContent = t(e.howKey);
    this.el.startHow.textContent = t(isTouch() ? e.touchKey : e.keysKey);
    this.difficulty = store.difficulty(e.id);
    this._syncDiff();
    const best = store.bestScore(e.id);
    this.el.startBest.textContent = best != null ? t('arc.best', { n: best.toLocaleString() }) : '';
    this.el.start.hidden = false;
    this.el.playBtn.focus();
  }

  _syncDiff() {
    this.el.diff.querySelectorAll('[data-diff]').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.diff === this.difficulty)));
  }

  _toast(text, ms) {
    const el = this.el.toast;
    el.textContent = text;
    el.classList.add('is-visible');
    clearTimeout(this._toastT);
    this._toastT = setTimeout(() => el.classList.remove('is-visible'), ms);
  }

  // ------------------------------------------------------------------ input

  _layoutControls(c) {
    this.el.joy.hidden = c.pad !== 'joystick';
    this.el.dpad.hidden = c.pad !== 'dpad';
    this.el.actionBtn.hidden = !c.action;
    this.root.classList.toggle('has-action', !!c.action);
  }

  _press(a) {
    if (this.state !== 'playing') return;
    this.game.onPress?.(a);
  }

  _bind() {
    const r = this.root;
    window.addEventListener('keydown', (e) => {
      if (this.state === 'closed' || e.ctrlKey || e.metaKey || e.altKey) return;
      if (e.target.closest?.('input, textarea')) return;
      if (e.code === 'Escape' || e.code === 'KeyP') {
        e.preventDefault();
        if (this.state === 'playing' || this.state === 'paused') this.togglePause();
        else if (this.state === 'over' || this.state === 'ready' || this.state === 'error') this.onExit?.();
        return;
      }
      if (e.code === 'KeyR' && (this.state === 'over' || this.state === 'paused')) { this.start(); return; }
      const a = KEYMAP[e.code];
      if (!a) return;
      if (this.state === 'playing') {
        e.preventDefault();
        if (!e.repeat) { this.held.add(a); this._press(a); }
      }
    });
    window.addEventListener('keyup', (e) => { const a = KEYMAP[e.code]; if (a) this.held.delete(a); });
    window.addEventListener('blur', () => { this.held.clear(); this._resetJoy(); });
    window.addEventListener('resize', () => { if (this.state !== 'closed') this.resize(); });
    document.addEventListener('visibilitychange', () => { if (document.hidden) this.pause(); });

    // Buttons
    r.querySelector('[data-a="exit"]').addEventListener('click', () => this.onExit?.());
    r.querySelector('[data-a="pauseBtn"]').addEventListener('click', () => this.pause());
    this.el.playBtn.addEventListener('click', () => { sfx.unlock(); this.start(); });
    this.el.diff.addEventListener('click', (e) => {
      const b = e.target.closest('[data-diff]'); if (!b) return;
      this.difficulty = b.dataset.diff;
      store.setDifficulty(this.entry.id, this.difficulty);
      this._syncDiff(); sfx.click();
    });
    this.el.fsBtn.addEventListener('click', () => {
      if (document.fullscreenElement) document.exitFullscreen?.().catch(() => {});
      else this.root.requestFullscreen?.().catch(() => {});
    });
    r.querySelectorAll('[data-a="resume"]').forEach((b) => b.addEventListener('click', () => this.resume()));
    r.querySelectorAll('[data-a="retry"]').forEach((b) => b.addEventListener('click', () => this.start()));
    r.querySelectorAll('[data-a="menu"]').forEach((b) => b.addEventListener('click', () => this.onExit?.()));

    // D-pad & action button
    const hold = (el, a) => {
      const on = (e) => { e.preventDefault(); capturePointer(el, e.pointerId); el.classList.add('is-pressed'); this.held.add(a); this._press(a); navigator.vibrate?.(6); };
      const off = () => { el.classList.remove('is-pressed'); this.held.delete(a); };
      el.addEventListener('pointerdown', on);
      ['pointerup', 'pointercancel', 'lostpointercapture'].forEach((ev) => el.addEventListener(ev, off));
      el.addEventListener('contextmenu', (e) => e.preventDefault());
    };
    this.el.dpad.querySelectorAll('[data-dir]').forEach((b) => hold(b, b.dataset.dir));
    hold(this.el.actionBtn, 'action');

    // Virtual joystick
    const joy = this.el.joy;
    const moveJoy = (e) => {
      const rect = joy.getBoundingClientRect();
      const cx = rect.left + rect.width / 2, cy = rect.top + rect.height / 2;
      const max = rect.width * 0.38;
      let dx = e.clientX - cx, dy = e.clientY - cy;
      const len = Math.hypot(dx, dy);
      if (len > max) { dx = (dx / len) * max; dy = (dy / len) * max; }
      this.joy.x = dx / max; this.joy.y = dy / max;
      this.el.knob.style.transform = `translate(${dx}px, ${dy}px)`;
    };
    joy.addEventListener('pointerdown', (e) => { e.preventDefault(); capturePointer(joy, e.pointerId); this.joy.id = e.pointerId; moveJoy(e); });
    joy.addEventListener('pointermove', (e) => { if (e.pointerId === this.joy.id) moveJoy(e); });
    ['pointerup', 'pointercancel', 'lostpointercapture'].forEach((ev) => joy.addEventListener(ev, () => this._resetJoy()));

    // Canvas pointer + swipe
    const cv = this.el.canvas;
    let swipe = null;
    const local = (e) => { const b = cv.getBoundingClientRect(); return [e.clientX - b.left, e.clientY - b.top]; };
    cv.addEventListener('pointerdown', (e) => {
      if (this.state !== 'playing') return;
      e.preventDefault();
      const [x, y] = local(e);
      swipe = { x, y, id: e.pointerId, done: false };
      capturePointer(cv, e.pointerId);
      this.game.onPointer?.('down', x, y);
    });
    cv.addEventListener('pointermove', (e) => {
      if (this.state !== 'playing') return;
      const [x, y] = local(e);
      this.game.onPointer?.('move', x, y, e.buttons > 0 || e.pointerType === 'touch');
      if (swipe && swipe.id === e.pointerId && !swipe.done && this.entry.controls?.swipe) {
        const dx = x - swipe.x, dy = y - swipe.y;
        if (Math.hypot(dx, dy) > 24) {
          swipe.done = true;
          this._press(Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 'right' : 'left') : (dy > 0 ? 'down' : 'up'));
        }
      }
    });
    const up = (e) => {
      if (this.state === 'playing') { const [x, y] = local(e); this.game.onPointer?.('up', x, y); }
      swipe = null;
    };
    cv.addEventListener('pointerup', up);
    cv.addEventListener('pointercancel', up);
    cv.addEventListener('contextmenu', (e) => e.preventDefault());
  }

  _resetJoy() {
    this.joy.x = this.joy.y = 0; this.joy.id = null;
    if (this.el.knob) this.el.knob.style.transform = '';
  }

  _pollGamepad() {
    const pads = navigator.getGamepads ? [...navigator.getGamepads()] : [];
    const gp = pads.find(Boolean) || null;
    this._gp = gp;
    if (!gp) return;
    const b = gp.buttons;
    const now = { action: !!(b[0]?.pressed || b[1]?.pressed), up: !!b[12]?.pressed, down: !!b[13]?.pressed, left: !!b[14]?.pressed, right: !!b[15]?.pressed, pause: !!b[9]?.pressed };
    const prev = this._gpPrev || {};
    for (const k of ['action', 'up', 'down', 'left', 'right']) if (now[k] && !prev[k]) this._press(k);
    if (now.pause && !prev.pause) this.pause();
    this._gpPrev = now;
  }

  _gpHeld(a) {
    const gp = this._gp; if (!gp) return false;
    const b = gp.buttons, ax = gp.axes;
    switch (a) {
      case 'action': return !!(b[0]?.pressed || b[1]?.pressed);
      case 'up': return !!b[12]?.pressed || ax[1] < -0.5;
      case 'down': return !!b[13]?.pressed || ax[1] > 0.5;
      case 'left': return !!b[14]?.pressed || ax[0] < -0.5;
      case 'right': return !!b[15]?.pressed || ax[0] > 0.5;
      default: return false;
    }
  }

  _axis() {
    let x = 0, y = 0;
    const h = (a) => this.held.has(a);
    if (h('left')) x -= 1; if (h('right')) x += 1;
    if (h('up')) y -= 1; if (h('down')) y += 1;
    x += this.joy.x; y += this.joy.y;
    const gp = this._gp;
    if (gp) {
      const ax = gp.axes[0] || 0, ay = gp.axes[1] || 0;
      if (Math.hypot(ax, ay) > 0.2) { x += ax; y += ay; }
      const b = gp.buttons;
      if (b[14]?.pressed) x -= 1; if (b[15]?.pressed) x += 1;
      if (b[12]?.pressed) y -= 1; if (b[13]?.pressed) y += 1;
    }
    const len = Math.hypot(x, y);
    if (len > 1) { x /= len; y /= len; }
    return { x, y };
  }
}
