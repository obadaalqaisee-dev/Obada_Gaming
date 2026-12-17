// Royal Memory — flip cards to find pairs before the hourglass runs out. Levels grow in size.
import { GOLD, GOLD_HI, Particles, Floaters, roundRect, darkBackdrop } from './util.js';

const SYMBOLS = ['👑', '⚔️', '🛡️', '💎', '🏰', '🐉', '🦁', '🔮', '🗝️', '🏹', '📜', '🪙', '🦅', '🌙', '⭐', '🔥', '🐺', '🍀'];
const LEVELS = [
  [4, 3, 40], [4, 4, 55], [5, 4, 65], [6, 4, 75], [6, 5, 90], [6, 6, 110],
];

function shuffle(a) {
  for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; }
  return a;
}

export default {
  create(api) {
    let level, cards, cols, rows, timeLeft, timeMax, open, lock, streak, layoutBox, cursor, clearing, time, found;
    const parts = new Particles();
    const floats = new Floaters();

    function levelSpec() {
      const i = Math.min(level - 1, LEVELS.length - 1);
      const [c, r, tl] = LEVELS[i];
      const extra = Math.max(0, level - LEVELS.length);
      return [c, r, Math.max(50, tl - extra * 8)];
    }

    function layout() {
      if (!cols) return;
      const s = api.safe;
      const portrait = api.h > api.w;
      const [c, r] = portrait && cols > rows ? [rows, cols] : [cols, rows];
      const availW = api.w - s.left - s.right - 16, availH = api.h - s.top - 40 - s.bottom;
      const gap = Math.max(6, Math.min(12, availW / 60));
      const cw = Math.min((availW - gap * (c - 1)) / c, ((availH - gap * (r - 1)) / r) * 0.75, 130);
      const ch = cw / 0.75;
      const w = cw * c + gap * (c - 1), h = ch * r + gap * (r - 1);
      layoutBox = { c, r, cw, ch, gap, x: (api.w - w) / 2, y: s.top + 40 + (availH - h) / 2 };
      cards.forEach((card, i) => {
        const cx = i % c, cy = Math.floor(i / c);
        card.x = layoutBox.x + cx * (cw + gap); card.y = layoutBox.y + cy * (ch + gap);
      });
    }

    function buildLevel() {
      const [c, r, tl] = levelSpec();
      cols = c; rows = r; timeLeft = timeMax = Math.round(tl / api.dm);
      const pairs = (c * r) / 2;
      const syms = shuffle(SYMBOLS.slice()).slice(0, pairs);
      cards = shuffle([...syms, ...syms]).map((s) => ({ s, flip: 0, target: 0, done: false, shake: 0 }));
      // Brief preview: show all cards at the start of each level.
      cards.forEach((cd) => { cd.target = 1; });
      lock = 1.2 + pairs * 0.05;
      open = []; streak = 0; found = 0; cursor = 0; clearing = 0;
      layout();
      api.toast(api.t('memory.level', { n: level }));
      info();
    }

    function info() { api.setInfo(`${api.t('memory.levelShort', { n: level })} · ${found}/${cards.length / 2}`); }

    function choose(i) {
      if (lock > 0 || clearing) return;
      const card = cards[i];
      if (!card || card.done || card.target === 1) return;
      card.target = 1; open.push(card);
      api.sfx.click();
      if (open.length === 2) {
        const [a, b] = open;
        if (a.s === b.s) {
          a.done = b.done = true; open = [];
          streak++; found++;
          const pts = 100 + (streak - 1) * 50;
          api.addScore(pts);
          const mx = (a.x + b.x) / 2 + layoutBox.cw / 2, my = (a.y + b.y) / 2 + layoutBox.ch / 2;
          floats.add(mx, my, `+${pts}`);
          parts.burst(a.x + layoutBox.cw / 2, a.y + layoutBox.ch / 2, GOLD_HI, 14, 150);
          parts.burst(b.x + layoutBox.cw / 2, b.y + layoutBox.ch / 2, GOLD_HI, 14, 150);
          if (streak > 1) api.toast(api.t('memory.streak', { n: streak }), 800);
          info();
          if (cards.every((c) => c.done)) {
            const bonus = Math.ceil(timeLeft) * 10;
            api.addScore(bonus);
            floats.add(api.w / 2, layoutBox.y + 20, `⏳ +${bonus}`);
            api.sfx.win();
            clearing = 1.5;
          }
        } else {
          streak = 0;
          lock = 0.75;
          a.shake = b.shake = 0.4;
        }
      }
    }

    function hitTest(x, y) {
      return cards.findIndex((c) => x >= c.x && x <= c.x + layoutBox.cw && y >= c.y && y <= c.y + layoutBox.ch);
    }

    return {
      reset() {
        level = 1; time = 0; cols = 0;
        parts.clear(); floats.clear();
        api.setScore(0);
        buildLevel();
      },
      resize() { layout(); },
      onPointer(type, x, y) { if (type === 'down') { const i = hitTest(x, y); if (i >= 0) { cursor = i; choose(i); } } },
      onPress(a) {
        const { c } = layoutBox; const n = cards.length;
        if (a === 'left') cursor = (cursor - 1 + n) % n;
        if (a === 'right') cursor = (cursor + 1) % n;
        if (a === 'up') cursor = (cursor - c + n) % n;
        if (a === 'down') cursor = (cursor + c) % n;
        if (a === 'action') choose(cursor);
        this._kbd = true;
      },
      update(dt) {
        time += dt;
        parts.update(dt, 200); floats.update(dt);
        for (const cd of cards) {
          cd.flip += (cd.target - cd.flip) * Math.min(1, dt * 14);
          cd.shake = Math.max(0, cd.shake - dt);
        }
        if (clearing) { clearing -= dt; if (clearing <= 0) { level++; buildLevel(); } return; }
        if (lock > 0) {
          lock -= dt;
          if (lock <= 0) {
            lock = 0;
            for (const cd of cards) if (!cd.done) cd.target = 0;
            open = [];
          }
          if (open.length < 2) return; // preview doesn't consume time
        }
        timeLeft -= dt;
        if (timeLeft <= 0) { timeLeft = 0; api.over(); }
      },
      render(ctx) {
        darkBackdrop(ctx, api.w, api.h, '#120d1c', '#060508');
        const { cw, ch } = layoutBox;
        // Hourglass bar
        const s = api.safe;
        const bw = Math.min(api.w - 40, 520), bx = (api.w - bw) / 2, by = s.top + 14;
        ctx.fillStyle = '#222'; roundRect(ctx, bx, by, bw, 10, 5); ctx.fill();
        const k = timeLeft / timeMax;
        ctx.fillStyle = k > 0.3 ? GOLD : '#e53935';
        roundRect(ctx, bx, by, Math.max(10, bw * k), 10, 5); ctx.fill();

        ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
        cards.forEach((cd, i) => {
          const sx = Math.abs(Math.cos(cd.flip * Math.PI)); // 1 → 0 → 1 while flipping
          const faceUp = cd.flip > 0.5;
          const shake = cd.shake > 0 ? Math.sin(cd.shake * 60) * 4 : 0;
          const cx = cd.x + cw / 2 + shake, cy = cd.y + ch / 2;
          ctx.save();
          ctx.translate(cx, cy); ctx.scale(Math.max(0.02, sx), 1);
          if (faceUp) {
            ctx.fillStyle = cd.done ? '#2a2412' : '#f4efe1';
            roundRect(ctx, -cw / 2, -ch / 2, cw, ch, cw * 0.1); ctx.fill();
            ctx.strokeStyle = cd.done ? GOLD : '#c9b98a'; ctx.lineWidth = cd.done ? 3 : 2; ctx.stroke();
            ctx.globalAlpha = cd.done ? 0.85 : 1;
            ctx.font = `${cw * 0.52}px "Apple Color Emoji","Segoe UI Emoji","Noto Color Emoji",sans-serif`;
            ctx.fillText(cd.s, 0, 2);
          } else {
            const g = ctx.createLinearGradient(0, -ch / 2, 0, ch / 2);
            g.addColorStop(0, '#3b2a5c'); g.addColorStop(1, '#1d1530');
            ctx.fillStyle = g;
            roundRect(ctx, -cw / 2, -ch / 2, cw, ch, cw * 0.1); ctx.fill();
            ctx.strokeStyle = GOLD; ctx.lineWidth = 2; ctx.stroke();
            ctx.strokeStyle = 'rgba(212,175,55,.35)'; ctx.lineWidth = 1;
            roundRect(ctx, -cw / 2 + 6, -ch / 2 + 6, cw - 12, ch - 12, cw * 0.07); ctx.stroke();
            ctx.fillStyle = GOLD; ctx.font = `800 ${cw * 0.32}px Cinzel, serif`;
            ctx.fillText('O', 0, 2);
          }
          ctx.restore();
          if (this._kbd && i === cursor) {
            ctx.strokeStyle = '#40c4ff'; ctx.lineWidth = 3;
            roundRect(ctx, cd.x - 4, cd.y - 4, cw + 8, ch + 8, cw * 0.12); ctx.stroke();
          }
        });
        parts.render(ctx); floats.render(ctx, 'bold 20px Orbitron, sans-serif');
      },
    };
  },
};
