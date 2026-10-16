"""The Descent's armour and arms in Blender (13 October 2026): the plate, mail, tabards and
weapons of the Black Fortress's soldiers and the Ancient City's revenants, built round a
generated humanoid skeleton ([humanoid_kit.Rig]) like the rest of a humanoid creature.

Plate is laid as shells of clay over the body (a helm round the head, a cuirass round the chest
with a keel down its front and lames below, pauldrons in overlapping rings, cops at the elbows and
knees, gauntlets, greaves and sabatons), each a closed form of its own so its edges stay its own.
Weapons are made in the right fist, as gripped in the skeleton's resting pose.
"""

import math

import numpy as np
from mathutils import Vector

import descent_kit as kit
import humanoid_kit as hk

UP = Vector((0.0, 0.0, 1.0))

## How metal plate is: half, so it is not black where no highlight falls; see [finish_plate].
METAL = 0.5


def _shell(name, build, voxel=0.004, hollow=None):
    clay = kit.Clay(name)
    build(clay)
    if hollow is not None:
        hollow(clay)
    return clay.to_mesh(name, voxel=voxel, smooth=3)


def great_helm(rig, centre, crest=False):
    """A great helm closed round the head: a flat-sided drum tapering a little to a domed crown,
    a keel up its front, an eye slit across it and breaths punched below; a crest of plume on top
    when [crest]."""
    s = rig.scale
    ahead = rig.forward()
    across = ahead.cross(UP).normalized()

    def build(clay):
        clay.stroke([(centre - UP * 0.1 * s, 0.112 * s), (centre + UP * 0.03 * s, 0.118 * s), (centre + UP * 0.08 * s, 0.11 * s)], sides=24)
        clay.ellipsoid(centre + UP * 0.085 * s, (0.108 * s, 0.112 * s, 0.065 * s))
        clay.stroke([(centre + ahead * 0.112 * s - UP * 0.1 * s, 0.012 * s), (centre + ahead * 0.118 * s + UP * 0.1 * s, 0.01 * s)])
        # The slit, and the breaths.
        clay.ellipsoid(centre + ahead * 0.12 * s + UP * 0.02 * s, (0.075 * s, 0.03 * s, 0.009 * s), negative=True)
        for row in range(2):
            for column in range(4):
                at = centre + ahead * 0.118 * s + across * (column - 1.5) * 0.022 * s - UP * (0.035 + row * 0.022) * s
                clay.ball(at, 0.005 * s, negative=True)
        clay.ellipsoid(centre - UP * 0.01 * s, (0.095 * s, 0.1 * s, 0.13 * s), negative=True)

    helm = _shell("Helm", build, voxel=0.0035 * s)
    plume = None
    if crest:
        top = centre + UP * 0.14 * s
        clay = kit.Clay("Plume")
        clay.stroke([(top, 0.02 * s), (top - ahead * 0.06 * s + UP * 0.05 * s, 0.03 * s), (top - ahead * 0.2 * s + UP * 0.02 * s, 0.035 * s), (top - ahead * 0.33 * s - UP * 0.1 * s, 0.02 * s)])
        plume = clay.to_mesh("Plume", voxel=0.004 * s, smooth=3)
    return helm, plume


def cuirass(rig, keel=True):
    """A breastplate and backplate as one shell over the chest, a keel down the front, and below
    it lames of plate over the belly in overlapping rings."""
    s = rig.scale
    ahead = rig.forward()
    chest = rig.along("Spine01", "Spine", 0.55)

    def build(clay):
        clay.ellipsoid(chest + ahead * 0.012 * s, (0.17 * s, 0.13 * s, 0.17 * s))
        clay.ellipsoid(chest + ahead * 0.05 * s - UP * 0.02 * s, (0.15 * s, 0.1 * s, 0.14 * s))
        if keel:
            clay.stroke([(chest + ahead * 0.14 * s - UP * 0.14 * s, 0.012 * s), (chest + ahead * 0.15 * s + UP * 0.02 * s, 0.014 * s), (chest + ahead * 0.11 * s + UP * 0.14 * s, 0.01 * s)])
        for index in range(4):
            at = rig.along("Hips", "Spine01", 0.95 - index * 0.2)
            clay.ellipsoid(at + ahead * 0.02 * s, ((0.155 + 0.004 * index) * s, (0.12 + 0.004 * index) * s, 0.045 * s))

    def hollow(clay):
        clay.ellipsoid(chest, (0.145 * s, 0.105 * s, 0.2 * s), negative=True)
        clay.ellipsoid(rig.along("Hips", "Spine01", 0.5), (0.13 * s, 0.095 * s, 0.2 * s), negative=True)
        for side in ("Left", "Right"):
            clay.ball(rig.j(f"{side}Arm"), 0.07 * s, negative=True)
        clay.ball(rig.j("neck") + UP * 0.03 * s, 0.075 * s, negative=True)

    return _shell("Cuirass", build, voxel=0.004 * s, hollow=hollow)


def pauldrons(rig):
    """Shoulder plates in three overlapping rings, each wider and lower than the last."""
    s = rig.scale
    made = []
    for side in ("Left", "Right"):
        shoulder = rig.j(f"{side}Arm")
        outward = (shoulder - rig.j("Spine")).normalized()

        def build(clay, shoulder=shoulder, outward=outward):
            for ring in range(3):
                at = shoulder + outward * (0.015 + ring * 0.025) * s + UP * (0.03 - ring * 0.035) * s
                clay.ellipsoid(at, ((0.085 + ring * 0.006) * s, (0.09 + ring * 0.006) * s, 0.05 * s))

        def hollow(clay, shoulder=shoulder, outward=outward):
            clay.ellipsoid(shoulder + outward * 0.02 * s - UP * 0.02 * s, (0.075 * s, 0.08 * s, 0.07 * s), negative=True)

        made.append(_shell(f"Pauldron{side}", build, voxel=0.0035 * s, hollow=hollow))
    return made


def limb_plates(rig):
    """Vambraces and gauntlets on the arms, cuisses and greaves on the legs, cops at the elbows
    and knees, sabatons over the feet."""
    s = rig.scale
    made = []
    for side in ("Left", "Right"):
        shoulder, elbow, wrist = rig.j(f"{side}Arm"), rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand")
        hip, knee, ankle = rig.j(f"{side}UpLeg"), rig.j(f"{side}Leg"), rig.j(f"{side}Foot")
        tip = rig.hand_tip(side)

        def build(clay):
            clay.stroke([(shoulder.lerp(elbow, 0.25), 0.05 * s), (elbow.lerp(shoulder, 0.08), 0.044 * s)])
            clay.ball(elbow, 0.05 * s)
            clay.stroke([(elbow.lerp(wrist, 0.1), 0.044 * s), (elbow.lerp(wrist, 0.8), 0.038 * s), (wrist, 0.048 * s)])
            clay.stroke([(wrist, 0.036 * s), (wrist.lerp(tip, 0.6), 0.04 * s), (tip, 0.03 * s)])
            clay.stroke([(hip.lerp(knee, 0.15), 0.09 * s), (knee.lerp(hip, 0.1), 0.062 * s)])
            clay.ball(knee, 0.064 * s)
            clay.ellipsoid(knee + rig.forward() * 0.03 * s, (0.05 * s, 0.03 * s, 0.06 * s))
            clay.stroke([(knee.lerp(ankle, 0.1), 0.064 * s), (knee.lerp(ankle, 0.4), 0.068 * s), (ankle, 0.048 * s)])
            ball, toe = rig.j(f"{side}ToeBase"), rig.toe_tip(side, 0.09)
            heel = ankle - (ball - ankle).normalized() * 0.04 * s
            heel.z = 0.045 * s
            clay.stroke([(heel, 0.05 * s), (ankle.lerp(ball, 0.5), 0.05 * s), (ball, 0.044 * s), (toe, 0.03 * s)])

        made.append(_shell(f"Limbs{side}", build, voxel=0.004 * s))
    return made


def mail_skirt(rig, hem=0.48):
    """A skirt of mail from under the cuirass to above the knees."""
    s = rig.scale
    ahead = rig.forward()
    waist = rig.along("Hips", "Spine02", 0.3)
    rings = []
    for step in range(6):
        t = step / 5.0
        z = waist.z + (hem * s - waist.z) * t
        middle = hk.spine_at(rig, z)
        rings.append((Vector((middle.x, middle.y, z)) + ahead * 0.01 * s, (0.165 + 0.04 * t) * s, (0.125 + 0.03 * t) * s))
    openings = [(2, 5, 0.0, 0.0), (2, 5, math.atan2(ahead.y, ahead.x), 0.18), (2, 5, math.atan2(-ahead.y, -ahead.x), 0.18)]
    return hk.garment("Mail", rings, columns=60, thickness=0.007 * s, openings=openings[1:], folds=(14, 0.006 * s), hem_tears=0.0, seed=3)


def tabard(rig, length=0.62, width=0.34):
    """A tabard: a panel of cloth before and behind, from the shoulders to below the waist."""
    s = rig.scale
    ahead = rig.forward()
    top = rig.along("Spine", "neck", 0.3)
    panels = []
    for index, direction in enumerate((ahead, -ahead)):
        start = top + direction * 0.11 * s
        end = start + direction * 0.05 * s - UP * length * s
        panels.append(hk.cloth_strip(f"Tabard{index}", start, end, width * s, direction, thickness=0.006 * s, segments=16, sway=0.04 * s))
    return panels


# --- Arms ------------------------------------------------------------------------------------


def fist(rig, side="Right"):
    wrist, tip = rig.j(f"{side}Hand"), rig.hand_tip(side)
    return wrist.lerp(tip, 0.55)


def grip_axis(rig, side="Right", lean=0.75):
    """Which way a haft runs through the fist at rest: forward, and up by [lean]."""
    ahead = rig.forward()
    return (ahead + UP * lean).normalized()


def spear(rig, length=2.1):
    s = rig.scale
    at = fist(rig)
    axis = grip_axis(rig, lean=1.6)
    butt = at - axis * 0.55 * s
    head_base = at + axis * (length - 0.55) * s
    shaft = kit.cone_mesh("Shaft", butt, head_base + axis * 0.02 * s, 0.017 * s, 10, Vector(), 2)
    blade = kit.cone_mesh("Spearhead", head_base, head_base + axis * 0.28 * s, 0.045 * s, 4, Vector(), 6)
    p = kit.points(blade)
    across = rig.forward().cross(UP).normalized()
    flat = np.array(across)
    offset = p - np.array(head_base)
    p -= np.outer(offset @ flat, flat) * 0.0
    kit.set_points(blade, p)
    socket = kit.cone_mesh("Socket", head_base - axis * 0.06 * s, head_base + axis * 0.03 * s, 0.025 * s, 10, Vector(), 2)
    return [(shaft, (0.24, 0.16, 0.09), 0.7, 0.0), (blade, (0.7, 0.7, 0.72), 0.25, 1.0), (socket, (0.4, 0.4, 0.42), 0.4, 1.0)]


def tower_shield(rig, emblem=True):
    """A tall shield strapped along the left forearm, curved round the bearer, facing out."""
    s = rig.scale
    elbow, wrist = rig.j("LeftForeArm"), rig.j("LeftHand")
    middle = elbow.lerp(wrist, 0.5)
    outward = (middle - rig.j("Spine"))
    outward.z = 0.0
    outward = (outward.normalized() + rig.forward() * 0.35).normalized()
    centre = middle + outward * 0.09 * s + UP * 0.05 * s
    face = outward
    side = face.cross(UP).normalized()
    import bmesh
    import bpy

    bm = bmesh.new()
    rows, columns = 14, 10
    grid = []
    for row in range(rows + 1):
        t = row / rows
        z = (t - 0.5) * 0.82 * s
        line = []
        for column in range(columns + 1):
            u = column / columns - 0.5
            curve = -abs(u) ** 2.0 * 0.22 * s
            taper = 1.0 - max(0.0, -z / s - 0.3) * 0.35
            point = centre + side * u * 0.46 * s * taper + UP * z + face * curve
            line.append(bm.verts.new(point))
        grid.append(line)
    for a, b in zip(grid, grid[1:]):
        for column in range(columns):
            bm.faces.new([a[column], a[column + 1], b[column + 1], b[column]])
    mesh = bpy.data.meshes.new("TowerShield")
    bm.to_mesh(mesh)
    bm.free()
    board = kit.mesh_object("TowerShield", mesh)
    solid = board.modifiers.new("Thickness", "SOLIDIFY")
    solid.thickness = 0.03 * s
    bevel = board.modifiers.new("Rim", "BEVEL")
    bevel.width = 0.008 * s
    bevel.segments = 2
    smooth = board.modifiers.new("Smooth", "SUBSURF")
    smooth.levels = 1
    kit.apply_modifiers(board)
    for polygon in board.data.polygons:
        polygon.use_smooth = True
    return board, centre, face, side


def crossbow(rig):
    """A crossbow held out in the right fist, its prod across the front, its string drawn."""
    s = rig.scale
    at = fist(rig)
    ahead = rig.forward()
    across = ahead.cross(UP).normalized()
    stock_back = at - ahead * 0.22 * s + UP * 0.02 * s
    stock_front = at + ahead * 0.42 * s
    stock = kit.cone_mesh("Stock", stock_back, stock_front, 0.028 * s, 6, Vector(), 3)
    prod_centre = stock_front - ahead * 0.04 * s
    parts = [(stock, (0.22, 0.14, 0.08), 0.65, 0.0)]
    for side_sign in (-1.0, 1.0):
        limb_end = prod_centre + across * side_sign * 0.3 * s - ahead * 0.08 * s
        limb = kit.cone_mesh("Prod", prod_centre, limb_end, 0.016 * s, 6, -ahead * 0.02 * s, 4)
        parts.append((limb, (0.35, 0.34, 0.36), 0.35, 1.0))
        string = kit.cone_mesh("String", limb_end, at + across * side_sign * 0.01 * s, 0.003 * s, 4, Vector(), 2)
        parts.append((string, (0.6, 0.55, 0.45), 0.8, 0.0))
    bolt = kit.cone_mesh("Bolt", at + ahead * 0.02 * s + UP * 0.03 * s, stock_front + ahead * 0.05 * s + UP * 0.03 * s, 0.006 * s, 6, Vector(), 2)
    parts.append((bolt, (0.3, 0.22, 0.14), 0.7, 0.0))
    return parts


def maul(rig, length=1.15):
    s = rig.scale
    at = fist(rig)
    axis = grip_axis(rig, lean=1.3)
    butt = at - axis * 0.25 * s
    head = at + axis * (length - 0.25) * s
    haft = kit.cone_mesh("Haft", butt, head, 0.022 * s, 10, Vector(), 2)
    across = rig.forward().cross(UP).normalized()
    clay = kit.Clay("MaulHead")
    clay.stroke([(head - across * 0.13 * s, 0.07 * s), (head + across * 0.13 * s, 0.07 * s)], sides=8)
    for sign in (-1.0, 1.0):
        clay.ellipsoid(head + across * sign * 0.15 * s, (0.03 * s, 0.08 * s, 0.08 * s))
    block = clay.to_mesh("MaulHead", voxel=0.004 * s, smooth=1)
    return [(haft, (0.17, 0.11, 0.07), 0.7, 0.0), (block, (0.22, 0.22, 0.25), 0.35, 1.0)]


def halberd(rig, length=2.0):
    s = rig.scale
    at = fist(rig)
    axis = grip_axis(rig, lean=1.6)
    butt = at - axis * 0.5 * s
    top = at + axis * (length - 0.5) * s
    shaft = kit.cone_mesh("Shaft", butt, top, 0.018 * s, 10, Vector(), 2)
    across = rig.forward().cross(axis).normalized()
    spike = kit.cone_mesh("Spike", top, top + axis * 0.3 * s, 0.03 * s, 4, Vector(), 5)
    clay = kit.Clay("Axe")
    blade_at = top - axis * 0.08 * s
    clay.ellipsoid(blade_at + across * 0.11 * s, (0.012 * s, 0.11 * s, 0.13 * s))
    clay.ellipsoid(blade_at - across * 0.05 * s, (0.01 * s, 0.05 * s, 0.03 * s))
    blade = clay.to_mesh("Axe", voxel=0.003 * s, smooth=1)
    return [(shaft, (0.2, 0.14, 0.08), 0.7, 0.0), (spike, (0.6, 0.55, 0.42), 0.3, 1.0), (blade, (0.6, 0.55, 0.42), 0.3, 1.0)]


# --- Finishes --------------------------------------------------------------------------------


def finish_plate(obj, colour, rough=0.32, wear=0.5, seed=0, patina=None):
    """Plate: brushed and dented, worn bright on its edges and dark in its seams, spotted with rust,
    or with a green patina where [patina] is a colour."""
    p = kit.points(obj)
    n = kit.normals(obj)
    dents = kit.fbm(p * 40.0, 3, seed=seed) - 0.5
    scratches = kit.value_noise(p * np.array([600.0, 600.0, 40.0]), seed=seed + 1) - 0.5
    kit.push(obj, dents * 0.0018 + scratches * 0.0003)
    p = kit.points(obj)
    grime = kit.ease(0.45, 0.8, kit.fbm(p * 14.0, 3, seed=seed + 2))
    base = np.array(colour)
    col = kit.mix(base, base * 0.55, grime * wear)
    rust = kit.ease(0.62, 0.8, kit.fbm(p * 22.0, 3, seed=seed + 3)) * wear
    stain = np.array(patina) if patina is not None else np.array([0.28, 0.12, 0.05])
    col = kit.mix(col, stain, rust * 0.7)
    kit.paint_array(obj, "colour", col)
    kit.paint_array(obj, "rough", rough + 0.35 * grime * wear + 0.3 * rust)
    # Half metal: the dungeon has no sky to reflect, and plate wholly metal shows only the
    # torches' highlights and is otherwise black. Half keeps the steel grey in torchlight.
    kit.paint_array(obj, "metal", METAL * (1.0 - 0.8 * rust))


def finish_mail(obj, colour, seed=0):
    p = kit.points(obj)
    near, far = kit.cells(p * 230.0, seed=seed)
    links = kit.ease(0.15, 0.3, near)
    kit.push(obj, (links - 0.5) * 0.0016)
    col = kit.mix(np.array(colour) * 0.45, np.array(colour), links)
    col = kit.mix(col, [0.2, 0.1, 0.05], kit.ease(0.6, 0.8, kit.fbm(p * 18.0, 2, seed=seed + 1)) * 0.5)
    kit.paint_array(obj, "colour", col)
    kit.paint_array(obj, "rough", 0.45 + 0.3 * (1.0 - links))
    kit.paint_array(obj, "metal", 0.85 * links)


def finish_cloth(obj, colour, trim=None, emblem=None, seed=0):
    """Heavy cloth: woven, folded, filthy at the hem; edged in [trim], and an [emblem] colour
    painted in a cross on its face."""
    p = kit.points(obj)
    folds = kit.fbm(p * np.array([24.0, 24.0, 5.0]), 3, seed=seed) - 0.5
    weave = kit.value_noise(p * np.array([900.0, 900.0, 900.0]), seed=seed + 1) - 0.5
    kit.push(obj, folds * 0.006 + weave * 0.0008)
    p = kit.points(obj)
    col = kit.mix(colour, np.array(colour) * 0.5, kit.fbm(p * 12.0, 3, seed=seed + 2))
    if emblem is not None:
        centre = p.mean(axis=0)
        rel = p - centre
        horizontal = np.abs(rel[:, 2] - 0.06) < 0.025
        vertical = np.sqrt(rel[:, 0] ** 2 + rel[:, 1] ** 2) < 0.025
        cross = (horizontal | vertical) & (np.abs(rel[:, 2]) < 0.2)
        col = kit.mix(col, emblem, cross.astype(float))
    bottom = p[:, 2].min()
    col = kit.mix(col, [0.05, 0.04, 0.03], kit.ease(bottom + 0.15, bottom, p[:, 2]) * 0.6)
    kit.paint_array(obj, "colour", col)
    kit.paint_array(obj, "rough", np.full(len(p), 0.9))
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def plain(obj, colour, rough, metal=0.0):
    count = len(obj.data.vertices)
    kit.paint_array(obj, "colour", np.tile(np.array(colour), (count, 1)))
    kit.paint_array(obj, "rough", np.full(count, rough))
    kit.paint_array(obj, "metal", np.full(count, metal))
