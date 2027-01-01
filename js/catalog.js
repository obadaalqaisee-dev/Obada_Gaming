// The game library. Add a game here (plus js/games/<id>.js, strings and a thumbnail) to list it on the portal.
// `verify` lets the server reject impossible scores: { max, perMinute, minSeconds } checked against a signed run token.
// `type: 'page'` is a game on a page of its own (`url`), made with another engine; it keeps its own scores.
export const GAMES = [
  {
    id: 'wrath', type: 'page', url: 'assets/wrath/index.html', titleKey: 'wrath.title', descKey: 'wrath.desc',
    cats: ['3d', 'action', 'shooter'], badge: 'new', accent: '#ff7a1f',
  },
  {
    id: 'apex', type: 'studio', titleKey: 'apex.title', descKey: 'apex.desc', howKey: 'apex.how', keysKey: 'apex.keys', touchKey: 'apex.touch',
    cats: ['3d', 'racing'], badge: 'new', accent: '#ff5a1f', theme: 'embers', tagline: 'apex.tagline', features: ['apex.f1', 'apex.f2', 'apex.f3'],
    surfaces: ['asphalt', 'grass', 'sand', 'rock', 'cliff', 'paving', 'concrete'], verify: { max: 150000, perMinute: 30000, minSeconds: 15 },
  },
  {
    id: 'football', type: 'studio', titleKey: 'football.title', descKey: 'football.desc', howKey: 'football.how', keysKey: 'football.keys', touchKey: 'football.touch',
    cats: ['3d', 'sports'], badge: 'new', accent: '#3ddc84', theme: 'confetti', tagline: 'football.tagline', features: ['football.f1', 'football.f2', 'football.f3'],
    surfaces: ['grass', 'concrete', 'sand', 'snow'], verify: { max: 60000, perMinute: 12000, minSeconds: 20 },
  },
  {
    id: 'falcon', type: 'studio', titleKey: 'falcon.title', descKey: 'falcon.desc', howKey: 'falcon.how', keysKey: 'falcon.keys', touchKey: 'falcon.touch',
    cats: ['3d', 'action', 'shooter'], badge: 'new', accent: '#e8b04a', theme: 'dust', tagline: 'falcon.tagline', features: ['falcon.f1', 'falcon.f2', 'falcon.f3'],
    surfaces: ['asphalt', 'sand', 'snow', 'rock', 'brick', 'plaster', 'concrete', 'paving', 'wood'], verify: { max: 90000, perMinute: 15000, minSeconds: 20 },
  },
  {
    id: 'city', type: 'studio', titleKey: 'city.title', descKey: 'city.desc', howKey: 'city.how', keysKey: 'city.keys', touchKey: 'city.touch',
    cats: ['3d', 'action'], badge: 'new', accent: '#2ec5ff', theme: 'rain', tagline: 'city.tagline', features: ['city.f1', 'city.f2', 'city.f3'],
    surfaces: ['asphalt', 'paving', 'concrete', 'grass', 'sand', 'rock', 'wood'], verify: { max: 150000, perMinute: 15000, minSeconds: 20 },
  },
  {
    id: 'strike', type: 'arcade', three: true, titleKey: 'strike.title', descKey: 'strike.desc', howKey: 'strike.how',
    keysKey: 'strike.keys', touchKey: 'strike.touch', cats: ['3d', 'action', 'shooter'], badge: 'hot', accent: '#ff5722',
    controls: { pad: 'joystick', action: true }, tagline: 'strike.tagline', features: ['strike.f1', 'strike.f2', 'strike.f3'],
  },
  {
    id: 'racer', type: 'arcade', three: true, titleKey: 'racer.title', descKey: 'racer.desc', howKey: 'racer.how',
    keysKey: 'racer.keys', touchKey: 'racer.touch', cats: ['3d', 'racing'], badge: 'hot', accent: '#ffc400',
    controls: { pad: 'dpad', action: true }, tagline: 'racer.tagline', features: ['racer.f1', 'racer.f2', 'racer.f3'],
  },
  {
    id: 'maze', type: 'maze', titleKey: 'tm.title', descKey: 'tm.desc', howKey: 'tm.how', keysKey: 'about.moveKeys', touchKey: 'about.touch', cats: ['3d', 'puzzle'], badge: 'hot',
    accent: '#1e88ff',
  },
  {
    id: 'glider', type: 'arcade', three: true, titleKey: 'glider.title', descKey: 'glider.desc', howKey: 'glider.how',
    keysKey: 'glider.keys', touchKey: 'glider.touch', cats: ['3d', 'action'], badge: 'new', accent: '#ff8a50',
    controls: { pad: 'joystick' },
  },
  {
    id: 'tunnel', type: 'arcade', three: true, titleKey: 'tunnel.title', descKey: 'tunnel.desc', howKey: 'tunnel.how',
    keysKey: 'tunnel.keys', touchKey: 'tunnel.touch', cats: ['3d', 'arcade'], badge: 'new', accent: '#ff2d75',
    controls: {},
  },
  {
    id: 'guard', type: 'arcade', three: true, titleKey: 'guard.title', descKey: 'guard.desc', howKey: 'guard.how',
    keysKey: 'guard.keys', touchKey: 'guard.touch', cats: ['3d', 'action'], badge: 'new', accent: '#80d8ff',
    controls: { action: true },
  },
  {
    id: 'fighter', type: 'arcade', titleKey: 'fighter.title', descKey: 'fighter.desc', howKey: 'fighter.how',
    keysKey: 'fighter.keys', touchKey: 'fighter.touch', cats: ['action'], badge: 'hot', accent: '#b388ff',
    controls: { pad: 'joystick', action: true },
  },
  {
    id: 'jewels', type: 'arcade', titleKey: 'jewels.title', descKey: 'jewels.desc', howKey: 'jewels.how',
    keysKey: 'jewels.keys', touchKey: 'jewels.touch', cats: ['puzzle', 'kids'], badge: 'new', accent: '#e040fb',
    controls: {},
  },
  {
    id: 'orbit', type: 'arcade', titleKey: 'orbit.title', descKey: 'orbit.desc', howKey: 'orbit.how',
    keysKey: 'orbit.keys', touchKey: 'orbit.touch', cats: ['arcade', 'kids'], badge: 'new', accent: '#4fc3f7',
    controls: {},
  },
  {
    id: 'mirror', type: 'arcade', titleKey: 'mirror.title', descKey: 'mirror.desc', howKey: 'mirror.how',
    keysKey: 'mirror.keys', touchKey: 'mirror.touch', cats: ['puzzle'], badge: 'new', accent: '#40c4ff',
    controls: {},
  },
  {
    id: 'runner', type: 'arcade', titleKey: 'runner.title', descKey: 'runner.desc', howKey: 'runner.how',
    keysKey: 'runner.keys', touchKey: 'runner.touchHow', cats: ['action', 'arcade'], accent: '#ff9800',
    controls: {},
  },
  {
    id: 'breaker', type: 'arcade', titleKey: 'breaker.title', descKey: 'breaker.desc', howKey: 'breaker.how',
    keysKey: 'breaker.keys', touchKey: 'breaker.touchHow', cats: ['arcade', 'classic'], accent: '#3fa7ff',
    controls: {},
  },
  {
    id: 'snake', type: 'arcade', titleKey: 'snake.title', descKey: 'snake.desc', howKey: 'snake.how',
    keysKey: 'snake.keys', touchKey: 'snake.touch', cats: ['classic', 'arcade'], accent: '#4caf50',
    controls: { pad: 'dpad', swipe: true },
  },
  {
    id: 'memory', type: 'arcade', titleKey: 'memory.title', descKey: 'memory.desc', howKey: 'memory.how',
    keysKey: 'memory.keys', touchKey: 'memory.touch', cats: ['puzzle', 'kids'], accent: '#e040fb',
    controls: {},
  },
];

export const CATEGORIES = ['all', 'fav', 'shooter', 'racing', 'sports', 'action', '3d', 'arcade', 'puzzle', 'classic', 'kids'];

/** Games with a leaderboard on this site. */
export const SCORED = GAMES.filter((g) => g.type !== 'page');

export const byId = (id) => GAMES.find((g) => g.id === id);
