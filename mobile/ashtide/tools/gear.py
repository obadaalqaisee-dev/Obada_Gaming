"""Original survivor gear modelled straight onto a character: pack, webbing, belt, pouches and thigh rig.

Everything is fitted by casting rays at the clothed body in its rest pose, then skinned to the nearest bones.
"""
import math
import numpy as np
from PIL import Image, ImageFilter
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

R = np.random.default_rng(11)


def canvas(path, rgb, size=512):
    """Worn canvas: weave, fading along folds, dirt. Returns colour and normal paths."""
    y, x = np.mgrid[0:size, 0:size] / size
    weave = .5 + .25 * np.sin(x * 2 * np.pi * 96) + .25 * np.sin(y * 2 * np.pi * 96)
    def blot(r): a = np.asarray(Image.fromarray((R.random((size, size)) * 255).astype('u1')).filter(ImageFilter.GaussianBlur(r)), float); return (a - a.min()) / (np.ptp(a) + 1e-6)
    wear, dirt = blot(14), blot(34)
    v = (.72 + .22 * weave) * (.62 + .55 * wear) * (.60 + .55 * dirt)
    col = np.clip(np.array(rgb) * v[..., None], 0, 255); c, n = path + '_color.jpg', path + '_normal.jpg'
    Image.fromarray(col.astype('u1')).save(c, quality=90)
    h = weave * .5 + wear * 3; dx, dy = np.roll(h, -1, 1) - np.roll(h, 1, 1), np.roll(h, -1, 0) - np.roll(h, 1, 0)
    N = np.stack([-dx, dy, np.full_like(h, 1.4)], -1); N /= np.linalg.norm(N, axis=-1, keepdims=True)
    Image.fromarray(((N * .5 + .5) * 255).astype('u1')).save(n, quality=92); return c, n


class Kit:
    def __init__(self, body):
        """body: list of (vertices, faces) in rest pose, metres, facing -Y"""
        self.tree = BVHTree.FromPolygons(*body); self.bm = bmesh.new(); self.uv = self.bm.loops.layers.uv.new('UVMap'); self.tag = {}

    def hit(self, start, to):
        d = Vector(to) - Vector(start); r = self.tree.ray_cast(Vector(start), d.normalized(), d.length)
        return (np.array(r[0]), np.array(r[1])) if r[0] else (None, None)

    def _uv(self, faces, scale=5.0):
        for f in faces:
            n = f.normal; a = max(range(3), key=lambda i: abs(n[i])); i, j = [(1, 2), (0, 2), (0, 1)][a]
            for l in f.loops: l[self.uv].uv = (l.vert.co[i] * scale, l.vert.co[j] * scale)

    def box(self, centre, size, bones, axes=None, bevel=.18, puff=.0):
        """A soft bag: a subdivided box with rounded edges and a slightly swollen front."""
        axes = np.eye(3) if axes is None else np.array(axes); N = 5; vs, fs = {}, []
        def vert(p):
            k = tuple(np.round(p, 4))
            if k not in vs:
                a = np.array(p, float); r1, r2 = np.roll(a, 1) ** 2, np.roll(a, 2) ** 2
                q = a * np.sqrt(np.clip(1 - (r1 + r2) / 2 + r1 * r2 / 3, 0, 1)); m = a * (1 - bevel) + q * bevel
                m = m * (1 + puff * (1 - np.min(np.abs(a)) ** 2) * (1 - np.sort(np.abs(a))[1] ** 2))
                v = self.bm.verts.new(Vector(np.array(centre) + axes @ (m * .5 * np.array(size)))); self.tag[v] = bones; vs[k] = v
            return vs[k]
        g = np.linspace(-1, 1, N)
        for ax in range(3):
            for s in (-1, 1):
                def at(i, j): p = np.zeros(3); p[ax] = s; p[(ax + 1) % 3] = g[i]; p[(ax + 2) % 3] = g[j]; return vert(p)
                for i in range(N - 1):
                    for j in range(N - 1):
                        f = self.bm.faces.new((at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1))); f.smooth = True; fs.append(f)
        self.bm.normal_update(); self._uv(fs)

    def ribbon(self, pts, nrm, width, bones, thick=.006, closed=False, side=None, round=False):
        """A strap following points on the body, standing off it by its own thickness."""
        n = len(pts); rows = []
        P = np.array(pts); N = np.array(nrm)
        for _ in range(3):   # iron out folds in the cloth
            Q = P.copy(); M = N.copy()
            for i in range(n):
                a, b = (i - 1) % n, (i + 1) % n
                if closed or 0 < i < n - 1: Q[i] = (P[a] + 2 * P[i] + P[b]) / 4; M[i] = N[a] + 2 * N[i] + N[b]
            P, N = Q, M / np.linalg.norm(M, axis=1, keepdims=True)
        for i in range(n):
            t = P[(i + 1) % n if closed else min(i + 1, n - 1)] - P[(i - 1) % n if closed else max(i - 1, 0)]; t /= np.linalg.norm(t) + 1e-9
            s = np.cross(N[i], t) if side is None else np.array(side, float); s -= N[i] * s.dot(N[i]); s /= np.linalg.norm(s) + 1e-9
            c = P[i] + N[i] * .004; w = width / 2
            row = [self.bm.verts.new(Vector(c + s * a + N[i] * h)) for a, h in (((-w, -.006), (-w * .8, thick * .7), (-w * .3, thick), (w * .3, thick), (w * .8, thick * .7), (w, -.006)) if round else ((-w, -.004), (-w, thick), (w, thick), (w, -.004)))]
            for v in row: self.tag[v] = bones(P[i]) if callable(bones) else bones
            rows.append(row)
        L = 0.0; fs = []
        for i in range(n if closed else n - 1):
            a, b = rows[i], rows[(i + 1) % n]; l = np.linalg.norm(P[(i + 1) % n] - P[i])
            for k in range(len(a) - 1):
                f = self.bm.faces.new((a[k], b[k], b[k + 1], a[k + 1])); fs.append(f); f.smooth = round or k == 1
                for lp, (u, v) in zip(f.loops, ((k * .1, L), (k * .1, L + l), (k * .1 + .1, L + l), (k * .1 + .1, L))): lp[self.uv].uv = (u, v * 5)
            L += l

    def ring(self, centre, axis_u, axis_v, radius, n=28, a0=0.0, a1=2 * math.pi):
        """Outermost body surface around a centre, in the plane of two axes."""
        ps, ns, c = [], [], np.array(centre, float); u, v = np.array(axis_u, float), np.array(axis_v, float); full = abs(a1 - a0 - 2 * math.pi) < 1e-6
        for i in range(n):
            a = a0 + (a1 - a0) * i / (n if full else n - 1); d = u * math.cos(a) + v * math.sin(a); p, _ = self.hit(c + d * radius, c)
            if p is not None: ps.append(p); ns.append(d)
        return ps, ns

    def finish(self, name, mat, names):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces); self.bm.verts.index_update(); order = [self.tag[v] for v in self.bm.verts]
        me = bpy.data.meshes.new(name); self.bm.to_mesh(me); self.bm.free(); me.materials.append(mat)
        ca = me.color_attributes.new('Mask', 'BYTE_COLOR', 'CORNER'); ca.data.foreach_set('color', np.tile(np.array([0, 0, 0, 1], 'f4'), len(me.loops))); me.color_attributes.active_color = ca
        o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); groups = {}
        for i, w in enumerate(order):
            for b, k in w.items():
                if b not in groups: groups[b] = o.vertex_groups.new(name=b)
                groups[b].add([i], k, 'REPLACE')
        return o


def wear(body, h, name, mats, gaiter=False):
    """h: rest-pose bone heads. mats: dict with 'canvas' and 'web' materials. Returns the gear objects."""
    X, Y, Z = np.eye(3); chest = {'spine_03': 1.0}
    c3, c2, pel = h['spine_03'], h['spine_02'], h['pelvis']; sh = (h['upperarm_l'] + h['upperarm_r']) / 2; top = sh[2]
    bag, web = Kit(body), Kit(body)
    # pack: sits on the back, lid over the top, pockets and a roll under it
    mid = np.array([0, 0, top - .17]); back, _ = bag.hit(mid + Y * .5, mid); by = back[1]
    bag.box((0, by + .085, top - .19), (.29, .165, .42), chest, bevel=.55, puff=.10)
    bag.box((0, by + .080, top + .045), (.27, .175, .095), chest, bevel=.7)
    bag.box((0, by + .190, top - .25), (.20, .065, .22), chest, bevel=.6, puff=.15)
    for s in (-1, 1): bag.box((s * .165, by + .085, top - .27), (.065, .12, .22), chest, bevel=.7, puff=.1)
    ax = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]; bag.box((0, by + .075, top - .435), (.36, .105, .105), {'spine_02': .5, 'spine_03': .5}, ax, bevel=.95)
    for s in (-1, 1):   # lid and roll straps
        web.ribbon([(s * .075, by + .150 + .02 * math.sin(math.pi * i / 9), top + .09 - .035 * i) for i in range(10)], [Y] * 10, .024, chest)
        # shoulder strap: over the shoulder, down the chest, back under the arm
        x = s * .105; o = np.array([x, (by + sh[1]) / 2 - .02, top - .13]); ps, ns = web.ring(o, Y, Z, .55, 30, math.radians(35), math.radians(205)); web.ribbon(ps, ns, .040, chest, .010)
        low = np.array([0, o[1], top - .215]); ps, ns = web.ring(low, X * s, -Y, .235, 16, math.radians(-42), math.radians(62)); web.ribbon(ps, ns, .026, chest)
    ps, ns = web.ring((0, (by + sh[1]) / 2 - .02, top - .15), X, -Y, .24, 14, math.radians(52), math.radians(128)); web.ribbon(ps, ns, .026, chest); m = ps[len(ps) // 2]
    web.box((m[0], m[1] - .010, m[2]), (.045, .016, .034), chest, bevel=.3)
    # belt with pouches
    z = pel[2] + .055; hip = {'pelvis': .6, 'spine_01': .4}; c = np.array([0, pel[1], z]); ps, ns = web.ring(c, X, -Y, .30, 40); web.ribbon(ps, ns, .046, hip, .008, True, Z)
    i = min(range(len(ps)), key=lambda k: ps[k][1]); web.box(ps[i] + ns[i] * .012, (.062, .018, .050), hip, bevel=.25)
    for deg, sz in ((28, (.075, .055, .125)), (152, (.075, .055, .125)), (-14, (.10, .065, .14)), (196, (.085, .06, .12))):
        a = math.radians(deg); d = X * math.cos(a) - Y * math.sin(a); p, _ = bag.hit(c + d * .30, c)
        if p is None: continue
        A = np.stack([np.cross(Z, d), d, Z], 1); q = p + d * (sz[1] * .5 + .004) - Z * .055
        bag.box(q, sz, {'pelvis': 1.0}, A, bevel=.45, puff=.08); bag.box(q + Z * sz[2] * .36 + d * .006, (sz[0] * 1.06, sz[1] * 1.1, sz[2] * .34), {'pelvis': 1.0}, A, bevel=.4)
    # thigh rig on the right leg
    t0, t1 = h['thigh_r'], h['calf_r']; ax = (t1 - t0) / np.linalg.norm(t1 - t0); u = X - ax * X.dot(ax); u /= np.linalg.norm(u); v = np.cross(ax, u); leg = {'thigh_r': 1.0}
    for k in (.40, .58):
        ps, ns = web.ring(t0 + (t1 - t0) * k, u, v, .125, 24); web.ribbon(ps, ns, .032, leg, .007, True, ax)
    c = t0 + (t1 - t0) * .49; p, _ = bag.hit(c - u * .14, c)
    if p is not None:
        A = np.stack([v, -u, -ax], 1); q = p - u * .036; bag.box(q, (.105, .06, .17), leg, A, bevel=.4, puff=.08); bag.box(q - ax * .062 - u * .005, (.112, .066, .05), leg, A, bevel=.4)
        web.ribbon([q - u * .036 - ax * (.09 - .02 * i) for i in range(9)], [-u] * 9, .022, leg)
    out = []
    if gaiter:          # a neck scarf: three soft rolls that hide the collar
        neck = Kit(body); n0, n1 = h['neck_01'], h['head']; ax = (n1 - n0) / np.linalg.norm(n1 - n0)
        for k, (t, rad, wd) in enumerate(((-.30, .100, .046), (-.02, .090, .044), (.24, .080, .038))):
            c = n0 + (n1 - n0) * t + np.array([0, -.012, 0]); a = np.linspace(0, 2 * math.pi, 28, endpoint=False)
            ps = [c + X * math.cos(q) * rad * .92 + Y * math.sin(q) * rad * 1.12 + Z * (.007 * math.sin(3 * q + k * 2) + .022 * math.sin(q)) for q in a]
            neck.ribbon(ps, [X * math.cos(q) + Y * math.sin(q) for q in a], wd, {'neck_01': .7, 'spine_03': .3}, .016, True, Z, True)
        out.append(neck.finish('Gaiter', mats['gaiter'], None))
    return out + [bag.finish('Pack', mats['canvas'], None), web.finish('Webbing', mats['web'], None)]
