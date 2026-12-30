// Studio shell: runs the large 3D games. Owns the lifecycle (intro → loading → menus → play → results),
// the frame loop, pause / settings, saving, scoring and clean disposal. Games only implement gameplay.
//
// A game module exports default async (ctx) => ({
//   mainMenu(), restart(), quit(), update(dt), idle(dt)?, frame(dt)?, onPause(paused)?, qualityChanged()?, dispose()?, controls })
import { store } from '../storage.js';
import { firstLaunch } from '../dom.js';
import { api } from '../api.js';
import { t } from '../i18n.js';
import { Renderer } from './renderer.js';
import { Assets } from './assets.js';
import { AudioSystem } from './audio.js';
import { Input } from './input.js';
import { UI, T, h } from './ui.js';
import { Effects } from './fx.js';
import { playIntro } from './intro.js';
import { sanitizeSettings, PRESET_IDS } from './quality.js';
import { configureTextures, clearTextures, loadSurfaces } from './textures.js';
import { clearHumans, updateHumanDetail } from './human.js';
import { setFaceDetail } from './face.js';
import { clearVehicles } from './vehicles.js';

export const SCORE_MULT = { easy: 0.75, normal: 1, hard: 1.5 };

export class Studio {
  constructor(hooks) { this.hooks = hooks; this.state = 'closed'; this.token = 0; document.addEventListener('visibilitychange', () => { if (document.hidden) this.pause(); }); window.addEventListener('resize', () => this.renderer?.resize()); window.addEventListener('keydown', (e) => this._key(e)); }

  async open(entry) {
    const tok = ++this.token; this.entry = entry; this.state = 'intro';
    const root = this.root = h('div', { class: 'studio', 'data-game': entry.id, style: `--ac:${entry.accent}` }); document.body.append(root);
    this.settings = sanitizeSettings(store.studioSettings); this.audio = new AudioSystem(this.settings, () => store.muted); this.audio.unlock();
    this.touchEl = h('div', { class: 'st-touch', hidden: true }); this.ui = new UI(root, this.audio);
    const title = t(entry.titleKey), exit = h('button', { type: 'button', class: 'st-exit', 'aria-label': T('Exit to website', 'خروج إلى الموقع'), text: '✕', onclick: () => this.hooks.onExit?.() }), menuBtn = h('button', { type: 'button', class: 'st-pausebtn', 'aria-label': T('Pause', 'إيقاف مؤقت'), text: '❚❚', onclick: () => this.pause() }); root.append(this.touchEl, exit, menuBtn); this.pauseBtn = menuBtn; menuBtn.hidden = true;
    const intro = playIntro(root, { title, tagline: entry.tagline ? t(entry.tagline) : '', accent: entry.accent, theme: entry.theme, audio: this.audio, brief: !firstLaunch() });
    const load = h('div', { class: 'st-load' }, h('b', { text: title }), h('div', { class: 'st-loadbar' }, h('i')), h('span', { text: T('Loading…', 'جارٍ التحميل…') })); root.append(load); const bar = load.querySelector('i');
    try {
      this.renderer = new Renderer(root, this.settings); this.renderer.onLost = () => { this.pause(); this.ui.toast(T('Graphics context lost – recovering…', 'فُقد سياق الرسوميات – جارٍ الاستعادة…')); };
      this.renderer.onStepDown = () => { store.studioSettings = { ...this.settings }; this.game?.qualityChanged?.(); this.ui.toast(T('Graphics lowered for smoother play', 'خُفضت الرسوميات للعب أكثر سلاسة')); };
      configureTextures(this.renderer.q.texture, this.renderer.q.aniso); this.assets = new Assets(this.renderer); this.assets.onProgress = (p) => { bar.style.width = `${Math.round(p * 100)}%`; };
      setFaceDetail(this.renderer.q.id === 'low' ? 1 : 0);
      this.input = new Input(root, this.settings); this.input.onUnlock = () => { if (this.state === 'playing') this.pause(); }; this.fx = new Effects(this.renderer);
      const self = this, ctx = this.ctx = { entry, renderer: this.renderer, scene: this.renderer.scene, assets: this.assets, audio: this.audio, input: this.input, ui: this.ui, fx: this.fx, settings: this.settings, T, shell: this, sky: null, get touch() { return self.input.device === 'touch'; }, save: { get: (def) => ({ ...def, ...store.studioSave(entry.id) }), set: (v) => store.setStudioSave(entry.id, v) } };
      const [mod] = await Promise.all([import(`../games3d/${entry.id}/index.js`), this.audio.load(['select', 'confirm', 'back']), this.renderer.q.id === 'low' ? null : this.assets.track(loadSurfaces(entry.surfaces || []))]); if (tok !== this.token) return;
      await intro.name; if (tok !== this.token) return; const game = await mod.default(ctx); if (tok !== this.token) { game.dispose?.(); return; } this.game = game;
      this.audio.apply(); await this.renderer.warm(); if (tok !== this.token) return; this.last = performance.now(); this._loop(tok); await intro.done; if (tok !== this.token) return;
      load.classList.add('out'); setTimeout(() => load.remove(), 500); this.toMenu();
    } catch (err) {
      if (tok !== this.token) return; console.error(err); this.state = 'error'; await intro.done; load.remove();
      this.ui.panel({ title: T('Could not start the game', 'تعذر تشغيل اللعبة'), body: [this.ui.text(err.code === 'webgl' ? T('This 3D game needs WebGL 2. Update your browser or enable hardware acceleration.', 'تحتاج هذه اللعبة إلى WebGL 2. حدّث المتصفح أو فعّل تسريع العتاد.') : t('error.load'))], actions: [{ label: T('Back to games', 'العودة إلى الألعاب'), primary: true, go: () => this.hooks.onExit?.() }] });
    }
  }

  _loop(tok) {
    const frame = (now) => {
      if (tok !== this.token) return; this._raf = requestAnimationFrame(frame); /* rAF timestamps can precede performance.now() */ const real = Math.max(0, (now - this.last) / 1000); this.last = now; if (this.manual) return;
      if (this.state === 'paused' && (this._skip = !this._skip)) return; this.step(Math.min(real, 0.05), real);
    }; this._raf = requestAnimationFrame(frame);
  }
  /** One frame. Tests call it directly with a fixed dt for deterministic runs. */
  step(dt, real = dt, render = true) {
    const g = this.game; if (!g || this.state === 'error') return; if (this.warming) { this.input.poll(); this.input.flush(); return; } this.input.poll(); this.ui.pollPad(this.input.pad);
    if (this.state === 'playing') { if (this.input.pad && this.input.hit.has('pad9')) { this.input.flush(); this.pause(); return; } g.update(dt); } else if (this.state === 'menu') g.idle?.(dt);
    if (this.state !== 'paused') this.fx.update(dt);
    if (this.state === 'playing' && !this.manual) this.renderer.tick(real);
    if (render) { this.ctx.sky?.update(this.state === 'paused' ? 0 : dt, this.renderer.camera); this.audio.setListener(this.renderer.camera); updateHumanDetail(this.renderer.camera); this.renderer.render(dt); }
    if (this.settings.fps) { this.ui.fpsEl.hidden = false; if ((this._f = (this._f || 0) + 1) % 15 === 0) this.ui.fpsEl.textContent = `${Math.round(this.renderer.fps)} FPS · ${Math.round(this.renderer.adaptive.scale * 100)}% · ${this.renderer.q.id} · ${this.renderer.gl.info.render.calls}`; } else this.ui.fpsEl.hidden = true;
    this.input.flush();
  }

  toMenu() { this.state = 'menu'; this.input.enabled = false; this.input.unlock(); this.input.wantLock = false; this.touchEl.hidden = true; this.pauseBtn.hidden = true; this.root.classList.remove('is-playing'); this.ui.showHud(false); this.audio.stopLoops(); this.audio.playMusic('menu'); this.renderer.adaptive.reset(); this.game.mainMenu(); }

  /** Begin gameplay. Counts the play and requests a server run token for score validation. */
  play({ lock = false, music = null, difficulty = 'normal', touch = null } = {}) {
    this.ui.clear(); this.state = 'playing'; this.difficulty = difficulty; this.root.classList.add('is-playing'); this.input.clear(); this.input.enabled = true; this.input.wantLock = lock; if (lock && !this.manual && this.input.device !== 'touch') this.input.lock();
    this.ui.showHud(true); this.pauseBtn.hidden = false; if (touch) this.input.buildTouch(this.touchEl, touch); this.touchEl.hidden = !matchMedia('(pointer: coarse)').matches; this.audio.unlock(); this.audio.apply(); if (music) this.audio.playMusic(music); this.renderer.adaptive.reset(); this.finished = false; this.lastPlay = { lock, music, difficulty, touch };
    store.notePlay(this.entry.id); api.notePlay(this.entry.id); this.hooks.onStart?.(this.entry.id); if (!this.manual) this._prepare();
  }
  /** Holds the first frame behind a short veil while shaders compile, instead of freezing in the middle of the action. */
  async _prepare() {
    const tok = this.token, me = this.warming = {}, veil = h('div', { class: 'st-load' }, h('b', { text: t(this.entry.titleKey) }), h('span', { text: T('Preparing…', 'جارٍ التجهيز…') })); this.root.append(veil);
    try { await new Promise((r) => setTimeout(r, 30)); if (tok !== this.token) return; if (this.state === 'playing') { this.game.update(1 / 60); this.ctx.sky?.update(1 / 60, this.renderer.camera); updateHumanDetail(this.renderer.camera); } /* the first step creates cars, people … so they are compiled too */ await this.renderer?.warm(); } catch (e) { console.error(e); }
    veil.classList.add('out'); setTimeout(() => veil.remove(), 450); if (tok !== this.token || this.warming !== me) return; this.warming = null; this.last = performance.now(); this.renderer.adaptive.reset();
  }
  /** Back into play from an in-game menu (shop, half-time …) without counting a new run. */
  resumePlay() { this.ui.clear(); this.state = 'playing'; this.input.clear(); this.input.enabled = true; if (this.input.wantLock && this.input.device !== 'touch' && !this.manual) this.input.lock(); this.audio.resume(); }
  /** In-game overlay menu: freezes gameplay while a panel is open. */
  hold() { this.state = 'held'; this.input.enabled = false; this.input.unlock(); this.input.clear(); }

  pause() { if (this.state !== 'playing') return; this.state = 'paused'; this.input.enabled = false; this.input.unlock(); this.input.clear(); this.game.onPause?.(true); this.audio.suspend(); this._pausePanel(); }
  _pausePanel() { this.ui.panel({ title: T('Paused', 'متوقفة مؤقتاً'), kicker: t(this.entry.titleKey), cls: 'st-pause', actions: [{ label: T('Resume', 'استئناف'), primary: true, go: () => this.resume() }, { label: T('Restart', 'إعادة'), go: () => { this.audio.resume(); this.audio.stopLoops(); this.game.onPause?.(false); this.ui.clear(); this.game.restart(); } }, { label: T('Controls', 'التحكم'), go: () => this.controls(() => this._pausePanel()) }, { label: T('Settings', 'الإعدادات'), go: () => this.openSettings(() => this._pausePanel()) }, { label: T('Quit to menu', 'العودة للقائمة'), go: () => { this.audio.resume(); this.game.quit?.(); this.toMenu(); } }] }); this.ui.onBack = () => this.resume(); }
  resume() { if (this.state !== 'paused') return; this.audio.resume(); this.audio.apply(); this.game.onPause?.(false); this.resumePlay(); }
  _key(e) { if (this.state === 'playing' && (e.code === 'Escape' || (e.code === 'KeyP' && !this.game?.usesP))) { e.preventDefault(); this.pause(); e.stopImmediatePropagation(); } }

  controls(back) { this.ui.panel({ title: T('Controls', 'التحكم'), kicker: t(this.entry.titleKey), wide: true, body: this.game.controls().map(([head, rows]) => h('div', { class: 'st-ctl' }, h('h3', { text: head }), this.ui.keys(rows))), back }); }

  openSettings(back) {
    const s = this.settings, U = this.ui, save = () => { store.studioSettings = { ...s }; }, gfx = () => { save(); this.applyGraphics(); }, snd = () => { save(); if (this.audio.ctx?.state === 'suspended') this.audio.resume(); this.audio.apply(); };
    const names = { low: T('Low', 'منخفضة'), medium: T('Medium', 'متوسطة'), high: T('High', 'عالية'), ultra: T('Ultra', 'فائقة') };
    U.panel({ title: T('Settings', 'الإعدادات'), wide: true, back, body: [
      h('h3', { text: T('Graphics', 'الرسوميات') }),
      U.choice(T('Quality', 'الجودة'), [['auto', `${T('Auto', 'تلقائي')} (${names[this.renderer.detected]})`], ...PRESET_IDS.map((p) => [p, names[p]])], s.quality, (v) => { s.quality = v; s.autoCap = null; gfx(); }),
      U.slider(T('Resolution scale', 'دقة العرض'), s.resolution, (v) => { s.resolution = v; gfx(); }, { min: 0.5, max: 1 }),
      U.toggle(T('Adaptive resolution', 'دقة متكيفة'), s.adaptive, (v) => { s.adaptive = v; gfx(); }),
      U.choice(T('Shadows', 'الظلال'), [['auto', T('Auto', 'تلقائي')], ['off', T('Off', 'إيقاف')], ['low', names.low], ['high', names.high]], s.shadows, (v) => { s.shadows = v; gfx(); }),
      U.choice(T('Textures (next start)', 'الخامات (عند التشغيل التالي)'), [['auto', T('Auto', 'تلقائي')], ['low', names.low], ['high', names.high]], s.textures, (v) => { s.textures = v; save(); }),
      U.toggle(T('Post-processing', 'المعالجة البصرية'), s.post, (v) => { s.post = v; gfx(); }), U.toggle(T('Motion blur', 'ضبابية الحركة'), s.motionBlur, (v) => { s.motionBlur = v; save(); }), U.toggle(T('FPS counter', 'عداد الإطارات'), s.fps, (v) => { s.fps = v; save(); }),
      h('h3', { text: T('Audio', 'الصوت') }), U.slider(T('Master', 'الرئيسي'), s.master, (v) => { s.master = v; snd(); }), U.slider(T('Music', 'الموسيقى'), s.music, (v) => { s.music = v; snd(); }), U.slider(T('Effects', 'المؤثرات'), s.sfx, (v) => { s.sfx = v; snd(); }), U.toggle(T('Mute', 'كتم'), s.mute, (v) => { s.mute = v; snd(); }),
      h('h3', { text: T('Controls', 'التحكم') }), U.slider(T('Look sensitivity', 'حساسية النظر'), s.sensitivity, (v) => { s.sensitivity = v; save(); }, { min: 0.2, max: 3, fmt: (v) => v.toFixed(2) }), U.toggle(T('Invert vertical look', 'عكس النظر العمودي'), s.invertY, (v) => { s.invertY = v; save(); }),
    ] });
  }
  applyGraphics() { this.renderer.settings = this.settings; this.renderer.applyQuality(); this.game?.qualityChanged?.(); this.renderer.render(0); }

  /** Saves a score without leaving the game (open-ended games call it when the player quits). */
  bank(score) { score = Math.floor(score * (SCORE_MULT[this.difficulty] || 1)); if (this.finished || !(score > 0)) return; this.finished = true; const id = this.entry.id; store.addScore(id, score); if (api.online) api.submitScore(id, score).then((r) => this.hooks.onScore?.(id, score, false, r)); this.hooks.onFinish?.(id, score, { difficulty: this.difficulty }); }
  /** End of a run → saves the score, awards XP and shows the results screen. */
  finish({ title, win, score = 0, stats = [], body = [], actions = [], kicker = '' }) {
    if (this.finished) return; this.finished = true; this.state = 'over'; this.input.enabled = false; this.input.unlock(); this.touchEl.hidden = true; this.pauseBtn.hidden = true; this.audio.stopLoops(); this.audio.stopMusic(); this.audio.fanfare(win);
    const id = this.entry.id; score = Math.max(0, Math.floor(score * (SCORE_MULT[this.difficulty] || 1))); const prev = store.bestScore(id), rank = store.addScore(id, score), record = score > 0 && (prev == null || score > prev), glob = h('p', { class: 'st-global', 'aria-live': 'polite' });
    if (score > 0 && api.online) api.submitScore(id, score).then((r) => { if (r) glob.textContent = t('arc.globalRank', { n: r.rank }); this.hooks.onScore?.(id, score, record, r); });
    this.hooks.onFinish?.(id, score, { record, difficulty: this.difficulty }); this.ui.showHud(false);
    this.ui.panel({ title, kicker, cls: `st-results ${win ? 'is-win' : 'is-loss'}`, wide: true, body: [h('div', { class: 'st-score' }, h('small', { text: T('Score', 'النتيجة') }), h('b', { text: score.toLocaleString() }), record && h('em', { text: T('New record!', 'رقم قياسي جديد!') }), rank > 0 && rank <= 10 && h('span', { text: t('arc.rank', { n: rank }) })), glob, stats.length ? this.ui.stats(stats) : null, ...body].filter(Boolean), actions: [...actions, { label: T('Main menu', 'القائمة الرئيسية'), go: () => { this.game.quit?.(); this.toMenu(); } }] });
  }

  close() {
    if (this.state === 'closed') return; this.token++; this.state = 'closed'; this.warming = null; cancelAnimationFrame(this._raf); try { this.game?.dispose?.(); } catch (e) { console.error(e); } this.game = null;
    this.input?.dispose(); this.ui?.dispose(); this.audio?.dispose(); if (this.renderer) { this.renderer.dead = true; this.assets?.dispose(); this.renderer.dispose(); } clearTextures(); clearHumans(); clearVehicles();
    if (document.fullscreenElement) document.exitFullscreen?.().catch(() => {}); this.root?.remove(); this.renderer = this.input = this.ui = this.audio = this.assets = this.ctx = this.fx = null;
  }
}
