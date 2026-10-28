"""The robed and cloaked folk of the deep (13 October 2026), built round the player's skeleton
so each moves with the player's own clips:

    void_assassin   tall and thin, a short hooded cloak over strapped leathers, two points of
                    violet in the hood, a blade of void-glass in each hand
    hollow_witch    a robe to the floor, a cowl over a pale gaunt face, a crooked staff
    lamplighter     a keeper's robe, hood drawn low, a long pole held out before it with a lamp
                    of white-gold hung from its end

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/robed_folk.py -- --species void_assassin [--stage high|low|all]
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import armour_kit as ak  # noqa: E402
import descent_kit as kit  # noqa: E402
import humanoid_kit as hk  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

UP = Vector((0.0, 0.0, 1.0))
SPECIES = {
    "void_assassin": {"cloak": (0.035, 0.03, 0.045), "under": (0.07, 0.055, 0.06), "skin": (0.3, 0.27, 0.32), "eyes": (0.75, 0.45, 1.0), "hem": 0.62, "flare": 1.25, "slit": 0.5},
    "hollow_witch": {"cloak": (0.11, 0.075, 0.13), "under": (0.08, 0.06, 0.09), "skin": (0.5, 0.48, 0.52), "eyes": (0.75, 0.45, 1.0), "hem": 0.02, "flare": 1.9, "slit": 0.12},
    "lamplighter": {"cloak": (0.2, 0.17, 0.12), "under": (0.12, 0.1, 0.07), "skin": (0.45, 0.41, 0.35), "eyes": (0.95, 0.85, 0.55), "hem": 0.06, "flare": 1.7, "slit": 0.1},
}
POSES = ["idle", "walk", "attack", "hit", "death"]


def head_centre(rig):
    return rig.j("Head") + Vector((0.0, -0.02, 0.09)) * rig.scale


def void_blades(rig):
    parts = []
    for side in ("Right", "Left"):
        at = ak.fist(rig, side)
        ahead = rig.forward()
        tip = at + ahead * 0.34 + UP * 0.05
        blade = kit.cone_mesh("VoidBlade", at + ahead * 0.03, tip, 0.028, 4, UP * 0.01, 8)
        p = kit.points(blade)
        across = ahead.cross(UP).normalized()
        offset = p - np.array(at)
        p -= np.outer(offset @ np.array(across), np.array(across)) * 0.75
        kit.set_points(blade, p)
        grip = kit.cone_mesh("Grip", at - ahead * 0.05, at + ahead * 0.035, 0.013, 8, Vector(), 2)
        parts.append((blade, (0.5, 0.3, 0.85), 0.04, 0.0))
        parts.append((grip, (0.06, 0.05, 0.07), 0.6, 0.0))
    return parts


def witch_staff(rig):
    at = ak.fist(rig, "Right")
    axis = ak.grip_axis(rig, lean=2.6)
    butt = at - axis * 0.75
    top = at + axis * 1.0
    clay = kit.Clay("Staff")
    clay.stroke([(butt, 0.018), (at, 0.02), (top - axis * 0.15, 0.022), (top + rig.forward() * 0.08 + UP * 0.06, 0.02), (top + rig.forward() * 0.1 - UP * 0.04, 0.016)])
    clay.ball(top + rig.forward() * 0.06 + UP * 0.05, 0.035)
    staff = clay.to_mesh("Staff", voxel=0.004, smooth=2)
    charm = kit.sphere_mesh("Charm", top + rig.forward() * 0.1 - UP * 0.09, 0.025, 12, 8)
    return [(staff, (0.12, 0.09, 0.06), 0.8, 0.0), (charm, (0.6, 0.35, 0.9), 0.1, 0.0)]


def lamp_pole(rig):
    at = ak.fist(rig, "Right")
    ahead = rig.forward()
    axis = (ahead * 1.0 + UP * 0.55).normalized()
    butt = at - axis * 0.4
    end = at + axis * 1.3
    pole = kit.cone_mesh("Pole", butt, end, 0.017, 10, Vector(), 2)
    hook = kit.cone_mesh("Hook", end, end + ahead * 0.08 - UP * 0.1, 0.009, 6, ahead * 0.03, 4)
    lamp_at = end + ahead * 0.08 - UP * 0.2
    cage = kit.sphere_mesh("LampCage", lamp_at, 0.06, 8, 6, scale=(1.0, 1.0, 1.35))
    glow = kit.sphere_mesh("LampGlow", lamp_at, 0.045, 12, 8, scale=(1.0, 1.0, 1.3))
    cap = kit.cone_mesh("LampCap", lamp_at + UP * 0.07, lamp_at + UP * 0.12, 0.05, 8, Vector(), 2)
    return [
        (pole, (0.2, 0.15, 0.09), 0.7, 0.0),
        (hook, (0.55, 0.46, 0.25), 0.35, 1.0),
        (cage, (0.55, 0.46, 0.25), 0.35, 1.0),
        (glow, (1.0, 0.92, 0.66), 0.05, 0.0),
        (cap, (0.55, 0.46, 0.25), 0.35, 1.0),
    ]


def straps(rig, colour):
    """Leather straps crossing the chest and belted at the waist, for the assassin's leathers."""
    clay = kit.Clay("Straps")
    s = rig.scale
    ahead = rig.forward()
    chest = rig.along("Spine01", "Spine", 0.55)
    for sign in (-1.0, 1.0):
        top = rig.j("LeftArm" if sign > 0 else "RightArm") + ahead * 0.04 - UP * 0.02
        bottom = rig.j("Hips") + Vector((-sign * 0.12, 0.0, 0.05)) + ahead * 0.1
        clay.stroke([(top, 0.012), (chest + ahead * 0.115 + Vector((sign * 0.02, 0.0, 0.0)), 0.012), (bottom, 0.012)], sides=8)
    waist = rig.along("Hips", "Spine02", 0.5)
    for step in range(28):
        angle = math.tau * step / 28
        clay.ball(waist + Vector((math.cos(angle) * 0.14, math.sin(angle) * 0.11, 0.0)), 0.016)
    obj = clay.to_mesh("Straps", voxel=0.004, smooth=2)
    ak.plain(obj, colour, 0.55)
    return obj


def main():
    options = kit.args()
    species = options.get("species", "void_assassin")
    spec = SPECIES[species]
    out = options.get("out", os.path.join(hk.MODELS, species))
    previews = os.path.abspath(options.get("previews", os.path.join(hk.ROOT, "art_review", "creatures", species)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    rig = hk.Rig("player")
    kit.log("body", species)
    clay = kit.Clay("Body")
    thin = 0.85 if species != "lamplighter" else 0.95
    hk.anatomy(clay, rig, bulk=thin, limb=thin)
    centre = head_centre(rig)
    hk.face(clay, centre, rig.forward(), size=0.95, gaunt=1.0 if species == "hollow_witch" else 0.4, nose=1.2 if species == "hollow_witch" else 1.0)
    boots, bracers, belt = hk.leathers(clay, rig)
    body = clay.to_mesh("Body", voxel=0.0035, smooth=6)
    kit.subdivide(body, 1)
    p = kit.points(body)
    face = 1.0 - kit.ease(0.085, 0.105, np.linalg.norm(p - np.array(centre), axis=1))
    hands = np.zeros(len(p))
    for side in ("Left", "Right"):
        hands = np.maximum(hands, 1.0 - kit.ease(0.06, 0.09, np.linalg.norm(p - np.array(rig.hand_tip(side, 0.05)), axis=1)))
    eye_level = centre.z + 0.012
    if species == "void_assassin":
        # Masked to the eyes, gloved.
        skin = face * (1.0 - kit.ease(0.018, 0.03, np.abs(p[:, 2] - eye_level)))
    else:
        skin = np.maximum(face, hands)
    leather = np.maximum.reduce([boots(p), bracers(p), belt(p)]) * (1.0 - skin)
    folds = kit.fbm(p * np.array([26.0, 26.0, 7.0]), 3, seed=4) - 0.5
    seams = 1.0 - kit.ease(0.0, 0.004, np.abs(np.mod(p[:, 0] * 9.0 + p[:, 2] * 3.0, 1.0) - 0.5) - 0.48)
    creases = kit.fbm(p * 90.0, 3, seed=5) - 0.5
    cloth = (1.0 - skin) * (1.0 - leather)
    amount = cloth * (folds * 0.007 + creases * 0.0015 - seams * 0.0008)
    amount += leather * (creases * 0.002 + (kit.fbm(p * 220.0, 2, seed=6) - 0.5) * 0.001)
    amount += skin * (kit.fbm(p * 200.0, 3, seed=3) - 0.5) * 0.0012
    kit.push(body, amount)
    p = kit.points(body)
    flesh = kit.mix(spec["skin"], np.array(spec["skin"]) * 0.6, kit.fbm(p * 50.0, 2, seed=5))
    fabric = kit.mix(spec["under"], np.array(spec["under"]) * 0.45, kit.fbm(p * 14.0, 3, seed=6))
    fabric = fabric * (0.8 + 0.4 * (folds + 0.5))[:, None]
    hide = kit.mix([0.085, 0.05, 0.03], [0.04, 0.025, 0.018], kit.fbm(p * 30.0, 2, seed=7))
    colour = kit.mix(kit.mix(fabric, hide, leather), flesh, skin)
    kit.paint_array(body, "colour", colour)
    kit.paint_array(body, "rough", 0.92 - 0.45 * skin - 0.35 * leather)
    kit.paint_array(body, "metal", np.zeros(len(p)))
    pieces = []
    cloak = hk.hooded_cloak(rig, centre, hem=spec["hem"], flare=spec["flare"], slit=spec["slit"], seed=7, wide=0.95, folds=(13, 0.016))
    ak.finish_cloth(cloak, spec["cloak"], seed=8)
    pieces.append(cloak)
    if species != "void_assassin":
        # A robe's sleeves, belling at the wrists.
        for index, side in enumerate(("Left", "Right")):
            arm = hk.sleeve(rig, side, cuff=0.105 if species == "hollow_witch" else 0.09)
            ak.finish_cloth(arm, spec["cloak"], seed=20 + index)
            pieces.append(arm)
    held = []
    if species == "void_assassin":
        pieces.append(straps(rig, (0.08, 0.05, 0.035)))
        held = void_blades(rig)
    elif species == "hollow_witch":
        held = witch_staff(rig)
    else:
        held = lamp_pole(rig)
    for obj, colour, rough, metal in held:
        if metal > 0.5:
            ak.finish_plate(obj, colour, rough=rough, wear=0.6, seed=12)
        else:
            ak.plain(obj, colour, rough, metal)
        pieces.append(obj)
    ahead = rig.forward()
    across = ahead.cross(UP).normalized()
    for side in (-1.0, 1.0):
        eye = kit.sphere_mesh("Eye", centre + ahead * 0.058 * 0.95 + across * side * 0.03 * 0.95 + UP * 0.012 * 0.95, 0.009, 10, 6)
        ak.plain(eye, spec["eyes"], 0.05)
        pieces.append(eye)
    if stage != "high":
        body_low = kit.game_mesh(body, "BodyLow", 6000, voxel=0.007)
        pieces_low = [kit.game_mesh(piece, piece.name + "_low", 4200 if piece.name.startswith("Cloak") else (900 if piece.name.startswith("Sleeve") else 500)) for piece in pieces]
    high = kit.join([body] + pieces, "RobedHigh")
    kit.set_material(high, kit.surface_material("RobedSurface", metal_layer="metal"))
    kit.log("high-poly triangles:", kit.triangles(high))
    side_eye, front_eye, target = (2.4, -1.0, 1.25), (0.6, -2.6, 1.2), (0.0, 0.0, 0.95)
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=45, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=45, samples=32)
        return
    body_count = len(body_low.data.vertices)
    low = kit.join([body_low] + pieces_low, species)
    kit.log("game mesh triangles:", kit.triangles(low))
    kit.unwrap(low)
    images = kit.bake_maps(high, low, size=1024)
    kit.save_images(images, os.path.join(previews, "textures"), species)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=side_eye, target=target, lens=45, samples=32)
    kit.preview([low], os.path.join(previews, "low_front.png"), eye=front_eye, target=target, lens=45, samples=32)
    if stage == "low":
        return
    kit.log("weighted by nearest bone:", kit.skin(low, rig.armature, body_vertices=body_count))
    kit.limit_weights(low, 4)
    hk.export_model(low, rig, out, POSES)
    kit.log("written", out)


if __name__ == "__main__":
    main()
