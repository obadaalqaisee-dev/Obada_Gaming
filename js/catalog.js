// The game library. Add a game here (plus js/games/<id>.js, strings and a thumbnail) to list it on the portal.
export const GAMES = [
  {
    id: 'maze', type: 'maze', titleKey: 'tm.title', descKey: 'tm.desc', cats: ['3d', 'puzzle'], badge: 'hot',
    accent: '#1e88ff',
  },
  {
    id: 'glider', type: 'arcade', titleKey: 'glider.title', descKey: 'glider.desc', howKey: 'glider.how',
    keysKey: 'glider.keys', touchKey: 'glider.touch', cats: ['3d', 'action'], badge: 'new', accent: '#ff8a50',
    controls: { pad: 'joystick' },
  },
  {
    id: 'tunnel', type: 'arcade', titleKey: 'tunnel.title', descKey: 'tunnel.desc', howKey: 'tunnel.how',
    keysKey: 'tunnel.keys', touchKey: 'tunnel.touch', cats: ['3d', 'arcade'], badge: 'new', accent: '#ff2d75',
    controls: {},
  },
  {
    id: 'guard', type: 'arcade', titleKey: 'guard.title', descKey: 'guard.desc', howKey: 'guard.how',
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

export const CATEGORIES = ['all', 'fav', 'action', 'arcade', 'puzzle', 'classic', '3d', 'kids'];

export const byId = (id) => GAMES.find((g) => g.id === id);
