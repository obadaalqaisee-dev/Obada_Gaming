"""Builds realistic people from Microsoft Rocketbox avatars (MIT) and puts the ASHTIDE clips on them.

usage: python3 build_people.py <rocketbox checkout> <out dir> [names...]
Needs: pip install bpy numpy pillow.  Only fully dressed adults are listed here.
"""
import glob, math, os, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter
import bpy
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rig_math import Rig, euler
import clips, gear

RB, OUT = sys.argv[1:3]; ONLY = sys.argv[3:]
PEOPLE = {   # name: avatar folder, clip set, clothes tint, body texture size
    'layth': dict(src='Adults/Male_Adult_07', clips='player', tint=(.82, .84, .88), size=2048),
    'keeper_a': dict(src='Professions/Construction_Male_02', clips='player', tint=(.52, .74, .78), size=1024, drop=('helmet',)),
    'keeper_b': dict(src='Adults/Female_Adult_06', clips='player', tint=(.46, .66, .72), size=1024),
    'trader_a': dict(src='Professions/Delivery_Male_01', clips='player', tint=(.95, .62, .52), size=1024),
    'trader_b': dict(src='Professions/Business_Female_02', clips='player', tint=(1.0, .62, .50), size=1024, drop=('glasses',)),
    # the two survivors the player can choose: dark hooded jackets, packs and webbing, fitted by gear.py
    # faces, beards and hair follow the owner's concept art; the base heads are Rocketbox ones, reshaped and repainted.
    'faris': dict(src='Adults/Male_Adult_04', head_src='Professions/Medical_Male_02', clips='player', tint=(.74, .73, .72), fade=.8, size=2048, head=2048, detail=1, gear=(104, 96, 72), gaiter=(34, 35, 38),
                  gloves=(.20, .20, .21), boots=(.42, .36, .31), skin=(.93, .82, .68), olive=.30, eyes=(.34, .20, .11), brows=.88, hair=(.015, .0015), scalp=.95,
                  beard=dict(must=.84, chin=.68, side=.20, cheek=.05), shape=dict(width=.94, jaw=.92, nose=.003, length=1.03, slim=.86), grime=.45),
    'ziad': dict(src='Adults/Male_Adult_04', head_src='Professions/Construction_Male_08', drop=('helmet',), clips='player', tint=(.86, .80, .74), fade=.85, size=2048, head=2048, detail=1, gear=(100, 86, 60), stocky=1.045,
                 gloves=(.20, .20, .21), boots=(.42, .36, .31), skin=(1.07, .98, .85), olive=.32, eyes=(.40, .25, .15), brows=.88, hair=(.017, .004), beard_len=.0050, scalp=.95,
                 beard=dict(must=.95, chin=1.0, side=.98, cheek=.40), shape=dict(width=1.0, jaw=1.0, slim=.93, nose=.0, length=1.0), grime=.45),
    # Kanan, the caller: Obada's younger brother, so the same head as his, taken by the ash
    'ashen_caller': dict(src='Adults/Male_Adult_06', head_src='Professions/Medical_Male_02', clips='zombie', tint=(.42, .12, .10), size=1024, hair=(.016, .004), scalp=.95, brows=0, eyes=(.3, .2, .1),
                         beard=dict(must=0, chin=0, side=0, cheek=0), shape=dict(width=.94, jaw=.92, nose=.003, length=1.02, slim=.88)),
    'ashen_drifter': dict(src='Adults/Male_Adult_08', clips='zombie', tint=(.62, .60, .58), size=1024),
    'ashen_docker': dict(src='Professions/Construction_Male_06', clips='zombie', tint=(.60, .56, .50), size=1024, drop=('helmet',)),
    'ashen_clerk': dict(src='Professions/Business_Male_02', clips='zombie', tint=(.80, .78, .76), size=1024, drop=('glasses',)),
    'ashen_stray': dict(src='Professions/Business_Female_01', clips='zombie', tint=(.80, .78, .78), size=1024, drop=('glasses',)),
}
KEEP_FACE = ('face_MJaw', 'face_LEye', 'face_REye', 'face_MTongue', 'face_MBottomLip')
SIDE = {'L': 'l', 'R': 'r'}
LIMB = {'Clavicle': 'clavicle', 'UpperArm': 'upperarm', 'Forearm': 'lowerarm', 'Hand': 'hand', 'Thigh': 'thigh', 'Calf': 'calf', 'Foot': 'foot', 'Toe0': 'ball'}
CORE = {'Pelvis': 'pelvis', 'Spine': 'spine_01', 'Spine1': 'spine_02', 'Spine2': 'spine_03', 'Neck': 'neck_01', 'Head': 'head'}
DIGIT = ('thumb', 'index', 'middle', 'ring', 'pinky')


def our_name(b):
    p = b.replace('Bip01 ', '').split(' ')
    if len(p) == 1: return CORE.get(p[0], 'face_' + p[0])
    s, n = SIDE[p[0]], p[1]
    if n.startswith('Finger'):
        d = n[6:]; return f'{DIGIT[int(d[0])]}_0{int(d[1]) + 1 if len(d) > 1 else 1}_{s}'
    return f'{LIMB[n]}_{s}'


def tga(folder, key, kind):
    f = glob.glob(f'{RB}/Assets/Avatars/{folder}/Textures/*_{key}_{kind}.tga')
    return Image.open(f[0]) if f else None


def save(im, path, size, q=90):
    if im.width != size: im = im.resize((size, size), Image.LANCZOS)
    im.save(path, quality=q); return path


def material(name, col, nrm, rough, alpha):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(col); nt.links.new(t.outputs[0], b.inputs['Base Color'])
    b.inputs['Metallic'].default_value = 0; b.inputs['Roughness'].default_value = .75
    if alpha: nt.links.new(t.outputs[1], b.inputs['Alpha'])
    m.use_backface_culling = not alpha
    if nrm:
        n = nt.nodes.new('ShaderNodeTexImage'); n.image = bpy.data.images.load(nrm); n.image.colorspace_settings.name = 'Non-Color'
        k = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(n.outputs[0], k.inputs[1]); nt.links.new(k.outputs[0], b.inputs['Normal'])
    if rough:
        r = nt.nodes.new('ShaderNodeTexImage'); r.image = bpy.data.images.load(rough); r.image.colorspace_settings.name = 'Non-Color'
        s = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(r.outputs[0], s.inputs[0]); nt.links.new(s.outputs[1], b.inputs['Roughness'])
    return m


def grime(x, k):
    """Uneven dirt and faded folds, so cloth never reads as one flat colour."""
    R = np.random.default_rng(3); n = x.shape[0]
    def blot(r):
        a = Image.fromarray((R.random((n // 4, n // 4)) * 255).astype('u1')).filter(ImageFilter.GaussianBlur(r)); a = np.asarray(a.resize((n, n), Image.BICUBIC), float); return (a - a.min()) / (np.ptp(a) + 1e-6)
    a, b = blot(5), blot(24); return x * (1 - k * (.25 + .75 * a * b) * .8)[..., None] + np.array([26, 22, 17]) * (k * a * b * .5)[..., None]


def dress(name, c, key, keep=None, hands=None, paint=None):
    """Textures for one Rocketbox material: colour, normal, and roughness taken from its specular map."""
    T = f'{OUT}/_tmp'; dead = c['clips'] != 'player'
    src = c.get('head_src', c['src']) if key == 'head' else c['src']; col = tga(src, key, 'color')
    if key == 'opacity':
        a = col.convert('RGBA'); p = f'{T}/{name}_{key}.png'; a.resize((1024, 1024), Image.LANCZOS).save(p)
        return material(f'{name}_opacity', p, None, None, True)
    im = col.convert('RGB')
    if key == 'body':
        x = np.asarray(im, float)
        k = np.asarray(keep.resize(im.size), float)[..., None] / 255          # hands and shoes keep their own colour
        if c.get('fade'):            # printed colours under the jacket become plain grey cloth
            col = np.clip((np.ptp(x, -1) - 22) / 25, 0, 1) * (x[..., 2] > x[..., 0] * .80); lum = x.mean(-1); x = x * (1 - col[..., None]) + (np.minimum(lum, 95) * .25 + 40)[..., None] * col[..., None]
        if c.get('fade'): x = x * (1 - c['fade']) + x.mean(-1, keepdims=True) * c['fade'] + 6
        if c.get('grime'): x = grime(x, c['grime'])
        im = Image.fromarray(np.clip(x * (np.array(c['tint']) * (1 - k) + k), 0, 255).astype('u1'))
        for area, col3 in ((hands, c.get('gloves')), (keep if c.get('boots') else None, c.get('boots'))):
            if area is None or col3 is None: continue
            z = np.asarray(im, float); m = area if area is hands else ImageChops.subtract(keep, c['_hand_all'])
            m = np.asarray(m.resize(im.size), float)[..., None] / 255; g = z.mean(-1, keepdims=True) if area is hands else z
            im = Image.fromarray(np.clip(z * (1 - m) + (g * np.array(col3) + (10 if area is hands else 0)) * m, 0, 255).astype('u1'))
    elif c.get('skin'):
        x = np.asarray(im, float); o = c.get('olive', 0); x = x * (1 - o) + x.mean(-1, keepdims=True) * np.array([1.10, 1.0, .82]) * o; x = x * np.array(c['skin'])
        if paint:
            sp = np.random.default_rng(5).random(x.shape[:2]); sp = np.asarray(Image.fromarray((sp * 255).astype('u1')).filter(ImageFilter.GaussianBlur(1.0)), float); sp = (sp - sp.mean()) / sp.std()
            g = lambda k: np.asarray(paint[k].resize(im.size, Image.BICUBIC), float) / 255
            e = g('eyes')[..., None]; lum = x.mean(-1, keepdims=True); iris = np.clip((lum.max() * .72 - lum) / 60, 0, 1)      # darken only the iris, not the white
            x = x * (1 - e * iris) + lum * np.array(c['eyes']) * 1.6 * e * iris
            # hair is follicles, not a stain: specks that thicken as the mask gets denser
            for k in ('beard', 'brows', 'scalp'):
                m = g(k); m = np.clip(m * (1 + .42 * sp * (1.15 - m)), 0, .96)[..., None]; x = x * (1 - m) + (np.array([25, 19, 16]) + 7 * sp[..., None]) * m
        im = Image.fromarray(np.clip(x, 0, 255).astype('u1'))
    elif dead: im = Image.fromarray(np.clip(np.asarray(ImageEnhance.Contrast(ImageEnhance.Color(im).enhance(.40)).enhance(1.35), float) * .66, 0, 255).astype('u1'))
    size = c['size'] if key == 'body' else c.get('head', 1024)
    p = save(im, f'{T}/{name}_{key}_color.jpg', size)
    n = tga(src, key, 'normal'); n = save(n.convert('RGB'), f'{T}/{name}_{key}_normal.jpg', 2048 if c.get('head') else 1024, 92) if n else None
    s = tga(src, key, 'specular'); r = None
    if s and not dead:
        g = np.asarray(s.convert('L').resize((512, 512), Image.LANCZOS), float) / 255
        g = np.clip((.80 if key == 'head' else .92) - g * (.75 if key == 'head' else .55), .30, .95)
        o = np.zeros((512, 512, 3)); o[..., 0] = 1; o[..., 1] = g; r = f'{T}/{name}_{key}_rough.jpg'
        Image.fromarray((o * 255).astype('u1')).save(r, quality=90)
    return material(f'{name}_{"head_" if key == "head" else ""}body', p, n, r, False)


def build(name, c):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    av = c['src'].split('/')[-1]
    bpy.ops.import_scene.fbx(filepath=f'{RB}/Assets/Avatars/{c["src"]}/Export/{av}.fbx', use_anim=False)
    src = next(o for o in bpy.data.objects if o.type == 'ARMATURE'); meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.context.view_layer.update()
    # bring everything into metres, facing -Y like the rest of the project
    W = src.matrix_world.copy(); B = src.data.bones
    toe = W @ B['Bip01 L Toe0'].head_local - W @ B['Bip01 L Foot'].head_local
    turn = Matrix.Rotation(math.radians(-90) - math.atan2(toe.y, toe.x), 4, 'Z')
    turn = Matrix.Rotation(round(math.atan2(turn[1][0], turn[0][0]) / (math.pi / 2)) * (math.pi / 2), 4, 'Z')
    low = min((turn @ o.matrix_world @ v.co).z for o in meshes for v in o.data.vertices)
    top = max((turn @ o.matrix_world @ v.co).z for o in meshes for v in o.data.vertices)
    mid = turn @ W @ B['Bip01 Pelvis'].head_local
    X = Matrix.Translation((-mid.x, -mid.y, -low)) @ turn; H = top - low
    donor = graft(c, X, W, B) if c.get('head_src') else None
    head, tail, axes, parent = {}, {}, {}, {}
    for b in B:
        n = our_name(b.name); M = X @ W @ b.matrix_local
        head[n] = np.array(M.translation); axes[n] = np.array(M.to_3x3().normalized())
        parent[n] = our_name(b.parent.name) if b.parent else 'Root'
        tail[n] = np.array((X @ W @ b.tail_local))
    if donor: head.update(donor[1])
    for s in 'lr': parent[f'clavicle_{s}'] = 'spine_03'; parent[f'thigh_{s}'] = 'pelvis'
    ad = bpy.data.armatures.new('Skeleton'); ao = bpy.data.objects.new('Rig', ad)
    bpy.context.scene.collection.objects.link(ao); bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode='EDIT'); e = ad.edit_bones.new('Root'); e.head = (0, 0, 0); e.tail = (0, 0, .1)
    for n in head:
        e = ad.edit_bones.new(n); A = axes[n]; l = max(.02, min(.3, np.linalg.norm(tail[n] - head[n])))
        e.head = Vector(head[n]); e.tail = Vector(head[n] + A[:, 1] * l); e.align_roll(Vector(A[:, 2]))
    for n, p in parent.items(): ad.edit_bones[n].parent = ad.edit_bones[p]
    bpy.ops.object.mode_set(mode='OBJECT')
    order, todo = [], ['Root']; parent['Root'] = ''
    while todo:
        b = todo.pop(0); order.append(b); todo += [k for k, p in parent.items() if p == b]
    D = ad.bones
    rig = Rig({b: np.array(D[b].head_local) for b in order}, {b: np.array(D[b].tail_local) for b in order},
              {b: np.array(D[b].matrix_local.to_3x3()) for b in order}, parent, order)
    Dl, grip = clips.weapon_socket(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    w = ad.edit_bones.new('weapon_r'); R = Dl.T
    w.head = Vector(rig.h['hand_r'] + Dl.T @ grip); w.tail = w.head + Vector(R[:, 1]) * .08
    w.align_roll(Vector(R[:, 2])); w.parent = ad.edit_bones['hand_r']; bpy.ops.object.mode_set(mode='OBJECT')

    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        with bpy.context.temp_override(active_object=meshes[0], selected_editable_objects=meshes, selected_objects=meshes): bpy.ops.object.join()
    o = meshes[0]; mw = X @ o.matrix_world
    for m in list(o.modifiers): o.modifiers.remove(m)
    o.parent = None; o.matrix_world = Matrix.Identity(4); o.data.transform(mw)
    if o.data.shape_keys: o.shape_key_clear()
    if donor: o = swap_head(o, donor[0], c)
    for g in o.vertex_groups: g.name = our_name(g.name) if g.name.startswith('Bip01 ') else g.name
    keys = [next((k for k in ('body', 'head', 'opacity', 'helmet', 'glasses') if k in m.name.replace('glasses_opacity', 'glasses').split('_', 1)[-1]), 'body') for m in o.data.materials]
    names = {g.index: g.name for g in o.vertex_groups}
    dom = [names[max(v.groups, key=lambda g: g.weight).group] if v.groups else '' for v in o.data.vertices]
    for a in list(o.data.color_attributes): o.data.color_attributes.remove(a)
    ca = o.data.color_attributes.new('Mask', 'BYTE_COLOR', 'CORNER'); col = np.zeros((len(o.data.loops), 4), 'f4'); col[:, 3] = 1
    for p in o.data.polygons:
        k = keys[p.material_index]
        for l in p.loop_indices:
            b = dom[o.data.loops[l].vertex_index]
            if 'Eye' in b and 'Blink' not in b and 'brow' not in b: col[l, 1] = 1
            elif 'Tongue' in b: col[l, 2] = 1
            elif k == 'head' or b.startswith(('hand', *DIGIT)): col[l, 0] = 1
    ca.data.foreach_set('color', col.ravel()); o.data.color_attributes.active_color = ca
    keep = Image.new('L', (1024, 1024)); dr = ImageDraw.Draw(keep); uv = o.data.uv_layers[0].data
    for p in o.data.polygons:
        if keys[p.material_index] == 'body' and all(dom[o.data.loops[l].vertex_index].startswith(('hand', 'foot', 'ball', *DIGIT)) for l in p.loop_indices):
            dr.polygon([((uv[l].uv[0] % 1.0001) * 1024, (1 - uv[l].uv[1] % 1.0001) * 1024) for l in p.loop_indices], fill=255)
    raw = {}
    for part, pre in (('_hand_all', ('hand', *DIGIT)), ('palm', ('hand', 'thumb_01', 'index_01', 'middle_01', 'ring_01', 'pinky_01'))):
        im = Image.new('L', (1024, 1024)); d2 = ImageDraw.Draw(im)
        for p in o.data.polygons:
            if keys[p.material_index] == 'body' and all(dom[o.data.loops[l].vertex_index].startswith(pre) for l in p.loop_indices):
                d2.polygon([((uv[l].uv[0] % 1.0001) * 1024, (1 - uv[l].uv[1] % 1.0001) * 1024) for l in p.loop_indices], fill=255)
        raw[part] = im.filter(ImageFilter.MaxFilter(9)) if part == '_hand_all' else im.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(1))
    c['_hand_all'] = raw['_hand_all']; hands = raw['palm']
    paint = features(o, c, rig, keys, dom, uv) if c.get('beard') else None
    keep = keep.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(2))
    lean = not c.get('beard_len') and not c.get('gaiter')      # everyone but the two heroes: the jaw and eyes are face enough
    if lean:
        ix = {g.name: g.index for g in o.vertex_groups}; hd = o.vertex_groups['head']
        fold = [i for n, i in ix.items() if n.startswith('face_') and n not in KEEP_FACE]
        for v in o.data.vertices:
            w = sum(g.weight for g in v.groups if g.group in fold)
            if w > 0: hd.add([v.index], w, 'ADD')
        for n in [n for n in ix if n.startswith('face_') and n not in KEEP_FACE]: o.vertex_groups.remove(o.vertex_groups[n])
    mats = {k: dress(name, c, k, keep, hands if c.get('gloves') else None, paint) for k in dict.fromkeys(keys) if k not in c.get('drop', ())}
    import bmesh
    parts = {}
    for part, want in (('Body', lambda k: k in mats and k != 'opacity'), ('Hair', lambda k: k == 'opacity')):
        if not any(want(k) for k in keys): continue
        q = o.copy(); q.data = o.data.copy(); q.name = q.data.name = part; bpy.context.scene.collection.objects.link(q)
        bm = bmesh.new(); bm.from_mesh(q.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not want(keys[f.material_index])], context='FACES'); bm.to_mesh(q.data); bm.free()
        idx = [p.material_index for p in q.data.polygons]; use = [k for k in dict.fromkeys(keys) if want(k)]
        q.data.materials.clear()
        for k in use: q.data.materials.append(mats[k])
        q.data.polygons.foreach_set('material_index', [use.index(keys[i]) for i in idx]); q.data.update()
        q.data.color_attributes.active_color_index = q.data.color_attributes.render_color_index = 0
        q.parent = ao; q.modifiers.new('arm', 'ARMATURE').object = ao; parts[part] = q
        for p in q.data.polygons: p.use_smooth = True
        with bpy.context.temp_override(active_object=q, object=q, selected_editable_objects=[q]):
            bpy.context.view_layer.objects.active = q; bpy.ops.object.vertex_group_limit_total(limit=4); bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    if c.get('hair'):
        if 'Hair' in parts: bpy.data.objects.remove(parts.pop('Hair'))
        parts['Hair'] = curls(name, c, rig, o, keys)
        parts['Hair'].parent = ao; parts['Hair'].modifiers.new('arm', 'ARMATURE').object = ao
    if c.get('beard_len'):
        q = curls(name, c, rig, o, keys, True); q.parent = ao; q.modifiers.new('arm', 'ARMATURE').object = ao; parts['Beard'] = q
    if c.get('gear'):
        T = f'{OUT}/_tmp/{name}'; g = c['gear']; mk = {}
        for k, rgb in (('canvas', g), ('web', tuple(int(v * .72) for v in g)), *((('gaiter', c['gaiter']),) if c.get('gaiter') else ())):
            p, q = gear.canvas(f'{T}_{k}', rgb); mk[k] = material(f'{name}_{k}_body', p, q, None, False)
        shell = ([v.co.copy() for v in o.data.vertices], [list(p.vertices) for p in o.data.polygons if keys[p.material_index] == 'body'])
        for q in gear.wear(shell, rig.h, name, mk, bool(c.get('gaiter'))): q.parent = ao; q.modifiers.new('arm', 'ARMATURE').object = ao; parts[q.name] = q
    if c.get('detail'):         # rounder heads and folds close up; the engine's own LODs take over with distance
        # only the head: it fills the screen in the scenes, while a denser body just costs every frame
        q = parts['Body']; bm = bmesh.new(); bm.from_mesh(q.data); hs = [i for i, m in enumerate(q.data.materials) if '_head_' in m.name]
        bmesh.ops.split_edges(bm, edges=[e for e in bm.edges if len({f.material_index in hs for f in e.link_faces}) > 1]); bm.to_mesh(q.data); bm.free()
        with bpy.context.temp_override(active_object=q, object=q, selected_editable_objects=[q], selected_objects=[q]):
            bpy.context.view_layer.objects.active = q; bpy.ops.object.select_all(action='DESELECT'); q.select_set(True); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT'); q.active_material_index = hs[0]; bpy.ops.object.material_slot_select(); bpy.ops.mesh.separate(type='SELECTED'); bpy.ops.object.mode_set(mode='OBJECT')
        new = next(x for x in bpy.context.selected_objects if x is not q); q.name, new.name = 'Trunk', 'Head'; both = [q, new]; q = max(both, key=lambda x: sum('_head_' in x.data.materials[p.material_index].name for p in x.data.polygons)); parts['Body'] = next(x for x in both if x is not q); parts['Head'] = q
        m = q.modifiers.new('s', 'SUBSURF'); m.levels = m.render_levels = c['detail']; m.uv_smooth = 'PRESERVE_BOUNDARIES'; m.boundary_smooth = 'PRESERVE_CORNERS'
        bpy.context.view_layer.objects.active = q
        with bpy.context.temp_override(active_object=q, object=q, selected_editable_objects=[q]):
            bpy.ops.object.modifier_move_to_index(modifier='s', index=0); bpy.ops.object.modifier_apply(modifier='s')
            d = q.modifiers.new('d', 'DECIMATE'); d.ratio = .42; d.use_collapse_triangulate = True; bpy.ops.object.modifier_move_to_index(modifier='d', index=0); bpy.ops.object.modifier_apply(modifier='d')
            bpy.ops.object.vertex_group_limit_total(limit=4); bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.data.objects.remove(o); bpy.data.objects.remove(src)
    for x in [x for x in bpy.data.objects if x.type == 'EMPTY']: bpy.data.objects.remove(x)
    if lean:
        bpy.context.view_layer.objects.active = ao; bpy.ops.object.mode_set(mode='EDIT')
        for n in [e.name for e in ad.edit_bones if e.name.startswith('face_') and e.name not in KEEP_FACE]: ad.edit_bones.remove(ad.edit_bones[n])
        bpy.ops.object.mode_set(mode='OBJECT'); rig.order = [b for b in rig.order if not b.startswith('face_') or b in KEEP_FACE]
    bake(ao, rig, getattr(clips, 'make_' + c['clips'])(rig, H), c['clips'] != 'player')
    out = f'{OUT}/{name}.glb'
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animation_mode='NLA_TRACKS', export_image_format='AUTO',
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_force_sampling=False,
                              export_optimize_animation_size=True, export_yup=True, export_skins=True, export_def_bones=False)
    print(f'BUILT {name} height={H:.2f} tris={sum(len(p.vertices) - 2 for q in parts.values() for p in q.data.polygons)} size={os.path.getsize(out) // 1024}KB')


def facing(arm):
    g = lambda b: arm.matrix_world @ arm.data.bones['Bip01 ' + b].head_local; t = g('L Toe0') - g('L Foot')
    return Matrix.Rotation(round((-math.pi / 2 - math.atan2(t.y, t.x)) / (math.pi / 2)) * (math.pi / 2), 4, 'Z'), g


def graft(c, X, W, B):
    """Loads the head of another avatar and lines it up on this one's neck. Returns the mesh and its face bones."""
    before = set(bpy.data.objects); av = c['head_src'].split('/')[-1]
    bpy.ops.import_scene.fbx(filepath=f'{RB}/Assets/Avatars/{c["head_src"]}/Export/{av}.fbx', use_anim=False); bpy.context.view_layer.update()
    new = [x for x in bpy.data.objects if x not in before]; arm = next(x for x in new if x.type == 'ARMATURE'); me = next(x for x in new if x.type == 'MESH')
    turn, g = facing(arm); at = X @ W @ B['Bip01 Head'].head_local; M = Matrix.Translation(at - turn @ g('Head')) @ turn
    import bmesh
    bm = bmesh.new(); bm.from_mesh(me.data); hs = [i for i, m in enumerate(me.data.materials) if 'head' in m.name]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index not in hs], context='FACES'); bm.to_mesh(me.data); bm.free()
    mw = M @ me.matrix_world; me.modifiers.clear(); me.parent = None; me.matrix_world = Matrix.Identity(4); me.data.transform(mw)
    face = {our_name(b.name): np.array(M @ arm.matrix_world @ b.head_local) for b in arm.data.bones if our_name(b.name).startswith('face_')}
    # reshape: width and jaw scale around the middle, nose pulled forward and down
    s = c['shape']; eye = (face['face_LEye'] + face['face_REye']) / 2; lip = face['face_MBottomLip']; nose = face['face_MNose']; mid = eye[0]
    def bend(p):
        q = np.array(p, float); low = np.clip((eye[2] - q[2]) / max(.01, eye[2] - lip[2]), 0, 1.3); front = np.clip((eye[1] + .075 - q[1]) / .06, 0, 1); up = np.clip((q[2] - (eye[2] - .16)) / .05, 0, 1)
        k = 1 + ((s['width'] - 1) * (1 - low) + (s['jaw'] - 1) * low) * up; q[0] = mid + (q[0] - mid) * k * (1 - .07 * np.clip((q[1] - eye[1] - .075) / .03, 0, 1) * (s['width'] < .97))
        if s['length'] != 1: q[2] = eye[2] + (q[2] - eye[2]) * (1 + (s['length'] - 1) * front * up)
        d = np.linalg.norm((np.array(p) - nose - np.array([0, .010, .006])) / np.array([.028, .034, .040])); q[0] = mid + (q[0] - mid) * (1 - (1 - s.get('slim', 1)) * min(1, max(0, 1.25 - d)))
        d = np.linalg.norm((np.array(p) - nose - np.array([0, .004, -.006])) / np.array([.020, .030, .026])); w = max(0, 1 - d) ** 1.5
        return q + np.array([0, -1, -.7]) * s['nose'] * w
    for v in me.data.vertices: v.co = Vector(bend(v.co))
    face = {k: bend(p) for k, p in face.items()}
    for x in new:
        if x is not me: bpy.data.objects.remove(x)
    return me, face


def swap_head(o, donor, c):
    import bmesh
    hs = [i for i, m in enumerate(o.data.materials) if 'head' in m.name or 'opacity' in m.name]
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in hs], context='FACES'); bm.to_mesh(o.data); bm.free()
    for a in list(donor.data.color_attributes): donor.data.color_attributes.remove(a)
    for a in list(o.data.color_attributes): o.data.color_attributes.remove(a)
    donor.data.uv_layers[0].name = o.data.uv_layers[0].name
    if c.get('stocky'):          # a broader build: trunk only, arms and legs keep their bones
        zs = [v.co.z for v in o.data.vertices]; H = max(zs)
        for v in o.data.vertices:
            w = np.clip((v.co.z / H - .48) / .08, 0, 1) * np.clip(1 - (abs(v.co.x) - .16) / .05, 0, 1); v.co.y *= 1 + (c['stocky'] - 1) * 2.0 * w; v.co.x *= 1 + (c['stocky'] - 1) * w
    with bpy.context.temp_override(active_object=o, selected_editable_objects=[o, donor], selected_objects=[o, donor]): bpy.ops.object.join()
    return o


def features(o, c, rig, keys, dom, uv):
    """Masks for beard, brows, scalp hair and eyes, computed from where each vertex sits on the face."""
    f = {k: rig.h['face_' + k] for k in ('MUpperLip', 'MBottomLip', 'LMouthCorner', 'RMouthCorner', 'MNose', 'LEye', 'REye', 'LInnerEyebrow', 'LOuterEyebrow', 'RInnerEyebrow', 'ROuterEyebrow')}
    b = c['beard']; mid = (f['LEye'][0] + f['REye'][0]) / 2; half = abs(f['LMouthCorner'][0] - f['RMouthCorner'][0]) / 2; lip, low, eye = f['MUpperLip'], f['MBottomLip'], (f['LEye'] + f['REye']) / 2
    sg = lambda x, k: 1 / (1 + math.exp(max(-40, min(40, -x / k)))); n = len(o.data.vertices); W = {k: np.zeros(n) for k in ('beard', 'brows', 'scalp', 'eyes')}; cards = np.zeros(n)
    headv = {i for p in o.data.polygons if keys[p.material_index] == 'head' for i in p.vertices}
    for i in headv:
        x, y, z = o.data.vertices[i].co; ax = abs(x - mid); d = dom[i]
        if 'Eye' in d and 'Blink' not in d and 'brow' not in d: W['eyes'][i] = 1; continue
        back = y - eye[1]                                     # how far behind the eyes
        nb = (f['MNose'][2] + lip[2]) / 2 - .001
        must = math.exp(-((z - (nb - .10 * max(0, ax - half * .4))) / .0065) ** 2) * sg(half * 1.22 - ax, .003) * sg(.03 - back, .006)
        lips = math.exp(-((z - (lip[2] + low[2]) / 2) / .0085) ** 4) * sg(half * 1.02 - ax, .002)
        under = sg(low[2] - .010 - z, .0035) * sg(z - (low[2] - .050 + .22 * max(0, back - .02)), .004)
        front = math.exp(-(ax / (half * 1.25)) ** 4); jaw = under * (1 - front) * sg(.074 - back, .005)
        burn = sg(back - .044, .005) * sg(.070 - back, .004) * sg(z - (low[2] - .02), .008) * sg(eye[2] + .004 - z, .006)
        cheek = sg(ax - half * 1.55, .004) * sg(low[2] + .012 - z, .006) * sg(z - (low[2] - .05), .006)
        link = math.exp(-((ax - half * 1.22) / .0055) ** 2) * sg(nb - z, .003) * sg(z - (low[2] - .02), .004)       # moustache running into the beard
        W['beard'][i] = min(1, max(must * b['must'], link * b['must'] * b['chin'], under * front * b['chin'], jaw * b['side'], burn * b['side'], cheek * b['cheek'])) * (1 - lips)
        cards[i] = min(1, max(must * b['must'], link * b['must'] * b['chin'], under * front * b['chin'], jaw * b['side'])) * (1 - lips)      # sideburns stay painted
        for s in 'LR':
            p, q = f[s + 'InnerEyebrow'][[0, 2]], f[s + 'OuterEyebrow'][[0, 2]]; v = np.array([x, z]); u = q - p; t = np.clip((v - p).dot(u) / u.dot(u), -.12, 1.15); dist = np.linalg.norm(v - p - u * t)
            W['brows'][i] = max(W['brows'][i], c['brows'] * math.exp(-(dist / (.0062 - .002 * max(0, t))) ** 2) * sg(.035 - back, .006))
        line = eye[2] + .066 + .0025 * math.sin(ax * 420) - .010 * (ax / .06) ** 2 - np.clip((back - .035) / .05, 0, 1) * .055                       # hairline falls toward the ears
        fade = np.clip((z - (eye[2] - .02)) / .05, .35, 1); W['scalp'][i] = c['scalp'] * sg(z - line, .0035) * (fade if back > .05 else 1) * (1 if back < .14 else 1)
        if back > .10: W['scalp'][i] = max(W['scalp'][i], c['scalp'] * .9 * sg(z - (eye[2] - .055), .008))
    c['_scalp'], c['_beard'] = W['scalp'], cards; out = {}
    for k, w in W.items():
        im = Image.new('F', (1024, 1024)); a = np.zeros((1024, 1024), 'f4')
        for p in o.data.polygons:                                 # smooth interpolation inside every triangle
            if keys[p.material_index] != 'head': continue
            L = list(p.loop_indices); P = [((uv[l].uv[0] % 1.0001) * 1023, (1 - uv[l].uv[1] % 1.0001) * 1023, w[o.data.loops[l].vertex_index]) for l in L]
            for t in range(1, len(P) - 1):
                (x0, y0, w0), (x1, y1, w1), (x2, y2, w2) = P[0], P[t], P[t + 1]
                if max(w0, w1, w2) < .01: continue
                xa, xb, ya, yb = int(min(x0, x1, x2)), int(max(x0, x1, x2)) + 2, int(min(y0, y1, y2)), int(max(y0, y1, y2)) + 2; D = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
                if abs(D) < 1e-6 or xb - xa > 700: continue
                Y, Xx = np.mgrid[ya:min(yb, 1024), xa:min(xb, 1024)]; l0 = ((y1 - y2) * (Xx - x2) + (x2 - x1) * (Y - y2)) / D; l1 = ((y2 - y0) * (Xx - x2) + (x0 - x2) * (Y - y2)) / D; l2 = 1 - l0 - l1
                m = (l0 > -.03) & (l1 > -.03) & (l2 > -.03); v = l0 * w0 + l1 * w1 + l2 * w2; q = a[ya:min(yb, 1024), xa:min(xb, 1024)]; q[m] = np.maximum(q[m], v[m])
        out[k] = Image.fromarray((np.clip(a, 0, 1) * 255).astype('u1')).filter(ImageFilter.GaussianBlur(1.6 if k != 'eyes' else .8))
    return out


def curls(name, c, rig, host, keys, beard=False):
    """Short curly hair grown on the painted scalp: stacked shells for density, small tufts for the outline."""
    import bmesh
    R = np.random.default_rng(9); tall, side = (c['beard_len'],) * 2 if beard else c['hair']; W = c['_beard'] if beard else c['_scalp']; LOW = .42 if beard else .55; H = host.data; eye = (rig.h['face_LEye'] + rig.h['face_REye']) / 2; C = eye + np.array([0, .085, .03])
    fs = [p for p in H.polygons if keys[p.material_index] == 'head' and min(W[i] for i in p.vertices) > (.20 if beard else .45) and max(W[i] for i in p.vertices) > LOW]
    # vertex positions are shared across texture seams, so the hair is welded by place, not by index
    key = lambda i: tuple(np.round(np.array(H.vertices[i].co), 4)); nr = {}
    for p in fs:
        for i in p.vertices: nr[key(i)] = nr.get(key(i), np.zeros(3)) + np.array(p.normal)
    nr = {k: v / (np.linalg.norm(v) + 1e-9) for k, v in nr.items()}
    def room(P, w):
        if beard: return tall * np.clip((w - .25) / .5, 0, 1)
        t = np.clip((P[2] - eye[2] - .045) / .05, 0, 1); return (side + (tall - side) * t) * np.clip((w - .45) / .45, .05, 1) * (1 + .22 * math.sin(P[0] * 90 + 1) * math.sin(P[1] * 80))
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new('UVMap'); nm = {}; N0 = 14 if beard else 9
    def suv(P): d = P - C; return (math.atan2(d[0], d[1]) / (2 * math.pi) * N0, d[2] / .20 * N0 * .3)
    LAY = 3 if beard else 4
    for k in range(LAY):
        vs = {}; q = (k + .6) / LAY
        for p in fs:
            ks = [key(i) for i in p.vertices]
            if len(set(ks)) < 3: continue
            for i, kk in zip(p.vertices, ks):
                if kk not in vs: P = np.array(H.vertices[i].co); vs[kk] = bm.verts.new(Vector(P + nr[kk] * (.001 + room(P, W[i]) * q))); nm[vs[kk]] = nr[kk]
            try: f = bm.faces.new([vs[x] for x in ks])
            except ValueError: continue
            uv = [suv(np.array(H.vertices[i].co)) for i in p.vertices]; m = max(u for u, _ in uv)
            for l, (u, v) in zip(f.loops, uv): l[uvl].uv = (u + N0 if m - u > N0 / 2 else u, v)
            f.material_index = k; f.smooth = True
    # tufts
    area = np.array([p.area for p in fs]); pick = R.choice(len(fs), 420 if beard else 1100, p=area / area.sum())
    for fi in pick:
        p = fs[fi]; w = R.dirichlet(np.ones(len(p.vertices))); P = sum(np.array(H.vertices[i].co) * a for i, a in zip(p.vertices, w)); N = sum(nr[key(i)] * a for i, a in zip(p.vertices, w)); N /= np.linalg.norm(N)
        L = room(P, sum(W[i] * a for i, a in zip(p.vertices, w)));
        if L < (.0035 if beard else .004): continue
        L *= R.uniform(.9, 1.35); d = R.normal(size=3); t = np.cross(N, d); t /= np.linalg.norm(t); lean = N * .85 + np.cross(t, N) * R.uniform(-.7, .7); lean /= np.linalg.norm(lean); wd = L * R.uniform(.55, .9)
        P0 = P - N * .001; bend = np.cross(t, N) * R.uniform(-.35, .35) * L; cell = R.integers(4); cu, cv = (cell % 2) * .5, (cell // 2) * .5; row = []
        for j, h in enumerate((0, .5, 1)):
            for sgn in (-1, 1): v = bm.verts.new(Vector(P0 + lean * L * h + bend * h * h + t * sgn * wd)); nm[v] = N; row.append(v)
        for j in (0, 1):
            f = bm.faces.new((row[2 * j], row[2 * j + 1], row[2 * j + 3], row[2 * j + 2])); f.material_index = LAY; f.smooth = True
            for l, (u, v) in zip(f.loops, ((0, j / 2), (1, j / 2), (1, j / 2 + .5), (0, j / 2 + .5))): l[uvl].uv = (cu + .01 + u * .48, cv + .01 + v * .48)
    bm.verts.index_update(); normals = [tuple(nm[v]) for v in bm.verts]; d = bpy.data.meshes.new('Beard' if beard else 'Hair'); bm.to_mesh(d); bm.free()
    d.normals_split_custom_set_from_vertices(normals); d.color_attributes.new('Mask', 'BYTE_COLOR', 'CORNER')
    # one texture per shell: the same curl field, thinning toward the tips
    n = 512; y, x = np.mgrid[0:n, 0:n] / n * 2 * np.pi; f = np.zeros((n, n))
    for _ in range(26): a, b = R.integers(-15, 16, 2); f += np.sin(a * x + b * y + R.uniform(0, 6.28) + 1.1 * np.sin(R.integers(1, 5) * x + R.integers(1, 5) * y))
    f = (f - f.min()) / np.ptp(f); rk = np.argsort(np.argsort(f.ravel())).reshape(n, n) / f.size; T = f'{OUT}/_tmp/{name}'; base = np.array([23, 18, 15]); T += '_beard' if beard else ''
    for k in range(LAY):
        q = (k + .6) / LAY; al = np.clip((rk - (.05 + .72 * q)) * 14 + .5, 0, 1); col = base * (.55 + .95 * q) * (.75 + .6 * f[..., None]); pth = f'{T}_curl{k}.png'
        Image.fromarray(np.clip(np.dstack([col, al * 255]), 0, 255).astype('u1')).save(pth); d.materials.append(material(f'{name}_{"beard" if beard else "shell"}{k}_opacity', pth, None, None, True))
    im = Image.new('RGBA', (1024, 1024), (23, 18, 15, 0)); dr = ImageDraw.Draw(im)
    for cell in range(4):
        ox, oy = (cell % 2) * 512, 512 - (cell // 2) * 512
        for _ in range(70):
            x0 = R.uniform(120, 392); amp, fr, ph, top = R.uniform(8, 34), R.uniform(1.5, 4), R.uniform(0, 6.28), R.uniform(.55, .97); sh = R.uniform(.7, 1.9); drift = R.uniform(-90, 90)
            pts = [(ox + np.clip(x0 + drift * t * t + amp * t * math.sin(fr * 6.28 * t + ph), 8, 504), oy + 508 - t * top * 490) for t in np.linspace(0, 1, 40)]
            dr.line(pts, fill=(*(int(v * sh) for v in base), 255), width=int(R.integers(4, 9)), joint='curve')
    p = f'{T}_tuft.png'; im.save(p); d.materials.append(material(f'{name}_{"beard" if beard else ""}tuft_opacity', p, None, None, True))
    h = bpy.data.objects.new(d.name, d); bpy.context.scene.collection.objects.link(h); h.vertex_groups.new(name='head').add(range(len(d.vertices)), 1.0, 'REPLACE')
    if beard:                 # the chin moves with the jaw
        z0 = rig.h['face_MBottomLip'][2]; j = h.vertex_groups.new(name='face_MJaw'); g = h.vertex_groups['head']
        for v in d.vertices: k = float(np.clip((z0 + .004 - v.co.z) / .008, 0, 1)) * float(np.clip((C[1] - .02 - v.co.y) / .03, 0, 1)); j.add([v.index], k, 'REPLACE'); g.add([v.index], 1 - k, 'REPLACE')
    return h


def face(b, p, dead, cname):
    """Expression for a face bone: (rotation about armature axes, offset in metres). Slack and torn open for the Ashen."""
    if dead:
        if b == 'face_MJaw': return euler(x=17 + 5 * math.sin(2 * math.pi * p)), None
        if b == 'face_MMiddleEyebrow': return None, (0, 0, -.004)
        if b in ('face_RInnerEyebrow', 'face_LInnerEyebrow'): return None, (0, 0, -.006)
        if b in ('face_RUpperlip', 'face_LUpperlip'): return None, (0, 0, .004)
        return None, None
    hurt = cname in ('hit', 'death', 'reel'); fire = cname.startswith('fire')
    if b == 'face_MJaw' and cname == 'argue': return euler(x=max(0, 5 * math.sin(2 * math.pi * p * 11) + 3 * math.sin(2 * math.pi * p * 5))), None
    if b == 'face_MJaw' and hurt: return euler(x=11 * math.sin(math.pi * min(1, p * 1.6))), None
    if b in ('face_LEyeBlinkTop', 'face_REyeBlinkTop'):
        shut = 1.0 if cname == 'death' and p > .55 else (.6 if hurt or fire else (max(0, 1 - abs(p - .55) / .035) if cname in ('idle', 'cheer') else 0))
        return (None, (0, -.001 * shut, -.009 * shut)) if shut else (None, None)
    if b in ('face_RInnerEyebrow', 'face_LInnerEyebrow') and (hurt or fire or cname in ('argue', 'listen', 'shove', 'reel')): return None, (0, 0, -.005)
    return None, None


def bake(ao, rig, all_clips, dead):
    ao.animation_data_create()
    for pb in ao.pose.bones: pb.rotation_mode = 'QUATERNION'
    fps = 30; bpy.context.scene.render.fps = fps
    for cname, (length, fn) in all_clips.items():
        act = bpy.data.actions.new(cname); ao.animation_data.action = act
        n = max(2, round(length * fps)); step = 2 if n > 8 else 1
        frames = sorted(set(range(0, n + 1, step)) | {n}); prev = {}; moved = set()
        for f in frames:
            sol = rig.solve(fn(f / n))
            for b in rig.order:
                if b == 'Root': continue
                pb = ao.pose.bones[b]
                if b.startswith('face_'):
                    r, off = face(b, f / n, dead, cname)
                    if r is None and off is None and b not in moved and f != frames[0]: continue
                    if r is not None or off is not None: moved.add(b)
                    if b in moved or f == frames[0]:
                        if 'Jaw' in b or 'Blink' in b or 'brow' in b or 'lip' in b:
                            q = Matrix((rig.rest[b].T @ (r if r is not None else np.eye(3)) @ rig.rest[b]).tolist()).to_quaternion()
                            pb.rotation_quaternion = q; pb.keyframe_insert('rotation_quaternion', frame=f)
                            pb.location = Vector(rig.rest[b].T @ np.array(off if off is not None else (0, 0, 0))); pb.keyframe_insert('location', frame=f)
                    continue
                Dg, pos = sol[b]; Dp, _ = sol[rig.parent[b]]
                q = Matrix((rig.rest[b].T @ Dp.T @ Dg @ rig.rest[b]).tolist()).to_quaternion()
                if b in prev and prev[b].dot(q) < 0: q.negate()
                prev[b] = q; pb.rotation_quaternion = q; pb.keyframe_insert('rotation_quaternion', frame=f)
                if b == 'pelvis': pb.location = Vector(rig.rest[b].T @ (pos - rig.h[b])); pb.keyframe_insert('location', frame=f)
        tr = ao.animation_data.nla_tracks.new(); tr.name = cname; tr.strips.new(cname, 0, act).name = cname
        ao.animation_data.action = None
    for pb in ao.pose.bones: pb.matrix_basis = Matrix()


if __name__ == '__main__':
    os.makedirs(OUT + '/_tmp', exist_ok=True)
    for n, c in PEOPLE.items():
        if not ONLY or n in ONLY: build(n, c)
