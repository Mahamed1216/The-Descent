"""The warren thief (13 October 2026): a thin hunched figure in rags and a deep hood, a knife
in its right hand, eyes catching the light in the hood's shadow.

Built round the skeleton rattler's skeleton, small and stooped, so it creeps as the rattler
does.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/warren_thief.py -- [--stage high|low|all]
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))

import descent_kit as kit  # noqa: E402
import humanoid_kit as hk  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

ID = "warren_thief"
POSES = ["idle", "walk", "attack", "hit", "death"]

SKIN = (0.4, 0.39, 0.35)
CLOAK = (0.055, 0.05, 0.045)
RAGS = [(0.17, 0.12, 0.075), (0.12, 0.085, 0.055), (0.22, 0.16, 0.09), (0.09, 0.07, 0.05)]
WRAPS = (0.44, 0.39, 0.3)
LEATHER = (0.17, 0.07, 0.035)


def skull(rig):
    """The skull's middle: forward of the stooped neck, as the rattler carries its head."""
    return rig.j("Head") + Vector((0.0, -0.045, 0.05))


def body(rig):
    clay = kit.Clay("ThiefClay")
    hk.anatomy(clay, rig, bulk=0.78, limb=0.78)
    hk.face(clay, skull(rig), rig.forward(), size=0.92, gaunt=1.0, nose=1.2)
    # Rags wound round the forearms and the shins.
    for side in ("Left", "Right"):
        elbow, wrist = rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand")
        for turn in range(7):
            t = 0.2 + turn * 0.1
            clay.ball(elbow.lerp(wrist, t), 0.036 - 0.008 * t)
        knee, ankle = rig.j(f"{side}Leg"), rig.j(f"{side}Foot")
        for turn in range(8):
            t = 0.15 + turn * 0.1
            clay.ball(knee.lerp(ankle, t), 0.05 - 0.016 * t)
    waist = rig.along("Hips", "Spine02", 0.55)
    for step in range(20):
        angle = math.tau * step / 20
        clay.ball(waist + Vector((math.cos(angle) * 0.1, math.sin(angle) * 0.075, 0.0)), 0.02)
    for side in (-1.0, 1.0):
        clay.ellipsoid(waist + Vector((side * 0.09, -0.045, -0.045)), (0.03, 0.025, 0.04))
    return clay.to_mesh("ThiefBody", voxel=0.0032, smooth=6), waist


def knife(rig):
    """A long knife in the right fist, its blade forward and a little down."""
    wrist, tip = rig.j("RightHand"), rig.hand_tip("Right")
    fist = wrist.lerp(tip, 0.55)
    ahead = rig.forward()
    end = fist + ahead * 0.24 + Vector((0.0, 0.0, -0.03))
    blade = kit.cone_mesh("Blade", fist + ahead * 0.035, end, 0.024, 4, Vector((0.0, 0.0, 0.008)), 8)
    p = kit.points(blade)
    p[:, 0] = fist.x + (p[:, 0] - fist.x) * 0.22
    kit.set_points(blade, p)
    guard = kit.sphere_mesh("Guard", fist + ahead * 0.03, 0.02, 10, 6, scale=(0.6, 0.35, 1.7))
    grip = kit.cone_mesh("Grip", fist - ahead * 0.05, fist + ahead * 0.035, 0.012, 8, Vector(), 2)
    return [(blade, (0.6, 0.6, 0.62), 0.28, 1.0), (guard, (0.32, 0.27, 0.2), 0.45, 0.85), (grip, (0.11, 0.075, 0.05), 0.7, 0.0)]


def tatters(rig):
    """Strips torn half off the cloak's edge and the belt, hanging loose."""
    rng = random.Random(7)
    strips = []
    ahead = rig.forward()
    waist = rig.along("Hips", "Spine02", 0.55)
    for index in range(9):
        angle = math.pi * 0.5 + (index - 4) * 0.32 + rng.uniform(-0.1, 0.1)
        out = Vector((math.cos(angle) * 0.11, -math.sin(angle) * 0.085, 0.0))
        top = waist + out
        bottom = top + out.normalized() * 0.03 + Vector((0.0, 0.0, -rng.uniform(0.16, 0.3)))
        strip = hk.cloth_strip(f"Rag{index}", top, bottom, rng.uniform(0.035, 0.055), out, sway=0.01)
        strips.append((strip, RAGS[index % len(RAGS)]))
    return strips


def work_body(obj, waist, rig):
    """The skin, the wrappings and the belt, from where each vertex is."""
    p = kit.points(obj)
    centre = np.array(skull(rig))
    wraps = np.zeros(len(p))
    for side in ("Left", "Right"):
        d, t = kit.distance_to_segment(p, rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand"))
        wraps = np.maximum(wraps, (1.0 - kit.ease(0.034, 0.042, d)) * kit.ease(0.12, 0.2, t) * (1.0 - kit.ease(0.88, 0.96, t)))
        d, t = kit.distance_to_segment(p, rig.j(f"{side}Leg"), rig.j(f"{side}Foot"))
        wraps = np.maximum(wraps, (1.0 - kit.ease(0.048, 0.06, d)) * kit.ease(0.08, 0.16, t))
    wraps = np.maximum(wraps, 1.0 - kit.ease(0.06, 0.09, p[:, 2]))
    radial = np.linalg.norm((p - np.array(waist))[:, :2] / np.array([1.0, 0.75]), axis=1)
    belt = (1.0 - kit.ease(0.015, 0.026, np.abs(p[:, 2] - waist.z))) * kit.ease(0.075, 0.095, radial)
    pouch = (1.0 - kit.ease(0.025, 0.05, np.abs(p[:, 2] - (waist.z - 0.045)))) * kit.ease(0.09, 0.11, np.linalg.norm((p - np.array(waist))[:, :2], axis=1))
    leather = np.maximum(belt, pouch)
    face = 1.0 - kit.ease(0.08, 0.1, np.linalg.norm(p - centre, axis=1))
    hands = np.zeros(len(p))
    for side in ("Left", "Right"):
        hands = np.maximum(hands, 1.0 - kit.ease(0.06, 0.085, np.linalg.norm(p - np.array(rig.hand_tip(side, 0.05)), axis=1)))
    skin = np.maximum(face, hands) * (1.0 - wraps)
    shirt = 1.0 - np.maximum.reduce([skin, wraps, leather])
    weave = kit.value_noise(p * np.array([700.0, 700.0, 140.0]), seed=3) - 0.5
    folds = kit.fbm(p * np.array([40.0, 40.0, 8.0]), 3, seed=5) - 0.5
    bands = np.abs(np.sin(p[:, 2] * 240.0 + kit.fbm(p * 30.0, 2, seed=9) * 5.0))
    veins = kit.ease(0.48, 0.52, kit.fbm(p * np.array([90.0, 90.0, 30.0]), 3, seed=10))
    amount = shirt * (folds * 0.005 + weave * 0.001)
    amount += wraps * (bands * 0.0028 + weave * 0.0009)
    amount += skin * ((kit.fbm(p * 220.0, 3, seed=11) - 0.5) * 0.0014 + veins * 0.0006)
    amount += leather * (kit.fbm(p * 120.0, 2, seed=13) - 0.5) * 0.0014
    kit.push(obj, amount)
    grime = kit.fbm(p * 18.0, 3, seed=15)
    shirt_colour = kit.mix(RAGS[1], RAGS[3], grime)
    wrap_colour = kit.mix(WRAPS, [0.16, 0.13, 0.09], grime) * (0.8 + 0.35 * bands)[:, None]
    wrap_colour = kit.mix(wrap_colour, [0.2, 0.06, 0.04], kit.ease(0.7, 0.85, kit.fbm(p * 25.0, 2, seed=16)) * 0.5)
    flesh = kit.mix(SKIN, [0.22, 0.2, 0.19], kit.fbm(p * 60.0, 2, seed=19))
    flesh = kit.mix(flesh, [0.17, 0.2, 0.16], veins * 0.4)
    colour = kit.mix(kit.mix(kit.mix(shirt_colour, wrap_colour, wraps), flesh, skin), LEATHER, leather)
    kit.paint_array(obj, "colour", colour)
    kit.paint_array(obj, "rough", 0.92 - 0.3 * skin - 0.4 * leather)
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def work_cloth(obj, base, seed, folds_depth=0.008):
    p = kit.points(obj)
    folds = kit.fbm(p * np.array([26.0, 26.0, 5.0]), 3, seed=seed) - 0.5
    weave = kit.value_noise(p * np.array([800.0, 800.0, 160.0]), seed=seed + 1) - 0.5
    kit.push(obj, folds * folds_depth + weave * 0.0011)
    p = kit.points(obj)
    grime = kit.fbm(p * 16.0, 3, seed=seed + 2)
    colour = kit.mix(base, np.array(base) * 0.5, grime)
    # Wet and filthy towards the hem.
    colour = kit.mix(colour, [0.05, 0.045, 0.035], kit.ease(0.5, 0.15, p[:, 2]) * 0.6)
    colour = kit.mix(colour, [0.06, 0.05, 0.04], kit.ease(0.6, 0.85, kit.fbm(p * 25.0, 2, seed=seed + 3)) * 0.5)
    kit.paint_array(obj, "colour", colour)
    kit.paint_array(obj, "rough", np.full(len(p), 0.94))
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def plain(obj, colour, rough, metal=0.0):
    count = len(obj.data.vertices)
    kit.paint_array(obj, "colour", np.tile(np.array(colour), (count, 1)))
    kit.paint_array(obj, "rough", np.full(count, rough))
    kit.paint_array(obj, "metal", np.full(count, metal))


def main():
    options = kit.args()
    out = options.get("out", os.path.join(hk.MODELS, ID))
    previews = os.path.abspath(options.get("previews", os.path.join(hk.ROOT, "art_review", "creatures", ID)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    rig = hk.Rig("skeleton_rattler")
    kit.log("body")
    body_obj, waist = body(rig)
    kit.subdivide(body_obj, 1)
    work_body(body_obj, waist, rig)
    kit.log("cloak")
    cloak = hk.hooded_cloak(rig, skull(rig), hem=0.3, flare=1.45, slit=0.42, seed=3, wide=0.85)
    work_cloth(cloak, CLOAK, 21)
    pieces = []
    for obj, colour in tatters(rig):
        work_cloth(obj, colour, 31 + len(pieces), folds_depth=0.004)
        pieces.append(obj)
    for obj, colour, rough, metal in knife(rig):
        plain(obj, colour, rough, metal)
        pieces.append(obj)
    centre = skull(rig)
    ahead, up = rig.forward(), Vector((0.0, 0.0, 1.0))
    across = ahead.cross(up).normalized()
    for side in (-1.0, 1.0):
        eye = kit.sphere_mesh("Eye", centre + ahead * 0.058 * 0.92 + across * side * 0.03 * 0.92 + up * 0.012 * 0.92, 0.0085, 10, 6)
        plain(eye, (0.8, 0.58, 0.1), 0.08)
        pieces.append(eye)
    if stage != "high":
        kit.log("game mesh")
        body_low = kit.game_mesh(body_obj, "ThiefLow", 7000, voxel=0.006)
        cloak_low = kit.game_mesh(cloak, "CloakLow", 3600, voxel=0.006)
        pieces_low = [kit.game_mesh(piece, piece.name + "_low", 200) for piece in pieces]
    high = kit.join([body_obj, cloak] + pieces, "ThiefHigh")
    kit.set_material(high, kit.surface_material("ThiefSurface", metal_layer="metal"))
    kit.log("high-poly triangles:", kit.triangles(high))
    side_eye, front_eye, target = (2.3, -1.0, 1.0), (0.55, -2.5, 1.0), (0.0, 0.05, 0.7)
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=45, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=45, samples=32)
        return
    body_count = len(body_low.data.vertices)
    low = kit.join([body_low, cloak_low] + pieces_low, ID)
    kit.log("game mesh triangles:", kit.triangles(low))
    kit.unwrap(low)
    kit.log("bake")
    images = kit.bake_maps(high, low, size=1024)
    kit.save_images(images, os.path.join(previews, "textures"), ID)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=side_eye, target=target, lens=45, samples=32)
    kit.preview([low], os.path.join(previews, "low_front.png"), eye=front_eye, target=target, lens=45, samples=32)
    if stage == "low":
        return
    kit.log("rig")
    missing = kit.skin(low, rig.armature, body_vertices=body_count)
    kit.log("weighted by nearest bone:", missing)
    kit.limit_weights(low, 4)
    hk.export_model(low, rig, out, POSES)
    kit.log("written", out)


if __name__ == "__main__":
    main()
