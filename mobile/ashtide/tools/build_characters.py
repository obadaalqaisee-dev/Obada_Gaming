"""Builds every ASHTIDE character GLB from CC0 MakeHuman data.

usage: python3 build_characters.py <mpfb2 data dir> <clothes data dir> <out dir> [names...]
Needs: pip install bpy numpy pillow
"""
import glob, gzip, json, math, os, struct, sys
import numpy as np
from PIL import Image, ImageEnhance, ImageFilter
import bpy
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rig_math import Rig
import clips

MH, CL, OUT = sys.argv[1:4]
ONLY = sys.argv[4:]
FINGERS = ('index', 'middle', 'ring', 'pinky', 'thumb')

# height is metres. morphs are MakeHuman target files with weights.
# Every character is fully dressed: no short, tight or revealing outfits.
CHARS = {
    'layth': dict(sex='male', race='caucasian', height=1.80, outfit='male_casualsuit05', shoes='shoes01',
                  skin='young_caucasian_male', skin_tint=(0.86, 0.74, 0.62), hair='short02', hair_rgb=(38, 28, 22),
                  brows='eyebrow001', morphs={'universal-male-young-averagemuscle-averageweight': .55,
                  'universal-male-young-maxmuscle-averageweight': .45, 'caucasian-male-young': 1},
                  face={}, clothes_tint=(0.80, 0.78, 0.74), clips='player', faces=11000),
    'ashen_drifter': dict(sex='male', height=1.76, outfit='male_casualsuit01', shoes='shoes02',
                  skin='old_caucasian_male_bare', hair='short01', hair_rgb=(70, 66, 62), brows=None,
                  morphs={'universal-male-old-minmuscle-minweight': .7, 'universal-male-old-averagemuscle-averageweight': .3,
                  'caucasian-male-old': 1}, clothes_tint=(.75, .72, .68), clips='zombie', faces=6500),
    'ashen_docker': dict(sex='male', height=1.82, outfit='male_worksuit01', shoes='shoes02',
                  skin='middleage_african_male_bare', hair=None, brows=None,
                  morphs={'universal-male-young-averagemuscle-minweight': .7, 'universal-male-old-averagemuscle-averageweight': .3,
                  'african-male-old': 1}, clothes_tint=(.85, .62, .42), clips='zombie', faces=6500),
    'ashen_clerk': dict(sex='male', height=1.74, outfit='male_elegantsuit01', shoes='shoes02',
                  skin='middleage_caucasian_male_bare', hair='short04', hair_rgb=(40, 36, 34), brows=None,
                  morphs={'universal-male-old-averagemuscle-averageweight': .5, 'universal-male-old-minmuscle-minweight': .5,
                  'caucasian-male-old': 1}, clothes_tint=(1.25, 1.2, 1.15), clips='zombie', faces=6500),
    'ashen_stray': dict(sex='female', height=1.68, outfit='toigo_female_double-breasted_suit', shoes='shoes04', solid=True,
                  skin='middleage_caucasian_female', hair='bob02', hair_rgb=(52, 40, 34), brows=None,
                  morphs={'universal-female-old-minmuscle-minweight': .5, 'universal-female-young-averagemuscle-minweight': .5,
                  'caucasian-female-young': .5, 'caucasian-female-old': .5}, clothes_tint=(.13, .15, .22), clips='zombie', faces=6500),
    'ashen_hulk': dict(sex='male', height=2.25, outfit='male_casualsuit04', shoes='shoes02', solid=True,
                  skin='old_caucasian_male_bare', hair=None, brows=None,
                  morphs={'universal-male-young-maxmuscle-maxweight': 1.0, 'caucasian-male-old': 1},
                  clothes_tint=(.55, .42, .36), clips='hulk', faces=8000),
    'ashen_spitter': dict(sex='male', height=1.94, outfit='male_casualsuit03', shoes='shoes02', solid=True,
                  skin='old_african_male_bare', hair=None, brows=None,
                  morphs={'universal-male-old-minmuscle-minweight': 1.0, 'african-male-old': .5, 'caucasian-male-old': .5},
                  face={'neck/measure-neck-circ-incr': 1.0, 'neck/measure-neck-height-incr': .8, 'neck/neck-double-incr': 1.0, 'expression/units/caucasian/mouth-open': .5},
                  clothes_tint=(.34, .33, .30), clips='spitter', faces=6500),
    # ---- survivors: two crews that share Layth's skeleton and clips
    'keeper_a': dict(sex='male', height=1.79, outfit='male_worksuit01', shoes='shoes02', solid=False,
                  skin='middleage_caucasian_male', skin_tint=(.80, .68, .56), hair='short04', hair_rgb=(30, 25, 22), brows='eyebrow004',
                  morphs={'universal-male-young-averagemuscle-averageweight': .8, 'universal-male-old-averagemuscle-averageweight': .2,
                  'caucasian-male-young': .5, 'caucasian-male-old': .5},
                  face={'nose/nose-scale-horiz-incr': .3, 'chin/chin-width-incr': .5}, clothes_tint=(.26, .40, .44), clips='player', faces=9000),
    'keeper_b': dict(sex='female', height=1.70, outfit='male_casualsuit05', shoes='shoes04',
                  skin='young_caucasian_female', skin_tint=(.84, .72, .60), hair='braid01', hair_rgb=(34, 26, 22), brows='eyebrow006',
                  morphs={'universal-female-young-averagemuscle-averageweight': .7, 'universal-female-young-maxmuscle-averageweight': .3,
                  'caucasian-female-young': 1}, face={}, clothes_tint=(.62, 1.05, 1.12), clips='player', faces=9000),
    'trader_a': dict(sex='male', height=1.84, outfit='male_casualsuit01', shoes='shoes01',
                  skin='middleage_african_male', skin_tint=(.92, .82, .74), hair=None, brows='eyebrow002',
                  morphs={'universal-male-young-maxmuscle-averageweight': .8, 'universal-male-old-averagemuscle-averageweight': .2,
                  'african-male-young': .6, 'african-male-old': .4}, face={'chin/chin-prominent-incr': .5}, clothes_tint=(1.15, .44, .28), clips='player', faces=9000),
    'trader_b': dict(sex='female', height=1.72, outfit='male_casualsuit03', shoes='shoes01', solid=True,
                  skin='middleage_caucasian_female', skin_tint=(.78, .64, .52), hair='bob01', hair_rgb=(70, 30, 18), brows='eyebrow007',
                  morphs={'universal-female-young-averagemuscle-averageweight': .8, 'universal-female-old-averagemuscle-averageweight': .2,
                  'caucasian-female-young': .6, 'caucasian-female-old': .4}, face={}, clothes_tint=(.52, .20, .12), clips='player', faces=9000),
}
ZFACE = {'expression/units/caucasian/mouth-open': .75, 'expression/units/caucasian/eyebrows-left-down': .8,
         'expression/units/caucasian/eyebrows-right-down': .8, 'cheek/l-cheek-volume-decr': 1, 'cheek/r-cheek-volume-decr': 1,
         'cheek/l-cheek-bones-incr': .7, 'cheek/r-cheek-bones-incr': .7, 'head/head-fat-decr': .8}


def load_obj(path):
    v, vt, faces, groups, g = [], [], [], {}, None
    for line in open(path):
        p = line.split()
        if not p: continue
        if p[0] == 'v': v.append([float(x) for x in p[1:4]])
        elif p[0] == 'vt': vt.append([float(x) for x in p[1:3]])
        elif p[0] == 'g': g = p[1]; groups.setdefault(g, [])
        elif p[0] == 'f':
            c = [tuple(int(x) - 1 for x in q.split('/')[:2]) for q in p[1:]]
            groups[g].append(len(faces)); faces.append(c)
    return np.array(v), np.array(vt), faces, groups


def add_target(v, name, w):
    path = f'{MH}/targets/{name}.target.gz'
    for line in gzip.open(path, 'rt'):
        p = line.split()
        if len(p) == 4 and p[0] != '#':
            v[int(p[0])] += w * np.array([float(x) for x in p[1:]])


def load_pack(name):
    b = gzip.open(f'{CL}/proxies/{name}.pack').read()
    n = struct.unpack('<I', b[4:8])[0]
    head = json.loads(b[8:8 + n].decode())
    start = 8 + n
    T = {'Uint32Array': 'u4', 'Float32Array': 'f4', 'Uint8Array': 'u1', 'Uint16Array': 'u2'}
    return head['meta'], {a['name']: np.frombuffer(b, '<' + T[a['type']], a['length'], start + a['offset']) for a in head['arrays']}


def fit(pack, base):
    meta, a = pack
    refs, w, off = a['refs'].reshape(-1, 3), a['weights'].reshape(-1, 3), a['offsets'].reshape(-1, 3)
    s = [abs(base[p][i] - base[q][i]) / d for i, (p, q, d) in enumerate(meta['scale'])]
    v = (base[refs] * w[..., None]).sum(1) + off * np.array(s)
    faces, k = [], 0
    for n in a['faceSizes'].tolist():
        fv, fu = a['faceVerts'][k:k + n], a['faceUVs'][k:k + n]
        f = [(int(p), int(q)) for p, q in zip(fv, fu)]
        if len(f) == 4 and f[3][0] == f[0][0]: f = f[:3]   # packed triangles
        faces.append(f); k += len(a['faceVerts']) // len(a['faceSizes']) if len(a['faceVerts']) % len(a['faceSizes']) == 0 else n
    return v, a['uvs'].reshape(-1, 2), faces, refs, w, set(int(x) for x in a.get('deleteVerts', []))


def to_bl(v):
    return np.stack([v[..., 0], -v[..., 2], v[..., 1]], -1) * .1


def tint(im, c):
    a = np.asarray(im.convert('RGB'), float) * np.array(c)
    return Image.fromarray(np.clip(a, 0, 255).astype('u1'))


def tex(name):
    for e in ('jpg', 'png'):
        p = f'{CL}/textures/{name}.{e}'
        if os.path.exists(p): return Image.open(p)
    return None


def build(name, c):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    zombie = c['clips'] != 'player'
    base, uv, faces, groups = load_obj(f'{MH}/3dobjs/base.obj')
    for t, w in c['morphs'].items(): add_target(base, 'macrodetails/' + t, w)
    for t, w in ({**ZFACE, **c.get('face', {})} if zombie else c['face']).items(): add_target(base, t, w)
    joints = {g: np.mean([base[i] for f in fs for i, _ in faces[f]], 0) for g, fs in groups.items() if g.startswith('joint-')}
    body_faces = [faces[i] for i in groups['body']]
    ids = sorted({i for f in body_faces for i, _ in f})
    lo, hi = base[ids, 1].min(), base[ids, 1].max()
    scale = c['height'] / ((hi - lo) * .1)
    conv = lambda v: (to_bl(np.asarray(v, float)) - np.array([0, 0, lo * .1])) * scale

    weights = json.load(open(f'{MH}/rigs/standard/weights.game_engine.json'))['weights']
    bones = list(weights)
    W = np.zeros((len(base), len(bones)))
    for bi, b in enumerate(bones):
        for i, w in weights[b]: W[i, bi] = w

    # ---- parts: (verts, uvs, faces, weights, atlas cell, mask colour, is_hair)
    parts, hidden = [], set()
    outfit = fit(load_pack('outfit_' + c['outfit']), base)
    hidden |= outfit[5]
    todo = [('outfit', outfit)]
    if c.get('shoes'):
        s = fit(load_pack('shoes_' + c['shoes']), base); hidden |= s[5]; todo.append(('shoes', s))
    todo.append(('eyes', fit(load_pack('eyes_low-poly'), base)))
    todo.append(('teeth', fit(load_pack('teeth_teeth_base'), base)))
    if c.get('hair'): todo.append(('hair', fit(load_pack('hair_' + c['hair']), base)))
    if c.get('brows'): todo.append(('brows', fit(load_pack('eyebrows_' + c['brows']), base)))
    vis = [f for f in body_faces if not all(i in hidden for i, _ in f)]
    CELL = {'skin': (.5, .5, .5), 'outfit': (0, .5, .5), 'shoes': (0, .25, .25), 'eyes': (.25, .25, .125), 'teeth': (.375, .25, .125)}
    MASK = {'skin': (1, 0, 0), 'outfit': (0, 0, 0), 'shoes': (0, 0, 0), 'eyes': (0, 1, 0), 'teeth': (0, 0, 1), 'hair': (0, 0, 0), 'brows': (0, 0, 0)}

    arm = make_rig(c, base, joints, conv)
    arm_obj, rig = arm
    objs = [mesh('skin', conv(base), uv, vis, W, CELL['skin'], MASK['skin'])]
    for n, (v, u, f, refs, w, _) in todo:
        pw = (W[refs] * np.clip(w, 0, None)[..., None]).sum(1)
        objs.append(mesh(n, conv(v), u, f, pw, CELL.get(n), MASK[n]))

    # ---- decimate skin and clothes to the triangle budget
    opaque = [o for o in objs if o.name not in ('hair', 'brows')]
    tris = lambda o: sum(len(p.vertices) - 2 for p in o.data.polygons)
    fixed = sum(tris(o) for o in opaque if o.name in ('eyes', 'teeth'))
    soft = [o for o in opaque if o.name not in ('eyes', 'teeth')]
    ratio = (c['faces'] - fixed) / sum(tris(o) for o in soft)
    for o in soft:
        if ratio < 1:
            m = o.modifiers.new('d', 'DECIMATE'); m.ratio = max(.2, ratio); m.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier='d')

    alb, nrm = atlas(name, c, zombie)
    m_op = material(name + '_body', alb, nrm)
    for o in opaque: o.data.materials.clear(); o.data.materials.append(m_op)
    hair = [o for o in objs if o not in opaque]
    for o in hair:
        im = tex(('hair_' + c['hair']) if o.name == 'hair' else ('brows_' + c['brows'])) or tex('eyebrows_' + str(c.get('brows')))
        im = im.convert('RGBA').resize((512, 512) if o.name == 'hair' else (256, 256), Image.LANCZOS)
        a = np.asarray(im, float).copy()
        lum = a[..., :3].mean(-1, keepdims=True) / max(1, a[..., :3][a[..., 3] > 128].mean())
        a[..., :3] = np.clip(lum * np.array(c.get('hair_rgb', (40, 30, 25))), 0, 255)
        p = f'{OUT}/_tmp/{name}_{o.name}.png'; Image.fromarray(a.astype('u1')).save(p)
        mt = material(f'{name}_{o.name}', p, None, alpha=True)
        o.data.materials.clear(); o.data.materials.append(mt)

    def join(lst, nm):
        with bpy.context.temp_override(active_object=lst[0], selected_editable_objects=lst, selected_objects=lst):
            bpy.ops.object.join()
        o = lst[0]; o.name = nm; o.data.name = nm
        o.parent = arm_obj
        o.modifiers.new('arm', 'ARMATURE').object = arm_obj
        for p in o.data.polygons: p.use_smooth = True
        with bpy.context.temp_override(active_object=o, object=o, selected_editable_objects=[o]):
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.vertex_group_limit_total(limit=4)
            bpy.ops.object.vertex_group_normalize_all(lock_active=False)
        return o
    body = join(opaque, 'Body')
    total = tris(body)
    for o in hair: h = join([o], o.name.capitalize()); total += tris(h)
    bake_clips(arm_obj, rig, getattr(clips, 'make_' + c['clips'])(rig, c['height']))
    out = f'{OUT}/{name}.glb'
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animation_mode='NLA_TRACKS', export_image_format='AUTO',
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_force_sampling=False,
                              export_optimize_animation_size=True, export_yup=True, export_skins=True, export_def_bones=False)
    print(f'BUILT {name} tris={total} size={os.path.getsize(out) // 1024}KB clips={len(bpy.data.actions)}')


def mesh(name, v, uv, faces, W, cell, mask):
    used = sorted({i for f in faces for i, _ in f}); m = {i: k for k, i in enumerate(used)}
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v[i]) for i in used], [], [[m[i] for i, _ in f] for f in faces])
    ul = me.uv_layers.new(name='UVMap')
    x0, y0, s = cell or (0, 0, 1)
    flat = [(x0 + (uv[t][0] % 1.0001) * s, y0 + (uv[t][1] % 1.0001) * s) for f in faces for _, t in f]
    ul.data.foreach_set('uv', np.array(flat, 'f4').ravel())
    ca = me.color_attributes.new('Color', 'BYTE_COLOR', 'CORNER')
    ca.data.foreach_set('color', np.tile(np.array([*mask, 1], 'f4'), len(flat)))
    me.color_attributes.active_color = ca
    me.validate(); me.update()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    names = BONES
    for bi, b in enumerate(names):
        nz = np.nonzero(W[used, bi] > 1e-3)[0]
        if len(nz):
            vg = o.vertex_groups.new(name=b)
            for k in nz: vg.add([int(k)], float(W[used[k], bi]), 'REPLACE')
    return o


def make_rig(c, base, joints, conv):
    spec = json.load(open(f'{MH}/rigs/standard/rig.game_engine.json')); spec = spec.get('bones', spec)
    global BONES
    BONES = list(json.load(open(f'{MH}/rigs/standard/weights.game_engine.json'))['weights'])
    pos = lambda e: conv(joints[e['cube_name']]) if e['strategy'] == 'CUBE' else conv(np.mean(base[e['vertex_indices']], 0))
    ad = bpy.data.armatures.new('Skeleton'); ao = bpy.data.objects.new('Rig', ad)
    bpy.context.scene.collection.objects.link(ao); bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode='EDIT')
    eb = {}
    for b, s in spec.items():
        e = ad.edit_bones.new(b); e.head = Vector(pos(s['head'])); e.tail = Vector(pos(s['tail'])); e.roll = s['roll']; eb[b] = e
        if b == 'Root': e.head = (0, 0, 0); e.tail = (0, 0, .1); e.roll = 0
        if (e.tail - e.head).length < .005: e.tail = e.head + Vector((0, 0, .03))
    for b, s in spec.items():
        if s['parent']: eb[b].parent = eb[s['parent']]
    bpy.ops.object.mode_set(mode='OBJECT')
    order, todo = [], ['Root']
    while todo:
        b = todo.pop(0); order.append(b); todo += [x for x, s in spec.items() if s['parent'] == b]
    B = ad.bones
    rig = Rig({b: np.array(B[b].head_local) for b in order}, {b: np.array(B[b].tail_local) for b in order},
              {b: np.array(B[b].matrix_local.to_3x3()) for b in order}, {b: spec[b]['parent'] for b in order}, order)
    # weapon socket: aligned so that in the aiming pose its axes equal the armature axes
    D, grip = clips.weapon_socket(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    w = ad.edit_bones.new('weapon_r'); R = D.T
    w.head = Vector(rig.h['hand_r'] + D.T @ grip); w.tail = w.head + Vector(R[:, 1]) * .08
    w.align_roll(Vector(R[:, 2])); w.parent = ad.edit_bones['hand_r']
    bpy.ops.object.mode_set(mode='OBJECT')
    return ao, rig


def bake_clips(ao, rig, all_clips):
    ao.animation_data_create()
    for pb in ao.pose.bones: pb.rotation_mode = 'QUATERNION'
    fps = 30; bpy.context.scene.render.fps = fps
    skip = {'Root'}
    for cname, (length, fn) in all_clips.items():
        act = bpy.data.actions.new(cname); ao.animation_data.action = act
        n = max(2, round(length * fps)); step = 2 if n > 8 else 1
        frames = sorted(set(range(0, n + 1, step)) | {n}); prev = {}
        for f in frames:
            sol = rig.solve(fn(f / n))
            for b in rig.order:
                if b in skip: continue
                D, pos = sol[b]; p = rig.parent[b]
                Dp, pp = sol[p]
                loc = rig.rest[b].T @ Dp.T @ D @ rig.rest[b]
                q = Matrix(loc.tolist()).to_quaternion()
                if b in prev and prev[b].dot(q) < 0: q.negate()
                prev[b] = q
                pb = ao.pose.bones[b]; pb.rotation_quaternion = q; pb.keyframe_insert('rotation_quaternion', frame=f)
                if b == 'pelvis':
                    pb.location = Vector(rig.rest[b].T @ (pos - rig.h[b])); pb.keyframe_insert('location', frame=f)
        tr = ao.animation_data.nla_tracks.new(); tr.name = cname
        tr.strips.new(cname, 0, act).name = cname
        ao.animation_data.action = None
    for pb in ao.pose.bones: pb.matrix_basis = Matrix()


def material(name, alb, nrm, alpha=False):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(alb); nt.links.new(t.outputs[0], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = .8
    if alpha: nt.links.new(t.outputs[1], b.inputs['Alpha']); m.use_backface_culling = False
    else: m.use_backface_culling = True
    if nrm:
        n = nt.nodes.new('ShaderNodeTexImage'); n.image = bpy.data.images.load(nrm); n.image.colorspace_settings.name = 'Non-Color'
        k = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(n.outputs[0], k.inputs[1]); nt.links.new(k.outputs[0], b.inputs['Normal'])
    return m


def bump_from(im, k):
    a = np.asarray(im.convert('L').filter(ImageFilter.GaussianBlur(1)), float) / 255
    dx = (np.roll(a, -1, 1) - np.roll(a, 1, 1)) * k; dy = (np.roll(a, -1, 0) - np.roll(a, 1, 0)) * k
    n = np.stack([-dx, dy, np.ones_like(a)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return Image.fromarray(((n * .5 + .5) * 255).astype('u1'))


def atlas(name, c, zombie):
    os.makedirs(f'{OUT}/_tmp', exist_ok=True)
    N = 2048; A = Image.new('RGB', (N, N), (30, 28, 26)); M = Image.new('RGB', (N, N), (128, 128, 255))
    H = N // 2
    def put(dst, im, x, y, s):   # x,y are UV origin (bottom-left)
        dst.paste(im.convert('RGB').resize((round(s * N),) * 2, Image.LANCZOS), (round(x * N), round((1 - y - s) * N)))
    sk = tex('skin_' + c['skin'])
    if zombie:
        g = ImageEnhance.Color(sk.convert('RGB')).enhance(.35); sk = tint(ImageEnhance.Contrast(g).enhance(1.35), (.60, .62, .63))
    else: sk = tint(sk, c.get('skin_tint', (1, 1, 1)))
    put(A, sk, .5, .5, .5); put(M, bump_from(sk.convert('RGB').resize((H, H)), 6 if zombie else 3), .5, .5, .5)
    o = tex('outfit_' + c['outfit'] + ('_solid' if c.get('solid') else ''))
    put(A, tint(o, c['clothes_tint']), 0, .5, .5)
    on = tex('outfit_' + c['outfit'] + '_normal'); put(M, on or bump_from(o.convert('RGB').resize((H, H)), 4), 0, .5, .5)
    if c.get('shoes'):
        s = tex('outfit_' + c['shoes']) or tex('shoes_' + c['shoes'])
        if s: put(A, tint(s, (.6, .58, .55)), 0, .25, .25)
        else: print('WARN no shoe texture', c['shoes'])
    put(A, tex('eyes_brown' if not zombie else 'eyes_lightblue'), .25, .25, .125)
    t = tex('teeth_teeth_base'); put(A, tint(t, (.72, .62, .48) if zombie else (.95, .93, .9)), .375, .25, .125)
    pa, pm = f'{OUT}/_tmp/{name}_albedo.jpg', f'{OUT}/_tmp/{name}_normal.jpg'
    A = A.crop((0, 0, N, N * 3 // 4)) if False else A
    A.save(pa, quality=88); M.resize((1024, 1024), Image.LANCZOS).save(pm, quality=90)
    return pa, pm


if __name__ == '__main__':
    os.makedirs(OUT + '/_tmp', exist_ok=True)
    for n, c in CHARS.items():
        if not ONLY or n in ONLY: build(n, c)
