// Text shown for a game in several sections.
import { t, getLang } from '../i18n.js';
import { store } from '../storage.js';
import { TOTAL_STAGES } from '../maze.js';

export const fmtDate = (ts) => new Date(ts).toLocaleDateString(getLang() === 'ar' ? 'ar' : 'en', { day: 'numeric', month: 'short' });

/** The player's best result in a game, or null if there is none yet. */
export function bestLabel(g) {
  if (g.type === 'maze') {
    const c = store.cleared();
    return c ? `${c}/${TOTAL_STAGES} · ${store.totalStars()}★` : null;
  }
  const b = store.bestScore(g.id);
  return b != null ? t('card.best', { n: b.toLocaleString() }) : null;
}
