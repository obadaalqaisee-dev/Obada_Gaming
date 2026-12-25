// Fictional clubs and players. No real clubs, leagues or people are depicted.
import { rng } from '../../engine/math.js';
export const CLUBS = [
  { id: 'royals', en: 'Crown Royals', ar: 'ملوك التاج', short: 'CRW', ovr: 86, form: '4-3-3', kit: { shirt: '#c8102e', trim: '#ffd166', shorts: '#c8102e', socks: '#7a0a1c', gk: '#1fb35a', pattern: 'plain' } },
  { id: 'falcons', en: 'Desert Falcons', ar: 'صقور الصحراء', short: 'FAL', ovr: 84, form: '4-4-2', kit: { shirt: '#f2f2f2', trim: '#0b2a55', shorts: '#0b2a55', socks: '#f2f2f2', gk: '#e0762b', pattern: 'sash', num: '#0b2a55' } },
  { id: 'tornado', en: 'Tornado FC', ar: 'نادي الإعصار', short: 'TOR', ovr: 83, form: '4-3-3', kit: { shirt: '#123a9c', trim: '#6fd0ff', shorts: '#0a1e52', socks: '#123a9c', gk: '#c9d42a', pattern: 'stripes' } },
  { id: 'harbour', en: 'Harbour City', ar: 'مدينة الميناء', short: 'HAR', ovr: 81, form: '3-5-2', kit: { shirt: '#0aa3a3', trim: '#ffffff', shorts: '#ffffff', socks: '#0aa3a3', gk: '#7c2bb0', pattern: 'halves', num: '#0b1b22' } },
  { id: 'olives', en: 'Olive United', ar: 'اتحاد الزيتون', short: 'OLV', ovr: 79, form: '4-4-2', kit: { shirt: '#2f7a35', trim: '#ffffff', shorts: '#ffffff', socks: '#2f7a35', gk: '#222222', pattern: 'hoops' } },
  { id: 'knights', en: 'Black Knights', ar: 'الفرسان السود', short: 'KNI', ovr: 82, form: '5-3-2', kit: { shirt: '#16161a', trim: '#d4af37', shorts: '#16161a', socks: '#16161a', gk: '#c23b3b', pattern: 'plain' } },
  { id: 'sunrise', en: 'Sunrise Athletic', ar: 'الشروق الرياضي', short: 'SUN', ovr: 78, form: '4-3-3', kit: { shirt: '#ff8a1f', trim: '#1b1b1b', shorts: '#1b1b1b', socks: '#ff8a1f', gk: '#2e6bd6', pattern: 'stripes', num: '#ffffff' } },
  { id: 'violets', en: 'Violet Stars', ar: 'النجوم البنفسجية', short: 'VIO', ovr: 77, form: '4-4-2', kit: { shirt: '#6a2bb8', trim: '#ffffff', shorts: '#ffffff', socks: '#6a2bb8', gk: '#e3c51f', pattern: 'sash' } },
];
export const clubById = (id) => CLUBS.find((c) => c.id === id) || CLUBS[0];
/** [depth −1 own goal … 1 opponent goal, width −1…1] for the ten outfield players. */
export const FORMATIONS = {
  '4-3-3': [[-0.62, -0.72], [-0.7, -0.25], [-0.7, 0.25], [-0.62, 0.72], [-0.25, -0.38], [-0.34, 0], [-0.25, 0.38], [0.3, -0.68], [0.4, 0], [0.3, 0.68]],
  '4-4-2': [[-0.62, -0.72], [-0.7, -0.25], [-0.7, 0.25], [-0.62, 0.72], [-0.15, -0.74], [-0.28, -0.22], [-0.28, 0.22], [-0.15, 0.74], [0.36, -0.2], [0.36, 0.2]],
  '3-5-2': [[-0.68, -0.42], [-0.74, 0], [-0.68, 0.42], [-0.2, -0.82], [-0.3, -0.3], [-0.36, 0], [-0.3, 0.3], [-0.2, 0.82], [0.36, -0.2], [0.36, 0.2]],
  '5-3-2': [[-0.56, -0.8], [-0.72, -0.4], [-0.78, 0], [-0.72, 0.4], [-0.56, 0.8], [-0.26, -0.4], [-0.34, 0], [-0.26, 0.4], [0.34, -0.2], [0.34, 0.2]],
};
const FIRST = ['K', 'S', 'M', 'A', 'R', 'Y', 'T', 'L', 'D', 'N', 'J', 'H', 'E', 'O', 'B'], LAST = ['Haddad', 'Rahal', 'Marlow', 'Okafor', 'Silvano', 'Brandt', 'Nakano', 'Duarte', 'Salem', 'Kovic', 'Lindholm', 'Mansour', 'Ferro', 'Adeyo', 'Castell', 'Najjar', 'Petrenko', 'Vidal', 'Osman', 'Hartley', 'Zidani', 'Moreno', 'Jansen', 'Qadri', 'Tavares', 'Bishara', 'Novak', 'Laurent', 'Toure', 'Sayegh', 'Ricci', 'Halabi', 'Mbeki', 'Olsen', 'Farouk', 'Paredes', 'Zane', 'Khoury', 'Baumann', 'Idris'];
export function squad(club, boost = 0) {
  const i = CLUBS.indexOf(club), r = rng(i * 733 + 19), base = (club.ovr + boost - 50) / 50; const nums = [1, 2, 4, 5, 3, 6, 8, 10, 7, 9, 11];
  return Array.from({ length: 11 }, (_, k) => { const v = () => Math.min(1, Math.max(0.3, base + (r() - 0.5) * 0.24)), def = k > 0 && k < 5, fwd = k >= 8; return { num: nums[k], name: `${FIRST[(i * 7 + k * 4) % FIRST.length]}. ${LAST[(i * 5 + k * 3 + (k > 6 ? 11 : 0)) % LAST.length]}`, pace: Math.min(1, v() + (fwd ? 0.08 : 0)), shoot: Math.min(1, v() + (fwd ? 0.1 : def ? -0.12 : 0)), pass: v(), tackle: Math.min(1, v() + (def ? 0.1 : fwd ? -0.14 : 0)), keep: v(), skin: Math.floor(r() * 6), hair: Math.floor(r() * 6), beard: r() < 0.35, bald: r() < 0.12, h: 0.96 + r() * 0.09 }; });
}
