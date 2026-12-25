// Iron Falcon — mission data (pure). Units: metres, y up, ground at 0.
// box: { x,z,w,d,h,y=0, m: material key, hp?: destructible, boom?: explosive }
import { rng } from '../../engine/math.js';

const L = (en, ar) => ({ en, ar });
class Builder {
  constructor(seed) { this.boxes = []; this.r = rng(seed); this.deco = []; this.lights = []; }
  box(x, z, w, d, h, m, o = {}) { const b = { x, z, w, d, h, y: 0, m, ...o }; this.boxes.push(b); return b; }
  /** Rectangular walls with door gaps: gaps = [[side 'n|s|e|w', offset, width], …] */
  room(x, z, w, d, h, m, gaps = [], t = 0.4, roof = null) {
    const seg = (side) => { const horiz = side === 'n' || side === 's', len = horiz ? w : d, g = gaps.filter((q) => q[0] === side).sort((a, b) => a[1] - b[1]); let at = -len / 2; for (const [, o, gw] of [...g, [side, len / 2 + 9, 18]]) { const end = Math.min(len / 2, o - gw / 2), l = end - at; if (l > 0.05) { const c = at + l / 2; horiz ? this.box(x + c, z + (side === 'n' ? -d / 2 : d / 2), l, t, h, m) : this.box(x + (side === 'w' ? -w / 2 : w / 2), z + c, t, l, h, m); } if (o < len / 2) { const lh = h - 2.4; if (lh > 0.3) horiz ? this.box(x + o, z + (side === 'n' ? -d / 2 : d / 2), gw, t, lh, m, { y: 2.4 }) : this.box(x + (side === 'w' ? -w / 2 : w / 2), z + o, t, gw, lh, m, { y: 2.4 }); } at = o + gw / 2; } };
    for (const s of ['n', 's', 'e', 'w']) seg(s); if (roof) this.box(x, z, w + t, d + t, 0.3, roof, { y: h, roof: true });
  }
  container(x, z, rot, c, lvl = 0) { return this.box(x, z, rot ? 6.1 : 2.45, rot ? 2.45 : 6.1, 2.6, `container${c}`, { y: lvl * 2.6 }); }
  crate(x, z, s = 1.1, y = 0) { return this.box(x, z, s, s, s, 'crate', { hp: 60, y }); }
  barrel(x, z) { return this.box(x, z, 0.62, 0.62, 0.95, 'barrel', { hp: 25, boom: true }); }
  bags(x, z, w, d) { return this.box(x, z, w, d, 1.05, 'sandbag'); }
  bounds(x0, z0, x1, z1, h, m) { const w = x1 - x0, d = z1 - z0, cx = (x0 + x1) / 2, cz = (z0 + z1) / 2; this.box(cx, z0 - 0.5, w + 2, 1, h, m); this.box(cx, z1 + 0.5, w + 2, 1, h, m); this.box(x0 - 0.5, cz, 1, d + 2, h, m); this.box(x1 + 0.5, cz, 1, d + 2, h, m); this.area = [x0, z0, x1, z1]; }
}
const G = (type, list, o = {}) => list.map(([x, z, y]) => ({ type, x, z, y: y || 0, ...o }));

function harbour() {
  const b = new Builder(4); b.bounds(-44, -62, 44, 46, 5, 'wall');
  // Container yard: lanes with stacks, readable but with many flank routes
  const lay = [[-32, 24, 0, 1], [-26, 24, 0, 2], [-32, 14, 0, 0], [-20, 16, 1, 3], [-6, 20, 1, 1], [-6, 23, 1, 2], [6, 14, 0, 0], [10, 14, 0, 1], [24, 22, 1, 2], [32, 14, 0, 3], [28, 6, 1, 1], [14, 2, 1, 0], [-2, 4, 1, 2], [-14, 4, 0, 1], [-30, 2, 1, 0], [-34, -8, 0, 2], [-22, -10, 1, 3], [-8, -10, 0, 0], [4, -8, 1, 1], [18, -10, 0, 2], [22, -10, 0, 0], [34, -8, 0, 1], [-30, -24, 1, 1], [-14, -24, 0, 3], [-2, -22, 1, 2], [12, -24, 1, 0], [28, -24, 0, 1], [-34, -38, 0, 0], [-20, -36, 1, 2], [32, -38, 0, 3]];
  lay.forEach(([x, z, r, c], i) => { b.container(x, z, r, c); if (i % 3 === 0) b.container(x, z, r, (c + 1) % 4, 1); if (i % 7 === 0) b.container(x, z, r, (c + 2) % 4, 2); });
  for (const [x, z] of [[-10, 30], [4, 30], [18, 32], [-22, 6], [6, -2], [26, -2], [-6, -17], [20, -18], [-26, -31], [8, -32], [0, -40]]) { b.crate(x, z, 1.2); if (b.r() < 0.7) b.crate(x + 1.35, z + 0.2, 1.05); if (b.r() < 0.4) b.crate(x + 0.1, z, 0.9, 1.2); }
  for (const [x, z] of [[-12, 12], [13, -5], [-18, -17], [25, -30], [-4, -30], [20, 10], [-28, -3]]) { b.barrel(x, z); b.barrel(x + 0.8, z + 0.35); }
  for (const [x, z, w, d] of [[-14, 34, 3, 0.8], [10, 24, 0.8, 3], [0, -14, 3, 0.8], [-10, -44, 4, 0.8], [10, -44, 4, 0.8], [30, -14, 0.8, 3]]) b.bags(x, z, w, d);
  b.room(0, -52, 22, 13, 4.2, 'metal', [['s', -5, 2.4], ['s', 6, 2.4], ['e', 0, 2.2]], 0.35, 'metalroof'); b.crate(-6, -54, 1.2); b.crate(5, -55, 1.2); b.box(0, -56.5, 5, 1, 1, 'desk');
  // Watch platform with stairs (sniper nest)
  b.box(-39, 6, 4, 4, 0.3, 'metalroof', { y: 4.2 }); for (const [x, z] of [[-40.6, 4.4], [-37.4, 4.4], [-40.6, 7.6], [-37.4, 7.6]]) b.box(x, z, 0.3, 0.3, 4.2, 'metal'); b.box(39, -20, 4, 4, 0.3, 'metalroof', { y: 4.2 }); for (const [x, z] of [[37.4, -21.6], [40.6, -21.6], [37.4, -18.4], [40.6, -18.4]]) b.box(x, z, 0.3, 0.3, 4.2, 'metal');
  b.lights = [[-20, 28], [16, 26], [0, 8], [-30, -14], [28, -14], [0, -34], [0, -46]]; b.deco = [{ k: 'crane', x: 56, z: 0 }, { k: 'crane', x: 56, z: -40 }, { k: 'ship', x: 74, z: -10 }, { k: 'water' }];
  return { id: 'harbour', time: 'night', weather: 'rain', ground: 'asphalt', start: [0, 41, Math.PI], ...b,
    name: L('Black Tide', 'المد الأسود'), place: L('Port Zarqa · 02:14', 'ميناء زرقاء · 02:14'), brief: L('Smugglers are jamming every satellite over the port. Slip in, destroy the three jammers and get out before the garrison wakes.', 'المهربون يشوشون على كل الأقمار فوق الميناء. تسلل، ودمّر أجهزة التشويش الثلاثة، واخرج قبل أن تستيقظ الحامية.'),
    loadout: ['rifle', 'pistol'], grenades: 2,
    steps: [
      { type: 'reach', x: -4, z: 26, r: 5, text: L('Enter the container yard', 'ادخل ساحة الحاويات'), say: L('Falcon, this is Command. Guards are relaxed – keep it that way.', 'صقر، هنا القيادة. الحراس مسترخون، فلا توقظهم.'), spawn: G('rifle', [[-4, 10], [12, 20], [-24, 20]], { patrol: true }) },
      { type: 'use', time: 2.2, targets: [[-24, -4], [24, 14], [2, -18]], text: L('Destroy the jammers', 'دمّر أجهزة التشويش'), say: L('Three jammers, marked on your display. Plant and move.', 'ثلاثة أجهزة تشويش محددة على شاشتك. ازرع المتفجرات وتحرك.'), checkpoint: true, spawn: [...G('rifle', [[-28, -6], [28, 10], [6, -14], [-10, -4], [16, -6]], { patrol: true }), ...G('rusher', [[-18, 0], [22, -16]]), ...G('sniper', [[-39, 6, 4.5]])] },
      { type: 'kill', text: L('Eliminate the harbour master', 'اقضِ على رئيس الميناء'), say: L('Jammers down! The harbour master is running for the warehouse. Stop him.', 'تعطلت الأجهزة! رئيس الميناء يهرب نحو المستودع. أوقفه.'), checkpoint: true, spawn: [...G('heavy', [[0, -52]], { tag: true, name: L('Harbour Master', 'رئيس الميناء') }), ...G('rifle', [[-12, -38], [10, -38], [-4, -47], [6, -48]]), ...G('rusher', [[-22, -30], [20, -34]]), ...G('sniper', [[39, -20, 4.5]])] },
      { type: 'reach', x: 0, z: 40, r: 5, text: L('Return to the extraction boat', 'عد إلى زورق الإخلاء'), say: L('Codes secured. Boat is waiting at the south gate – they know you are here!', 'حصلنا على الرموز. الزورق عند البوابة الجنوبية، لقد كشفوا وجودك!'), checkpoint: true, spawn: [...G('rifle', [[-10, 14], [12, 8], [0, 0], [-26, 10]]), ...G('rusher', [[8, 26], [-14, 26]])] },
    ] };
}

function town() {
  const b = new Builder(12); b.bounds(-52, -52, 52, 52, 7, 'plaster0');
  const solid = [[-38, 34, 14, 12, 8, 1], [-18, 38, 12, 10, 6.5, 2], [20, 38, 12, 10, 7, 0], [40, 32, 12, 14, 9, 1], [-40, 10, 12, 14, 7, 0], [40, 6, 12, 14, 7.5, 2], [-40, -16, 12, 12, 9, 2], [40, -20, 12, 14, 7, 0], [-36, -40, 14, 12, 7, 1], [36, -42, 14, 10, 8, 2], [-12, -42, 12, 9, 6.5, 0], [12, -42, 11, 9, 7.5, 1]]; solid.forEach(([x, z, w, d, h, m]) => b.box(x, z, w, d, h, `house${m}`));
  b.room(-19, 14, 13, 11, 4, 'plaster1', [['e', 0, 2], ['s', 2, 2], ['w', -2, 1.8]], 0.4, 'mudroof'); b.room(20, 12, 13, 11, 4, 'plaster2', [['w', 0, 2], ['n', -2, 2], ['s', 3, 1.8]], 0.4, 'mudroof'); b.room(-20, -22, 13, 12, 4, 'plaster2', [['e', 2, 2], ['n', 0, 2]], 0.4, 'mudroof'); b.room(20, -22, 12, 12, 4, 'plaster1', [['w', -2, 2], ['n', 2, 2], ['e', 0, 1.8]], 0.4, 'mudroof');
  // Square with the radio tower
  b.box(0, -6, 5, 5, 0.9, 'stone'); b.box(0, -6, 1, 1, 12, 'metal', { y: 0.9 }); for (const [x, z, w, d] of [[-7, -1, 3.4, 0.8], [7, -1, 3.4, 0.8], [-7, -11, 3.4, 0.8], [7, -11, 3.4, 0.8], [-9.5, -6, 0.8, 3.4], [9.5, -6, 0.8, 3.4], [0, 4, 4, 0.8], [-28, 26, 3, 0.8], [28, 24, 3, 0.8], [-10, 28, 0.8, 3], [10, 30, 0.8, 3], [-28, -4, 0.8, 3], [28, -6, 0.8, 3], [0, -28, 4, 0.8]]) b.bags(x, z, w, d);
  for (const [x, z] of [[-10, 18], [9, 20], [-29, 16], [30, 18], [-11, -16], [10, -18], [-30, -28], [30, -30], [-3, 34], [4, 22], [-3, -34]]) { b.crate(x, z, 1.15); if (b.r() < 0.6) b.crate(x + 1.3, z + 0.3, 0.95); } for (const [x, z] of [[-13, 24], [13, 22], [-28, 5], [29, -12], [8, -30], [-9, -29]]) { b.barrel(x, z); if (b.r() < 0.6) b.barrel(x + 0.8, z); }
  for (const [x, z, c] of [[-4, 14, 0], [12, 3, 1], [-13, -34, 2]]) b.box(x, z, 2, 4.4, 1.5, 'wreck', { c }); b.deco = [{ k: 'palms', list: [[-30, 40], [30, 40], [-29, 21], [29, 8], [-29, -34], [28, -36], [6, 30], [-6, -24]] }, { k: 'stall', x: -11, z: 6 }, { k: 'stall', x: 11, z: 12 }, { k: 'tower', x: 0, z: -6 }, { k: 'dunes' }];
  return { id: 'town', time: 'day', weather: null, ground: 'sand', start: [0, 47, Math.PI], ...b,
    name: L('Dust Line', 'خط الغبار'), place: L('Qasr al-Reeh · 13:40', 'قصر الريح · 13:40'), brief: L('Civilians are trapped behind a militia line. Retake the radio tower, call the convoy, and hold the square until it arrives.', 'المدنيون محاصرون خلف خط الميليشيا. استعد برج الإرسال، واطلب القافلة، واصمد في الساحة حتى وصولها.'),
    loadout: ['rifle', 'shotgun', 'pistol'], grenades: 3,
    steps: [
      { type: 'clear', count: 5, text: L('Clear the northern streets', 'طهّر الشوارع الشمالية'), say: L('Militia on the rooftops and in the market. Clear a path.', 'الميليشيا على الأسطح وفي السوق. افتح طريقاً.'), spawn: [...G('rifle', [[-8, 22], [10, 26], [-26, 22], [24, 20]], { patrol: true }), ...G('rusher', [[-18, 14], [20, 12]]), ...G('sniper', [[-18, 38, 6.5]])] },
      { type: 'use', time: 3, targets: [[0, -2.6]], text: L('Activate the radio tower', 'شغّل برج الإرسال'), say: L('That is the tower. Get it transmitting.', 'هذا هو البرج. ابدأ الإرسال.'), checkpoint: true, spawn: [...G('rifle', [[-8, -8], [8, -8], [-20, -8], [22, -6]]), ...G('heavy', [[0, -16]]), ...G('rusher', [[12, -14]])] },
      { type: 'defend', x: 0, z: -4, r: 26, time: 100, text: L('Hold the square', 'اصمد في الساحة'), say: L('Convoy is two minutes out. Everything they have is coming at you.', 'القافلة على بعد دقيقتين. سيهاجمونك بكل ما لديهم.'), checkpoint: true, waves: [{ at: 2, spawn: [...G('rifle', [[-46, 0], [46, -4], [0, -47]]), ...G('rusher', [[46, 18]])] }, { at: 26, spawn: [...G('rifle', [[-46, -28], [46, -32], [-4, 46]]), ...G('rusher', [[-46, 24], [3, 46]]), ...G('sniper', [[40, 6, 7.5]])] }, { at: 54, spawn: [...G('heavy', [[0, -47], [46, 0]]), ...G('rifle', [[-46, 0], [-46, -28]]), ...G('rusher', [[24, -47]])] }, { at: 78, spawn: [...G('rusher', [[-46, 2], [46, -4], [2, 46]]), ...G('rifle', [[-24, -47], [24, -47]])] }] },
      { type: 'reach', x: 0, z: 45, r: 5, text: L('Join the convoy', 'انضم إلى القافلة'), say: L('Convoy is here! Get to the north road.', 'وصلت القافلة! توجه إلى الطريق الشمالي.'), checkpoint: true, spawn: G('rifle', [[-10, 30], [12, 30]]) },
    ] };
}

function vault() {
  const b = new Builder(23); b.bounds(-40, -70, 40, 46, 9, 'rock');
  // Snow field with radar and trenches
  for (const [x, z, w, d] of [[-12, 34, 5, 0.9], [12, 34, 5, 0.9], [0, 28, 4, 0.9], [-24, 26, 0.9, 5], [24, 26, 0.9, 5], [-14, 18, 5, 0.9], [14, 18, 5, 0.9], [0, 12, 4, 0.9]]) b.bags(x, z, w, d); for (const [x, z, s] of [[-30, 32, 5], [30, 30, 6], [-32, 14, 6], [32, 12, 5], [-20, 38, 3], [20, 38, 3.4], [-26, 6, 4], [27, 5, 4]]) b.box(x, z, s, s * 0.9, s * 0.62, 'rock'); for (const [x, z] of [[-7, 22], [8, 24], [-18, 11], [19, 13], [-3, 36], [5, 17]]) { b.crate(x, z, 1.15); b.crate(x + 1.3, z, 1); } for (const [x, z] of [[-10, 14], [11, 11], [22, 20]]) b.barrel(x, z);
  // Bunker: entrance hall, side labs, reactor
  const m = 'bunker', y = 5; b.room(0, -4, 26, 14, y, m, [['s', 0, 4], ['n', 0, 3], ['w', 0, 2.4], ['e', 0, 2.4]], 0.6, 'bunkroof'); b.room(-23.3, -8, 20, 22, y, m, [['e', 4, 2.4], ['n', 0, 2.4]], 0.6, 'bunkroof'); b.room(23.3, -8, 20, 22, y, m, [['w', 4, 2.4], ['n', 0, 2.4]], 0.6, 'bunkroof'); b.room(0, -20, 14, 17.4, y, m, [['s', 0, 3], ['n', 0, 3]], 0.6, 'bunkroof'); b.room(0, -46, 44, 34, 8, m, [['s', 0, 3], ['n', -14, 2.6], ['s', -18, 2.6], ['s', 18, 2.6]], 0.6, 'bunkroof');
  b.box(-22, -25, 20, 0.6, 5, m); b.box(22, -25, 20, 0.6, 5, m); b.box(-32.5, -25, 0.6, 13, 5, m, {}); b.box(32.5, -25, 0.6, 13, 5, m); 
  b.box(0, -46, 7, 7, 6.5, 'reactor'); for (const [x, z] of [[-9, -38], [9, -38], [-9, -54], [9, -54], [-16, -46], [16, -46]]) b.box(x, z, 1.8, 1.8, 7.7, m); for (const [x, z, w, d] of [[-7, -5, 3, 1], [7, -3, 3, 1], [-24, -8, 5, 1.2], [-19, -14, 1.2, 4], [24, -8, 5, 1.2], [19, -14, 1.2, 4], [-3, -18, 1.4, 3], [3.4, -24, 1.4, 3], [-14, -36, 3, 1], [14, -36, 3, 1], [-6, -58, 4, 1], [6, -58, 4, 1]]) b.box(x, z, w, d, 1.15, 'console'); for (const [x, z] of [[-28, -4], [28, -4], [-18, -52], [18, -52], [-12, -41], [12, -50]]) b.crate(x, z, 1.2); for (const [x, z] of [[-29, -16], [28, -16], [-19, -58], [19, -40]]) b.barrel(x, z);
  b.lights = [[0, -4, 4.4], [-23, -8, 4.4], [23, -8, 4.4], [0, -20, 4.4], [-13, -40, 7], [13, -52, 7]]; b.deco = [{ k: 'pines' }, { k: 'dish', x: -24, z: 34 }, { k: 'mountains' }]; b.indoor = [[-34, -70, 34, 3.2]];
  return { id: 'vault', time: 'snow', weather: 'snow', ground: 'snow', start: [0, 42, Math.PI], ...b,
    name: L('Cold Vault', 'القبو البارد'), place: L('Station Kurgan · 06:55', 'محطة كورغان · 06:55'), brief: L('A stolen reactor is hidden under the ice. Copy the launch data, mine the core and get out before it goes critical.', 'مفاعل مسروق مخبأ تحت الجليد. انسخ بيانات الإطلاق، ولغّم القلب، واخرج قبل الانفجار.'),
    loadout: ['rifle', 'sniper', 'pistol'], grenades: 3,
    steps: [
      { type: 'reach', x: 0, z: 5, r: 4, text: L('Reach the bunker door', 'ابلغ باب المخبأ'), say: L('Long sightlines out here. Your rifle scope will earn its keep.', 'مجال الرؤية بعيد هنا. منظار بندقيتك سيفيدك.'), spawn: [...G('rifle', [[-12, 20], [12, 20], [0, 14], [-22, 14]], { patrol: true }), ...G('sniper', [[24, 8], [-24, 8]]), ...G('rusher', [[6, 8]])] },
      { type: 'use', time: 4, targets: [[-24, -10]], text: L('Copy the launch data in the west lab', 'انسخ بيانات الإطلاق من المختبر الغربي'), say: L('West lab. Plug in and cover the door.', 'المختبر الغربي. وصّل الجهاز وراقب الباب.'), checkpoint: true, spawn: [...G('rifle', [[-6, -6], [7, -6], [-22, -4], [-28, -13]]), ...G('rusher', [[22, -6], [-16, -16]])] },
      { type: 'use', time: 2.6, targets: [[-5.2, -46], [5.2, -46], [0, -51.2]], text: L('Plant charges on the reactor', 'ازرع العبوات على المفاعل'), say: L('Data received. Now mine the core – three charges.', 'وصلت البيانات. الآن لغّم القلب بثلاث عبوات.'), checkpoint: true, spawn: [...G('rifle', [[-10, -34], [10, -34], [-14, -50], [14, -48], [0, -20]]), ...G('heavy', [[0, -58]]), ...G('rusher', [[-18, -40], [18, -56]])] },
      { type: 'escape', x: 0, z: 40, r: 6, time: 70, text: L('Escape before detonation', 'اهرب قبل الانفجار'), say: L('Charges are live! Seventy seconds – run!', 'العبوات تعمل! سبعون ثانية، اركض!'), checkpoint: true, spawn: [...G('rifle', [[0, -12], [-6, 0], [8, 10], [-10, 24]]), ...G('rusher', [[4, -24], [0, 16]])] },
    ] };
}

function fortress() {
  const b = new Builder(31); b.bounds(-50, -64, 50, 50, 10, 'castle');
  b.room(0, -24, 84, 64, 7, 'castle', [['s', 0, 8], ['s', -30, 3], ['s', 30, 3]], 1.4); for (const [x, z] of [[-42, 8], [42, 8], [-42, -56], [42, -56]]) b.box(x, z, 7, 7, 11, 'castle'); b.box(-6.5, 8, 4, 4, 9, 'castle'); b.box(6.5, 8, 4, 4, 9, 'castle');
  for (const [x, z, w, d] of [[-14, 34, 4, 0.9], [14, 34, 4, 0.9], [-4, 26, 4, 0.9], [22, 24, 0.9, 4], [-24, 24, 0.9, 4], [6, 18, 4, 0.9], [-14, 0, 4, 0.9], [14, 0, 4, 0.9], [0, -8, 5, 0.9], [-26, -6, 0.9, 4], [26, -6, 0.9, 4]]) b.bags(x, z, w, d);
  for (const [x, z] of [[-20, -16], [20, -16], [-20, -34], [20, -34]]) b.box(x, z, 5, 5, 2.2, 'stone'); for (const [x, z] of [[-9, -22], [9, -22], [-9, -34], [9, -34]]) b.box(x, z, 1.6, 1.6, 6.4, 'stone'); b.box(-34, -26, 9, 16, 5.5, 'house1'); b.box(34, -26, 9, 16, 5.5, 'house1');
  for (const [x, z] of [[-32, 30], [30, 34], [-10, 40], [34, 16], [-34, 14], [-30, -8], [30, -8], [-14, -44], [15, -45], [-36, -42], [36, -40]]) { b.crate(x, z, 1.2); b.crate(x + 1.35, z - 0.1, 1.05); } for (const [x, z] of [[-18, 26], [17, 30], [-24, -20], [25, -22], [-28, -40], [12, -28], [-12, -12]]) { b.barrel(x, z); b.barrel(x - 0.7, z + 0.4); } b.box(0, -50, 16, 8, 1.1, 'stone'); b.box(0, -45.6, 8, 1.2, 0.55, 'stone'); b.deco = [{ k: 'banners' }, { k: 'dunes' }, { k: 'palms', list: [[-40, 38], [40, 40], [-44, 24], [44, 26]] }, { k: 'braziers', list: [[-9.5, 11.5], [9.5, 11.5], [-7, -45], [7, -45]] }];
  return { id: 'fortress', time: 'sunset', weather: null, ground: 'sand', start: [0, 46, Math.PI], ...b,
    name: L('Iron Crown', 'التاج الحديدي'), place: L('Hisn al-Aswad · 18:20', 'الحصن الأسود · 18:20'), brief: L('General Varkas holds the old fortress with an armoured column. Breach the gate, kill the tank and end his war.', 'الجنرال فاركاس يتحصن في القلعة القديمة برتل مدرع. اقتحم البوابة، ودمّر الدبابة، وأنهِ حربه.'),
    loadout: ['rifle', 'shotgun', 'sniper', 'pistol'], grenades: 4,
    steps: [
      { type: 'clear', count: 7, text: L('Break the outer defence', 'اكسر الدفاع الخارجي'), say: L('Whole army out front. Pick your angles, Falcon.', 'جيش كامل في المقدمة. اختر زواياك يا صقر.'), spawn: [...G('rifle', [[-14, 24], [14, 26], [0, 18], [-26, 20], [26, 18]]), ...G('rusher', [[-6, 30], [20, 30]]), ...G('sniper', [[-42, 8, 11], [42, 8, 11]])] },
      { type: 'pickup', x: 0, z: 14, r: 2.2, give: 'launcher', text: L('Pick up the rocket launcher', 'التقط قاذف الصواريخ'), say: L('Armour moving inside the walls. Grab that launcher by the gate!', 'مدرعات تتحرك داخل الأسوار. خذ القاذف قرب البوابة!'), checkpoint: true, spawn: G('rifle', [[-10, 2], [10, 2]]) },
      { type: 'boss', text: L('Destroy the tank', 'دمّر الدبابة'), say: L('Tank! Rockets and grenades only – aim, shoot, move!', 'دبابة! الصواريخ والقنابل فقط. صوّب وأطلق وتحرك!'), checkpoint: true, tank: { path: [[0, -16], [-28, -14], [-28, -46], [0, -40], [28, -46], [28, -14]] }, spawn: [...G('rifle', [[-20, -12], [20, -12], [-14, -30]]), ...G('rusher', [[14, -26]])] },
      { type: 'kill', text: L('Kill General Varkas', 'اقتل الجنرال فاركاس'), say: L('Tank is scrap! Varkas is at the throne with his guard. Finish it.', 'تحطمت الدبابة! فاركاس عند العرش مع حرسه. أنهِ الأمر.'), checkpoint: true, spawn: [...G('heavy', [[0, -42.5]], { tag: true, boss: true, name: L('General Varkas', 'الجنرال فاركاس') }), ...G('heavy', [[-12, -40], [12, -40]]), ...G('rifle', [[-24, -48], [24, -48], [-20, -26], [20, -26]]), ...G('rusher', [[-6, -34], [6, -34]])] },
    ] };
}

export const MISSIONS = [harbour, town, vault, fortress];
export const buildMission = (i) => { const m = MISSIONS[i](); for (const b of m.boxes) { b.x0 = b.x - b.w / 2; b.x1 = b.x + b.w / 2; b.z0 = b.z - b.d / 2; b.z1 = b.z + b.d / 2; b.y0 = b.y; b.y1 = b.y + b.h; } m.index = i; return m; };
