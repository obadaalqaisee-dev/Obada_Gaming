// Game UI toolkit: full-screen menus, option widgets, HUD layer, toasts, and keyboard / gamepad focus navigation.
// All dynamic text goes through textContent; `html` is only used for static markup written by the games.
export const lang = () => (document.documentElement.lang === 'ar' ? 'ar' : 'en');
/** Inline bilingual string. */
export const T = (en, ar) => (lang() === 'ar' ? ar : en);

export function h(tag, props = {}, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v == null || v === false) continue;
    if (k === 'class') el.className = v; else if (k === 'text') el.textContent = v; else if (k === 'html') el.innerHTML = v;
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v); else if (k === 'style') el.style.cssText = v; else el.setAttribute(k, v === true ? '' : v);
  }
  el.append(...kids.flat().filter((x) => x != null && x !== false)); return el;
}

export class UI {
  constructor(root, audio) {
    this.root = root; this.audio = audio; this.hudEl = h('div', { class: 'st-hud', hidden: true }); this.screenEl = h('div', { class: 'st-screens' }); this.toastEl = h('div', { class: 'st-toasts', 'aria-live': 'polite' }); this.banEl = h('div', { class: 'st-banner', 'aria-live': 'assertive' }); this.fpsEl = h('div', { class: 'st-fps', hidden: true });
    root.append(this.hudEl, this.banEl, this.toastEl, this.screenEl, this.fpsEl); this.onBack = null;
    this._key = (e) => this._nav(e); window.addEventListener('keydown', this._key);
  }
  get open() { return this.screenEl.childElementCount > 0; }
  clear() { this.screenEl.replaceChildren(); this.onBack = null; }
  _mount(el, back) {
    this.screenEl.replaceChildren(el); this.onBack = back || null;
    requestAnimationFrame(() => { el.classList.add('is-in'); if (!el.contains(document.activeElement)) (el.querySelector('[data-first]') || el.querySelector('button'))?.focus({ preventScroll: true }); });
    return el;
  }
  btn(label, go, { primary = false, sub = '', first = false, disabled = false, cls = '' } = {}) {
    return h('button', { type: 'button', class: `st-btn ${primary ? 'is-primary' : ''} ${cls}`, 'data-first': first || primary, disabled, onclick: () => { this.audio.unlock(); this.audio.ui('ok'); go(); }, onfocus: () => this.audio.ui('move') }, h('span', { text: label }), sub ? h('small', { text: sub }) : null);
  }
  /** Main menu: title block plus a vertical list. items: [{ label, sub, go, primary }] */
  menu({ title, tag = '', items, side = null, back = null }) {
    return this._mount(h('section', { class: 'st-screen st-main', role: 'dialog', 'aria-label': title },
      h('div', { class: 'st-main-l' }, h('div', { class: 'st-kicker', text: 'OBADA GAMING' }), h('h1', { class: 'st-title', text: title }), tag && h('p', { class: 'st-tag', text: tag }), h('nav', { class: 'st-list' }, items.filter(Boolean).map((i, k) => this.btn(i.label, i.go, { ...i, first: k === 0, cls: 'st-item' })))),
      side && h('div', { class: 'st-side' }, side)), back);
  }
  /** Generic panel. body: Node | Node[]; actions: [{ label, go, primary, disabled }] */
  panel({ title, kicker = '', body = [], actions = [], back = null, wide = false, cls = '', dim = true }) {
    const list = [...actions]; if (back) list.push({ label: T('Back', 'رجوع'), go: back, cls: 'is-ghost' });
    return this._mount(h('section', { class: `st-screen st-panel ${wide ? 'is-wide' : ''} ${dim ? 'is-dim' : ''} ${cls}`, role: 'dialog', 'aria-modal': 'true', 'aria-label': title },
      h('div', { class: 'st-box' }, h('header', {}, kicker && h('div', { class: 'st-kicker', text: kicker }), h('h2', { text: title })), h('div', { class: 'st-body' }, body), h('footer', { class: 'st-actions' }, list.map((a) => this.btn(a.label, a.go, a))))), back);
  }
  choice(label, options, value, on) {
    const row = h('div', { class: 'st-choice', role: 'radiogroup', 'aria-label': label }), box = h('div', { class: 'st-row' }, h('span', { class: 'st-label', text: label }), row);
    for (const [v, text, locked] of options) row.append(h('button', { type: 'button', class: 'st-opt', role: 'radio', 'aria-checked': String(v === value), disabled: locked, onclick: (e) => { row.querySelectorAll('.st-opt').forEach((b) => b.setAttribute('aria-checked', 'false')); e.currentTarget.setAttribute('aria-checked', 'true'); this.audio.ui('move'); on(v); } }, text));
    return box;
  }
  slider(label, value, on, { min = 0, max = 1, step = 0.05, fmt = (v) => `${Math.round(v * 100)}%` } = {}) {
    const out = h('output', { text: fmt(value) }), inp = h('input', { type: 'range', min, max, step, value, 'aria-label': label, oninput: () => { out.textContent = fmt(+inp.value); on(+inp.value); } });
    return h('label', { class: 'st-row' }, h('span', { class: 'st-label', text: label }), h('span', { class: 'st-range' }, inp, out));
  }
  toggle(label, value, on) { return this.choice(label, [[true, T('On', 'تشغيل')], [false, T('Off', 'إيقاف')]], value, on); }
  /** Selectable cards: [{ id, title, desc, meta, locked, art(canvas) }] */
  cards(items, value, on) {
    const grid = h('div', { class: 'st-cards', role: 'radiogroup' });
    for (const c of items) { const b = h('button', { type: 'button', class: 'st-card', role: 'radio', 'aria-checked': String(c.id === value), disabled: c.locked && !c.clickLocked, 'data-first': c.id === value, onclick: () => { grid.querySelectorAll('.st-card').forEach((x) => x.setAttribute('aria-checked', String(x === b))); this.audio.ui('move'); on(c.id); } }, c.art ? (() => { const cv = h('canvas', { width: 320, height: 150, 'aria-hidden': 'true' }); c.art(cv.getContext('2d'), 320, 150); return cv; })() : null, h('b', { text: c.title }), c.desc && h('small', { text: c.desc }), c.meta && h('em', { text: c.meta }), c.locked && h('i', { class: 'st-lock', text: '🔒' })); grid.append(b); }
    return grid;
  }
  bars(rows) { return h('div', { class: 'st-bars' }, rows.map(([l, v]) => h('div', { class: 'st-bar' }, h('span', { text: l }), h('i', {}, h('b', { style: `width:${Math.round(v * 100)}%` }))))); }
  stats(rows) { return h('dl', { class: 'st-stats' }, rows.map(([k, v]) => h('div', {}, h('dt', { text: k }), h('dd', { text: v })))); }
  table(head, rows, mark = -1) { return h('table', { class: 'st-table' }, h('thead', {}, h('tr', {}, head.map((x) => h('th', { text: x })))), h('tbody', {}, rows.map((r, i) => h('tr', { class: i === mark ? 'is-you' : '' }, r.map((x) => h('td', { text: x })))))); }
  text(t, cls = '') { return h('p', { class: `st-text ${cls}`, text: t }); }
  keys(rows) { return h('div', { class: 'st-keys' }, rows.map(([k, d]) => h('div', {}, h('kbd', { text: k }), h('span', { text: d })))); }

  /** Replace HUD markup; returns { key: element } for every [data-h]. */
  hud(html) { this.hudEl.innerHTML = html; const r = {}; this.hudEl.querySelectorAll('[data-h]').forEach((e) => { r[e.dataset.h] = e; }); return r; }
  showHud(on) { this.hudEl.hidden = !on; }
  toast(text, kind = '') { const e = h('div', { class: `st-toast ${kind}`, text }); this.toastEl.append(e); while (this.toastEl.childElementCount > 4) this.toastEl.firstChild.remove(); setTimeout(() => e.classList.add('out'), 2600); setTimeout(() => e.remove(), 3000); }
  /** Large centred announcement (GOAL!, FINAL LAP, 3-2-1…). */
  banner(text, sub = '', ms = 2000, cls = '') { clearTimeout(this._bt); this.banEl.className = `st-banner is-on ${cls}`; this.banEl.replaceChildren(h('b', { text }), sub ? h('span', { text: sub }) : ''); this.banEl.firstChild.getAnimations?.().forEach((a) => a.play()); this._bt = setTimeout(() => this.banEl.classList.remove('is-on'), ms); }
  subtitle(who, text, ms = 4500) { clearTimeout(this._st); this.subEl ||= this.root.appendChild(h('div', { class: 'st-sub', 'aria-live': 'polite' })); this.subEl.replaceChildren(who ? h('b', { text: `${who}: ` }) : '', text); this.subEl.classList.add('is-on'); this._st = setTimeout(() => this.subEl.classList.remove('is-on'), ms); }

  // ---- focus navigation (arrows + gamepad)
  _move(dx, dy) {
    const s = this.screenEl.firstChild; if (!s) return; const list = [...s.querySelectorAll('button:not(:disabled),input')].filter((e) => e.offsetParent !== null), cur = document.activeElement;
    if (!list.includes(cur)) { list[0]?.focus(); return; } const a = cur.getBoundingClientRect(), ax = a.left + a.width / 2, ay = a.top + a.height / 2; let best = null, bs = 1e9;
    for (const e of list) { if (e === cur) continue; const b = e.getBoundingClientRect(), x = b.left + b.width / 2 - ax, y = b.top + b.height / 2 - ay, along = x * dx + y * dy, across = Math.abs(x * dy) + Math.abs(y * dx); if (along < 4) continue; const sc = along + across * 2.5; if (sc < bs) { bs = sc; best = e; } }
    best?.focus(); best?.scrollIntoView({ block: 'nearest' });
  }
  _nav(e) {
    if (!this.open || this.root.hidden) return; const d = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] }[e.code];
    if (d) { if (document.activeElement?.type === 'range' && d[0]) return; e.preventDefault(); this._move(...d); } else if (e.code === 'Escape' && this.onBack) { e.preventDefault(); e.stopImmediatePropagation(); this.audio.ui('back'); this.onBack(); }
  }
  pollPad(pad) {
    if (!this.open || !pad) { this._pp = null; return; } const ax = pad.axes[0] || 0, ay = pad.axes[1] || 0, b = (i) => !!pad.buttons[i]?.pressed, now = { u: b(12) || ay < -0.6, d: b(13) || ay > 0.6, l: b(14) || ax < -0.6, r: b(15) || ax > 0.6, a: b(0), b: b(1) }, p = this._pp || now, hit = (k) => now[k] && !p[k];
    if (hit('u')) this._move(0, -1); if (hit('d')) this._move(0, 1); if (hit('l')) this._move(-1, 0); if (hit('r')) this._move(1, 0); if (hit('a')) document.activeElement?.click?.(); if (hit('b') && this.onBack) this.onBack(); this._pp = now;
  }
  dispose() { window.removeEventListener('keydown', this._key); clearTimeout(this._bt); clearTimeout(this._st); }
}
