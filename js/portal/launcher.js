// Opens and closes games. Exactly one game is open at a time; it owns a `session`, and every async step checks that its
// session is still the current one, so leaving during an intro or a download can never open or close the wrong game.
import { t, getLang } from '../i18n.js';
import { api } from '../api.js';
import { store } from '../storage.js';
import { sfx } from '../audio.js';
import { byId } from '../catalog.js';
import { Arcade } from '../arcade.js';
import { maze, setMazeHooks, nextStageToPlay } from '../maze-ui.js';
import { playSplash } from '../splash.js';
import { notePlayStarted, noteRunFinished, noteMazeWin } from '../progress.js';
import { $, firstLaunch } from '../dom.js';

/** Portal callbacks: onScore() after a score was sent, onClosed(game) after a game closed. */
const hooks = { onScore() {}, onClosed() {} };
let session = null; // { game, abort }
let studio = null;  // shell of the large 3D games, downloaded with the first one

const playHooks = {
  onExit: () => close(),
  onStart: () => notePlayStarted(),
  onScore: () => hooks.onScore(),
  onFinish: (id, score, { difficulty }) => noteRunFinished(id, score, difficulty),
};
export const arcade = new Arcade($('#arcade'), playHooks);

// ---------------------------------------------------------------- browser history (the back button leaves the game)

let unwinding = null; // set while our own history.back() is on its way; popstate arrives later
function goBack() {
  unwinding = new Promise((resolve) => {
    const done = () => { clearTimeout(timer); removeEventListener('popstate', done); unwinding = null; resolve(); };
    const timer = setTimeout(done, 500);
    addEventListener('popstate', done);
  });
  history.back();
}

async function pushEntry(s) {
  if (unwinding) await unwinding;
  if (session !== s || history.state?.overlay === true) return;
  const hash = `#play=${s.game.id}`;
  // The address bar may already point at the game (typed or pasted link).
  history[location.hash === hash ? 'replaceState' : 'pushState']({ overlay: true }, '', hash);
}

addEventListener('popstate', () => {
  if (unwinding) return;
  if (session) { close({ fromHistory: true }); return; }
  const id = gameInHash(); // forward button, or a #play= link typed into the address bar
  if (id) launch(id);
});

export function gameInHash() {
  const m = location.hash.match(/^#play=([\w-]+)/);
  return m && byId(m[1]) ? m[1] : null;
}

// ---------------------------------------------------------------- open / close

function begin(game) {
  const s = session = { game, abort: new AbortController() };
  document.body.classList.add('is-playing');
  pushEntry(s);
  return s;
}

export const isOpen = () => session !== null;

const fetched = new Set();
/** Starts downloading a game's code before it is opened (hover, focus or finger down on a play button). */
export function prefetch(id) {
  const game = byId(id);
  if (!game || game.type === 'page' || fetched.has(id)) return;
  fetched.add(id);
  const jobs = game.type === 'maze' ? [maze.warmUp()] : game.type === 'studio' ? [import('../engine/studio.js'), import(`../games3d/${id}/index.js`)] : [import(`../games/${id}.js`)];
  Promise.all(jobs).catch(() => fetched.delete(id)); // launch() reports the error
}

let left = null; // the page game the player went to; the browser may bring this page back as it was
async function openPage(game) {
  if (left) return;
  left = game;
  store.notePlay(game.id);
  notePlayStarted();
  await Promise.race([api.notePlay(game.id), new Promise((r) => { setTimeout(r, 400); })]); // leaving would cancel the request
  location.href = `${game.url}?lang=${getLang()}`;
}
addEventListener('pageshow', (e) => {
  if (!e.persisted || !left) return;
  const game = left; left = null;
  hooks.onClosed(game);
});

export async function launch(id) {
  const game = byId(id);
  if (!game || session) return;
  if (game.type === 'page') { openPage(game); return; }
  sfx.unlock();
  const s = begin(game);
  try {
    if (game.type === 'studio') { // has its own cinematic opening
      const { Studio } = await import('../engine/studio.js');
      if (session !== s) return;
      studio ||= new Studio(playHooks);
      await studio.open(game);
      return;
    }
    prefetch(id); // downloads behind the title card
    await playSplash(game, { long: game.type === 'maze', brief: !firstLaunch(), signal: s.abort.signal, onExit: () => close() });
    if (session !== s) return;
    if (game.type === 'maze') await maze.open(nextStageToPlay());
    else await arcade.open(game);
  } catch (err) {
    console.error(err);
    if (session !== s) return;
    close();
    alert(t('error.load'));
  }
}

export function close({ fromHistory = false } = {}) {
  if (!session) return;
  const { game, abort } = session;
  session = null;
  abort.abort();
  try {
    if (game.type === 'maze') maze.close();
    else if (game.type === 'studio') studio?.close();
    else arcade.close();
  } catch (err) { console.error(err); } // a failing clean-up must not lock the player inside the game
  document.body.classList.remove('is-playing');
  if (!fromHistory && history.state?.overlay === true) goBack();
  hooks.onClosed(game);
}

export function initLauncher(h) {
  Object.assign(hooks, h);
  setMazeHooks({
    // The stage picker opens the maze directly, without launch().
    onOpen: () => { if (!session) begin(byId('maze')); notePlayStarted(); },
    onProgress: () => hooks.onScore(),
    onWin: (stars) => noteMazeWin(stars),
    requestClose: () => close(),
  });
}

/** Tiny hook for automated tests and debugging. */
export const debug = { launch, closeOverlay: close, arcade, maze, get studio() { return studio; }, get game() { return maze.debug; }, openGame: (s) => maze.open(s) };
