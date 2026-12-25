// Crown City layout (pure): an 8 × 8 block grid with five districts, buildings, street graph and points of interest.
import { rng } from '../../engine/math.js';

export const P = 84, N = 8, RW = 8, WALK = 4, HALF = P * N / 2; // block pitch, blocks per side, road half-width, sidewalk
export const EDGE = HALF + 12, SHORE = HALF + 66;
export const DISTRICTS = {
  downtown: { en: 'Downtown', ar: 'وسط المدينة' }, oldtown: { en: 'Old Town', ar: 'البلدة القديمة' }, marina: { en: 'Marina Bay', ar: 'خليج المارينا' }, industrial: { en: 'Ironworks', ar: 'المنطقة الصناعية' }, gardens: { en: 'Garden Heights', ar: 'مرتفعات الحدائق' },
};
export const district = (i, j) => (j >= 6 ? 'marina' : i <= 1 ? 'oldtown' : i >= 6 ? 'industrial' : j <= 1 ? 'gardens' : 'downtown');
export const blockCenter = (i, j) => [(i - (N - 1) / 2) * P, (j - (N - 1) / 2) * P];
export const roadPos = (k) => (k - N / 2) * P;
export const districtAt = (x, z) => { const i = Math.min(N - 1, Math.max(0, Math.floor(x / P + N / 2))), j = Math.min(N - 1, Math.max(0, Math.floor(z / P + N / 2))); return district(i, j); };
/** Distance to the nearest street centre-line on each axis. */
export const roadDist = (v) => { const k = Math.round(v / P + N / 2); return k < 0 || k > N ? 1e3 : Math.abs(v - roadPos(k)); };
export const onRoad = (x, z) => (Math.abs(x) < HALF + RW && Math.abs(z) < HALF + RW) && (roadDist(x) < RW || roadDist(z) < RW);
export const isPark = (i, j) => (i === 3 && j === 1) || (i === 4 && j === 1) || (i === 2 && j === 6);

export function buildCity(seed = 77) {
  const r = rng(seed), buildings = [], solids = [], trees = [], props = []; const add = (x, z, w, d, h, style, s, base, o = {}) => { buildings.push({ x, z, w, d, h, style, seed: s, base, y: 0.14, ...o }); solids.push({ x0: x - w / 2, x1: x + w / 2, z0: z - d / 2, z1: z + d / 2, y0: 0, y1: h }); };
  const B = P / 2 - RW - WALK; // buildable half-size
  for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
    const [cx, cz] = blockCenter(i, j), D = district(i, j); if (isPark(i, j)) { for (let k = 0; k < 26; k++) trees.push([cx + (r() * 2 - 1) * (B - 3), cz + (r() * 2 - 1) * (B - 3), j > 4 ? 'palm' : 'oak']); continue; }
    const cells = (n, m, f) => { const w = B * 2 / n, d = B * 2 / m; for (let a = 0; a < n; a++) for (let b = 0; b < m; b++) f(cx - B + w * (a + 0.5), cz - B + d * (b + 0.5), w, d, a, b); };
    if (D === 'downtown') { if (i === 4 && j === 3) { add(cx, cz, 34, 34, 172, 'glass', 9, [58, 78, 112], { crown: true }); continue; } const n = r() < 0.4 ? 1 : 2, m = r() < 0.5 ? 1 : 2; cells(n, m, (x, z, w, d) => { const s = r.pick([['glass', 1, [92, 112, 134]], ['glass', 2, [70, 86, 112]], ['office', 3, [164, 158, 150]], ['office', 4, [124, 118, 124]], ['glass', 5, [116, 134, 138]]]), h = 34 + r() ** 1.6 * 92; add(x, z, w - 5, d - 5, h, s[0], s[1], s[2]); if (h > 60 && r() < 0.5) add(x, z, (w - 5) * 0.62, (d - 5) * 0.62, h + 16 + r() * 14, s[0], s[1], s[2]); }); }
    else if (D === 'oldtown') cells(3, 2, (x, z, w, d) => { const s = r.pick([['stone', 6, [178, 146, 112]], ['stone', 7, [156, 104, 82]], ['stone', 8, [198, 178, 146]]]); add(x, z, w - 1.2, d - 2.4 - r() * 4, 9 + r() * 10, s[0], s[1], s[2]); });
    else if (D === 'industrial') cells(r() < 0.5 ? 1 : 2, 2, (x, z, w, d) => { const s = r.pick([['industrial', 10, [128, 134, 138]], ['industrial', 11, [146, 104, 84]]]); add(x, z, w - 8, d - 7, 8 + r() * 7, s[0], s[1], s[2]); if (r() < 0.4) props.push(['silo', x + w / 2 - 6, z + d / 2 - 5]); });
    else if (D === 'gardens') cells(3, 2, (x, z, w, d) => { add(x, z, w * 0.58, d * 0.42, 6.5 + r() * 3, 'stone', r() < 0.5 ? 12 : 13, r() < 0.5 ? [214, 206, 190] : [190, 176, 158]); for (let k = 0; k < 3; k++) trees.push([x + (r() - 0.5) * w * 0.9, z + (r() < 0.5 ? -1 : 1) * d * 0.4, r() < 0.7 ? 'oak' : 'pine']); });
    else cells(2, 1, (x, z, w, d) => { const s = r.pick([['office', 14, [222, 218, 208]], ['office', 15, [196, 214, 218]], ['stone', 16, [232, 214, 186]]]); add(x, z, w - 8, d - 16, 20 + r() * 30, s[0], s[1], s[2]); trees.push([x - w / 2 + 3, z + d / 2 - 4, 'palm'], [x + w / 2 - 3, z + d / 2 - 4, 'palm']); });
    for (let k = 0; k < 4; k++) { const o = P / 2 - RW - 1.3, t = -B + 8 + k * (B * 2 - 16) / 3, kind = D === 'marina' ? 'palm' : 'oak'; if (D !== 'industrial' && D !== 'oldtown') { if (k % 2) trees.push([cx + t, cz - o, kind], [cx + t, cz + o, kind]); else trees.push([cx - o, cz + t, kind], [cx + o, cz + t, kind]); } }
  }
  // Tree trunks near streets do not block cars; buildings do. Beach palms and the pier are decorative.
  for (let k = -11; k <= 11; k++) trees.push([k * 29 + (r() - 0.5) * 8, HALF + 17 + r() * 6, 'palm']);
  const at = (i, j, side, off = 0) => { const [x, z] = blockCenter(i, j), o = P / 2 - RW - WALK / 2; return side === 'n' ? [x + off, z - o] : side === 's' ? [x + off, z + o] : side === 'e' ? [x + o, z + off] : [x - o, z + off]; };
  const shops = [
    { id: 'clinic', kind: 'clinic', pos: at(3, 4, 's'), en: 'City Clinic', ar: 'عيادة المدينة' }, { id: 'spray1', kind: 'spray', pos: at(6, 3, 'w', 10), en: 'Royal Respray', ar: 'ورشة الدهان الملكية' }, { id: 'spray2', kind: 'spray', pos: at(1, 5, 'e', -10), en: 'Old Town Respray', ar: 'ورشة البلدة القديمة' }, { id: 'cafe1', kind: 'cafe', pos: at(2, 2, 'e', 8), en: 'Crown Café', ar: 'مقهى التاج' }, { id: 'cafe2', kind: 'cafe', pos: at(4, 6, 's', -12), en: 'Bay Kiosk', ar: 'كشك الخليج' }, { id: 'style', kind: 'style', pos: at(5, 4, 'n', 6), en: 'Al Qaisee Tailors', ar: 'خياطة القيسي' }, { id: 'dealer', kind: 'dealer', pos: at(5, 2, 'e', 0), en: 'Falcon Motors', ar: 'سيارات الصقر' },
  ];
  // Hidden crowns: alleys, parks, rooftitles, beach — deterministic
  const crowns = []; const cr = rng(5151); const free = (x, z) => !solids.some((b) => x > b.x0 - 1.2 && x < b.x1 + 1.2 && z > b.z0 - 1.2 && z < b.z1 + 1.2); while (crowns.length < 25) { const k = crowns.length; let x, z; if (k < 5) { x = (cr() * 2 - 1) * 300; z = HALF + 20 + cr() * 34; } else { const i = Math.floor(cr() * N), j = Math.floor(cr() * N), [cx, cz] = blockCenter(i, j); x = cx + (cr() * 2 - 1) * B; z = cz + (cr() * 2 - 1) * B; } if (free(x, z) && !onRoad(x, z) && !crowns.some((c) => Math.hypot(c[0] - x, c[1] - z) < 40)) crowns.push([Math.round(x * 10) / 10, Math.round(z * 10) / 10]); }
  // Parked cars along kerbs
  const parked = []; for (let k = 0; k < 70; k++) { const i = Math.floor(r() * (N + 1)), j = Math.floor(r() * N), vert = r() < 0.5, line = roadPos(i), t = blockCenter(j, j)[0] + (r() - 0.5) * 38, s = r() < 0.5 ? 1 : -1; const x = vert ? line + s * 6.6 : t, z = vert ? t : line + s * 6.6; if (parked.some((q) => Math.hypot(q.x - x, q.z - z) < 7)) continue; const D = districtAt(x, z); parked.push({ x, z, yaw: vert ? (s < 0 ? 0 : Math.PI) : s > 0 ? Math.PI / 2 : -Math.PI / 2, type: r.pick({ downtown: ['sedan', 'gt', 'suv', 'hyper'], oldtown: ['rally', 'sedan', 'van'], marina: ['gt', 'suv', 'hyper', 'muscle'], industrial: ['van', 'van', 'muscle', 'suv'], gardens: ['sedan', 'suv', 'rally'] }[D]), color: r.pick([0xb01818, 0x1a3f8a, 0xd8dadd, 0x15171b, 0x2f6a4a, 0xc98a1a, 0x7d848c, 0x5b2a6b]) }); }
  return { buildings, solids, trees, props, shops, crowns, parked, spawn: [...at(4, 5, 'n', -8), 0], clinic: at(3, 4, 's'), station: at(2, 4, 'e', 6), at };
}
