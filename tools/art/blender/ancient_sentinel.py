"""The ancient sentinel (13 October 2026): a golem of worked stone half as tall again as a delver,
a block of a chest banded with gilt, a head with a slit of white-gold light for eyes, and arms
like pillars ending in fists. Asleep it stands as still as the statues it is set among.

Built in blocks of dressed stone round the bone hulk's skeleton, each block moving whole with the
bone under it, so it walks and strikes as the hulk does and never bends where stone would not.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/ancient_sentinel.py -- [--stage high|low|all]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import bmesh  # noqa: E402
import bpy  # noqa: E402
import descent_kit as kit  # noqa: E402
import humanoid_kit as hk  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

ID = "ancient_sentinel"
SCALE = 0.86
STONE = (0.36, 0.34, 0.3)
STONE_DARK = (0.17, 0.16, 0.15)
GILT = (0.7, 0.55, 0.22)
LIGHT = (1.0, 0.94, 0.7)
POSES = ["idle", "walk", "attack", "hit", "death"]
UP = Vector((0.0, 0.0, 1.0))


def block(name, a, b, width, depth, bevel=0.025, taper=1.0):
    """A dressed block of stone from [a] to [b], [width] across and [depth] deep, its edges
    chamfered, narrowing to [taper] at [b]."""
    a, b = Vector(a), Vector(b)
    axis = b - a
    length = axis.length
    up = axis.normalized()
    side = up.cross(Vector((0.0, -1.0, 0.0)))
    if side.length < 1e-4:
        side = Vector((1.0, 0.0, 0.0))
    side.normalize()
    front = side.cross(up).normalized()
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vertex in bm.verts:
        x, y, z = vertex.co
        scale = 1.0 + (taper - 1.0) * (z + 0.5)
        vertex.co = a + up * ((z + 0.5) * length) + side * (x * width * scale) + front * (y * depth * scale)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = kit.mesh_object(name, mesh)
    chamfer = obj.modifiers.new("Chamfer", "BEVEL")
    chamfer.width = bevel
    chamfer.segments = 2
    kit.apply_modifiers(obj)
    detail = obj.modifiers.new("Detail", "SUBSURF")
    detail.levels = 3
    detail.subdivision_type = "SIMPLE"
    kit.apply_modifiers(obj)
    return obj


def chunk(name, points, voxel):
    """A hewn mass of stone through [points] (position, radius): sculpted as clay, then remeshed
    coarse so its faces stay flat as a mason's chisel leaves them."""
    clay = kit.Clay(name)
    clay.stroke(points, sides=8)
    obj = clay.to_mesh(name, voxel=voxel * 2.2, smooth=0)
    hewn(obj)
    return obj


def hewn(obj):
    """Keeps a mass's flat chiselled faces while giving it the density to carve: subdivided
    without smoothing."""
    detail = obj.modifiers.new("Detail", "SUBSURF")
    detail.levels = 2
    detail.subdivision_type = "SIMPLE"
    kit.apply_modifiers(obj)


def ring(name, centre, axis, radius, thickness):
    """A band of gilt round a limb or the chest: a ring of clay about [axis]."""
    axis = Vector(axis).normalized()
    side = axis.orthogonal().normalized()
    other = axis.cross(side).normalized()
    clay = kit.Clay(name)
    loop = [(centre + (side * math.cos(math.tau * step / 40) + other * math.sin(math.tau * step / 40)) * radius, thickness) for step in range(41)]
    clay.stroke(loop, sides=8)
    return clay.to_mesh(name, voxel=thickness * 0.35, smooth=2)


def build(rig):
    s = rig.scale
    ahead = rig.forward()
    pieces = []
    voxel = 0.016 * s
    hips, chest = rig.j("Hips"), rig.along("Spine01", "Spine", 0.6)
    pieces.append((chunk("Pelvis", [(hips - UP * 0.05 * s, 0.2 * s), (hips + UP * 0.08 * s, 0.22 * s)], voxel), "stone"))
    clay = kit.Clay("Chest")
    clay.ellipsoid(chest + UP * 0.02 * s, (0.36 * s, 0.25 * s, 0.26 * s))
    clay.ellipsoid(chest + ahead * 0.08 * s + UP * 0.08 * s, (0.3 * s, 0.18 * s, 0.18 * s))
    clay.ellipsoid(rig.along("Spine02", "Spine01", 0.5), (0.25 * s, 0.2 * s, 0.16 * s))
    torso = clay.to_mesh("Chest", voxel=voxel * 2.2, smooth=0)
    hewn(torso)
    pieces.append((torso, "stone"))
    for height in (0.0, 0.14):
        band = ring("ChestBand", chest + UP * (height - 0.06) * s, UP, 0.33 * s, 0.024 * s)
        pieces.append((band, "gilt"))
    head = rig.j("Head") + UP * 0.1 * s
    clay = kit.Clay("Head")
    clay.ellipsoid(head, (0.17 * s, 0.18 * s, 0.19 * s))
    clay.ellipsoid(head + ahead * 0.11 * s + UP * 0.04 * s, (0.15 * s, 0.07 * s, 0.06 * s))
    clay.ellipsoid(head + ahead * 0.1 * s - UP * 0.1 * s, (0.13 * s, 0.08 * s, 0.07 * s))
    clay.ellipsoid(head + ahead * 0.175 * s + UP * 0.02 * s, (0.11 * s, 0.035 * s, 0.016 * s), negative=True)
    skull = clay.to_mesh("Head", voxel=voxel * 1.4, smooth=0)
    hewn(skull)
    pieces.append((skull, "stone"))
    pieces.append((ring("Crown", head + UP * 0.12 * s, UP, 0.16 * s, 0.022 * s), "gilt"))
    for side in ("Left", "Right"):
        shoulder, elbow, wrist = rig.j(f"{side}Arm"), rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand")
        tip = rig.hand_tip(side, 0.14)
        pieces.append((chunk(f"Shoulder{side}", [(shoulder.lerp(rig.j("Spine"), 0.2) + UP * 0.04 * s, 0.17 * s), (shoulder + UP * 0.02 * s, 0.16 * s)], voxel), "stone"))
        pieces.append((chunk(f"UpperArm{side}", [(shoulder.lerp(elbow, 0.08), 0.12 * s), (elbow.lerp(shoulder, 0.08), 0.11 * s)], voxel), "stone"))
        pieces.append((chunk(f"ForeArm{side}", [(elbow, 0.12 * s), (elbow.lerp(wrist, 0.6), 0.14 * s), (wrist, 0.13 * s)], voxel), "stone"))
        pieces.append((ring(f"Cuff{side}", elbow.lerp(wrist, 0.82), wrist - elbow, 0.135 * s, 0.022 * s), "gilt"))
        clay = kit.Clay(f"Fist{side}")
        clay.ellipsoid(wrist.lerp(tip, 0.5), (0.15 * s, 0.16 * s, 0.16 * s))
        for knuckle in range(4):
            offset = (knuckle - 1.5) * 0.06 * s
            clay.ball(tip + Vector((offset, 0.0, 0.0)) - UP * 0.03 * s, 0.055 * s)
        fist = clay.to_mesh(f"Fist{side}", voxel=voxel * 1.6, smooth=0)
        hewn(fist)
        pieces.append((fist, "stone"))
        hip, knee, ankle = rig.j(f"{side}UpLeg"), rig.j(f"{side}Leg"), rig.j(f"{side}Foot")
        pieces.append((chunk(f"Thigh{side}", [(hip, 0.15 * s), (knee.lerp(hip, 0.08), 0.13 * s)], voxel), "stone"))
        pieces.append((chunk(f"Shin{side}", [(knee, 0.13 * s), (knee.lerp(ankle, 0.5), 0.14 * s), (ankle, 0.12 * s)], voxel), "stone"))
        toe = rig.toe_tip(side, 0.14)
        heel = ankle - (rig.j(f"{side}ToeBase") - ankle).normalized() * 0.1 * s
        heel.z = toe.z = 0.07 * s
        pieces.append((chunk(f"Foot{side}", [(heel, 0.08 * s), (ankle.lerp(toe, 0.5) - UP * 0.03 * s, 0.1 * s), (toe, 0.075 * s)], voxel), "stone"))
    return pieces, head


def finish(obj, kind, seed):
    p = kit.points(obj)
    if kind == "stone":
        near, far = kit.cells(p * 7.0, seed=seed)
        chips = np.clip(far - near, 0.0, 0.4)
        joints = 1.0 - kit.ease(0.0, 0.04, chips)
        cracks = 1.0 - kit.ease(0.0, 0.012, np.abs(kit.fbm(p * 4.0, 3, seed=seed + 2) - 0.5))
        pits = kit.cells(p * 60.0, seed=seed + 1)
        grain = kit.fbm(p * 90.0, 3, seed=seed + 5) - 0.5
        kit.push(obj, -joints * 0.012 - cracks * 0.009 + np.clip(0.2 - pits[0], 0.0, 0.2) * -0.012 + grain * 0.003)
        p = kit.points(obj)
        colour = kit.mix(STONE, STONE_DARK, kit.fbm(p * 5.0, 3, seed=seed + 3))
        colour = kit.mix(colour, np.array(STONE) * 1.25, kit.ease(0.05, 0.0, chips) * 0.3)
        colour = kit.mix(colour, [0.03, 0.03, 0.028], cracks * 0.85)
        colour = kit.mix(colour, [0.12, 0.17, 0.09], kit.ease(0.6, 0.75, kit.fbm(p * 7.0, 3, seed=seed + 4)) * kit.ease(-0.3, 0.6, kit.normals(obj)[:, 2]) * 0.7)
        kit.paint_array(obj, "colour", colour)
        kit.paint_array(obj, "rough", np.full(len(p), 0.85))
        kit.paint_array(obj, "metal", np.zeros(len(p)))
    else:
        engraving = np.abs(np.sin(p[:, 0] * 160.0 + np.sin(p[:, 1] * 90.0) * 2.0))
        kit.push(obj, (kit.ease(0.85, 0.95, engraving) * -0.0015))
        colour = kit.mix(GILT, np.array(GILT) * 0.5, kit.ease(0.85, 0.95, engraving))
        colour = kit.mix(colour, [0.12, 0.28, 0.2], kit.ease(0.6, 0.8, kit.fbm(p * 20.0, 2, seed=seed)) * 0.5)
        kit.paint_array(obj, "colour", colour)
        kit.paint_array(obj, "rough", np.full(len(p), 0.35))
        kit.paint_array(obj, "metal", np.full(len(p), 0.5))


def main():
    options = kit.args()
    out = options.get("out", os.path.join(hk.MODELS, ID))
    previews = os.path.abspath(options.get("previews", os.path.join(hk.ROOT, "art_review", "creatures", ID)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    rig = hk.Rig("bone_hulk", scale=SCALE)
    pieces, head = build(rig)
    objects = []
    for index, (obj, kind) in enumerate(pieces):
        finish(obj, kind, index * 5)
        objects.append(obj)
    ahead = rig.forward()
    slit = kit.sphere_mesh("Eyes", head + ahead * 0.2 * rig.scale + UP * 0.02 * rig.scale, 0.09 * rig.scale, 16, 8, scale=(1.0, 0.3, 0.16))
    kit.paint_array(slit, "colour", np.tile(np.array(LIGHT), (len(slit.data.vertices), 1)))
    kit.paint_array(slit, "rough", np.full(len(slit.data.vertices), 0.1))
    kit.paint_array(slit, "metal", np.zeros(len(slit.data.vertices)))
    objects.append(slit)
    if stage != "high":
        lows = [kit.game_mesh(obj, obj.name + "_low", 1400 if obj.name.startswith(("Chest", "Head")) else 650) for obj in objects]
    high = kit.join(objects, "SentinelHigh")
    kit.set_material(high, kit.surface_material("SentinelSurface", metal_layer="metal"))
    kit.log("high-poly triangles:", kit.triangles(high))
    side_eye, front_eye, target = (3.6, -1.6, 1.6), (1.0, -3.9, 1.5), (0.0, 0.0, 1.1)
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=45, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=45, samples=32)
        return
    low = kit.join(lows, ID)
    kit.unwrap(low)
    images = kit.bake_maps(high, low, size=1024, extrusion=0.015, distance=0.04)
    kit.save_images(images, os.path.join(previews, "textures"), ID)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=side_eye, target=target, lens=45, samples=32)
    kit.preview([low], os.path.join(previews, "low_front.png"), eye=front_eye, target=target, lens=45, samples=32)
    if stage == "low":
        return
    kit.log("weighted by nearest bone:", kit.skin(low, rig.armature, rigid=True))
    hk.export_model(low, rig, out, POSES)
    kit.log("written", out)


if __name__ == "__main__":
    main()
