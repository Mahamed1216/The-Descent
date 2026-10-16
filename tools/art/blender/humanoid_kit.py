"""The Descent's humanoid creatures in Blender (13 October 2026).

A humanoid of the deep cast is built round one of the catacombs' generated skeletons, so it moves
with the clips that skeleton was rigged and animated with: a body of clay laid along its bones,
clothing and armour over that, its hands holding what it carries. Its own idle clip is written
with the model; its other clips are the skeleton's, copied beside it, and
`game/tools/art/build_character.gd` fits them to it as it fits any generated character's.

The generated skeletons are kept in `art_review/_fullres/models/<character>`: the player's, a
skeleton rattler's (small and hunched), a skeleton warrior's, and a bone hulk's (huge).
"""

import math
import os
import shutil

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

import descent_kit as kit

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
MODELS = os.path.join(ROOT, "art_review", "_fullres", "models")


class Rig:
    """A generated character's skeleton, its mesh taken away: where each joint rests, in metres,
    and the idle clip it came with."""

    def __init__(self, source, scale=1.0):
        self.source = source
        self.folder = os.path.join(MODELS, source)
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(self.folder, "idle.glb"))
        made = [obj for obj in bpy.data.objects if obj not in before]
        self.armature = next(obj for obj in made if obj.type == "ARMATURE")
        for obj in made:
            if obj.type == "MESH":
                bpy.data.objects.remove(obj)
        self.armature.scale = self.armature.scale * scale
        bpy.context.view_layer.update()
        self.armature.data.pose_position = "REST"
        self.action = self.armature.animation_data.action if self.armature.animation_data else None
        world = self.armature.matrix_world
        self.joints = {bone.name: world @ bone.head_local for bone in self.armature.data.bones}
        self.scale = scale

    def j(self, name):
        return self.joints[name].copy()

    def along(self, a, b, t):
        return self.j(a).lerp(self.j(b), t)

    def hand_tip(self, side, length=0.09):
        wrist, elbow = self.j(f"{side}Hand"), self.j(f"{side}ForeArm")
        return wrist + (wrist - elbow).normalized() * length * self.scale

    def toe_tip(self, side, length=0.07):
        ball, ankle = self.j(f"{side}ToeBase"), self.j(f"{side}Foot")
        forward = ball - ankle
        forward.z = 0.0
        return ball + forward.normalized() * length * self.scale

    def head_top(self):
        return self.j("head_end")

    def forward(self):
        """Which way the creature faces, level: from its heels to its toes."""
        ahead = (self.j("LeftToeBase") + self.j("RightToeBase")) - (self.j("LeftFoot") + self.j("RightFoot"))
        ahead.z = 0.0
        return ahead.normalized()


def limbs(clay, rig, arm=(0.05, 0.04, 0.03), leg=(0.08, 0.055, 0.04), hand=0.035, foot=0.04):
    """Arms and legs of clay along [rig]'s bones: upper, lower and wrist or ankle thickness."""
    for side in ("Left", "Right"):
        shoulder, elbow, wrist = rig.j(f"{side}Arm"), rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand")
        clay.stroke([(shoulder, arm[0]), (elbow, arm[1]), (wrist, arm[2])])
        tip = rig.hand_tip(side)
        clay.stroke([(wrist, hand * 0.9), (wrist.lerp(tip, 0.55), hand), (tip, hand * 0.6)])
        hip, knee, ankle = rig.j(f"{side}UpLeg"), rig.j(f"{side}Leg"), rig.j(f"{side}Foot")
        clay.stroke([(hip, leg[0]), (knee, leg[1]), (ankle, leg[2])])
        ball, toe = rig.j(f"{side}ToeBase"), rig.toe_tip(side)
        heel = ankle + (ankle - ball).normalized() * 0.03
        heel.z = max(foot * 0.8, 0.02)
        clay.stroke([(heel, foot * 0.8), (ankle.lerp(ball, 0.5) * 1.0, foot), (ball, foot * 0.85), (toe, foot * 0.6)])


def torso(clay, rig, chest=(0.17, 0.11, 0.13), belly=(0.15, 0.1, 0.12), hips=(0.16, 0.11, 0.1)):
    """A torso: hips, belly and chest as masses along the spine, a neck and the shoulders."""
    clay.ellipsoid(rig.j("Hips"), hips)
    clay.ellipsoid(rig.along("Spine02", "Spine01", 0.5), belly)
    clay.ellipsoid(rig.along("Spine01", "Spine", 0.6), chest)
    for side in ("Left", "Right"):
        clay.stroke([(rig.along("Spine", "neck", 0.3), 0.06), (rig.j(f"{side}Arm"), 0.06)])
    clay.stroke([(rig.j("Spine"), 0.07), (rig.j("neck"), 0.055), (rig.j("Head"), 0.05)])


def head(clay, rig, size=(0.085, 0.1, 0.11)):
    """A head between the skull's base and its top, a little forward of the neck."""
    centre = rig.j("Head").lerp(rig.head_top(), 0.45) + rig.forward() * 0.02 * rig.scale
    clay.ellipsoid(centre, size)
    return centre


def drape(clay, rig, top, bottom, top_radius, bottom_radius, front=1.0):
    """A hanging fall of cloth from [top] to [bottom], widening from [top_radius] to
    [bottom_radius]: a robe's skirt, a cloak's fall."""
    clay.stroke([(top, top_radius), (top.lerp(bottom, 0.5), (top_radius + bottom_radius) * 0.5), (bottom, bottom_radius)], sides=20)


def copy_clips(rig, folder, poses):
    """Copies [rig]'s own clips for [poses] beside the model, for the builder to fit to it."""
    for pose in poses:
        shutil.copyfile(os.path.join(rig.folder, f"{pose}.glb"), os.path.join(folder, f"{pose}.glb"))


def export_model(low, rig, folder, poses, notes=None):
    """Writes the model with [rig]'s idle as `idle.glb` into [folder], and copies the rig's other
    clips for [poses] beside it."""
    os.makedirs(folder, exist_ok=True)
    rig.armature.data.pose_position = "POSE"
    actions = {"idle": rig.action}
    kit.export_poses(low, rig.armature, actions, folder, notes or {})
    copy_clips(rig, folder, [pose for pose in poses if pose != "idle"])


def spine_at(rig, z):
    """Where the body's middle is at height [z]: up the spine above the hips, under them below."""
    chain = [rig.j(name) for name in ("Hips", "Spine02", "Spine01", "Spine", "neck")]
    if z <= chain[0].z:
        return Vector((chain[0].x, chain[0].y, z))
    for a, b in zip(chain, chain[1:]):
        if a.z <= z <= b.z:
            t = (z - a.z) / max(b.z - a.z, 1e-6)
            return a.lerp(b, t)
    return Vector((chain[-1].x, chain[-1].y, z))


def _limb(clay, start, end, radii, bulge_at=0.35):
    """A limb from [start] to [end]: thick at the start, swelling with its muscle at [bulge_at],
    narrowing to the joint at the end."""
    a, b = Vector(start), Vector(end)
    clay.stroke([(a, radii[0]), (a.lerp(b, bulge_at), radii[1]), (a.lerp(b, 0.75), (radii[1] + radii[2]) * 0.5), (b, radii[2])])


def anatomy(clay, rig, bulk=1.0, limb=1.0, belly=0.0, hands=True):
    """A body of the forms a figure sculptor lays down: pelvis and buttocks, belly, rib cage and
    chest, the trapezius sloping to the shoulders, deltoids, and limbs that swell with muscle and
    narrow at the joints. [bulk] widens the trunk, [limb] thickens the limbs, [belly] swells the
    gut forward."""
    s = rig.scale
    ahead = rig.forward()
    hips = rig.j("Hips")
    clay.ellipsoid(hips, (0.15 * bulk * s, 0.1 * bulk * s, 0.1 * s))
    for side in (-1.0, 1.0):
        clay.ellipsoid(hips + Vector((side * 0.07 * s, 0.0, -0.035 * s)) - ahead * 0.05 * s, (0.075 * s, 0.065 * s, 0.085 * s))
    middle = rig.along("Spine02", "Spine01", 0.4)
    clay.ellipsoid(middle + ahead * belly * 0.6 * s, (0.13 * bulk * s, (0.09 + belly) * bulk * s, 0.11 * s))
    ribs = rig.along("Spine01", "Spine", 0.6)
    clay.ellipsoid(ribs, (0.15 * bulk * s, 0.105 * bulk * s, 0.14 * s))
    for side in (-1.0, 1.0):
        clay.ellipsoid(rig.j("Spine") + Vector((side * 0.06 * s, 0.0, -0.04 * s)) + ahead * 0.05 * s, (0.07 * bulk * s, 0.03 * bulk * s, 0.055 * s))
    clay.stroke([(rig.j("Spine"), 0.075 * s), (rig.j("neck"), 0.05 * s), (rig.j("Head"), 0.045 * s)])
    for side in ("Left", "Right"):
        clay.stroke([(rig.along("Spine", "neck", 0.5), 0.055 * bulk * s), (rig.j(f"{side}Arm"), 0.048 * bulk * s)])
        clay.ball(rig.j(f"{side}Arm"), 0.052 * limb * s)
        shoulder, elbow, wrist = rig.j(f"{side}Arm"), rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand")
        _limb(clay, shoulder, elbow, (0.046 * limb * s, 0.048 * limb * s, 0.034 * limb * s), 0.4)
        _limb(clay, elbow, wrist, (0.036 * limb * s, 0.042 * limb * s, 0.026 * limb * s), 0.25)
        if hands:
            hand(clay, rig, side, limb)
        hip, knee, ankle = rig.j(f"{side}UpLeg"), rig.j(f"{side}Leg"), rig.j(f"{side}Foot")
        _limb(clay, hip, knee, (0.085 * limb * s, 0.088 * limb * s, 0.05 * limb * s), 0.3)
        _limb(clay, knee, ankle, (0.05 * limb * s, 0.058 * limb * s, 0.032 * limb * s), 0.35)
        foot(clay, rig, side, limb)


def hand(clay, rig, side, limb=1.0, bony=1.0):
    """A hand: a palm, four fingers spread a little and a thumb."""
    s = rig.scale
    wrist, elbow = rig.j(f"{side}Hand"), rig.j(f"{side}ForeArm")
    along = (wrist - elbow).normalized()
    across = along.cross(Vector((0.0, 0.0, 1.0)))
    if across.length < 1e-4:
        across = Vector((1.0, 0.0, 0.0))
    across.normalize()
    palm = wrist + along * 0.045 * s
    clay.stroke([(wrist, 0.026 * limb * s), (palm, 0.03 * limb * s)])
    for finger in range(4):
        spread = (finger - 1.5) * 0.017 * s
        root = palm + along * 0.025 * s + across * spread
        tip = root + along * 0.075 * s + across * spread * 0.4
        clay.stroke([(root, 0.0095 * bony * s), (root.lerp(tip, 0.5), 0.008 * bony * s), (tip, 0.006 * bony * s)], sides=8)
    thumb_root = wrist + along * 0.03 * s - across * 0.025 * s
    clay.stroke([(thumb_root, 0.011 * s), (thumb_root + along * 0.04 * s - across * 0.025 * s, 0.007 * s)], sides=8)


def leathers(clay, rig):
    """Clothes laid over a body of clay: tall boots, bracers on the forearms, a belt, and the
    folds of a tunic at the waist. Returns where each is, for painting: (boots, bracers, belt)
    as tests over points."""
    s = rig.scale
    for side in ("Left", "Right"):
        knee, ankle = rig.j(f"{side}Leg"), rig.j(f"{side}Foot")
        clay.stroke([(knee.lerp(ankle, 0.15), 0.062 * s), (knee.lerp(ankle, 0.6), 0.06 * s), (ankle, 0.05 * s)])
        clay.ball(knee.lerp(ankle, 0.12), 0.066 * s)
        ball, toe = rig.j(f"{side}ToeBase"), rig.toe_tip(side, 0.08)
        heel = ankle - (ball - ankle).normalized() * 0.04 * s
        heel.z = 0.04 * s
        clay.stroke([(heel, 0.042 * s), (ankle.lerp(ball, 0.5), 0.046 * s), (ball, 0.04 * s), (toe, 0.03 * s)])
        elbow, wrist = rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand")
        clay.stroke([(elbow.lerp(wrist, 0.35), 0.042 * s), (wrist, 0.035 * s)])
    waist = rig.along("Hips", "Spine02", 0.5)
    for step in range(28):
        angle = math.tau * step / 28
        clay.ball(waist + Vector((math.cos(angle) * 0.14 * s, math.sin(angle) * 0.11 * s, 0.0)), 0.018 * s)

    def boots(p):
        found = np.zeros(len(p))
        for side in ("Left", "Right"):
            d, t = kit.distance_to_segment(p, rig.j(f"{side}Leg"), rig.j(f"{side}Foot"))
            found = np.maximum(found, (1.0 - kit.ease(0.07 * s, 0.085 * s, d)) * kit.ease(0.1, 0.18, t))
        return np.maximum(found, 1.0 - kit.ease(0.06 * s, 0.09 * s, p[:, 2]))

    def bracers(p):
        found = np.zeros(len(p))
        for side in ("Left", "Right"):
            d, t = kit.distance_to_segment(p, rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand"))
            found = np.maximum(found, (1.0 - kit.ease(0.048 * s, 0.056 * s, d)) * kit.ease(0.3, 0.38, t))
        return found

    def belt(p):
        radial = np.linalg.norm((p - np.array(waist))[:, :2], axis=1)
        return (1.0 - kit.ease(0.02 * s, 0.03 * s, np.abs(p[:, 2] - waist.z))) * kit.ease(0.12 * s, 0.14 * s, radial)

    return boots, bracers, belt


def sleeve(rig, side, cuff=0.1, thickness=0.012):
    """A robe's sleeve on [side]'s arm: a tube of cloth from the shoulder, widening to a bell of
    [cuff] metres at the wrist, open at its end."""
    s = rig.scale
    shoulder, elbow, wrist = rig.j(f"{side}Arm"), rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand")
    past = wrist + (wrist - elbow).normalized() * 0.05 * s
    clay = kit.Clay(f"Sleeve{side}")
    clay.stroke([(shoulder, 0.068 * s), (elbow, 0.066 * s), (wrist.lerp(elbow, 0.2), cuff * 0.85 * s), (wrist, cuff * s)])
    inside = [(shoulder.lerp(elbow, 0.05), (0.068 - thickness) * s), (elbow, (0.066 - thickness) * s), (wrist, (cuff - thickness) * s), (past + (past - wrist) * 2.0, (cuff - thickness) * s)]
    clay.stroke(inside, negative=True)
    return clay.to_mesh(f"Sleeve{side}", voxel=0.0035 * s, smooth=2)


def foot(clay, rig, side, limb=1.0):
    s = rig.scale
    ankle, ball, toe = rig.j(f"{side}Foot"), rig.j(f"{side}ToeBase"), rig.toe_tip(side)
    heel = ankle - (ball - ankle).normalized() * 0.035 * s
    heel.z = 0.035 * s
    clay.stroke([(heel, 0.032 * limb * s), (ankle.lerp(ball, 0.5), 0.036 * limb * s), (ball, 0.032 * limb * s), (toe, 0.022 * limb * s)])


def face(clay, centre, ahead, size=1.0, gaunt=0.0, nose=1.0):
    """A head and face about [centre], looking along [ahead]: the skull, a brow ridge, cheekbones,
    a nose, the jaw and chin, sunken eye sockets and a mouth. [gaunt] hollows the cheeks."""
    up = Vector((0.0, 0.0, 1.0))
    across = ahead.cross(up).normalized()
    k = size
    clay.ellipsoid(centre, (0.072 * k, 0.085 * k, 0.092 * k))
    clay.ellipsoid(centre + ahead * 0.058 * k + up * 0.035 * k, (0.062 * k, 0.025 * k, 0.018 * k))
    for side in (-1.0, 1.0):
        clay.ball(centre + ahead * 0.05 * k + across * side * 0.042 * k - up * 0.008 * k, 0.022 * k)
        clay.ball(centre + ahead * 0.062 * k + across * side * 0.03 * k + up * 0.012 * k, 0.016 * k, negative=True)
        if gaunt > 0.0:
            clay.ball(centre + ahead * 0.06 * k + across * side * 0.05 * k - up * 0.045 * k, 0.018 * k * gaunt, negative=True)
    clay.ellipsoid(centre + ahead * 0.035 * k - up * 0.06 * k, (0.05 * k, 0.05 * k, 0.04 * k))
    clay.ball(centre + ahead * 0.07 * k - up * 0.085 * k, 0.02 * k)
    clay.stroke([(centre + ahead * 0.075 * k + up * 0.012 * k, 0.012 * k * nose), (centre + ahead * 0.098 * k - up * 0.02 * k, 0.013 * k * nose)])
    clay.ellipsoid(centre + ahead * 0.085 * k - up * 0.052 * k, (0.022 * k, 0.012 * k, 0.004 * k), negative=True)


def cloak(rig, centre, hem, flare=1.5, hood=True, front_open=0.05, thickness=0.018, seed=0, shoulders_wide=1.0):
    """A hooded cloak as a shell of cloth: the hood round the head at [centre] and peaked over the
    brow, a mantle over the shoulders, the fall widening by [flare] down to [hem] metres from the
    floor, open at the face, slit at the sides for the arms and open down the front by
    [front_open], its hem torn ragged."""
    s = rig.scale
    ahead = rig.forward()
    rng = np.random.default_rng(seed)
    clay = kit.Clay("Cloak")
    if hood:
        clay.ellipsoid(centre + Vector((0.0, 0.0, 0.01 * s)) - ahead * 0.01 * s, (0.1 * s, 0.112 * s, 0.118 * s))
        clay.ellipsoid(centre + ahead * 0.04 * s + Vector((0.0, 0.0, 0.065 * s)), (0.07 * s, 0.06 * s, 0.045 * s), (0.5, 0.0, 0.0))
        clay.ellipsoid(centre, (0.083 * s, 0.094 * s, 0.1 * s), negative=True)
        clay.ellipsoid(centre + ahead * 0.1 * s - Vector((0.0, 0.0, 0.02 * s)), (0.056 * s, 0.07 * s, 0.078 * s), negative=True)
    top = rig.along("Spine", "neck", 0.5).z
    rings = 10
    for ring in range(rings + 1):
        t = ring / rings
        z = top - 0.02 * s + (hem - top) * t
        middle = spine_at(rig, z) - ahead * 0.015 * s
        rx = (0.2 * shoulders_wide + (0.2 * flare - 0.2) * t) * s
        ry = (0.13 + (0.13 * flare - 0.13) * t) * s
        clay.ellipsoid(Vector((middle.x, middle.y, z)), (rx, ry, 0.09 * s))
        clay.ellipsoid(Vector((middle.x, middle.y, z - 0.01 * s)), (rx - thickness * s, ry - thickness * s, 0.1 * s), negative=True)
        if t > 0.25 and front_open > 0.0:
            gap = front_open * (t - 0.25) / 0.75 * s
            clay.ellipsoid(Vector((middle.x, middle.y, z)) + ahead * ry, (gap + 0.01 * s, 0.05 * s, 0.1 * s), negative=True)
    bottom = spine_at(rig, hem)
    clay.ellipsoid(Vector((bottom.x, bottom.y, hem - 0.12 * s)), (0.5 * s, 0.5 * s, 0.12 * s), negative=True)
    # The arms come out at the sides under the mantle.
    for side in ("Left", "Right"):
        shoulder, elbow = rig.j(f"{side}Arm"), rig.j(f"{side}ForeArm")
        clay.stroke([(shoulder.lerp(elbow, 0.15), 0.055 * s), (elbow, 0.05 * s), (elbow + (elbow - shoulder) * 0.4, 0.05 * s)], negative=True)
    # The hem torn ragged: bites out of it at all heights.
    for bite in range(28):
        angle = math.tau * bite / 28 + rng.uniform(-0.1, 0.1)
        rx = (0.2 * flare + 0.02) * s
        ry = (0.13 * flare + 0.02) * s
        at = Vector((bottom.x + math.cos(angle) * rx, bottom.y + math.sin(angle) * ry, hem + rng.uniform(-0.01, 0.07) * s))
        clay.ellipsoid(at, (rng.uniform(0.015, 0.035) * s, rng.uniform(0.015, 0.035) * s, rng.uniform(0.03, 0.09) * s), negative=True)
    return clay.to_mesh("Cloak", voxel=0.004 * s, smooth=3)


def garment(
    name,
    rings,
    columns=72,
    thickness=0.008,
    openings=(),
    folds=(9, 0.012),
    hem_tears=0.05,
    seed=0,
):
    """A garment as a sheet of cloth lofted through [rings], from its top to its hem: each ring is
    (centre, half-width across, half-depth front to back), and the sheet goes round each one.
    [openings] are holes left in it, each (lowest ring, highest ring, angle, half-width in
    radians): a face looking out of a hood, a cloak open down the front, a slit for an arm. An
    angle of nought is the creature's left, and it turns towards its front (the face is at
    minus a quarter turn, since the creature faces minus y). [folds] hang it in so many folds, so
    deep, deepening towards the hem; [hem_tears] tears the hem ragged, up to so many metres."""
    import bmesh

    rng = np.random.default_rng(seed)
    tear = rng.uniform(0.0, 1.0, columns) ** 2.0 * hem_tears
    tear = np.maximum(tear, np.roll(tear, 1) * 0.6)
    phase = rng.uniform(0.0, math.tau)
    bm = bmesh.new()
    grid = []
    count = len(rings)
    for row, (centre, rx, ry) in enumerate(rings):
        centre = Vector(centre)
        t = row / max(count - 1, 1)
        line = []
        for column in range(columns):
            angle = math.tau * column / columns
            hidden = False
            for lowest, highest, middle, half in openings:
                gap = abs((angle - middle + math.pi) % math.tau - math.pi)
                if lowest <= row <= highest and gap < half:
                    hidden = True
            if hidden:
                line.append(None)
                continue
            depth = folds[1] * (0.25 + 0.75 * t) * math.sin(angle * folds[0] + phase + t * 1.3)
            at = centre + Vector((math.cos(angle) * (rx + depth), math.sin(angle) * (ry + depth), 0.0))
            if row == count - 1:
                at.z += float(tear[column])
            elif row == count - 2:
                at.z += float(tear[column]) * 0.45
            line.append(bm.verts.new(at))
        grid.append(line)
    for row in range(count - 1):
        for column in range(columns):
            nxt = (column + 1) % columns
            quad = [grid[row][column], grid[row][nxt], grid[row + 1][nxt], grid[row + 1][column]]
            if all(vertex is not None for vertex in quad):
                bm.faces.new(quad)
    loose = [vertex for vertex in bm.verts if not vertex.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = kit.mesh_object(name, mesh)
    solid = obj.modifiers.new("Thickness", "SOLIDIFY")
    solid.thickness = thickness
    solid.offset = -1.0
    solid.use_even_offset = True
    smooth = obj.modifiers.new("Smooth", "SUBSURF")
    smooth.levels = 2
    kit.apply_modifiers(obj)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def hooded_cloak(rig, centre, hem, flare=1.5, slit=0.35, face_half=0.95, hood=True, seed=0, wide=1.0, folds=(11, 0.014)):
    """A hooded cloak lofted from the crown of the hood round the head at [centre], over the
    shoulders and down to [hem] metres from the floor, flaring by [flare]: open at the face, open
    down the front by [slit] radians either side, slit at the sides for the arms."""
    s = rig.scale
    ahead = rig.forward()
    front = math.atan2(ahead.y, ahead.x)
    rings = []
    if hood:
        crown = centre + Vector((0.0, 0.0, 0.11 * s)) - ahead * 0.02 * s
        rings.append((crown, 0.02 * s, 0.025 * s))
        for t, rx, ry in ((0.25, 0.075, 0.085), (0.5, 0.1, 0.11), (0.75, 0.108, 0.12), (1.0, 0.1, 0.115)):
            at = crown.lerp(centre - Vector((0.0, 0.0, 0.02 * s)), t)
            rings.append((at, rx * s, ry * s))
        rings.append((centre - Vector((0.0, 0.0, 0.085 * s)) - ahead * 0.015 * s, 0.095 * s, 0.105 * s))
    neck = rig.along("Spine", "neck", 0.7)
    rings.append((neck - ahead * 0.02 * s, 0.13 * wide * s, 0.11 * s))
    shoulders = rig.along("Spine", "neck", 0.2)
    rings.append((shoulders - ahead * 0.015 * s, 0.24 * wide * s, 0.15 * s))
    top = shoulders.z
    steps = 9
    for step in range(1, steps + 1):
        t = step / steps
        z = top + (hem - top) * t
        middle = spine_at(rig, z) - ahead * 0.02 * s
        rx = (0.24 * wide + (0.22 * flare - 0.24 * wide) * t) * s
        ry = (0.15 + (0.15 * flare - 0.15) * t) * s
        rings.append((Vector((middle.x, middle.y, z)), rx, ry))
    head_rows = 6 if hood else 0
    openings = []
    if hood:
        openings.append((2, head_rows - 1, front, face_half))
    openings.append((head_rows - 1 if hood else 0, len(rings) - 1, front, slit))
    arm_from = head_rows + 1
    arm_to = head_rows + 4
    for side in (0.0, math.pi):
        openings.append((arm_from, arm_to, side, 0.32))
    return garment("Cloak", rings, columns=84, thickness=0.009 * s, openings=openings, folds=folds, hem_tears=0.07 * s, seed=seed)


def cloth_strip(name, top, bottom, width, outward, thickness=0.004, segments=10, sway=0.0):
    """A hanging strip of cloth from [top] to [bottom], [width] across, its face turned to
    [outward]: a rag of a skirt, a tabard's panel, a torn banner."""
    import bmesh

    top, bottom, outward = Vector(top), Vector(bottom), Vector(outward).normalized()
    down = (bottom - top).normalized()
    across = down.cross(outward).normalized()
    bm = bmesh.new()
    rows = []
    for step in range(segments + 1):
        t = step / segments
        centre = top.lerp(bottom, t) + outward * math.sin(math.pi * t) * sway
        half = width * 0.5 * (1.0 - 0.25 * t)
        rows.append([bm.verts.new(centre - across * half), bm.verts.new(centre + across * half)])
    for a, b in zip(rows, rows[1:]):
        bm.faces.new([a[0], a[1], b[1], b[0]])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = kit.mesh_object(name, mesh)
    solid = obj.modifiers.new("Thickness", "SOLIDIFY")
    solid.thickness = thickness
    solid.offset = 0.0
    smooth = obj.modifiers.new("Smooth", "SUBSURF")
    smooth.levels = 2
    kit.apply_modifiers(obj)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj
