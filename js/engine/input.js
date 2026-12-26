// Unified input: keyboard, mouse (pointer lock), gamepad and touch, mapped to named actions.
import { capturePointer } from '../dom.js';

// bindings: { jump: ['Space', 'pad0', 'touch:jump'], fire: ['Mouse0', 'pad7'] }
const DEAD = 0.16;
const dz = (v) => (Math.abs(v) < DEAD ? 0 : (v - Math.sign(v) * DEAD) / (1 - DEAD));

export class Input {
  constructor(el, settings) {
    this.el = el; this.settings = settings;
    this.down = new Set(); this.hit = new Set(); this.touch = new Set();
    this.bind = {}; this.mouse = { dx: 0, dy: 0, wheel: 0 };
    this.stick = { x: 0, y: 0 }; this.look = { x: 0, y: 0 };
    this.enabled = false; this.wantLock = false; this.pad = null; this.prevPad = [];
    this.device = matchMedia('(pointer: coarse)').matches ? 'touch' : 'keyboard';
    this._l = [];
    const on = (t, ev, fn, o) => { t.addEventListener(ev, fn, o); this._l.push(() => t.removeEventListener(ev, fn, o)); };
    on(window, 'keydown', (e) => {
      if (!this.enabled || e.ctrlKey || e.metaKey || e.target.closest?.('input,textarea')) return;
      this.device = 'keyboard';
      if (e.code === 'Tab' || e.code === 'Space' || e.code.startsWith('Arrow') || e.code === 'AltLeft') e.preventDefault();
      if (!e.repeat) { this.down.add(e.code); this.hit.add(e.code); }
    });
    on(window, 'keyup', (e) => this.down.delete(e.code));
    on(window, 'blur', () => this.clear());
    on(el, 'mousedown', (e) => {
      if (!this.enabled || e.target.closest('button,[data-touch]')) return;
      if (this.wantLock && document.pointerLockElement !== el && this.device !== 'touch') { this.lock(); }
      this.down.add(`Mouse${e.button}`); this.hit.add(`Mouse${e.button}`);
    });
    on(window, 'mouseup', (e) => this.down.delete(`Mouse${e.button}`));
    on(window, 'mousemove', (e) => {
      if (this.enabled && document.pointerLockElement === el) { this.mouse.dx += clampMove(e.movementX); this.mouse.dy += clampMove(e.movementY); }
    });
    on(el, 'wheel', (e) => { if (this.enabled) { this.mouse.wheel += Math.sign(e.deltaY); e.preventDefault(); } }, { passive: false });
    on(el, 'contextmenu', (e) => e.preventDefault());
    on(document, 'pointerlockchange', () => {
      if (document.pointerLockElement === el) this.wasLocked = true;
      else if (this.wasLocked) { this.wasLocked = false; if (this.enabled && this.wantLock) this.onUnlock?.(); }
    });
  }

  lock() { try { const p = this.el.requestPointerLock?.(); p?.catch?.(() => {}); } catch { /* unsupported */ } }
  unlock() { this.wasLocked = false; if (document.pointerLockElement) document.exitPointerLock?.(); }
  setBindings(b) { this.bind = b; }
  clear() { this.down.clear(); this.hit.clear(); this.touch.clear(); this.stick.x = this.stick.y = 0; this.look.x = this.look.y = 0; this.mouse.dx = this.mouse.dy = this.mouse.wheel = 0; }

  /** Call once at the start of a frame. */
  poll() {
    const pads = navigator.getGamepads ? navigator.getGamepads() : [];
    this.pad = null;
    for (const p of pads) if (p?.connected) { this.pad = p; break; }
    if (this.pad) {
      this.pad.buttons.forEach((b, i) => { if (b.pressed && !this.prevPad[i]) { this.hit.add(`pad${i}`); this.device = 'gamepad'; } this.prevPad[i] = b.pressed; });
    }
  }
  /** Call at the end of a frame. */
  flush() { this.hit.clear(); this.mouse.dx = this.mouse.dy = this.mouse.wheel = 0; this.look.x = this.look.y = 0; }

  _code(c) { return c.startsWith('pad') ? !!this.pad?.buttons[+c.slice(3)]?.pressed : c.startsWith('touch:') ? this.touch.has(c.slice(6)) : this.down.has(c); }
  held(a) { return this.enabled && (this.touch.has(a) || (this.bind[a] || []).some((c) => this._code(c))); }
  pressed(a) { return this.enabled && (this.hit.has(`touch:${a}`) || (this.bind[a] || []).some((c) => this.hit.has(c))); }
  /** Analog 0..1 (gamepad triggers), 1 for digital keys. */
  value(a) {
    if (!this.enabled) return 0;
    let v = 0;
    for (const c of this.bind[a] || []) v = Math.max(v, c.startsWith('pad') ? this.pad?.buttons[+c.slice(3)]?.value || 0 : this._code(c) ? 1 : 0);
    return this.touch.has(a) ? 1 : v;
  }
  /** Movement vector, y forward-negative (screen style), length ≤ 1. */
  move() {
    if (!this.enabled) return { x: 0, y: 0 };
    let x = (this.held('right') ? 1 : 0) - (this.held('left') ? 1 : 0) + this.stick.x;
    let y = (this.held('down') ? 1 : 0) - (this.held('up') ? 1 : 0) + this.stick.y;
    if (this.pad) { x += dz(this.pad.axes[0] || 0); y += dz(this.pad.axes[1] || 0); }
    const l = Math.hypot(x, y); if (l > 1) { x /= l; y /= l; }
    return { x, y };
  }
  /** Look delta in radians for this frame. */
  lookDelta(dt) {
    if (!this.enabled) return { x: 0, y: 0 };
    const s = this.settings.sensitivity, inv = this.settings.invertY ? -1 : 1;
    let x = this.mouse.dx * 0.0022 * s + this.look.x * 0.006 * s, y = this.mouse.dy * 0.0022 * s + this.look.y * 0.006 * s;
    if (this.pad) { const ax = dz(this.pad.axes[2] || 0), ay = dz(this.pad.axes[3] || 0); x += ax * Math.abs(ax) * 3.4 * dt * s; y += ay * Math.abs(ay) * 2.4 * dt * s; }
    return { x, y: y * inv };
  }
  rumble(strong = 0.5, ms = 120) {
    this.pad?.vibrationActuator?.playEffect?.('dual-rumble', { duration: ms, strongMagnitude: strong, weakMagnitude: strong * 0.6 })?.catch?.(() => {});
    if (this.device === 'touch') navigator.vibrate?.(ms * 0.3);
  }

  /** Builds touch controls: a movement stick, a look area and labelled buttons. */
  buildTouch(host, { stick = true, look = false, buttons = [] } = {}) {
    host.innerHTML = '';
    host.classList.toggle('has-look', look);
    if (look) {
      const pad = document.createElement('div'); pad.className = 'st-look'; pad.dataset.touch = '';
      let last = null;
      pad.addEventListener('pointerdown', (e) => { last = [e.clientX, e.clientY]; capturePointer(pad, e.pointerId); this.device = 'touch'; });
      pad.addEventListener('pointermove', (e) => { if (!last) return; this.look.x += e.clientX - last[0]; this.look.y += e.clientY - last[1]; last = [e.clientX, e.clientY]; });
      for (const ev of ['pointerup', 'pointercancel']) pad.addEventListener(ev, () => { last = null; });
      host.append(pad);
    }
    if (stick) {
      const s = document.createElement('div'); s.className = 'st-stick'; s.dataset.touch = ''; s.innerHTML = '<i></i>';
      const knob = s.firstChild; let id = null;
      const mv = (e) => {
        const r = s.getBoundingClientRect(), m = r.width * 0.4;
        let x = e.clientX - r.left - r.width / 2, y = e.clientY - r.top - r.height / 2; const l = Math.hypot(x, y);
        if (l > m) { x *= m / l; y *= m / l; }
        this.stick.x = x / m; this.stick.y = y / m; knob.style.transform = `translate(${x}px,${y}px)`;
      };
      s.addEventListener('pointerdown', (e) => { id = e.pointerId; capturePointer(s, id); this.device = 'touch'; mv(e); });
      s.addEventListener('pointermove', (e) => { if (e.pointerId === id) mv(e); });
      for (const ev of ['pointerup', 'pointercancel']) s.addEventListener(ev, () => { id = null; this.stick.x = this.stick.y = 0; knob.style.transform = ''; });
      host.append(s);
    }
    const box = document.createElement('div'); box.className = 'st-tbtns'; host.append(box);
    for (const b of buttons) {
      const el = document.createElement('button'); el.type = 'button'; el.tabIndex = -1; el.className = `st-tbtn ${b.size || ''}`; el.textContent = b.label; el.dataset.touch = b.id; el.setAttribute('aria-label', b.name || b.id);
      const off = () => { this.touch.delete(b.id); el.classList.remove('on'); };
      el.addEventListener('pointerdown', (e) => { e.preventDefault(); capturePointer(el, e.pointerId); this.device = 'touch'; this.touch.add(b.id); this.hit.add(`touch:${b.id}`); el.classList.add('on'); navigator.vibrate?.(8); });
      for (const ev of ['pointerup', 'pointercancel', 'lostpointercapture']) el.addEventListener(ev, off);
      box.append(el);
    }
  }
  dispose() { this.unlock(); this._l.forEach((f) => f()); this.clear(); }
}
const clampMove = (v) => (Math.abs(v) > 300 ? 0 : v || 0); // some browsers report bogus spikes
