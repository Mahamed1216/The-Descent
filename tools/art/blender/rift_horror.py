"""The rift horror (13 October 2026), after the eyed horror of the owner's bestiary, in the Void's
colours: a mass of violet flesh hanging in the air a hand over the floor, eyes all over it, a
maw split down its front full of teeth, and tentacles hanging under it that coil and lash.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/rift_horror.py -- [--stage high|low|all]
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
ID = "rift_horror"
FLESH = (0.16, 0.08, 0.18)
FLESH_DEEP = (0.06, 0.025, 0.07)
MAW = (0.3, 0.04, 0.08)
EYE = (0.72, 0.45, 1.0)
CENTRE = Vector((0.0, 0.0, 1.35))
TENTACLES = 8
SEGMENTS = 5


def tentacle_points(index):
    """Where tentacle [index] hangs at rest: from under the mass, curving out and down to just
    over the floor."""
    angle = math.tau * index / TENTACLES + 0.2
    out = Vector((math.cos(angle), math.sin(angle), 0.0))
    start = CENTRE + out * 0.32 - Vector((0.0, 0.0, 0.3))
    points = [start]
    for step in range(1, SEGMENTS + 1):
        t = step / SEGMENTS
        points.append(start + out * (0.25 * math.sin(t * 2.0)) - Vector((0.0, 0.0, 0.88 * t)))
    return points


def body_clay():
    clay = kit.Clay("HorrorClay")
    clay.ellipsoid(CENTRE, (0.55, 0.5, 0.48))
    rng = random.Random(5)
    for lump in range(14):
        direction = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.6, 1))).normalized()
        clay.ball(CENTRE + Vector((direction.x * 0.5, direction.y * 0.45, direction.z * 0.42)), rng.uniform(0.12, 0.2))
    # The maw, split down the front.
    front = CENTRE + Vector((0.0, -0.5, -0.02))
    clay.ellipsoid(front, (0.12, 0.2, 0.3), negative=True)
    for side in (-1.0, 1.0):
        clay.ellipsoid(front + Vector((side * 0.15, 0.05, 0.0)), (0.07, 0.08, 0.32))
    for index in range(TENTACLES):
        points = tentacle_points(index)
        radii = [0.09, 0.075, 0.06, 0.045, 0.03, 0.014]
        clay.stroke(list(zip(points, radii)))
    return clay.to_mesh("HorrorBody", voxel=0.007, smooth=8)


def eye_places():
    rng = random.Random(11)
    places = []
    for index in range(26):
        theta = rng.uniform(-math.pi, math.pi)
        phi = rng.uniform(-0.4, 1.2)
        direction = Vector((math.cos(phi) * math.sin(theta), -math.cos(phi) * math.cos(theta), math.sin(phi)))
        if direction.y < -0.75 and abs(direction.z) < 0.4:
            continue
        places.append((CENTRE + Vector((direction.x * 0.57, direction.y * 0.53, direction.z * 0.5)), rng.uniform(0.05, 0.1), direction))
    return places[:22]


def work(obj):
    p = kit.points(obj)
    centres = [at for at, radius, direction in eye_places()]
    radii = [radius * 1.6 for at, radius, direction in eye_places()]
    sockets = kit.swell(obj, centres, radii, [r * 0.25 for r in radii])
    p = kit.points(obj)
    veins = 1.0 - kit.ease(0.0, 0.018, np.abs(kit.fbm(p * 7.0, 3, seed=3) - 0.5))
    folds = kit.fbm(p * np.array([6.0, 6.0, 14.0]), 3, seed=4) - 0.5
    pores = kit.cells(p * 60.0, seed=5)
    amount = folds * 0.02 + veins * 0.006 + np.clip(0.3 - pores[0], 0.0, 0.3) * 0.01
    tentacle = 1.0 - kit.ease(0.85, 1.0, p[:, 2])
    rings = np.abs(np.sin(p[:, 2] * 70.0)) * tentacle
    amount += rings * 0.004
    kit.push(obj, amount)
    p = kit.points(obj)
    front = CENTRE + Vector((0.0, -0.5, -0.02))
    maw = 1.0 - kit.ease(0.12, 0.2, np.linalg.norm((p - np.array(front)) / np.array([1.0, 1.4, 0.45]), axis=1))
    colour = kit.mix(FLESH, FLESH_DEEP, kit.fbm(p * 5.0, 3, seed=6))
    colour = kit.mix(colour, [0.4, 0.18, 0.5], veins * 0.6)
    colour = kit.mix(colour, [0.08, 0.02, 0.07], sockets * 0.8)
    colour = kit.mix(colour, MAW, maw)
    # Underneath, the tentacles pale towards their tips.
    colour = kit.mix(colour, [0.3, 0.18, 0.32], tentacle * kit.ease(0.9, 0.2, p[:, 2]) * 0.6)
    kit.paint_array(obj, "colour", colour)
    kit.paint_array(obj, "rough", 0.35 - 0.15 * maw + 0.2 * (1.0 - veins))
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def hard_parts():
    parts = []
    for at, radius, direction in eye_places():
        ball = kit.sphere_mesh("Eye", at + direction * radius * 0.2, radius, 14, 10)
        parts.append((ball, EYE, 0.04))
        pupil = kit.sphere_mesh("Pupil", at + direction * radius * 1.05, radius * 0.38, 10, 6, scale=(1.0, 1.0, 1.0))
        parts.append((pupil, (0.02, 0.0, 0.03), 0.05))
    front = CENTRE + Vector((0.0, -0.5, -0.02))
    for index in range(16):
        side = -1.0 if index % 2 else 1.0
        z = -0.24 + (index // 2) * 0.065
        base = front + Vector((side * 0.1, 0.04, z))
        parts.append((kit.cone_mesh("Tooth", base, base + Vector((-side * 0.07, -0.02, 0.0)), 0.018, 6, Vector(), 3), (0.62, 0.55, 0.42), 0.35))
    made = []
    for obj, colour, rough in parts:
        count = len(obj.data.vertices)
        kit.paint_array(obj, "colour", np.tile(np.array(colour), (count, 1)))
        kit.paint_array(obj, "rough", np.full(count, rough))
        kit.paint_array(obj, "metal", np.zeros(count))
        made.append(obj)
    return made


def skeleton():
    bones = kit.Skeleton()
    bones.bone("Hips", CENTRE - Vector((0.0, 0.0, 0.3)), CENTRE + Vector((0.0, 0.0, 0.3)))
    front = CENTRE + Vector((0.0, -0.5, -0.02))
    for mark, side in (("L", 1.0), ("R", -1.0)):
        bones.bone(f"Lip{mark}", front + Vector((side * 0.15, 0.2, 0.0)), front + Vector((side * 0.15, -0.05, 0.0)), "Hips")
    for index in range(TENTACLES):
        points = tentacle_points(index)
        bones.chain([f"Tentacle{index}_{step}" for step in range(SEGMENTS)], points, "Hips")
    return bones


X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))


def animate(rig):
    rest = kit.Rest(rig)

    def build(shift, tilt=0.0, roll=0.0, spin=0.0, maw=0.0, writhe=0.3, phase=0.0, reach=0.0, trail=0.0, limp=0.0):
        whole = Quaternion(Z, spin) @ Quaternion(Y, roll) @ Quaternion(X, tilt)
        turns = {"Hips": whole}
        for mark, side in (("L", 1.0), ("R", -1.0)):
            turns[f"Lip{mark}"] = whole @ Quaternion(Z, side * maw)
        for index in range(TENTACLES):
            angle = math.tau * index / TENTACLES + 0.2
            out = Vector((math.cos(angle), math.sin(angle), 0.0))
            side_axis = Vector((-out.y, out.x, 0.0))
            front = max(0.0, -out.y)
            previous = whole
            for step in range(SEGMENTS):
                wave = writhe * math.sin(phase * math.tau + index * 1.7 - step * 0.9) * (0.15 + 0.08 * step)
                bend = Quaternion(side_axis, wave) @ Quaternion(out, wave * 0.6)
                bend = Quaternion(X, -reach * front * (0.35 + 0.1 * step) + trail * (0.1 + 0.04 * step)) @ bend
                if limp:
                    bend = Quaternion(side_axis, limp * (0.25 + 0.05 * step)) @ bend
                previous = previous @ bend
                turns[f"Tentacle{index}_{step}"] = previous
        return turns, shift

    def idle(t):
        return build(Vector((0.0, 0.0, 0.05 * math.sin(t * math.tau / 3.0))), roll=0.05 * math.sin(t * math.tau / 6.0), spin=0.1 * math.sin(t * math.tau / 6.0), maw=0.08 + 0.06 * math.sin(t * math.tau / 3.0), writhe=0.5, phase=t / 3.0)

    def drift(t):
        return build(Vector((0.0, 0.0, 0.04 * math.sin(t * math.tau / 1.5))), tilt=-0.15, maw=0.1, writhe=0.7, phase=t / 1.5, trail=1.0)

    lands = 0.38

    def lash(t):
        wind = kit.smoothstep(0.0, lands - 0.05, t) * (1.0 - kit.smoothstep(lands - 0.05, lands, t))
        strike = kit.smoothstep(lands - 0.07, lands, t) * (1.0 - kit.smoothstep(lands + 0.15, 0.9, t))
        return build(Vector((0.0, 0.15 * wind - 0.3 * strike, 0.08 * wind)), tilt=0.2 * wind - 0.25 * strike, maw=0.15 + 0.5 * wind + 0.3 * strike, writhe=0.6, phase=t, reach=-0.6 * wind + 1.4 * strike)

    def flinch(t):
        jolt = math.sin(math.pi * kit.smoothstep(0.0, 0.5, t))
        return build(Vector((0.0, 0.18 * jolt, 0.05 * jolt)), tilt=0.3 * jolt, roll=0.2 * jolt, maw=0.5 * jolt, writhe=1.0, phase=t * 2.0, trail=0.8 * jolt)

    def die(t):
        fall = kit.smoothstep(0.1, 0.9, t)
        return build(Vector((0.0, 0.0, -0.95 * fall)), tilt=0.4 * fall, roll=0.3 * fall, maw=0.5 * fall, writhe=0.6 * (1.0 - fall), phase=t, limp=1.3 * fall)

    clips = {
        "idle": (6.0, True, idle),
        "walk": (1.5, True, drift),
        "attack": (0.9, False, lash),
        "hit": (0.5, False, flinch),
        "death": (1.5, False, die),
    }
    actions = {name: kit.animate(rig, name, seconds, looping, make) for name, (seconds, looping, make) in clips.items()}
    return actions, {"walk": {"ground_speed": 1.6}, "attack": {"strike_time": lands}}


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
    small = hard_parts()
    if stage != "high":
        body_low = kit.game_mesh(body, "HorrorLow", 9000, voxel=0.014)
        small_low = [kit.duplicate(part, part.name + "_low") for part in small]
    high = kit.join([body] + small, "HorrorHigh")
    kit.set_material(high, kit.surface_material("HorrorSurface", metal_layer="metal"))
    kit.log("high-poly triangles:", kit.triangles(high))
    side_eye, front_eye, target = (3.0, -1.6, 1.8), (0.9, -3.4, 1.6), (0.0, 0.0, 1.0)
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=40, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=40, samples=32)
        return
    low = kit.join([body_low] + small_low, ID)
    kit.unwrap(low)
    images = kit.bake_maps(high, low, size=1024, extrusion=0.02, distance=0.05)
    kit.save_images(images, os.path.join(previews, "textures"), ID)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=side_eye, target=target, lens=40, samples=32)
    kit.preview([low], os.path.join(previews, "low_front.png"), eye=front_eye, target=target, lens=40, samples=32)
    if stage == "low":
        return
    rig = skeleton().build("HorrorRig")
    kit.log("weighted by nearest bone:", kit.skin(low, rig))
    kit.limit_weights(low, 4)
    actions, notes = animate(rig)
    kit.export_poses(low, rig, actions, out, notes)
    kit.log("written", out)


if __name__ == "__main__":
    main()
