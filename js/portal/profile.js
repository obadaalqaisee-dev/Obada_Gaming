// Player area: name, stats, level, achievements and the live score ticker.
import { t } from '../i18n.js';
import { store } from '../storage.js';
import { api } from '../api.js';
import { GAMES, byId } from '../catalog.js';
import { countTo, reveal } from '../fx.js';
import { ACHIEVEMENTS, xpFor, levelOf, rankOf } from '../progress.js';
import { $, esc } from '../dom.js';
import { ui } from './state.js';

const el = {
  games: $('#statGames'), plays: $('#statPlays'), records: $('#statRecords'), players: $('#statPlayers'), playsLabel: $('#statPlaysLabel'),
  playerBtn: $('#playerBtn'), playerName: $('#playerName'), ticker: $('#ticker'), tickerTrack: $('#tickerTrack'),
  levelBadge: $('#levelBadge'), levelTitle: $('#levelTitle'), levelXp: $('#levelXp'), levelBar: $('#levelBar'),
  achCount: $('#achCount'), achGrid: $('#achGrid'),
};

export function renderStats() {
  const g = ui.global;
  countTo(el.games, GAMES.length);
  countTo(el.players, g ? g.players : 1);
  countTo(el.plays, g ? g.plays : store.totalPlays());
  el.playsLabel.textContent = t(g ? 'stats.playsGlobal' : 'stats.plays');
  const localRecords = GAMES.filter((x) => x.type !== 'maze' && store.bestScore(x.id) != null).length + (store.cleared() ? 1 : 0);
  countTo(el.records, g ? g.scores : localRecords);
  el.players.parentElement.hidden = !g;
  el.playerName.textContent = `${t('player.label')}: ${store.nickname || t('player.anon')}`;
}

export function renderLevel() {
  const xp = store.xp, L = levelOf(xp), a = xp - xpFor(L), b = xpFor(L + 1) - xpFor(L);
  el.levelBadge.textContent = L;
  el.levelTitle.textContent = `${t('level.n', { n: L })} · ${t(`rank.${rankOf(L)}`)}`;
  el.levelXp.textContent = t('level.xp', { a: Math.round(a), b });
  el.levelBar.style.width = `${Math.min(100, (a / b) * 100)}%`;
  el.achCount.textContent = `${store.achievementCount()}/${ACHIEVEMENTS.length}`;
}

export function renderAchievements() {
  el.achGrid.innerHTML = ACHIEVEMENTS.map((a) => `<div class="ach${store.hasAchievement(a.id) ? ' is-on' : ''}" data-reveal><span class="ach-ico">${a.icon}</span><span><b>${esc(t(`ach.${a.id}`))}</b><small>${esc(t(`ach.${a.id}.d`))}</small></span></div>`).join('')
    + `<p class="ach-progress">${esc(t('ach.progress', { a: store.achievementCount(), b: ACHIEVEMENTS.length }))}</p>`;
  reveal(el.achGrid);
}

function renderTicker(scores) {
  el.ticker.hidden = !scores?.length;
  if (!scores?.length) return;
  const items = scores.map((r) => {
    const g = byId(r.game);
    return `<span class="tick" style="--accent:${g?.accent || '#d4af37'}"><b>${esc(r.name)}</b> ${esc(t('ticker.scored'))} <em>${r.score.toLocaleString()}</em> · ${esc(g ? t(g.titleKey) : r.game)}</span>`;
  }).join('');
  el.tickerTrack.innerHTML = items + items; // duplicated for a seamless loop
  el.tickerTrack.style.setProperty('--dur', `${Math.max(20, scores.length * 4)}s`);
}

let recent = null;
/** Fetches the shared stats and latest scores. Does nothing while offline. */
export async function refreshGlobal() {
  if (!api.online) return;
  const [stats, latest] = await Promise.all([api.stats(), api.recent(14)]);
  if (stats) { ui.global = stats; renderStats(); }
  if (latest) { recent = latest.scores; renderTicker(recent); }
}

export function renderProfile() {
  renderStats(); renderLevel(); renderAchievements();
  if (recent) renderTicker(recent);
}

/** `onRename` runs after the player picked a new name. */
export function initProfile({ onRename }) {
  el.playerBtn.addEventListener('click', () => {
    const name = prompt(t('player.prompt'), store.nickname);
    if (name == null) return;
    store.nickname = name;
    renderStats();
    // Wait for the rename, so the refreshed leaderboard already shows the new name.
    Promise.resolve(store.nickname ? api.saveName(store.nickname) : null).then(onRename);
  });
}
