// Faces: the packed head loads, every identity / style builds valid geometry, and identities differ.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
globalThis.fetch = async (u) => { const b = fs.readFileSync(new URL(u)); return { ok: true, arrayBuffer: async () => b.buffer.slice(b.byteOffset, b.byteOffset + b.length) }; };
const { loadHead, buildFace, identity, setFaceDetail, HAIR, headReady } = await import('../js/engine/face.js');
test('faces build for every style at both detail levels', async () => {
  await loadHead(); assert.ok(headReady());
  for (const lod of [0, 1]) { setFaceDetail(lod); for (const style of HAIR) for (const beard of [0, 1]) for (const mask of [0, 1]) { const f = buildFace(identity(7, { style, beard, mask, female: style === 'hijab' })), n = f.zone.length; assert.ok(n % 3 === 0 && n / 3 < (lod ? 6000 : 22000), `${style} ${n / 3}`); for (const k of ['p', 'n', 'c', 'rest']) { assert.equal(f[k].length, n * 3); assert.ok(f[k].every(Number.isFinite), `${style} ${k}`); } for (let i = 1; i < f.p.length; i += 3) assert.ok(f.p[i] > 1.3 && f.p[i] < 1.95, `${style} height ${f.p[i]}`); } }
});
test('identities are repeatable and different', () => { setFaceDetail(1); const a = buildFace(identity(1)).p, b = buildFace(identity(1)).p, c = buildFace(identity(2)).p; assert.deepEqual(a, b); let d = 0; for (let i = 0; i < 2000; i++) d = Math.max(d, Math.abs(a[i] - c[i])); assert.ok(d > 0.0015, `difference ${d}`); });
