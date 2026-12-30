"""Optimises Poly Haven (CC0) scans for mobile and models the original ASHTIDE props.

usage: python3 build_props.py <poly haven dir> <out dir> [names...]
"""
import math, os, re, sys
import numpy as np
from PIL import Image
import bpy, bmesh
from mathutils import Matrix, Vector, Euler

PH, OUT = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
ONLY = sys.argv[3:]
TMP = OUT + '/_tmp'; os.makedirs(TMP, exist_ok=True)

# name: (source, object regex or None, triangle budget, texture size)
SCANS = {
    'explosive_barrel': ('Barrel_01', None, 900, 512), 'barrel_blue': ('barrel_03', None, 800, 512),
    'ammo_box': ('ammo_box', None, 900, 512), 'medical_box': ('medical_box', None, 1100, 512),
    'covered_car': ('covered_car', None, 5200, 512), 'road_barrier': ('concrete_road_barrier', None, 1600, 512),
    'street_lamp': ('street_lamp_01', None, 3200, 512), 'crate_a': ('wooden_crate_01', None, 1400, 512),
    'crate_b': ('wooden_crate_02', None, 1600, 512), 'military_crate': ('old_military_crate', r'_(a|a_.*)$', 2200, 512),
    'fence': ('modular_chainlink_fence', r'^(modular_chainlink_fence_double|modular_chainlink_fence_post)$', 1500, 512),
    'trashbag': ('trashbag', None, 900, 512), 'generator': ('portable_generator', None, 4500, 512),
    'flood_light': ('flood_lights', r'standing_double_a', 3800, 512), 'manhole': ('water_manhole_cover', None, 700, 512),
    'trash_can': ('metal_trash_can', r'rust', 2200, 512), 'tyre': ('old_tyre', None, 700, 512),
    'utility_box': ('utility_box_01', None, 1200, 512), 'sea_marker': ('lateral_sea_marker', None, 2600, 512),
    'buoy': ('ocean_buoy', None, 2400, 512), 'cement_bag': ('cement_bag', None, 500, 512),
    # the old souk and the tunnels
    'lantern': ('Lantern_01', r'^Lantern_01$', 1300, 512), 'brass_vase': ('brass_vase_01', None, 900, 512), 'clay_jar': ('ceramic_vase_01', None, 700, 512),
    'shelves': ('wooden_display_shelves_01', None, 1300, 512), 'big_door': ('large_castle_door', None, 3000, 1024), 'basket': ('wicker_basket_01', None, 900, 512),
    'wood_barrel': ('wooden_barrels_01', r'barrel01$', 1100, 512), 'old_table': ('wooden_table_02', None, 196, 512), 'clay_pot': ('planter_pot_clay', None, 600, 512),
    'pipe_run': ('modular_industrial_pipes_01', r'pipe02$', 420, 512), 'pipe_valve': ('modular_industrial_pipes_01', r'pipe08$', 900, 512), 'tube_light': ('mounted_fluorescent_lights', r'_g$', 500, 512),
    'metal_rack': ('worn_metal_rack', None, 1700, 512), 'tool_chest': ('metal_tool_chest', None, 1900, 512), 'welding_cart': ('portable_welding_cart', None, 3200, 512),
    'power_box': ('power_box_01', r'box$', 900, 512),
    'marksman': ('bolt_action_rifle_7_62', r'(7_62|bolt_a|bolt_b|scope|trigger)$', 5000, 512),
    'service_pistol': ('service_pistol', r'_(pistol|slide|hammer|trigger)_a$', 3600, 512),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def shrink(size):
    for im in list(bpy.data.images):
        if im.size[0] and im.source == 'FILE' and max(im.size) > size:
            im.scale(size, size)


def join(objs, name):
    for o in objs:
        o.data = o.data.copy()
        o.data.transform(o.matrix_world); o.parent = None; o.matrix_world = Matrix()
    with bpy.context.temp_override(active_object=objs[0], selected_editable_objects=objs, selected_objects=objs):
        bpy.ops.object.join()
    objs[0].name = name; objs[0].data.name = name
    return objs[0]


def modify(o, **kw):
    m = o.modifiers.new('m', 'DECIMATE')
    for k, v in kw.items(): setattr(m, k, v)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier='m')


def dedupe_materials(o):
    """Collapse 'name.001' duplicates into one slot so the prop costs fewer draw calls."""
    base = {}; remap = []
    for i, m in enumerate(o.data.materials):
        k = re.sub(r'\.\d+$', '', m.name); remap.append(base.setdefault(k, len(base)))
    idx = [remap[p.material_index] for p in o.data.polygons]
    mats = {}
    for m in o.data.materials: mats.setdefault(re.sub(r'\.\d+$', '', m.name), m)
    o.data.materials.clear()
    for k in base: o.data.materials.append(mats[k])
    for p, i in zip(o.data.polygons, idx): p.material_index = i


def export(name, q=82):
    p = f'{OUT}/{name}.glb'
    bpy.ops.export_scene.gltf(filepath=p, export_format='GLB', export_image_format='JPEG' if name != 'fence' else 'AUTO',
                              export_image_quality=q, export_animations=False, export_yup=True, export_vertex_color='ACTIVE')
    print(f'PROP {name} tris={sum(tris(o) for o in bpy.data.objects if o.type == "MESH")} {os.path.getsize(p) // 1024}KB')


def scan(name, src, rx, budget, size):
    reset(); bpy.ops.import_scene.gltf(filepath=f'{PH}/m/{src}/{src}.gltf'); bpy.context.view_layer.update()
    objs = [o for o in bpy.data.objects if o.type == 'MESH']
    keep = [o for o in objs if not rx or re.search(rx, o.name)]
    if name == 'trash_can': keep = [o for o in keep if o.name.startswith('metal_trash_can_rust')]
    for o in objs:
        if o not in keep: bpy.data.objects.remove(o)
    if name == 'fence':
        for o in keep:
            if o.name.endswith('post'): o.location += Vector((-1.0, -1.0, 0))
        bpy.context.view_layer.update()
    o = join(keep, name); dedupe_materials(o)
    for e in [e for e in bpy.data.objects if e != o]: bpy.data.objects.remove(e)
    if tris(o) > budget: modify(o, ratio=budget / tris(o), use_collapse_triangulate=True)
    v = np.array([p.co for p in o.data.vertices]); lo, hi = v.min(0), v.max(0)
    if name == 'service_pistol':       # origin at the grip, barrel along -Y
        o.data.transform(Matrix.Rotation(-math.pi / 2, 4, 'Z') @ Matrix.Translation((.028, 0, .025)))
    elif name == 'marksman':           # origin at the wrist of the stock, barrel along -Y
        o.data.transform(Matrix.Rotation(-math.pi / 2, 4, 'Z') @ Matrix.Translation((.335, 0, .022)))
    else:
        z = 0 if name in ('buoy', 'sea_marker', 'manhole') else lo[2]
        o.data.transform(Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -z)))
    shrink(size); export(name)


# ------------------------------------------------------------ facades
def facade(name, src, rows, width, size=1024):
    """rows: list of (z, [(module index, wall object, [detail objects])])"""
    reset(); bpy.ops.import_scene.gltf(filepath=f'{PH}/m/{src}/{src}.gltf'); bpy.context.view_layer.update()
    lib = {o.name: o for o in bpy.data.objects if o.type == 'MESH'}; made = []
    # planar walls carry a lot of flat tessellation: dissolve it once per module
    used = {n for _, r in rows for _, w, d in r for n in [w, *d]}
    for n in used:
        if n.startswith('wall_'): modify(lib[n], decimate_type='DISSOLVE', angle_limit=math.radians(3), delimit={'UV', 'MATERIAL'})
    for z, row in rows:
        for x, w, det in row:
            wm = lib[w].matrix_world; bb = [wm @ Vector(c) for c in lib[w].bound_box]
            pier = 'pier' in w
            ox = (min(b.x for b in bb) + max(b.x for b in bb)) / 2 if pier else round(min(b.x for b in bb)); oz = round(min(b.z for b in bb))
            for n in [w, *det]:
                o = lib[n]; c = o.copy(); c.data = o.data.copy(); bpy.context.scene.collection.objects.link(c)
                c.matrix_world = Matrix.Translation((x * 3 - width * 1.5 - ox, 0, z - oz)) @ o.matrix_world
                made.append(c)
    bpy.context.view_layer.update()
    for o in lib.values(): bpy.data.objects.remove(o)
    o = join(made, name); dedupe_materials(o)
    for e in [e for e in bpy.data.objects if e != o]: bpy.data.objects.remove(e)
    modify(o, ratio=.5, use_collapse_triangulate=True); shrink(size); export(name, 80)


def warehouse():
    S, G, D = 'wall_standard_standard_01', 'wall_door_garage_centered_01', 'wall_door_centered_large_01'
    g = [(0, S, []), (1, G, []), (3, S, []), (4, D, ['door_centered_large_01']), (5, S, []),
         (6, G, []), (8, S, []), (9, G, []), (11, S, [])]
    a = lambda k: [(i, f'wall_window_centered_{t}_0{k}', [f'window_centered_{t}_0{k}']) for i, t in enumerate(['large', 'double', 'large', 'large', 'double', 'large'] * 2)]
    co = lambda n: [(i, n, []) for i in range(12)]
    pr = lambda: [(i, 'wall_pier_standard_01', []) for i in (0, 3, 6, 9, 12)]
    rows = [(0, g), (0, pr()), (3, co('cornice02_standard_standard_01')), (3.1, a(1)), (3.1, pr()), (6.1, co('cornice01_standard_standard_01')),
            (6.2, a(1)), (6.2, pr()), (9.2, co('crown_standard_standard_01'))]
    facade('warehouse', 'modular_factory_facade', rows, 12)


def apartments():
    w = lambda i, k: (i, f'wall_window_centered_{t(i)}_0{k}', [f'window_centered_{t(i)}_0{k}'])
    t = lambda i: 'double' if i % 3 == 1 else 'large'
    st = lambda i: (i, 'wall_standard_standard_01', [])
    g = [st(0), (1, 'wall_door_centered_large_01', ['door_centered_large_01']), st(2), st(3), (4, 'wall_door_centered_small_01', ['door_centered_small_01']), st(5), st(6), st(7)]
    up = lambda k: [w(0, k), w(1, k), st(2), w(3, k), w(4, k), st(5), w(6, k), w(7, k)]
    co = [(i, 'cornice_standard_standard_01', []) for i in range(8)]
    facade('apartments', 'modular_urban_apartments_facade', [(0, g), (2.6, co), (3.2, up(1)), (6.2, up(2)), (9.2, up(1)),
           (12.2, [(i, 'crown_standard_standard_01', []) for i in range(8)])], 8, 1024)


# ------------------------------------------------------------ original models
def mat(name, rgb, rough=.6, metal=0., emit=None, tex=None, scale=None):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']; nt = m.node_tree
    b.inputs['Base Color'].default_value = (*rgb, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    if emit: b.inputs['Emission Color'].default_value = (*emit, 1); b.inputs['Emission Strength'].default_value = 1
    if tex:
        def im(k, nc):
            p = f'{PH}/t/{tex}_{k}.jpg'
            if k == 'Diffuse' and tex == 'container_side':      # neutral paint so the game can tint it
                g = np.asarray(Image.open(p).convert('L'), float); g = np.clip(g / g.mean() * 150, 0, 255); p = f'{TMP}/container_grey.png'; Image.fromarray(g.astype('u1')).convert('RGB').save(p)
            t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(p)
            if nc: t.image.colorspace_settings.name = 'Non-Color'
            return t
        nt.links.new(im('Diffuse', 0).outputs[0], b.inputs['Base Color'])
        n = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(im('nor_gl', 1).outputs[0], n.inputs[1]); nt.links.new(n.outputs[0], b.inputs['Normal'])
        nt.links.new(im('Rough', 1).outputs[0], b.inputs['Roughness'])
    return m


class Kit:
    """Collects bevelled primitives, then joins them into one mesh."""
    def __init__(s): s.o = []
    def _add(s, bm, m, bevel=0, seg=1, smooth=True):
        if bevel: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0) > .6], offset=bevel, segments=seg, affect='EDGES', clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new('p'); bm.to_mesh(me); bm.free()
        uv = me.uv_layers.new(name='UVMap'); 
        for p in me.polygons:
            n = p.normal; a = max(range(3), key=lambda i: abs(n[i])); u, v = [(1, 2), (0, 2), (0, 1)][a]
            for li in p.loop_indices: c = me.vertices[me.loops[li].vertex_index].co; uv.data[li].uv = (c[u], c[v])
            p.use_smooth = smooth and bevel == 0
        o = bpy.data.objects.new('p', me); bpy.context.scene.collection.objects.link(o); me.materials.append(m); s.o.append(o); return o
    def box(s, c, d, m, bevel=0, rot=(0, 0, 0)):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.transform(bm, matrix=Matrix.LocRotScale(Vector(c), Euler(rot), Vector(d)), verts=bm.verts)
        return s._add(bm, m, bevel, smooth=False)
    def cyl(s, a, b, r, m, n=12, r2=None, cap=True):
        a, b = Vector(a), Vector(b); bm = bmesh.new()
        bmesh.ops.create_cone(bm, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length, cap_ends=cap)
        q = (b - a).to_track_quat('Z', 'Y'); bmesh.ops.transform(bm, matrix=Matrix.LocRotScale((a + b) / 2, q, None), verts=bm.verts)
        o = s._add(bm, m)
        for p in o.data.polygons: p.use_smooth = len(p.vertices) == 4
        return o
    def poly(s, pts, depth, m, bevel=0, axis='X'):
        """extrude a (y, z) profile along X, centred"""
        bm = bmesh.new(); f = bm.faces.new([bm.verts.new((-depth / 2, y, z)) for y, z in pts])
        r = bmesh.ops.extrude_face_region(bm, geom=[f])
        bmesh.ops.translate(bm, verts=[v for v in r['geom'] if isinstance(v, bmesh.types.BMVert)], vec=(depth, 0, 0))
        return s._add(bm, m, bevel, smooth=False)
    def done(s, name):
        o = join(s.o, name); return o


def rifle():
    """KESTREL carbine: an original design, not based on a real product."""
    reset(); k = Kit(); st = mat('gun_steel', (.045, .048, .052), .38, .85); po = mat('gun_polymer', (.06, .062, .055), .72); ac = mat('gun_accent', (.55, .16, .03), .5); gl = mat('gun_glow', (.1, .02, .0), .3, 0, (1, .28, .05))
    k.poly([(.10, .035), (.10, .098), (-.20, .098), (-.225, .08), (-.225, .032), (-.03, .025)], .044, po, .005)       # receiver
    k.poly([(.03, .03), (.055, -.095), (.012, -.105), (-.022, .03)], .034, po, .007)                                  # grip
    k.poly([(-.06, .03), (-.092, -.135), (-.155, -.12), (-.125, .03)], .027, st, .004)                                 # magazine
    k.poly([(-.022, .03), (-.026, -.018), (-.062, -.016), (-.062, -.024), (-.018, -.027), (-.012, .03)], .010, st)     # trigger guard
    k.cyl((0, -.014, .028), (0, -.022, .0), .004, st, 6)
    k.poly([(.10, .092), (.33, .082), (.345, -.035), (.315, -.045), (.17, .030), (.10, .038)], .036, po, .007)         # stock
    k.box((0, .345, .022), (.040, .014, .125), st, .003)
    k.poly([(-.215, .094), (-.465, .088), (-.465, .046), (-.215, .036)], .048, po, .008)                                # handguard
    for y in np.arange(-.25, -.45, -.036):
        for x in (-1, 1): k.box((x * .0245, y, .067), (.003, .020, .014), st)
    k.cyl((0, -.46, .069), (0, -.62, .069), .0095, st, 12); k.cyl((0, -.60, .069), (0, -.665, .069), .0155, st, 12)
    k.box((0, -.15, .106), (.022, .44, .012), st, .002)
    for y in np.arange(.06, -.36, -.022): k.box((0, y, .114), (.024, .010, .005), st)
    k.box((0, -.05, .124), (.030, .075, .014), st, .002)                                                              # sight body
    k.cyl((0, -.018, .152), (0, -.082, .152), .021, st, 16, cap=False); k.cyl((0, -.05, .152), (0, -.052, .152), .019, gl, 16)
    k.box((.024, -.12, .078), (.004, .07, .022), st, .001); k.box((-.0235, -.02, .06), (.003, .05, .03), ac)
    k.cyl((.022, -.06, .085), (.040, -.06, .085), .006, st, 8)
    worn(k.done('rifle'), 3); export('rifle')


def worn(o, seed=3):
    """Gives plain gun materials a machined, scratched, handled surface instead of one flat colour."""
    R = np.random.default_rng(seed); n = 512
    from PIL import ImageDraw, ImageFilter
    def blot(r): a = Image.fromarray((R.random((n, n)) * 255).astype('u1')); a = np.tile(np.asarray(a), (3, 3)); a = np.asarray(Image.fromarray(a).filter(ImageFilter.GaussianBlur(r)), float)[n:2 * n, n:2 * n]; return (a - a.min()) / (np.ptp(a) + 1e-6)
    fine, mid, big = blot(.8), blot(6), blot(26); im = Image.new('L', (n, n)); d = ImageDraw.Draw(im)
    for _ in range(150): x, y, a, l = R.uniform(0, n), R.uniform(0, n), R.uniform(-.5, .5) + (0 if R.random() < .7 else 1.5), R.uniform(6, 90); d.line((x, y, x + math.cos(a) * l, y + math.sin(a) * l), fill=int(R.uniform(40, 200)), width=1)
    scr = np.asarray(im, float) / 255
    for uv in o.data.uv_layers[0].data: uv.uv *= 5.0
    for m in o.data.materials:
        b = m.node_tree.nodes['Principled BSDF']; rgb = np.array(b.inputs['Base Color'].default_value[:3]); ro = b.inputs['Roughness'].default_value
        if m.name.split('.')[0] in ('gun_glow',): continue
        metal = b.inputs['Metallic'].default_value > .3; srgb = np.clip(rgb, 0, 1) ** (1 / 2.2) * 255
        c = srgb * (.72 + .34 * mid + .22 * (fine - .5) + .18 * (big - .5))[..., None] + (scr * (70 if metal else 26))[..., None] * np.array([1, .98, .94]); r = np.clip(ro + .22 * (mid - .5) + .25 * (big - .5) - .25 * scr, .18, .95)
        p, q = f'{TMP}/{o.name}_{m.name}_c.jpg', f'{TMP}/{o.name}_{m.name}_r.jpg'; Image.fromarray(np.clip(c, 0, 255).astype('u1')).save(p, quality=90); Image.fromarray(np.dstack([np.ones_like(r) * 255, r * 255, np.full_like(r, 255 if metal else 0)]).astype('u1')).save(q, quality=90)
        nt = m.node_tree; t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(p); nt.links.new(t.outputs[0], b.inputs['Base Color'])
        g = nt.nodes.new('ShaderNodeTexImage'); g.image = bpy.data.images.load(q); g.image.colorspace_settings.name = 'Non-Color'; sp = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(g.outputs[0], sp.inputs[0]); nt.links.new(sp.outputs[1], b.inputs['Roughness'])


def smg():
    """BREAKER submachine gun: short, boxy, side-folding wire stock. Original design."""
    reset(); k = Kit(); st = mat('gun_steel', (.050, .052, .056), .40, .85); po = mat('gun_polymer', (.045, .047, .050), .75); ac = mat('gun_accent', (.05, .30, .34), .5); gl = mat('gun_glow', (.0, .05, .06), .4, 0, (.1, .9, 1.0))
    k.poly([(.085, .034), (.095, .060), (.085, .098), (-.215, .098), (-.235, .085), (-.235, .040), (-.05, .030)], .046, st, .006)
    k.poly([(.028, .034), (.048, -.092), (.004, -.100), (-.024, .032)], .034, po, .008); k.poly([(-.024, .032), (-.028, -.018), (-.064, -.016), (-.064, -.024), (-.020, -.027), (-.014, .032)], .010, st); k.cyl((0, -.018, .03), (0, -.025, .002), .004, st, 6)
    k.poly([(-.098, .036), (-.112, -.175), (-.152, -.170), (-.140, .036)], .026, st, .004)
    for z in (-.05, -.08, -.11, -.14): k.box((0, -.128, z), (.029, .030, .004), st)
    k.poly([(-.160, .040), (-.172, -.052), (-.206, -.050), (-.222, .040)], .030, po, .008)
    k.cyl((0, -.235, .070), (0, -.345, .070), .0085, st, 14); k.cyl((0, -.262, .070), (0, -.340, .070), .0165, st, 16); k.cyl((0, -.340, .070), (0, -.352, .070), .0125, st, 14)
    for i in range(6): a = i * math.pi / 3; k.cyl((.0165 * math.cos(a), -.275, .07 + .0165 * math.sin(a)), (.0165 * math.cos(a), -.325, .07 + .0165 * math.sin(a)), .0026, po, 6)
    for z in (.050, .086): k.cyl((0, .085, z), (0, .275, z - .012), .0052, st, 10)
    k.box((0, .280, .038), (.030, .012, .110), po, .004); k.box((0, -.07, .105), (.022, .27, .010), st, .002)
    for y in np.arange(.04, -.20, -.020): k.box((0, y, .1115), (.024, .009, .005), st)
    k.box((0, -.060, .120), (.028, .046, .014), st, .002); k.box((0, -.060, .140), (.036, .034, .034), st, .004); k.box((0, -.0775, .141), (.027, .002, .024), gl)
    k.box((.0240, -.11, .074), (.003, .060, .020), st, .001); k.box((-.0240, -.04, .066), (.003, .075, .020), ac); k.cyl((-.022, -.15, .088), (-.042, -.15, .088), .005, st, 8)
    o = k.done('smg'); worn(o, 5); export('smg')


def lmg():
    """ANCHOR light machine gun: heavy barrel, box magazine, carry handle and folded bipod. Original design."""
    reset(); k = Kit(); st = mat('gun_steel', (.052, .052, .050), .42, .85); po = mat('gun_polymer', (.070, .066, .050), .78); ac = mat('gun_accent', (.55, .16, .03), .5); gl = mat('gun_glow', (.1, .02, .0), .4, 0, (1.0, .25, .05))
    k.poly([(.115, .030), (.115, .105), (-.265, .110), (-.285, .092), (-.285, .036), (-.03, .024)], .058, st, .006)
    k.poly([(.032, .03), (.056, -.098), (.010, -.106), (-.024, .03)], .036, po, .008); k.poly([(-.024, .03), (-.028, -.020), (-.066, -.018), (-.066, -.026), (-.020, -.029), (-.014, .03)], .010, st); k.cyl((0, -.016, .028), (0, -.024, .0), .0045, st, 6)
    k.poly([(.115, .100), (.215, .096), (.350, .090), (.362, -.050), (.330, -.058), (.215, .010), (.115, .034)], .040, po, .010); k.box((0, .362, .018), (.044, .014, .140), st, .004)
    k.box((-.004, -.150, -.045), (.078, .135, .125), po, .012); k.box((-.004, -.150, .022), (.060, .110, .020), st, .004); k.box((-.0445, -.150, -.045), (.003, .080, .060), ac)
    k.poly([(-.285, .100), (-.500, .094), (-.500, .046), (-.285, .034)], .056, po, .009)
    for y in np.arange(-.31, -.49, -.034):
        for x in (-1, 1): k.box((x * .0285, y, .070), (.003, .018, .020), st)
    k.cyl((0, -.49, .072), (0, -.745, .072), .0125, st, 16); k.cyl((0, -.53, .072), (0, -.70, .072), .0165, st, 16); k.cyl((0, -.735, .072), (0, -.800, .072), .0195, st, 14)
    for y in np.arange(-.745, -.795, -.016): k.box((0, y, .072), (.042, .006, .010), st)
    for x in (-1, 1): k.cyl((x * .012, -.52, .046), (x * .020, -.295, .024), .0062, st, 8); k.box((x * .021, -.290, .022), (.018, .022, .010), po, .003)
    k.cyl((0, -.515, .046), (0, -.535, .046), .017, st, 12); k.box((0, -.10, .114), (.024, .34, .010), st, .002)
    for y in np.arange(.05, -.26, -.022): k.box((0, y, .1205), (.026, .010, .005), st)
    k.cyl((0, -.225, .118), (0, -.225, .165), .006, st, 8); k.cyl((0, -.300, .110), (0, -.300, .160), .006, st, 8); k.cyl((0, -.205, .168), (0, -.320, .163), .0125, po, 12)
    k.box((0, -.045, .132), (.032, .070, .016), st, .002); k.cyl((0, -.008, .162), (0, -.090, .162), .0235, st, 18, cap=False); k.cyl((0, -.050, .162), (0, -.052, .162), .0215, gl, 18)
    k.box((.030, -.14, .080), (.004, .085, .024), st, .001); k.cyl((.029, -.05, .090), (.052, -.05, .090), .0062, st, 8)
    o = k.done('lmg'); worn(o, 8); export('lmg')


def shotgun():
    """GANTRY pump gun: original design."""
    reset(); k = Kit(); st = mat('gun_steel', (.05, .05, .053), .34, .9); wd = mat('gun_wood', (.20, .085, .035), .5); ac = mat('gun_accent', (.55, .16, .03), .5)
    k.poly([(.08, .028), (.085, .085), (.05, .098), (-.17, .098), (-.18, .03), (-.02, .02)], .042, st, .006)
    k.poly([(.075, .082), (.14, .058), (.365, .052), (.375, -.075), (.35, -.082), (.16, .000), (.05, -.052), (.018, -.045), (.03, .03)], .036, wd, .010)
    k.box((0, .374, -.012), (.038, .012, .128), mat('rubber', (.02, .02, .02), .9), .003)
    k.poly([(-.022, .03), (-.026, -.018), (-.066, -.016), (-.066, -.024), (-.018, -.027), (-.012, .03)], .010, st); k.cyl((0, -.03, .03), (0, -.04, .0), .004, st, 6)
    k.cyl((0, -.17, .080), (0, -.68, .080), .0135, st, 14); k.cyl((0, -.17, .048), (0, -.60, .048), .0125, st, 12); k.cyl((0, -.595, .048), (0, -.615, .048), .0145, st, 12)
    k.cyl((0, -.28, .048), (0, -.45, .048), .0245, wd, 14)
    for y in np.arange(-.295, -.44, -.02): k.cyl((0, y, .048), (0, y - .007, .048), .0262, wd, 14)
    k.box((0, -.60, .064), (.010, .022, .04), st, .002); k.cyl((0, -.672, .093), (0, -.672, .102), .003, ac, 6)
    k.box((.0215, -.07, .072), (.003, .075, .026), mat('port', (.12, .12, .12), .25, 1))
    for i in range(4): k.cyl((-.028, .055 - i * .028, .035), (-.028, .055 - i * .028, .092), .0105, mat('shell', (.45, .05, .03), .5) if i == 0 else bpy.data.materials['shell'], 8)
    worn(k.done('shotgun'), 4); export('shotgun')


def container():
    reset(); k = Kit(); side = mat('container_side', (1, 1, 1), .6, 0, tex='container_side'); fr = mat('container_frame', (.16, .16, .16), .7)
    L, W, H = 6.06, 2.44, 2.59; o = k.box((0, 0, H / 2), (L - .10, W - .10, H - .12), side)
    for p in o.data.polygons:
        n = p.normal
        for li in p.loop_indices:
            c = o.data.vertices[o.data.loops[li].vertex_index].co
            o.data.uv_layers[0].data[li].uv = ((c.y / W + .5) * .95, c.z / H) if abs(n.x) > .5 else ((c.x / L + .5) * 2.4, (c.z / H) if abs(n.y) > .5 else c.y / W)
    for x in (-1, 1):
        for y in (-1, 1): k.box((x * (L / 2 - .08), y * (W / 2 - .08), H / 2), (.16, .16, H), fr, .015)
        for z in (.08, H - .06): k.box((x * (L / 2 - .06), 0, z), (.12, W - .1, .14), fr, .01)
    for y in (-1, 1):
        for z in (.08, H - .06): k.box((0, y * (W / 2 - .06), z), (L - .1, .12, .14), fr, .01)
    for y in (-.75, -.35, .35, .75): k.cyl((L / 2 - .02, y, .15), (L / 2 - .02, y, H - .15), .022, fr, 8)
    for y in (-.55, .55): k.box((L / 2 - .01, y, 1.05), (.04, .34, .05), fr)
    k.done('container'); shrink(1024); export('container', 85)


def tug():
    """Rescue tug NOUR-7."""
    reset(); k = Kit(); red = mat('hull_red', (.32, .035, .02), .5); blk = mat('hull_black', (.03, .032, .036), .6); wh = mat('cabin_white', (.62, .62, .58), .55)
    dk = mat('deck', (.12, .16, .14), .8); gl = mat('window_warm', (.3, .2, .08), .2, 0, (1, .62, .25)); yl = mat('rail', (.65, .42, .04), .55); rb = mat('rubber', (.02, .02, .02), .95)
    rows = []; N = 17
    for i in range(N):
        t = i / (N - 1); y = 6.5 - 13 * t; w = 2.15 * (1 - max(0, (t - .55) / .45) ** 2.2) * (.86 + .14 * min(1, t * 5)); sheer = 1.25 + 1.0 * max(0, t - .45) ** 1.6
        rows.append([(-w, y, sheer), (-w * .93, y, .25), (-w * .6, y + .25 * t, -.75), (0, y + .5 * t, -1.05), (w * .6, y + .25 * t, -.75), (w * .93, y, .25), (w, y, sheer)])
    def loft(c0, c1, m):
        bm = bmesh.new(); vs = [[bm.verts.new(p) for p in r[c0:c1 + 1]] for r in rows]
        for a, b in zip(vs, vs[1:]):
            for j in range(len(a) - 1):
                try: bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
                except ValueError: pass
        if c1 - c0 == 4: bm.faces.new(vs[0])
        o = k._add(bm, m)
        for p in o.data.polygons: p.use_smooth = True
    loft(1, 5, red); loft(0, 1, blk); loft(5, 6, blk)
    bm = bmesh.new(); vs = [(bm.verts.new((r[0][0] * .97, r[0][1], .85)), bm.verts.new((r[6][0] * .97, r[0][1], .85))) for r in rows]
    for a, b in zip(vs, vs[1:]): bm.faces.new((a[0], a[1], b[1], b[0]))
    k._add(bm, dk); k.box((0, 6.5, .75), (3.7, .08, 1.0), blk)
    for a, b in zip(rows, rows[1:]):
        for j in (0, 6): k.cyl(a[j], b[j], .07, rb, 6)
    k.box((0, -.6, 1.75), (2.7, 4.2, 1.8), wh, .08); k.box((0, -1.5, 3.35), (2.3, 2.2, 1.5), wh, .08); k.box((0, -1.5, 4.16), (2.6, 2.6, .12), red, .03)
    k.box((0, -1.5, 3.55), (2.36, 2.0, .55), gl); k.box((0, -1.5, 3.55), (2.0, 2.26, .55), gl)
    for y in (.6, -.4, -1.5): 
        for x in (-1, 1): k.cyl((x * 1.33, y, 1.95), (x * 1.38, y, 1.95), .2, gl, 14)
    k.cyl((0, .55, 2.6), (0, .7, 4.3), .34, red, 14); k.cyl((0, .7, 4.3), (0, .72, 4.55), .35, blk, 14)
    k.cyl((0, -1.2, 4.2), (0, -1.0, 6.4), .05, yl, 8); k.box((0, -1.05, 5.8), (1.3, .05, .05), yl); k.box((0, -2.5, 4.35), (.3, .2, .25), blk, .03); k.cyl((0, -2.62, 4.35), (0, -2.66, 4.35), .1, gl, 12)
    for x in (-1, 1):
        for i in range(2, 13):
            r = rows[i][0]; k.cyl((x * abs(r[0]) * .96, r[1], r[2]), (x * abs(r[0]) * .96, r[1], r[2] + .75), .022, yl, 5)
            q = rows[min(12, i + 1)][0]; k.cyl((x * abs(r[0]) * .96, r[1], r[2] + .75), (x * abs(q[0]) * .96, q[1], q[2] + .75), .022, yl, 5) if i < 12 else None
        for y in (4.8, 2.6, .4, -1.8): 
            r = min(rows, key=lambda r: abs(r[0][1] - y))[0]; k.cyl((x * (abs(r[0]) - .02), y, .75), (x * (abs(r[0]) + .2), y, .75), .34, rb, 14)
    k.cyl((-.5, 4.6, .85), (-.5, 4.6, 1.35), .13, blk, 10); k.cyl((.5, 4.6, .85), (.5, 4.6, 1.35), .13, blk, 10); k.cyl((-.6, 3.0, 1.25), (.6, 3.0, 1.25), .32, yl, 14)
    k.done('tug'); export('tug')


def skyline():
    reset(); k = Kit(); wh = mat('tower_white', (.55, .53, .5), .8); rd = mat('tower_red', (.36, .05, .03), .8); st = mat('dark_steel', (.05, .055, .06), .7); lamp = mat('lamp_glow', (1, .8, .5), .3, 0, (1, .78, .45))
    z = 0
    for i in range(6): k.cyl((0, 0, z), (0, 0, z + 3.4), 2.7 - i * .2, wh if i % 2 == 0 else rd, 20, 2.7 - (i + 1) * .2, cap=False); z += 3.4
    k.cyl((0, 0, z), (0, 0, z + .3), 2.3, st, 20); k.cyl((0, 0, z + .3), (0, 0, z + 2.2), .8, lamp, 12)
    for i in range(8): a = i * math.pi / 4; k.cyl((1.2 * math.cos(a), 1.2 * math.sin(a), z + .3), (1.2 * math.cos(a), 1.2 * math.sin(a), z + 2.3), .06, st, 5)
    k.cyl((0, 0, z + 2.3), (0, 0, z + 3.6), 1.5, rd, 16, .1)
    k.done('lighthouse'); export('lighthouse')
    reset(); k = Kit(); st = mat('crane_steel', (.10, .055, .03), .8)
    beam = lambda a, b, w=.45: k.cyl(a, b, w, st, 4)
    for x in (-6, 6):
        for y in (-5, 5): beam((x, y, 0), (x * .8, y * .75, 22), .5)
        beam((x, -5, 9), (x, 5, 9)); beam((x * .9, -4.4, 9), (x * .82, 4, 21), .22); beam((x * .8, -4, 22), (x * .8, 4, 22))
    for y in (-3, 3): beam((-26, y, 23), (16, y, 23), .5); beam((0, y * .4, 34), (-22, y, 23.4), .16); beam((0, y * .4, 34), (14, y, 23.4), .16); beam((-4.8, y, 22), (0, y * .4, 34), .35); beam((4.8, y, 22), (0, y * .4, 34), .35)
    for x in range(-26, 16, 3): beam((x, -3, 23), (x + 3, 3, 23), .14)
    k.box((-8, 0, 21.3), (3, 2.4, 2.4), st, .1); beam((-11, 0, 22), (-11, 0, 10), .05); k.box((-11, 0, 9.6), (6, 2.4, .5), st)
    k.done('crane'); export('crane')


if __name__ == '__main__':
    jobs = {n: (lambda n=n, a=a: scan(n, *a)) for n, a in SCANS.items()}
    jobs.update(warehouse=warehouse, apartments=apartments, rifle=rifle, shotgun=shotgun, smg=smg, lmg=lmg, container=container, tug=tug, skyline=skyline)
    for n in (ONLY or jobs):
        try: jobs[n]()
        except Exception as e:
            import traceback; traceback.print_exc(); print('FAIL', n, e)
