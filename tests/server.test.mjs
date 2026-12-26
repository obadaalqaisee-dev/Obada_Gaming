// Backend tests: both storage engines and a real server process with the HTTP API.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { openDatabase } from '../server/db.js';

for (const prefer of ['sqlite', 'json']) {
  test(`database (${prefer}): leaderboard keeps each player's best`, async () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'og-db-'));
    const db = await openDatabase(dir, { prefer });
    if (prefer === 'json') assert.equal(db.kind, 'json');
    assert.deepEqual(db.addScore('snake', 'p1', 'Ali', 100), { best: 100, rank: 1 });
    assert.equal(db.addScore('snake', 'p2', 'Mona', 50).rank, 2);
    assert.deepEqual(db.addScore('snake', 'p2', 'Mona', 300), { best: 300, rank: 1 });
    db.addScore('snake', 'p1', 'Ali', 20); // worse run doesn't change Ali's best
    const top = db.top('snake', 10);
    assert.deepEqual(top.map((r) => [r.name, r.score]), [['Mona', 300], ['Ali', 100]]);
    db.savePlayer('p1', 'Ali K');
    assert.equal(db.top('snake', 10)[1].name, 'Ali K', 'rename applies to old scores');
    db.addPlay('snake'); db.addPlay('snake'); db.addPlay('maze');
    db.touchPlayer('p3', 'Zed');
    const st = db.stats();
    assert.equal(st.plays, 3);
    assert.equal(st.players, 2); // p1 (renamed) and p3 (touched); scores alone don't create players
    assert.equal(st.games.snake.best, 300);
    assert.equal(db.recent(2).length, 2);
    db.close();
  });
}

test('HTTP API', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'og-srv-'));
  const port = 20000 + Math.floor(Math.random() * 20000);
  const proc = spawn(process.execPath, ['--no-warnings', 'server/server.js', '--port', String(port), '--data', dir, '--host', '127.0.0.1'], { stdio: ['ignore', 'pipe', 'pipe'] });
  t.after(() => proc.kill());
  await new Promise((res, rej) => {
    proc.stdout.on('data', (d) => { if (String(d).includes('running')) res(); });
    proc.on('exit', (c) => rej(new Error(`server exited ${c}`)));
    setTimeout(() => rej(new Error('timeout')), 8000);
  });
  const base = `http://127.0.0.1:${port}`;
  const post = (p, body) => fetch(base + p, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) });

  const h = await (await fetch(`${base}/api/health`)).json();
  assert.equal(h.ok, true);

  let r = await post('/api/scores', { game: 'jewels', score: 1234, playerId: 'abcdefgh-1234', name: '  <Obada>\u202e  ' });
  assert.equal(r.status, 201);
  assert.equal((await r.json()).rank, 1);
  r = await post('/api/scores', { game: 'jewels', score: -5, playerId: 'abcdefgh-1234' });
  assert.equal(r.status, 400);
  r = await post('/api/scores', { game: 'nope', score: 5, playerId: 'abcdefgh-1234' });
  assert.equal(r.status, 400);
  r = await post('/api/scores', { game: 'maze', score: 151, playerId: 'abcdefgh-1234' });
  assert.equal(r.status, 400, 'maze stars are capped');

  // Studio games need a signed, single-use run token and a plausible score.
  const pid = 'abcdefgh-1234', sc = (score, run, game = 'apex', playerId = pid) => post('/api/scores', { game, score, playerId, run }).then(async (x) => [x.status, (await x.json()).error]);
  assert.deepEqual(await sc(500), [400, 'run_required']);
  const play = await (await post('/api/plays', { game: 'apex', playerId: pid })).json();
  assert.ok(play.run, 'token issued');
  assert.equal((await (await post('/api/plays', { game: 'snake', playerId: pid })).json()).run, undefined);
  assert.deepEqual(await sc(500, `${play.run}x`), [400, 'bad_run']);
  assert.deepEqual(await sc(500, play.run.replace('apex', 'city'), 'city'), [400, 'bad_run'], 'token is bound to its game');
  assert.deepEqual(await sc(500, play.run, 'apex', 'someone-else-1'), [400, 'bad_run'], 'token is bound to its player');
  assert.deepEqual(await sc(500, play.run), [400, 'implausible_score'], 'finishing in milliseconds is rejected');

  const glb = await fetch(`${base}/assets/models/adventurer.glb`); assert.equal(glb.headers.get('content-type'), 'model/gltf-binary');
  assert.equal((await fetch(`${base}/js/vendor/three/three.module.min.js`)).status, 200);

  const top = await (await fetch(`${base}/api/scores?game=jewels`)).json();
  assert.equal(top.scores[0].name, 'Obada', 'name is sanitised');

  assert.equal((await fetch(`${base}/`)).status, 200);
  assert.equal((await fetch(`${base}/js/catalog.js`)).status, 200);
  for (const p of ['/server/server.js', '/package.json', '/data/obada-gaming.sqlite', '/.git/HEAD', '/%2e%2e/package.json']) {
    assert.equal((await fetch(base + p)).status, 404, `${p} must not be served`);
  }

  // Malformed requests get an error; they used to stop the whole server.
  const raw = (text) => new Promise((resolve, reject) => {
    const s = net.connect(port, '127.0.0.1', () => s.write(text)); let out = '';
    s.on('data', (d) => { out += d; }); s.on('end', () => resolve(out)); s.on('error', reject);
  });
  assert.match(await raw('GET // HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n'), /^HTTP\/1\.1 400/);
  assert.equal((await post('/api/scores', null)).status, 400);
  assert.equal((await post('/api/players', { playerId: 'abcdefgh-1234', name: 'x'.repeat(9000) })).status, 413);

  // Compressed copies: same content, revalidation without a body.
  const js = await fetch(`${base}/js/app.js`);
  assert.equal(js.headers.get('content-encoding'), 'gzip');
  assert.equal(await js.text(), fs.readFileSync('js/app.js', 'utf8'));
  const again = await fetch(`${base}/js/app.js`, { headers: { 'if-none-match': js.headers.get('etag') } });
  assert.equal(again.status, 304);
  assert.equal((await fetch(`${base}/api/health`)).status, 200, 'still running');
});
