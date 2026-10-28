"""The plague carrier (13 October 2026): a body swollen with plague, its hide grey-green and
split with sores, boils clustered on its back and shoulders, rags still tied round its gut and
limbs, a small head sunk between its shoulders, eyes clouded white.

Built round the bone hulk's skeleton at three quarters of its size, so it lumbers as the hulk
does.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/plague_carrier.py -- [--stage high|low|all]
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

ID = "plague_carrier"
POSES = ["idle", "walk", "attack", "hit", "death"]
SCALE = 0.75

HIDE = (0.17, 0.21, 0.13)
HIDE_DARK = (0.07, 0.09, 0.055)
BRUISE = (0.28, 0.18, 0.24)
SORE = (0.5, 0.6, 0.12)
RAW = (0.42, 0.12, 0.09)
RAG = (0.3, 0.26, 0.19)


def skull(rig):
    return rig.j("Head") + Vector((0.0, -0.08, 0.06))


def body(rig):
    """A body gone to swelling: a gut hanging forward and low, a hump of a back, shoulders like
    sacks, the neck sunk into them, limbs thick and puffed, big hands and flat feet."""
    clay = kit.Clay("CarrierClay")
    ahead = rig.forward()
    up = Vector((0.0, 0.0, 1.0))
    hips, chest = rig.j("Hips"), rig.along("Spine01", "Spine", 0.6)
    clay.ellipsoid(hips + ahead * 0.02 - up * 0.06, (0.27, 0.2, 0.17))
    clay.ellipsoid(rig.along("Hips", "Spine02", 0.6) + ahead * 0.14, (0.3, 0.27, 0.3))
    clay.ellipsoid(rig.along("Hips", "Spine02", 0.1) + ahead * 0.17 - up * 0.08, (0.25, 0.2, 0.18))
    clay.ellipsoid(chest - ahead * 0.02, (0.33, 0.24, 0.22))
    clay.ellipsoid(chest - ahead * 0.15 + up * 0.06, (0.27, 0.17, 0.19))
    clay.ellipsoid(rig.j("neck") + ahead * 0.01 - up * 0.02, (0.19, 0.17, 0.11))
    for side in ("Left", "Right"):
        shoulder = rig.j(f"{side}Arm")
        clay.ball(shoulder.lerp(rig.j("Spine"), 0.15) + up * 0.02, 0.15)
        elbow, wrist = rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand")
        clay.stroke([(shoulder, 0.125), (shoulder.lerp(elbow, 0.45), 0.115), (elbow, 0.088)])
        clay.stroke([(elbow, 0.09), (elbow.lerp(wrist, 0.35), 0.112), (elbow.lerp(wrist, 0.75), 0.085), (wrist, 0.064)])
        hk.hand(clay, rig, side, limb=2.1, bony=2.0)
        hip, knee, ankle = rig.j(f"{side}UpLeg"), rig.j(f"{side}Leg"), rig.j(f"{side}Foot")
        clay.stroke([(hip, 0.15), (hip.lerp(knee, 0.35), 0.15), (knee, 0.105)])
        clay.stroke([(knee, 0.105), (knee.lerp(ankle, 0.3), 0.12), (knee.lerp(ankle, 0.8), 0.08), (ankle, 0.07)])
        ball, toe = rig.j(f"{side}ToeBase"), rig.toe_tip(side, 0.09)
        heel = ankle - (ball - ankle).normalized() * 0.05
        heel.z = 0.05
        clay.stroke([(heel, 0.055), (ankle.lerp(ball, 0.5), 0.07), (ball, 0.062), (toe, 0.045)])
    centre = skull(rig)
    hk.face(clay, centre, ahead, size=1.32, gaunt=0.0, nose=1.5)
    # Jowls hanging off the jaw, and the jaw dropped open.
    for side in (-1.0, 1.0):
        clay.ball(centre + ahead * 0.045 + Vector((side * 0.08, 0.0, -0.1)), 0.065)
    clay.ellipsoid(centre + ahead * 0.11 - up * 0.1, (0.042, 0.04, 0.028), negative=True)
    return clay.to_mesh("CarrierBody", voxel=0.005, smooth=10)


def work_body(obj, rig):
    ahead = np.array(rig.forward())
    # Boils clustered over the back and shoulders, and a few on the gut, raised out of the hide.
    back_middle = np.array(rig.along("Spine01", "Spine", 0.7))

    def on_back(p, n):
        behind = (p - back_middle) @ ahead < 0.05
        return behind & (n[:, 2] > -0.2) & (p[:, 2] > rig.j("Hips").z + 0.15) & (p[:, 2] < rig.j("neck").z + 0.02)

    gut_middle = np.array(rig.along("Hips", "Spine02", 0.6) + rig.forward() * 0.14)

    def on_gut(p, n):
        return (np.linalg.norm(p - gut_middle, axis=1) < 0.34) & ((p - gut_middle) @ ahead > 0.12)

    rng = np.random.default_rng(5)
    spots = kit.surface_spots(obj, 30, on_back, seed=3, spacing=0.06) + kit.surface_spots(obj, 8, on_gut, seed=4, spacing=0.08)
    radii = rng.uniform(0.03, 0.065, len(spots))
    heights = radii * rng.uniform(0.45, 0.8, len(spots))
    swollen = kit.swell(obj, spots, radii, heights)
    p = kit.points(obj)
    waist = np.array(rig.along("Hips", "Spine02", 0.45))
    radial = np.linalg.norm((p - waist)[:, :2], axis=1)
    rags = np.zeros(len(p))
    for height in (-0.02, 0.15):
        rags = np.maximum(rags, (1.0 - kit.ease(0.025, 0.04, np.abs(p[:, 2] - (waist[2] + height)))) * kit.ease(0.15, 0.2, radial))
    for side in ("Left", "Right"):
        d, t = kit.distance_to_segment(p, rig.j(f"{side}ForeArm"), rig.j(f"{side}Hand"))
        rags = np.maximum(rags, (1.0 - kit.ease(0.11, 0.13, d)) * (1.0 - kit.ease(0.04, 0.07, np.abs(t - 0.6))))
        d, t = kit.distance_to_segment(p, rig.j(f"{side}UpLeg"), rig.j(f"{side}Leg"))
        rags = np.maximum(rags, (1.0 - kit.ease(0.16, 0.19, d)) * (1.0 - kit.ease(0.05, 0.08, np.abs(t - 0.75))))
    rags *= 1.0 - swollen
    centre = np.array(skull(rig))
    mouth = 1.0 - kit.ease(0.03, 0.05, np.linalg.norm(p - (centre + ahead * 0.11 - np.array([0.0, 0.0, 0.1])), axis=1))
    sores = kit.ease(0.6, 0.7, kit.fbm(p * 6.0, 3, seed=5)) * (1.0 - swollen) * (1.0 - rags)
    cracks = (1.0 - kit.ease(0.0, 0.025, np.abs(kit.fbm(p * 22.0, 2, seed=7) - 0.5)))
    veins = 1.0 - kit.ease(0.0, 0.012, np.abs(kit.fbm(p * 14.0, 3, seed=9) - 0.5))
    folds = kit.fbm(p * np.array([24.0, 24.0, 60.0]), 3, seed=13) - 0.5
    amount = (1.0 - rags) * ((kit.fbm(p * 140.0, 3, seed=11) - 0.5) * 0.002 + folds * 0.005 + veins * 0.0012 - cracks * 0.0012)
    amount += sores * ((kit.fbm(p * 90.0, 2, seed=15) - 0.5) * 0.004 - 0.0025)
    amount += rags * (0.006 + np.abs(np.sin(p[:, 2] * 260.0 + p[:, 0] * 40.0)) * 0.0025 + (kit.fbm(p * 200.0, 2, seed=19) - 0.5) * 0.002)
    kit.push(obj, amount)
    mottle = kit.fbm(p * 9.0, 3, seed=21)
    hide = kit.mix(HIDE, HIDE_DARK, mottle)
    hide = kit.mix(hide, BRUISE, kit.ease(0.6, 0.75, kit.fbm(p * 5.0, 2, seed=23)) * 0.7)
    hide = kit.mix(hide, [0.13, 0.17, 0.1], veins * 0.6)
    hide = kit.mix(hide, [0.12, 0.1, 0.08], cracks * 0.5)
    sore = kit.mix(RAW, SORE, kit.ease(0.4, 0.7, kit.fbm(p * 50.0, 2, seed=25)))
    pus = kit.mix([0.62, 0.55, 0.18], [0.35, 0.08, 0.04], kit.ease(0.5, 0.95, swollen))
    colour = kit.mix(hide, sore, sores)
    colour = kit.mix(colour, pus, kit.ease(0.0, 0.3, swollen))
    colour = kit.mix(colour, kit.mix(RAG, [0.12, 0.1, 0.06], mottle), rags)
    colour = kit.mix(colour, [0.12, 0.03, 0.025], mouth)
    kit.paint_array(obj, "colour", colour)
    rough = 0.5 - 0.32 * kit.ease(0.0, 0.3, swollen) - 0.22 * sores + 0.42 * rags
    kit.paint_array(obj, "rough", rough)
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def loincloth(rig):
    """A filthy cloth hanging from the lower binding under the gut, and one behind."""
    waist = rig.along("Hips", "Spine02", 0.45) - Vector((0.0, 0.0, 0.02))
    ahead = rig.forward()
    pieces = []
    for index, (direction, out, length, width) in enumerate(((ahead, 0.28, 0.42, 0.3), (-ahead, 0.22, 0.38, 0.34))):
        top = waist + direction * out
        bottom = top + direction * 0.05 + Vector((0.0, 0.0, -length))
        pieces.append(hk.cloth_strip(f"Loincloth{index}", top, bottom, width, direction, thickness=0.007, sway=0.03))
    return pieces


def plain(obj, colour, rough, metal=0.0):
    count = len(obj.data.vertices)
    kit.paint_array(obj, "colour", np.tile(np.array(colour), (count, 1)))
    kit.paint_array(obj, "rough", np.full(count, rough))
    kit.paint_array(obj, "metal", np.full(count, metal))


def work_cloth(obj, base, seed):
    p = kit.points(obj)
    folds = kit.fbm(p * np.array([26.0, 26.0, 5.0]), 3, seed=seed) - 0.5
    kit.push(obj, folds * 0.006)
    p = kit.points(obj)
    grime = kit.fbm(p * 16.0, 3, seed=seed + 2)
    colour = kit.mix(base, np.array(base) * 0.45, grime)
    colour = kit.mix(colour, [0.25, 0.2, 0.06], kit.ease(0.65, 0.85, kit.fbm(p * 20.0, 2, seed=seed + 3)) * 0.5)
    kit.paint_array(obj, "colour", colour)
    kit.paint_array(obj, "rough", np.full(len(p), 0.9))
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def main():
    options = kit.args()
    out = options.get("out", os.path.join(hk.MODELS, ID))
    previews = os.path.abspath(options.get("previews", os.path.join(hk.ROOT, "art_review", "creatures", ID)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    rig = hk.Rig("bone_hulk", scale=SCALE)
    kit.log("body")
    body_obj = body(rig)
    kit.subdivide(body_obj, 1)
    work_body(body_obj, rig)
    pieces = []
    for cloth in loincloth(rig):
        work_cloth(cloth, RAG, 41 + len(pieces))
        pieces.append(cloth)
    centre = skull(rig)
    ahead, up = rig.forward(), Vector((0.0, 0.0, 1.0))
    across = ahead.cross(up).normalized()
    for side in (-1.0, 1.0):
        eye = kit.sphere_mesh("Eye", centre + ahead * 0.062 * 1.32 + across * side * 0.03 * 1.32 + up * 0.012 * 1.32, 0.016, 12, 8)
        plain(eye, (0.62, 0.64, 0.56), 0.15)
        pieces.append(eye)
    for index in range(6):
        side = -1.0 if index % 2 else 1.0
        base = centre + ahead * 0.115 + across * side * (0.01 + 0.008 * (index // 2)) - up * 0.078
        tooth = kit.cone_mesh("Tooth", base, base - up * 0.018, 0.005, 6, Vector(), 2)
        plain(tooth, (0.45, 0.4, 0.22), 0.4)
        pieces.append(tooth)
    if stage != "high":
        kit.log("game mesh")
        body_low = kit.game_mesh(body_obj, "CarrierLow", 10000, voxel=0.008)
        pieces_low = [kit.game_mesh(piece, piece.name + "_low", 300) for piece in pieces]
    high = kit.join([body_obj] + pieces, "CarrierHigh")
    kit.set_material(high, kit.surface_material("CarrierSurface", metal_layer="metal"))
    kit.log("high-poly triangles:", kit.triangles(high))
    side_eye, front_eye, target = (3.2, -1.4, 1.3), (0.8, -3.4, 1.25), (0.0, 0.0, 0.95)
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=45, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=45, samples=32)
        return
    body_count = len(body_low.data.vertices)
    low = kit.join([body_low] + pieces_low, ID)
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
