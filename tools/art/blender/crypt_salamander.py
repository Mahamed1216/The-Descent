"""The crypt salamander (13 October 2026): long, low and black, splayed on four short legs, a
wide flat head, and spots along its back that burn like coals.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/crypt_salamander.py -- [--stage high|low|all]
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))

import descent_kit as kit  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Quaternion, Vector  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
ID = "crypt_salamander"
HIDE = (0.03, 0.026, 0.025)
COAL = (1.0, 0.42, 0.06)
SPINE = [(0.0, -0.36, 0.11), (0.0, -0.22, 0.12), (0.0, -0.05, 0.125), (0.0, 0.12, 0.115), (0.02, 0.28, 0.09), (0.05, 0.44, 0.06), (0.05, 0.6, 0.035), (0.02, 0.74, 0.02)]
RADII = [0.05, 0.065, 0.075, 0.068, 0.05, 0.035, 0.022, 0.01]
SPOTS = [(-0.03, -0.18, 0.17), (0.035, -0.08, 0.19), (-0.03, 0.02, 0.19), (0.03, 0.12, 0.175), (-0.02, 0.24, 0.14), (0.04, 0.34, 0.11), (0.0, 0.46, 0.085), (0.04, 0.56, 0.06), (0.05, -0.3, 0.155), (-0.05, -0.3, 0.155)]
LEGS = [(-0.15, "Fore"), (0.12, "Hind")]


def body_clay():
    clay = kit.Clay("SalamanderClay")
    clay.stroke(list(zip([Vector(p) for p in SPINE], RADII)))
    # A wide flat head with a broad mouth.
    clay.ellipsoid(Vector((0.0, -0.42, 0.105)), Vector((0.065, 0.075, 0.035)))
    clay.ellipsoid(Vector((0.0, -0.47, 0.095)), Vector((0.055, 0.04, 0.025)))
    clay.ellipsoid(Vector((0.0, -0.46, 0.085)), Vector((0.05, 0.05, 0.004)), negative=True)
    for side in (-1.0, 1.0):
        clay.ball(Vector((side * 0.042, -0.43, 0.135)), 0.016)
        for y, kind in LEGS:
            shoulder = Vector((side * 0.06, y, 0.1))
            elbow = Vector((side * 0.15, y - 0.02, 0.1))
            foot = Vector((side * 0.19, y - 0.05, 0.012))
            clay.stroke([(shoulder, 0.03), (elbow, 0.022), (foot, 0.016)])
            for toe in range(4):
                angle = (toe - 1.5) * 0.45
                tip = foot + Vector((side * 0.035 * math.cos(angle), -0.035 * math.sin(angle) - 0.012, -0.004))
                clay.stroke([(foot, 0.009), (tip, 0.006)], sides=8)
                clay.ball(tip, 0.0075)
    return clay.to_mesh("SalamanderBody", voxel=0.0025, smooth=5)


def work(obj):
    p = kit.points(obj)
    n = kit.normals(obj)
    spots = np.zeros(len(p))
    for at in SPOTS:
        spots = np.maximum(spots, 1.0 - kit.ease(0.012, 0.024, np.linalg.norm(p - np.array(at), axis=1)))
    belly = kit.ease(0.1, -0.5, n[:, 2])
    pores = kit.cells(p * 160.0, seed=3)
    warts = np.clip(0.35 - pores[0], 0.0, 0.35)
    amount = (1.0 - spots) * (warts * 0.004 + (kit.fbm(p * 220.0, 2, seed=5) - 0.5) * 0.001) + spots * 0.0025
    kit.push(obj, amount)
    p = kit.points(obj)
    colour = kit.mix(HIDE, [0.07, 0.05, 0.045], kit.fbm(p * 30.0, 3, seed=7))
    colour = kit.mix(colour, [0.11, 0.06, 0.04], belly * 0.6)
    # The coals: white-hot at the heart, orange, then dull red into the hide.
    heart = kit.ease(0.6, 1.0, spots)
    glow = kit.mix(kit.mix([0.25, 0.04, 0.01], COAL, kit.ease(0.2, 0.6, spots)), [1.0, 0.85, 0.5], heart)
    colour = kit.mix(colour, glow, kit.ease(0.05, 0.3, spots))
    kit.paint_array(obj, "colour", colour)
    kit.paint_array(obj, "rough", 0.35 + 0.4 * belly - 0.2 * spots)
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def eyes():
    made = []
    for side in (-1.0, 1.0):
        eye = kit.sphere_mesh("Eye", (side * 0.044, -0.437, 0.14), 0.0095, 12, 8)
        count = len(eye.data.vertices)
        kit.paint_array(eye, "colour", np.tile(np.array([1.0, 0.55, 0.08]), (count, 1)))
        kit.paint_array(eye, "rough", np.full(count, 0.05))
        kit.paint_array(eye, "metal", np.zeros(count))
        made.append(eye)
    return made


def skeleton():
    bones = kit.Skeleton()
    bones.bone("Hips", Vector((0.0, 0.12, 0.115)), Vector((0.0, -0.05, 0.125)))
    bones.bone("Chest", Vector((0.0, -0.05, 0.125)), Vector((0.0, -0.22, 0.12)), "Hips")
    bones.bone("Head", Vector((0.0, -0.22, 0.12)), Vector((0.0, -0.5, 0.095)), "Chest")
    tail = [Vector((0.0, 0.12, 0.115))] + [Vector(p) for p in SPINE[4:]]
    bones.chain([f"Tail{index + 1}" for index in range(len(tail) - 1)], tail, "Hips")
    for mark, side in (("L", 1.0), ("R", -1.0)):
        for y, kind in LEGS:
            parent = "Chest" if kind == "Fore" else "Hips"
            shoulder = Vector((side * 0.06, y, 0.1))
            elbow = Vector((side * 0.15, y - 0.02, 0.1))
            foot = Vector((side * 0.19, y - 0.05, 0.012))
            bones.chain([f"{kind}Upper{mark}", f"{kind}Lower{mark}"], [shoulder, elbow, foot], parent)
    return bones


X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))


def animate(rig):
    rest = kit.Rest(rig)
    stride = 0.5
    ground = 1.4
    on_floor = 0.6
    travel = ground * stride * on_floor
    feet_home = {}
    for mark in ("L", "R"):
        for y, kind in LEGS:
            feet_home[(kind, mark)] = rest.tail[f"{kind}Lower{mark}"].copy()
    phases = {("Fore", "L"): 0.0, ("Hind", "R"): 0.0, ("Fore", "R"): 0.5, ("Hind", "L"): 0.5}

    def build(shift, wave=0.0, phase=0.0, head=0.0, head_turn=0.0, feet=None, roll=0.0):
        whole = Quaternion(Y, -roll) @ Quaternion(Z, wave * math.sin(phase))
        turns = {"Hips": whole}
        turns["Chest"] = whole @ Quaternion(Z, -wave * 1.6 * math.sin(phase))
        turns["Head"] = turns["Chest"] @ Quaternion(Z, wave * 0.8 * math.sin(phase) + head_turn) @ Quaternion(X, head)
        previous = whole
        for index in range(len(SPINE) - 4):
            previous = previous @ Quaternion(Z, wave * 1.4 * math.sin(phase - 0.9 * (index + 1)))
            turns[f"Tail{index + 1}"] = previous
        for (kind, mark), foot in (feet or feet_home).items():
            side = 1.0 if mark == "L" else -1.0
            kit.reach(rest, turns, f"{kind}Upper{mark}", f"{kind}Lower{mark}", foot, Vector((0.0, 0.0, 1.0)), shift)
        return turns, shift

    def idle(t):
        breath = math.sin(t * math.tau / 2.0)
        return build(Vector((0.0, 0.0, 0.002 * breath)), wave=0.05, phase=t * math.tau / 4.0, head=0.04 * breath, head_turn=0.25 * math.sin(t * math.tau / 4.0))

    def walk(t):
        cycle = t / stride
        feet = {}
        for key, home in feet_home.items():
            phase = (cycle + phases[key]) % 1.0
            if phase < on_floor:
                feet[key] = home + Vector((0.0, -travel * 0.5 + travel * phase / on_floor, 0.0))
            else:
                along = (phase - on_floor) / (1.0 - on_floor)
                swing = 0.5 - 0.5 * math.cos(math.pi * along)
                feet[key] = home + Vector((0.0, travel * 0.5 - travel * swing, 0.025 * math.sin(math.pi * along)))
        return build(Vector(), wave=0.22, phase=cycle * math.tau, feet=feet)

    lands = 0.25

    def bite(t):
        wind = kit.smoothstep(0.0, lands - 0.05, t) * (1.0 - kit.smoothstep(lands - 0.05, lands, t))
        lunge = kit.smoothstep(lands - 0.06, lands, t) * (1.0 - kit.smoothstep(lands + 0.1, 0.65, t))
        return build(Vector((0.0, 0.03 * wind - 0.07 * lunge, 0.0)), wave=0.1 * wind, phase=1.0, head=0.3 * wind - 0.15 * lunge)

    def flinch(t):
        jolt = math.sin(math.pi * kit.smoothstep(0.0, 0.4, t))
        return build(Vector((0.0, 0.03 * jolt, 0.0)), wave=0.3 * jolt, phase=t * 12.0, head=0.3 * jolt, roll=0.2 * jolt)

    def die(t):
        over = kit.smoothstep(0.1, 0.7, t)
        turns, shift = build(Vector((0.0, 0.0, 0.06 * math.sin(math.pi * over) + 0.03 * over)), wave=0.3 * (1.0 - over), phase=t * 10.0, roll=math.pi * over)
        for mark in ("L", "R"):
            for y, kind in LEGS:
                turns[f"{kind}Upper{mark}"] = turns["Hips"] @ Quaternion(X, 0.8 * over)
                turns[f"{kind}Lower{mark}"] = turns[f"{kind}Upper{mark}"] @ Quaternion(X, -1.2 * over)
        return turns, shift

    clips = {
        "idle": (4.0, True, idle),
        "walk": (stride * 2.0, True, walk),
        "attack": (0.65, False, bite),
        "hit": (0.4, False, flinch),
        "death": (1.2, False, die),
    }
    actions = {}
    for name, (seconds, looping, make) in clips.items():
        actions[name] = kit.animate(rig, name, seconds, looping, make)
    return actions, {"walk": {"ground_speed": ground}, "attack": {"strike_time": lands}}


def main():
    options = kit.args()
    out = options.get("out", os.path.join(ROOT, "art_review", "_fullres", "models", ID))
    previews = os.path.abspath(options.get("previews", os.path.join(ROOT, "art_review", "creatures", ID)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    body = body_clay()
    kit.subdivide(body, 1)
    work(body)
    small = eyes()
    if stage != "high":
        body_low = kit.game_mesh(body, "SalamanderLow", 6000, voxel=0.004)
        small_low = [kit.duplicate(part, part.name + "_low") for part in small]
    high = kit.join([body] + small, "SalamanderHigh")
    kit.set_material(high, kit.surface_material("SalamanderSurface", metal_layer="metal"))
    side_eye, front_eye, target = (0.9, -0.45, 0.4), (0.3, -1.0, 0.35), (0.0, -0.05, 0.08)
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=40, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=40, samples=32)
        return
    low = kit.join([body_low] + small_low, ID)
    kit.unwrap(low)
    images = kit.bake_maps(high, low, size=1024, extrusion=0.006, distance=0.015)
    kit.save_images(images, os.path.join(previews, "textures"), ID)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=side_eye, target=target, lens=40, samples=32)
    if stage == "low":
        return
    rig = skeleton().build("SalamanderRig")
    kit.log("weighted by nearest bone:", kit.skin(low, rig))
    kit.limit_weights(low, 4)
    actions, notes = animate(rig)
    kit.export_poses(low, rig, actions, out, notes)
    kit.log("written", out)


if __name__ == "__main__":
    main()
