"""Genera las personas del juego con MPFB (MakeHuman para Blender), en estilo PS2.

    BLENDER_USER_RESOURCES=<carpeta con MPFB y sus "system assets"> \
        blender -b --python-exit-code 3 --python tools/people/build_people.py -- [modelos texturas [male] [female] [textures]]

Sin carpetas, escribe en assets/models/people y assets/textures/people. MPFB (GPL) solo es la
herramienta; sus recursos y lo que sale de ella son CC0. La persona se coloca hueso a hueso
sobre el esqueleto de assets/models/mixamo_base.glb, así que todas las animaciones y poses del
juego le sirven sin tocarlas. Un archivo por sexo, con una malla por prenda y peinado; las viste
y las tiñe scripts/character/person.gd.
"""
import json
import os
import struct
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
P = "mixamorig:"
# Triángulos de cada parte: un personaje entero queda en unos 3000.
TRIS = {"body": 2000, "clothes": 1500, "shoes": 260, "hair": 420}
TEX = {"skin": 256, "cloth": 256, "shoes": 64, "hair": 128, "eyes": 32}
# Ropa -> [prenda de hombre, prenda de mujer, zapatos].
OUTFITS = {
    "training": ("male_casualsuit04", "female_casualsuit01", "shoes06"),
    "sport": ("male_casualsuit06", "female_sportsuit01", "shoes05"),
    "street": ("male_casualsuit05", "male_casualsuit05", "shoes02"),
    "work": ("male_worksuit01", "male_worksuit01", "shoes03"),
    "suit": ("male_elegantsuit01", "male_elegantsuit01", "shoes04"),
}
# Qué se tiñe de cada prenda, en rectángulos [x0, y0, x1, y1] de su textura (0,0 arriba a la
# izquierda): `dye` sí, `keep` no aunque caiga dentro. `logo`: dibujos y etiquetas que se tapan.
SHIRT = {"dye": [(0, 0, 1, 0.43), (0.72, 0.56, 1, 0.88)], "keep": []}
CLOTH = {
    "male_casualsuit04": {"dye": [(0, 0, 1, 0.41)], "keep": [], "logo": [(0.47, 0.09, 0.64, 0.25), (0.49, 0.43, 0.585, 0.468)]},
    "female_casualsuit01": dict(SHIRT, logo=[(0.69, 0.13, 0.88, 0.31), (0.455, 0.432, 0.57, 0.48)]),
    "male_casualsuit06": dict(SHIRT, logo=[(0.17, 0.09, 0.32, 0.18), (0.41, 0.09, 0.65, 0.22), (0.71, 0.14, 0.76, 0.19), (0.455, 0.432, 0.57, 0.48)]),
    "female_sportsuit01": dict(SHIRT, logo=[]),
    "male_casualsuit05": {"dye": [(0, 0, 1, 1)], "logo": [(0.355, 0.555, 0.455, 0.615)], "keep": [
        (0, 0.55, 0.6, 1), (0.01, 0.12, 0.175, 0.22), (0.58, 0.01, 0.70, 0.31), (0.83, 0.25, 0.97, 0.56), (0.6, 0.55, 0.8, 0.63)]},
    "male_worksuit01": {"dye": [(0, 0, 1, 1)], "logo": [], "keep": [(0.32, 0.04, 0.68, 0.34), (0.03, 0.01, 0.28, 0.19)]},
    "male_elegantsuit01": {"dye": [(0, 0, 1, 1)], "logo": [], "keep": [
        (0.32, 0, 0.49, 0.18), (0.32, 0.10, 0.365, 0.47), (0.36, 0.31, 0.39, 0.38), (0.88, 0.38, 0.93, 0.47), (0.72, 0.46, 0.98, 0.72)]},
}
HAIR = ["short01", "short02", "short03", "short04", "afro01", "bob01", "ponytail01", "braid01"]
# Tono de piel -> texturas de las que sale (si son dos, a medias).
TONES = {"light": ["caucasian"], "medium": ["asian"], "tan": ["asian", "african"], "dark": ["african"]}
SHAPES = {
    "male": dict(gender=1.0, age=0.5, muscle=0.85, weight=0.5, proportions=0.75, height=0.55, cupsize=0.5, firmness=0.5,
                 race=dict(asian=0.45, caucasian=0.45, african=0.1)),
    "female": dict(gender=0.0, age=0.5, muscle=0.62, weight=0.45, proportions=0.75, height=0.6, cupsize=0.4, firmness=0.7,
                   race=dict(asian=0.45, caucasian=0.45, african=0.1)),
}


# Hueso -> cuánto ensancha la persona sobre el esqueleto, que es de mujer: [de lado, de fondo].
BUILD = {
    "female": {},
    "male": {"Spine2": (1.13, 1.04), "Spine1": (1.05, 0.95), "Spine": (0.97, 0.87), "Hips": (0.97, 0.92), "Neck": (1.12, 1.08),
             "Shoulder": (1.1, 1.1), "Arm": (1.16, 1.16), "ForeArm": (1.12, 1.12), "Hand": (1.05, 1.05), "Leg": (1.04, 1.04)},
}


def mpfb():
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.locationservice import LocationService
    return HumanService, LocationService.get_user_data()


# --- Leer lo que genera MPFB ---

def read(obj, rig):
    """Vértices en reposo (m), caras, UV y pesos de un objeto, sin esqueleto ni suavizado."""
    for mod in obj.modifiers:
        mod.show_viewport = False
    graph = bpy.context.evaluated_depsgraph_get()
    graph.update()
    shape = obj.evaluated_get(graph).to_mesh()
    place = np.array(obj.matrix_world)
    v = np.array([p.co[:] for p in shape.vertices])
    v = v @ place[:3, :3].T + place[:3, 3]
    bones = {b.name: i for i, b in enumerate(rig.data.bones)}
    w = np.zeros((len(v), len(bones)))
    for p in obj.data.vertices:
        for g in p.groups:
            name = obj.vertex_groups[g.group].name
            if name in bones:
                w[p.index, bones[name]] = g.weight
    total = w.sum(1, keepdims=True)
    w = np.where(total > 0, w / np.maximum(total, 1e-9), 0)
    # Lo que no tiene pesos (ojos, pelo suelto) va con la cabeza.
    w[total[:, 0] == 0, bones[P + "Head"]] = 1.0
    uv = shape.uv_layers.active.data
    faces = [(list(p.vertices), [tuple(uv[i].uv) for i in p.loop_indices]) for p in shape.polygons]
    return {"v": v, "f": faces, "w": w, "bones": list(bones)}


# --- Llevarla al esqueleto del juego ---

def between(a, b):
    return np.array(Vector(a).rotation_difference(Vector(b)).to_matrix())


def frame(y, x):
    y = y / np.linalg.norm(y)
    z = np.cross(x, y)
    z /= np.linalg.norm(z)
    return np.stack([np.cross(y, z), y, z], 1)


def joints(rig):
    m = rig.matrix_world
    heads = {b.name: np.array(m @ b.head_local) for b in rig.data.bones}
    tails = {b.name: np.array(m @ b.tail_local) for b in rig.data.bones}
    return heads, tails


AIM = {"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head"}
for _side in ("Left", "Right"):
    AIM.update({_side + "Shoulder": _side + "Arm", _side + "Arm": _side + "ForeArm", _side + "ForeArm": _side + "Hand",
                _side + "Hand": _side + "HandMiddle1", _side + "UpLeg": _side + "Leg", _side + "Leg": _side + "Foot", _side + "Foot": _side + "ToeBase"})
    for _finger in ("Thumb", "Index", "Middle", "Ring", "Pinky"):
        for _i in (1, 2):
            AIM["%sHand%s%d" % (_side, _finger, _i)] = "%sHand%s%d" % (_side, _finger, _i + 1)


def fit(source, target, build):
    """Hueso -> (matriz, origen de partida, origen de llegada)."""
    sh, st = joints(source)
    th, _ = joints(target)
    trunk = np.mean([th[P + b][1] - sh[P + b][1] for b in ("Hips", "Spine", "Spine1", "Spine2")])
    moves = {}
    turns = {}
    for bone in source.data.bones:
        name = bone.name
        short = name[len(P):]
        aim = AIM.get(short)
        way = (sh[P + aim] if aim else st[name]) - sh[name]
        length = np.linalg.norm(way)
        goal = None
        if aim and P + aim in th:
            goal = th[P + aim] - th[name]
        if short in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"):
            # Los dos están de pie y derechos: el tronco no se gira.
            turn = np.eye(3)
        elif short.endswith("Hand"):
            side = short[:-4]
            across = lambda h: h[P + side + "HandPinky1"] - h[P + side + "HandIndex1"]
            turn = frame(goal, across(th)) @ frame(way, across(sh)).T
        elif goal is not None:
            before = turns[bone.parent.name]
            turn = between(before @ way, goal) @ before
        else:
            turn = turns[bone.parent.name]
        turns[name] = turn
        stretch = np.linalg.norm(goal) / length if goal is not None else 1.0
        if short in ("Hips", "Head"):
            stretch = 1.0
        stretch = min(max(stretch, 0.75), 1.3)
        axis = (way / length)[:, None]
        wide, deep = build.get(short.replace("Left", "").replace("Right", ""), (1.0, 1.0))
        if short in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"):
            scale = np.diag([wide, deep, 1.0])
        else:
            scale = np.eye(3) * wide
        scale = scale @ (np.eye(3) - axis @ axis.T) + stretch * (axis @ axis.T)
        at = th[name].copy()
        if short in ("Hips", "Spine", "Spine1", "Spine2"):
            # Cada columna se curva a su manera: seguirla dejaría escalones en el pecho.
            at[1] = sh[name][1] + trunk
        moves[name] = (turn @ scale, sh[name], at)
    return moves


def bind(rig, path):
    """Deja el esqueleto en su pose de enlace: el importador lo trae ladeado con la cadera."""
    raw = open(path, "rb").read()
    size = struct.unpack("<I", raw[12:16])[0]
    doc = json.loads(raw[20:20 + size])
    skin = doc["skins"][0]
    access = doc["accessors"][skin["inverseBindMatrices"]]
    start = doc["bufferViews"][access["bufferView"]].get("byteOffset", 0) + access.get("byteOffset", 0)
    inverse = np.frombuffer(raw[28 + size:], "<f4", access["count"] * 16, start).reshape(-1, 4, 4).transpose(0, 2, 1)
    up = np.array([[1.0, 0, 0, 0], [0, 0, -1.0, 0], [0, 1.0, 0, 0], [0, 0, 0, 1.0]])
    into = np.linalg.inv(np.array(rig.matrix_world)) @ up
    goals = {doc["nodes"][node]["name"]: into @ np.linalg.inv(inverse[i]) for i, node in enumerate(skin["joints"])}
    rig.animation_data_clear()
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    # De padres a hijos, que es como están guardados.
    for bone in rig.data.bones:
        loc, rot, _ = Matrix(goals[bone.name]).decompose()
        rig.pose.bones[bone.name].matrix = Matrix.LocRotScale(loc, rot, Vector((1, 1, 1)))
        bpy.context.view_layer.update()
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def soften(part, heads):
    """Reparte el tronco entre sus vértebras según la altura, sin saltos: si no, una barriga o
    un pecho más anchos harían un escalón."""
    chain = [P + b for b in ("Hips", "Spine", "Spine1", "Spine2", "Neck")]
    middle = [(heads[a][2] + heads[b][2]) / 2 for a, b in zip(chain, chain[1:])]
    own = [part["bones"].index(b) for b in chain[:4]]
    share = part["w"][:, own].sum(1)
    for i, bone in enumerate(own):
        part["w"][:, bone] = share * np.interp(part["v"][:, 2], middle, np.eye(4)[i])


def pose(part, moves):
    v = part["v"]
    out = np.zeros_like(v)
    for i, name in enumerate(part["bones"]):
        w = part["w"][:, i:i + 1]
        if w.any():
            m, a, b = moves[name]
            out += w * ((v - a) @ m.T + b)
    part["v"] = out


def ground(parts, sole, ankle):
    """Ajusta lo que va del tobillo al suelo para que esa suela lo pise justo."""
    for v in (p["v"] for p in parts):
        low = v[:, 2] < ankle
        v[low, 2] = ankle - (ankle - v[low, 2]) * ankle / (ankle - sole)


# --- Bajar polígonos ---

def make(name, part):
    faces = part["f"]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in part["v"]], [], [f[0] for f in faces])
    layer = mesh.uv_layers.new(name="UVMap")
    flat = [uv for f in faces for uv in f[1]]
    for i, uv in enumerate(flat):
        layer.data[i].uv = uv
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for i, bone in enumerate(part["bones"]):
        group = obj.vertex_groups.new(name=bone)
        for j in np.nonzero(part["w"][:, i] > 0.01)[0]:
            group.add([int(j)], float(part["w"][j, i]), "REPLACE")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def reduce(obj, limit):
    count = tris(obj)
    if count > limit:
        mod = obj.modifiers.new("menos", "DECIMATE")
        mod.ratio = limit / count
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in obj.data.polygons:
        p.use_smooth = True


def outward(part):
    v = part["v"]
    normals = np.zeros_like(v)
    for f, _ in part["f"]:
        n = np.cross(v[f[1]] - v[f[0]], v[f[-1]] - v[f[0]])
        normals[f] += n
    return normals / np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)


def tuck(part, covers, bare=()):
    """Caras que se ven bajo esas prendas; las del borde se meten un poco, que no asomen.
    `bare`: huesos que siempre van vestidos."""
    trees = [BVHTree.FromPolygons([tuple(p) for p in c["v"]], [f[0] for f in c["f"]]) for c in covers]
    dressed = [i for i, b in enumerate(part["bones"]) if b.endswith(bare)] if bare else []
    v = part["v"]
    normals = outward(part)
    never = part["w"][:, dressed].sum(1) > 0.5
    under = np.zeros(len(v), bool)
    for i in np.nonzero(~never)[0]:
        at, way = Vector(v[i]), Vector(normals[i])
        under[i] = any(t.ray_cast(at - way * 0.012, way, 0.07)[0] is not None for t in trees)
    covered = never | under
    inner = dict(part, v=v - normals * under[:, None] * 0.008)
    inner["f"] = [f for f in part["f"] if not all(covered[j] for j in f[0])]
    return inner


# --- Texturas ---

def small(path, size):
    """La imagen a ese tamaño, con las filas de arriba abajo, sin que el fondo manche los bordes."""
    image = bpy.data.images.load(path)
    w, h = image.size
    px = np.array(image.pixels[:]).reshape(h, w, 4)[::-1]
    bpy.data.images.remove(image)
    rows, cols = np.arange(h) * size // h, np.arange(w) * size // w
    cell = (rows[:, None] * size + cols[None, :]).ravel()
    alpha = px[..., 3].ravel()
    total = np.bincount(cell, minlength=size * size)
    cover = np.bincount(cell, alpha, size * size)
    out = np.zeros((size * size, 4))
    for c in range(3):
        out[:, c] = np.bincount(cell, px[..., c].ravel() * alpha, size * size) / np.maximum(cover, 1e-6)
    out[:, 3] = cover / np.maximum(total, 1)
    out = out.reshape(size, size, 4)
    known = out[..., 3] > 0.05
    for _ in range(8):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            near = np.roll(known, step, axis) & ~known
            out[near, :3] = np.roll(out[..., :3], step, axis)[near]
            known |= near
    return out


def write(folder, name, px, alpha=False):
    """Pocos colores (5 bits), como las de entonces."""
    size = len(px)
    px = px.copy()
    px[..., :3] = np.round(np.clip(px[..., :3], 0, 1) * 31) / 31
    px[..., 3] = (px[..., 3] > 0.45) if alpha else 1.0
    image = bpy.data.images.new(name, size, size, alpha=alpha)
    image.pixels = px[::-1].ravel().tolist()
    image.filepath_raw = os.path.join(folder, name + ".png")
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


def inside(rects, x, y):
    hit = np.zeros(np.shape(x), bool)
    for x0, y0, x1, y1 in rects:
        hit |= (x >= x0) & (x < x1) & (y >= y0) & (y < y1)
    return hit


def dyed(suit, x, y):
    return inside(CLOTH[suit]["dye"], x, y) & ~inside(CLOTH[suit]["keep"], x, y)


def gray(px, level=0.74):
    """En gris y con su tono medio en `level`: al multiplicarla por un color, sale ese color."""
    light = px[..., :3] @ np.array([0.30, 0.59, 0.11])
    # El fondo negro de algunas no cuenta.
    middle = np.median(light[(px[..., 3] > 0.5) & (light > 0.03)])
    return np.clip(light / middle * level, 0.0, 1.0)


def paint_cloth(folder, suit, path):
    px = small(path, TEX["cloth"])
    size = len(px)
    y, x = (np.mgrid[0:size, 0:size] + 0.5) / size
    mask = dyed(suit, x, y)
    for x0, y0, x1, y1 in CLOTH[suit]["logo"]:
        spot = inside([(x0, y0, x1, y1)], x, y)
        around = inside([(x0 - 0.03, y0 - 0.03, x1 + 0.03, y1 + 0.03)], x, y) & ~spot & (dyed(suit, x, y) == dyed(suit, (x0 + x1) / 2, (y0 + y1) / 2))
        px[spot, :3] = np.median(px[around, :3], axis=0)
    # Los ribetes de otro color quedan claros, y el resto en gris para teñirlo.
    trim = mask & (px[..., 0] - px[..., 2] > 0.25)
    only = px.copy()
    only[~mask, 3] = 0
    light = gray(only)
    light[trim] = 1.0
    px[mask, :3] = light[mask][:, None]
    write(folder, "cloth_" + suit, px)


def plain_skin(px):
    """El tronco y las piernas van siempre vestidos: solo queda su color."""
    size = len(px)
    y, x = (np.mgrid[0:size, 0:size] + 0.5) / size
    soft = px.copy()
    for _ in range(3):
        for axis in (0, 1):
            soft = sum(np.roll(soft, k, axis) for k in range(-12, 13)) / 25
    zone = inside([(0, 0, 0.64, 0.81)], x, y)
    px[zone] = soft[zone]
    return px


def diffuse(folder):
    names = sorted(n for n in os.listdir(folder) if n.endswith(".png"))
    return os.path.join(folder, next(n for n in names if "diffuse" in n))


def textures(data, folder):
    for suit in CLOTH:
        paint_cloth(folder, suit, diffuse(os.path.join(data, "clothes", suit)))
    for shoes in {o[2] for o in OUTFITS.values()}:
        write(folder, "cloth_" + shoes, small(diffuse(os.path.join(data, "clothes", shoes)), TEX["shoes"]))
    for hair in HAIR:
        px = small(diffuse(os.path.join(data, "hair", hair)), TEX["hair"])
        px[..., :3] = gray(px, 0.6)[..., None]
        write(folder, "hair_" + hair, px, True)
    for sex in SHAPES:
        for tone, races in TONES.items():
            faces = [small(diffuse(os.path.join(data, "skins", "young_%s_%s" % (race, sex))), TEX["skin"]) for race in races]
            write(folder, "skin_%s_%s" % (sex, tone), plain_skin(sum(faces) / len(faces)))
    write(folder, "eyes", small(os.path.join(data, "eyes/materials/brown_eye.png"), TEX["eyes"]))


# --- Juntarlo ---

def slot(obj, suit=None):
    """Lo que se tiñe va en su propia superficie («Dye»); lo demás, en «Plain»."""
    for name in ("Plain", "Dye"):
        obj.data.materials.append(bpy.data.materials.get(name) or bpy.data.materials.new(name))
    uv = obj.data.uv_layers.active.data
    for p in obj.data.polygons:
        middle = np.mean([uv[i].uv[:] for i in p.loop_indices], axis=0)
        p.material_index = int(suit is not None and bool(dyed(suit, middle[0], 1 - middle[1])))


def save(objects, rig, path):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.parent = rig
        obj.matrix_parent_inverse = rig.matrix_world.inverted()
        obj.modifiers.new("Armature", "ARMATURE").object = rig
        obj.select_set(True)
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_animations=False,
                              export_yup=True, export_influence_nb=4, export_all_influences=False, export_def_bones=False)
    print("LISTO", os.path.basename(path), {o.name: tris(o) for o in objects})


def build(sex, models):
    bpy.ops.wm.read_homefile(use_empty=True, use_factory_startup=False)
    human, data = mpfb()
    basemesh = human.create_human(macro_detail_dict=SHAPES[sex])
    rig = human.add_builtin_rig(basemesh, "mixamo")
    opts = dict(subdiv_levels=0, material_type="NONE", import_subrig=False)
    asset = lambda kind, name, ext="mhclo": os.path.join(data, kind, name, name + "." + ext)
    proxy = {"male": "male1591", "female": "female1605"}[sex]
    load = lambda path, kind: read(human.add_mhclo_asset(path, basemesh, kind, **opts), rig)
    body = load(asset("proxymeshes", proxy, "proxy"), "Proxymeshes")
    eyes = load(asset("eyes", "low-poly"), "Eyes")
    suits = {n: o[0 if sex == "male" else 1] for n, o in OUTFITS.items()}
    clothes = {n: load(asset("clothes", s), "Clothes") for n, s in suits.items()}
    shoes = {n: load(asset("clothes", o[2]), "Clothes") for n, o in OUTFITS.items()}
    hair = {n: load(asset("hair", n), "Hair") for n in HAIR}

    before = set(bpy.data.objects)
    model = os.path.join(ROOT, "assets/models/mixamo_base.glb")
    bpy.ops.import_scene.gltf(filepath=model)
    target = next(o for o in set(bpy.data.objects) - before if o.type == "ARMATURE")
    bind(target, model)
    for part in [body, *clothes.values()]:
        soften(part, joints(rig)[0])
    moves = fit(rig, target, BUILD[sex])
    bare = ("UpLeg", "Leg", "Foot", "ToeBase", "Toe_End")
    bodies = {n: tuck(body, [clothes[n], shoes[n]], bare) for n in OUTFITS}
    shoes = {n: tuck(shoes[n], [clothes[n]]) for n in OUTFITS}
    for part in clothes.values():
        # Holgada: con tan pocos polígonos, la piel la atravesaría.
        part["v"] = part["v"] + outward(part) * 0.005
    for part in [eyes, *bodies.values(), *clothes.values(), *shoes.values(), *hair.values()]:
        pose(part, moves)
    ankle = float(joints(target)[0][P + "LeftFoot"][2])
    for n in OUTFITS:
        ground([clothes[n], shoes[n]], float(shoes[n]["v"][:, 2].min()), ankle)
    # Con tan pocos polígonos, el cráneo asomaría entre el pelo.
    crown = joints(target)[0][P + "Head"] + np.array([0, 0, 0.08])
    for part in hair.values():
        part["v"] = crown + (part["v"] - crown) * 1.045
    for obj in list(bpy.data.objects):
        if obj is not target:
            bpy.data.objects.remove(obj)

    objects = []

    def add(name, part, limit, suit=None):
        obj = make(name, part)
        if limit:
            reduce(obj, limit)
        slot(obj, suit)
        objects.append(obj)
    for n in OUTFITS:
        add("Body_" + n, bodies[n], TRIS["body"])
        add("Clothes_" + n, clothes[n], TRIS["clothes"], suit=suits[n])
        add("Shoes_" + n, shoes[n], TRIS["shoes"])
    add("Eyes", eyes, 0)
    for n, part in hair.items():
        add("Hair_" + n, part, TRIS["hair"])
    save(objects, target, os.path.join(models, sex + ".glb"))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    models = args[0] if args else os.path.join(ROOT, "assets/models/people")
    images = args[1] if len(args) > 1 else os.path.join(ROOT, "assets/textures/people")
    for folder in (models, images):
        os.makedirs(folder, exist_ok=True)
    # Se puede pedir solo una parte: cada una puede ir en su propio Blender, a la vez.
    for each in args[2:] or [*SHAPES, "textures"]:
        if each == "textures":
            textures(mpfb()[1], images)
        else:
            build(each, models)
