"""The plague rat (13 October 2026): a rat the size of a dog, from the owner's bestiary.

Hunched, its back arched high, matted fur standing up in quills along the spine, boils swollen
red on its flanks, a bare ringed tail as long again as its body, bony clawed feet, and a snarl
of long yellow teeth under red eyes.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/plague_rat.py -- [--stage high|low|all]
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))

import descent_kit as kit  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Quaternion, Vector  # noqa: E402

ID = "plague_rat"
# Where the boils swell, and how big: on the flanks, the haunch and the back.
BOILS = [
    ((0.135, -0.02, 0.33), 0.05),
    ((-0.125, 0.06, 0.37), 0.044),
    ((0.10, 0.17, 0.41), 0.034),
    ((-0.14, -0.15, 0.30), 0.032),
    ((0.05, -0.1, 0.455), 0.03),
    ((-0.075, 0.2, 0.425), 0.026),
    ((0.155, 0.1, 0.27), 0.024),
    ((-0.06, -0.24, 0.36), 0.022),
]
# The tail, from the rump back and down to the floor, curling to one side.
TAIL = [
    ((0.0, 0.30, 0.30), 0.048),
    ((0.0, 0.42, 0.25), 0.04),
    ((0.03, 0.56, 0.17), 0.032),
    ((0.09, 0.70, 0.10), 0.025),
    ((0.17, 0.84, 0.05), 0.019),
    ((0.26, 0.96, 0.03), 0.014),
    ((0.36, 1.05, 0.025), 0.01),
    ((0.45, 1.10, 0.022), 0.006),
]
EARS = [(side * 0.066, -0.392, 0.436) for side in (-1.0, 1.0)]

# The walk: a scurry, two strides a loop. How long a stride takes, how much of it a foot is on
# the floor, how fast the floor goes by under it, and how high a foot lifts.
STRIDE_SECONDS = 0.3
ON_FLOOR = 0.42
GROUND_SPEED = 2.6
LIFT = 0.05
# The bite: drawn back, then the lunge, the jaws closing on the moment the game's blow lands.
BITE_SECONDS = 0.7
BITE_LANDS = 0.24


# --- The body -----------------------------------------------------------------------------


def legs(clay):
    """Four legs: the front ones thin and set under the chest, the hind ones folded under big
    haunches with long flat feet."""
    for side in (-1.0, 1.0):
        clay.stroke(
            [
                ((side * 0.085, -0.22, 0.29), 0.05),
                ((side * 0.09, -0.17, 0.16), 0.03),
                ((side * 0.08, -0.24, 0.05), 0.019),
                ((side * 0.078, -0.285, 0.018), 0.017),
            ]
        )
        clay.ellipsoid((side * 0.078, -0.295, 0.014), (0.024, 0.032, 0.012))
        for finger in range(4):
            spread = (finger - 1.5) * 0.013
            clay.stroke(
                [
                    ((side * 0.078 + spread, -0.3, 0.014), 0.008),
                    ((side * 0.078 + spread * 1.8, -0.335, 0.008), 0.0055),
                ],
                sides=8,
            )
        clay.ellipsoid((side * 0.115, 0.16, 0.29), (0.075, 0.11, 0.1), (0.3, 0.0, side * 0.1))
        clay.stroke(
            [
                ((side * 0.125, 0.14, 0.24), 0.06),
                ((side * 0.135, 0.07, 0.14), 0.034),
                ((side * 0.125, 0.19, 0.05), 0.02),
            ]
        )
        clay.stroke(
            [
                ((side * 0.125, 0.19, 0.04), 0.02),
                ((side * 0.122, 0.12, 0.016), 0.018),
                ((side * 0.12, 0.07, 0.013), 0.016),
            ]
        )
        for toe in range(5):
            spread = (toe - 2.0) * 0.012
            clay.stroke(
                [
                    ((side * 0.12 + spread * 0.6, 0.075, 0.012), 0.0075),
                    ((side * 0.12 + spread * 1.6, 0.035, 0.007), 0.0052),
                ],
                sides=8,
            )


def body_clay():
    clay = kit.Clay("RatClay")
    # The spine's arch, from the neck to the rump: the back rides high in the middle.
    clay.ellipsoid((0.0, -0.22, 0.31), (0.13, 0.13, 0.12))
    clay.ellipsoid((0.0, -0.05, 0.36), (0.15, 0.17, 0.13))
    clay.ellipsoid((0.0, 0.15, 0.34), (0.155, 0.15, 0.135))
    clay.ball((0.0, -0.02, 0.25), 0.12)
    clay.ball((0.0, -0.22, 0.22), 0.08)
    # Bridges over the joins, so the back is one long hunch and not three humps.
    clay.ellipsoid((0.0, -0.14, 0.35), (0.135, 0.1, 0.12))
    clay.ellipsoid((0.0, 0.06, 0.37), (0.15, 0.1, 0.125))
    clay.ellipsoid((0.0, 0.05, 0.27), (0.14, 0.14, 0.1))
    # The neck, thick with fur, into a long skull and a pointed snout.
    clay.stroke([((0.0, -0.3, 0.33), 0.1), ((0.0, -0.38, 0.35), 0.085)])
    clay.ellipsoid((0.0, -0.44, 0.35), (0.082, 0.1, 0.072), (0.12, 0.0, 0.0))
    for side in (-1.0, 1.0):
        clay.ball((side * 0.048, -0.47, 0.315), 0.048)
        # Brows heavy over the eyes, and the sockets sunk under them.
        clay.ellipsoid((side * 0.052, -0.465, 0.392), (0.03, 0.03, 0.016), (0.0, 0.0, side * 0.4))
        clay.ball((side * 0.061, -0.482, 0.372), 0.021, negative=True)
        # Thin round ears, set back and turned out.
        clay.ellipsoid((side * 0.066, -0.392, 0.432), (0.04, 0.01, 0.044), (0.3, 0.0, side * 0.6))
    # The muzzle and snout, upper jaw over a lower jaw dropped open in a snarl.
    clay.stroke([((0.0, -0.5, 0.325), 0.062), ((0.0, -0.58, 0.3), 0.045), ((0.0, -0.645, 0.275), 0.026)])
    clay.ball((0.0, -0.664, 0.27), 0.017)
    clay.stroke([((0.0, -0.46, 0.27), 0.04), ((0.0, -0.56, 0.235), 0.028), ((0.0, -0.615, 0.222), 0.016)])
    # The mouth between them, carved out.
    clay.ellipsoid((0.0, -0.575, 0.256), (0.026, 0.07, 0.012), (0.2, 0.0, 0.0), negative=True)
    for at, radius in BOILS:
        clay.ball(at, radius)
    clay.stroke(TAIL[:3])
    legs(clay)
    return clay


def regions(p):
    """How much of each kind of surface each of [p] is: boil, bare skin, mange, mouth, tail."""
    boil = np.zeros(len(p))
    for at, radius in BOILS:
        d = np.linalg.norm(p - np.array(at), axis=1)
        boil = np.maximum(boil, 1.0 - kit.ease(radius * 0.72, radius * 1.15, d))
    feet = 1.0 - kit.ease(0.022, 0.05, p[:, 2])
    snout = kit.ease(-0.612, -0.65, p[:, 1])
    ear = np.zeros(len(p))
    for at in EARS:
        ear = np.maximum(ear, 1.0 - kit.ease(0.035, 0.062, np.linalg.norm(p - np.array(at), axis=1)))
    tail = kit.ease(0.33, 0.4, p[:, 1]) * (1.0 - kit.ease(0.31, 0.37, p[:, 2]))
    mouth = (1.0 - kit.ease(0.01, 0.024, np.abs(p[:, 2] - 0.252) + np.abs(p[:, 0]) * 0.3)) * kit.ease(
        -0.52, -0.56, p[:, 1]
    )
    mange = kit.ease(0.6, 0.72, kit.fbm(p * 9.0, 3, seed=5)) * (1.0 - feet) * (1.0 - tail) * (1.0 - snout)
    bare = np.maximum.reduce([feet, snout, ear, tail])
    return boil, bare, mange, mouth, tail


def work_body(body):
    """The fur, the skin and the sores, pushed into the clay."""
    p = kit.points(body)
    boil, bare, mange, mouth, tail = regions(p)
    furred = np.clip(1.0 - np.maximum.reduce([boil, bare, mouth]) * 1.4, 0.0, 1.0) * (1.0 - mange * 0.85)
    # Fur runs from the head back to the tail, and down the flanks as it goes: read along a
    # flow that leans down with the distance from the spine, stretched along it.
    across = np.abs(p[:, 0])
    flow = np.stack([p[:, 0], p[:, 1] - (0.46 - p[:, 2]) * 0.6, p[:, 2] + across * 0.8], axis=1)
    clumps = kit.fbm(flow * np.array([1.0 / 0.012, 1.0 / 0.07, 1.0 / 0.012]), 3, seed=11) - 0.5
    strands = kit.value_noise(flow * np.array([1.0 / 0.0042, 1.0 / 0.035, 1.0 / 0.0042]), seed=7) - 0.5
    fine = kit.value_noise(flow * np.array([1.0 / 0.0025, 1.0 / 0.02, 1.0 / 0.0025]), seed=8) - 0.5
    # Along the spine the fur stands up in a ragged crest.
    crest = (1.0 - kit.ease(0.012, 0.05, across)) * kit.ease(0.36, 0.44, p[:, 2]) * kit.ease(-0.34, -0.2, p[:, 1])
    spikes = np.clip(kit.value_noise(flow * np.array([1.0 / 0.008, 1.0 / 0.03, 1.0 / 0.008]), seed=19) - 0.35, 0.0, 1.0)
    wrinkles = kit.fbm(p * 160.0, 3, seed=9) - 0.5
    pits = kit.fbm(p * 90.0, 2, seed=13)
    amount = furred * (clumps * 0.006 + strands * 0.0032 + fine * 0.0016 + crest * spikes * 0.03)
    amount += bare * wrinkles * 0.0016
    amount += mange * (-0.0025 + (pits - 0.5) * 0.004)
    amount += boil * (kit.fbm(p * 70.0, 2, seed=17) - 0.5) * 0.002
    kit.push(body, amount)

    p = kit.points(body)
    height = kit.ease(0.18, 0.46, p[:, 2])
    fur = kit.mix([0.11, 0.095, 0.085], [0.045, 0.04, 0.038], height)
    streak = kit.value_noise(p * np.array([60.0, 9.0, 60.0]), seed=21)
    fur = fur * (0.72 + 0.56 * streak)[:, None]
    fur = kit.mix(fur, [0.09, 0.08, 0.05], kit.fbm(p * 14.0, 3, seed=23) * 0.4)
    # The tips of the clumps catch the light paler.
    fur = kit.mix(fur, [0.2, 0.18, 0.16], np.clip(clumps * 2.5 + strands, 0.0, 1.0) * 0.4)
    skin = kit.mix([0.36, 0.17, 0.15], [0.22, 0.09, 0.08], kit.fbm(p * 40.0, 2, seed=25))
    raw = kit.mix([0.46, 0.17, 0.14], [0.16, 0.06, 0.045], kit.ease(0.35, 0.7, kit.fbm(p * 70.0, 3, seed=27)))
    colour = kit.mix(kit.mix(fur, skin, bare), raw, mange * 0.85)
    swollen = kit.mix([0.3, 0.025, 0.02], [0.55, 0.36, 0.08], kit.ease(0.8, 1.0, boil) * 0.55)
    # Weeping round each boil, and blood about the jaws.
    colour = kit.mix(colour, [0.16, 0.03, 0.02], np.clip(boil * 2.0, 0.0, 1.0) * (1.0 - boil) * 0.8)
    gore = (1.0 - kit.ease(0.0, 0.05, np.abs(p[:, 2] - 0.24))) * kit.ease(-0.5, -0.6, p[:, 1])
    colour = kit.mix(colour, [0.18, 0.02, 0.015], gore * kit.ease(0.4, 0.7, kit.fbm(p * 60.0, 2, seed=29)))
    colour = kit.mix(colour, swollen, boil)
    colour = kit.mix(colour, [0.22, 0.035, 0.035], mouth)
    kit.paint_array(body, "colour", colour)
    rough = 0.88 + (0.6 - 0.88) * bare
    rough = rough + (0.45 - rough) * mange
    rough = rough + (0.12 - rough) * boil
    rough = rough + (0.3 - rough) * mouth
    kit.paint_array(body, "rough", rough)


def tail_mesh():
    """The bare tail, ringed like a real rat's, from where the body's clay leaves off."""
    clay = kit.Clay("TailClay")
    clay.stroke(TAIL[1:])
    tail = clay.to_mesh("Tail", voxel=0.0028, smooth=2)
    p = kit.points(tail)
    distance, along = kit.distance_to_path(p, [point for point, _ in TAIL[1:]])
    ring = np.abs(np.mod(along / 0.013, 1.0) - 0.5) * 2.0
    groove = kit.ease(0.75, 0.95, ring)
    scales = kit.fbm(p * 220.0, 2, seed=31) - 0.5
    kit.push(tail, -0.0011 * groove + scales * 0.0004)
    p = kit.points(tail)
    shade = kit.fbm(p * 50.0, 2, seed=33)
    colour = kit.mix([0.42, 0.2, 0.18], [0.3, 0.13, 0.12], shade)
    colour = kit.mix(colour, [0.2, 0.08, 0.07], groove * 0.7)
    kit.paint_array(tail, "colour", colour)
    kit.paint_array(tail, "rough", np.full(len(p), 0.5))
    return tail


def hard_parts():
    """Eyes, teeth, claws and the quills of the spine, which stay as made: too fine for the clay."""
    parts = []
    for side in (-1.0, 1.0):
        eye = kit.sphere_mesh("Eye", (side * 0.059, -0.479, 0.37), 0.0135, 14, 9)
        parts.append((eye, (0.42, 0.02, 0.012), 0.05))
    for side in (-1.0, 1.0):
        parts.append((kit.cone_mesh("Incisor", (side * 0.008, -0.648, 0.262), (side * 0.007, -0.655, 0.214), 0.0075, 6, Vector((0, -0.006, 0)), 3), (0.72, 0.6, 0.34), 0.32))
        parts.append((kit.cone_mesh("Incisor", (side * 0.006, -0.612, 0.226), (side * 0.006, -0.638, 0.262), 0.006, 6, Vector((0, -0.004, 0)), 3), (0.72, 0.6, 0.34), 0.32))
        for index in range(3):
            y = -0.6 + index * 0.025
            parts.append((kit.cone_mesh("Fang", (side * 0.022, y, 0.268), (side * 0.02, y - 0.004, 0.243), 0.0045, 6, Vector(), 2), (0.66, 0.55, 0.32), 0.32))
            parts.append((kit.cone_mesh("Fang", (side * 0.019, y + 0.008, 0.233), (side * 0.018, y + 0.006, 0.255), 0.004, 6, Vector(), 2), (0.66, 0.55, 0.32), 0.32))
    for side in (-1.0, 1.0):
        for finger in range(4):
            spread = (finger - 1.5) * 0.013
            base = Vector((side * 0.078 + spread * 1.8, -0.335, 0.008))
            parts.append((kit.cone_mesh("Claw", base, base + Vector((spread * 0.4, -0.022, -0.006)), 0.0045, 6, Vector((0, 0, 0.003)), 3), (0.11, 0.09, 0.07), 0.4))
        for toe in range(5):
            spread = (toe - 2.0) * 0.012
            base = Vector((side * 0.12 + spread * 1.6, 0.035, 0.007))
            parts.append((kit.cone_mesh("Claw", base, base + Vector((spread * 0.4, -0.024, -0.005)), 0.0045, 6, Vector((0, 0, 0.003)), 3), (0.11, 0.09, 0.07), 0.4))
    rng = random.Random(4)
    for index in range(46):
        t = index / 45.0
        y = -0.3 + t * 0.58
        arch = 0.36 + 0.115 * math.sin(math.pi * (t * 0.9 + 0.08))
        x = rng.uniform(-0.05, 0.05)
        base = Vector((x, y, arch + 0.07 - abs(x) * 0.6))
        length = rng.uniform(0.035, 0.085) * (0.6 + 0.6 * math.sin(math.pi * t))
        tip = base + Vector((x * 0.6 + rng.uniform(-0.01, 0.01), length * 0.75, length * 0.7))
        quill = kit.cone_mesh("Quill", base, tip, rng.uniform(0.004, 0.0065), 5, Vector((0, 0.004, -0.004)), 3)
        parts.append((quill, (0.055, 0.05, 0.045), 0.7))
    made = []
    for obj, colour, rough in parts:
        count = len(obj.data.vertices)
        kit.paint_array(obj, "colour", np.tile(np.array(colour), (count, 1)))
        kit.paint_array(obj, "rough", np.full(count, rough))
        made.append(obj)
    return made


def build_high():
    kit.log("clay")
    body = body_clay().to_mesh("RatBody", voxel=0.0042, smooth=14)
    kit.subdivide(body, 1)
    kit.log("body", len(body.data.vertices), "vertices")
    work_body(body)
    kit.log("tail")
    tail = tail_mesh()
    small = hard_parts()
    return body, tail, small


# --- The skeleton -------------------------------------------------------------------------


def skeleton():
    bones = kit.Skeleton()
    bones.bone("Hips", (0.0, 0.2, 0.33), (0.0, 0.06, 0.36))
    bones.bone("Spine", (0.0, 0.06, 0.36), (0.0, -0.1, 0.37), "Hips")
    bones.bone("Chest", (0.0, -0.1, 0.37), (0.0, -0.26, 0.34), "Spine")
    bones.bone("Neck", (0.0, -0.26, 0.34), (0.0, -0.38, 0.35), "Chest")
    bones.bone("Head", (0.0, -0.38, 0.35), (0.0, -0.62, 0.29), "Neck")
    bones.bone("Jaw", (0.0, -0.45, 0.275), (0.0, -0.62, 0.225), "Head")
    tail = [Vector((0.0, 0.25, 0.32))] + [Vector(point) for point, _ in TAIL[1:]]
    bones.chain([f"Tail{index + 1}" for index in range(len(tail) - 1)], tail, "Hips")
    for side, mark in ((1.0, "L"), (-1.0, "R")):
        bones.bone(f"Shoulder{mark}", (side * 0.04, -0.17, 0.35), (side * 0.085, -0.21, 0.27), "Chest")
        bones.bone(f"UpperArm{mark}", (side * 0.085, -0.21, 0.27), (side * 0.09, -0.17, 0.16), f"Shoulder{mark}")
        bones.bone(f"ForeArm{mark}", (side * 0.09, -0.17, 0.16), (side * 0.08, -0.24, 0.05), f"UpperArm{mark}")
        bones.bone(f"Hand{mark}", (side * 0.08, -0.24, 0.05), (side * 0.078, -0.31, 0.012), f"ForeArm{mark}")
        bones.bone(f"Thigh{mark}", (side * 0.11, 0.16, 0.3), (side * 0.135, 0.07, 0.15), "Hips")
        bones.bone(f"Shin{mark}", (side * 0.135, 0.07, 0.15), (side * 0.125, 0.19, 0.045), f"Thigh{mark}")
        bones.bone(f"Foot{mark}", (side * 0.125, 0.19, 0.045), (side * 0.121, 0.08, 0.014), f"Shin{mark}")
        bones.bone(f"Toe{mark}", (side * 0.121, 0.08, 0.014), (side * 0.12, 0.03, 0.008), f"Foot{mark}")
    return bones


# --- The animation ------------------------------------------------------------------------
#
# Turns are taken about the rat's own axes: x across it to its left, y from its nose back to its
# tail, z up. A turn about x by a positive angle lifts the front of anything pointing forward.

X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))


def about(axis, angle):
    return Quaternion(axis, angle)


class Body:
    """The rat's pose in parts: how the spine, head, jaw and tail are turned and where the root
    is, from which every bone's whole turn is made, and where each foot should stand."""

    def __init__(self, rest):
        self.rest = rest
        self.shift = Vector()
        self.pitch = 0.0  # the whole body's nose up (+) or down
        self.roll = 0.0  # leaning to its left (+) or right
        self.yaw = 0.0  # its nose turned to its left (+) or right
        self.arch = 0.0  # the back humped up (+) or flattened
        self.neck = 0.0  # the head raised (+) or lowered
        self.head_turn = 0.0
        self.jaw = 0.0  # how far open
        self.tail_sway = 0.0
        self.tail_lift = 0.0
        self.tail_phase = 0.0
        self.feet = {}
        self.curl = 0.0  # legs drawn in, dying

    def turns(self):
        whole = about(Z, self.yaw) @ about(Y, -self.roll) @ about(X, self.pitch)
        turns = {"Hips": whole}
        spine = whole @ about(X, self.arch * 0.5)
        turns["Spine"] = spine
        chest = spine @ about(X, -self.arch * 0.6)
        turns["Chest"] = chest
        neck = chest @ about(X, self.neck * 0.5) @ about(Z, self.head_turn * 0.5)
        turns["Neck"] = neck
        head = neck @ about(X, self.neck * 0.5) @ about(Z, self.head_turn * 0.5)
        turns["Head"] = head
        turns["Jaw"] = head @ about(X, -self.jaw)
        previous = whole
        for index in range(7):
            bend = (
                about(Z, self.tail_sway * math.sin(self.tail_phase - index * 0.55) * (0.3 + index * 0.1))
                @ about(X, self.tail_lift * (0.25 + 0.05 * index))
            )
            previous = previous @ bend
            turns[f"Tail{index + 1}"] = previous
        return turns


def reach_feet(body, turns):
    """Bends each leg so its foot stands where [body] says, its sole flat."""
    rest = body.rest
    for mark in ("L", "R"):
        side = 1.0 if mark == "L" else -1.0
        hind = body.feet.get(f"hind{mark}")
        if hind is not None:
            # The knee bends forward and out; the heel stays up off the floor behind the foot.
            kit.reach(rest, turns, f"Thigh{mark}", f"Shin{mark}", hind, Vector((side * 0.2, -1.0, 0.3)), body.shift)
            turns[f"Foot{mark}"] = body.feet.get(f"hind{mark}_tilt", Quaternion())
            turns[f"Toe{mark}"] = turns[f"Foot{mark}"]
        fore = body.feet.get(f"fore{mark}")
        if fore is not None:
            kit.reach(rest, turns, f"UpperArm{mark}", f"ForeArm{mark}", fore, Vector((side * 0.15, 1.0, 0.2)), body.shift)
            turns[f"Hand{mark}"] = body.feet.get(f"fore{mark}_tilt", Quaternion())


def standing(rest):
    """Where each foot stands at rest: under its leg, flat on the floor."""
    return {
        "hindL": rest.head["FootL"].copy(),
        "hindR": rest.head["FootR"].copy(),
        "foreL": rest.head["HandL"].copy(),
        "foreR": rest.head["HandR"].copy(),
    }


def curled(turns, amount):
    """Legs drawn in under a dying body, the paws curled."""
    for mark in ("L", "R"):
        side = 1.0 if mark == "L" else -1.0
        hips, chest = turns["Hips"], turns["Chest"]
        turns[f"Thigh{mark}"] = hips @ about(X, 0.9 * amount) @ about(Y, side * 0.4 * amount)
        turns[f"Shin{mark}"] = turns[f"Thigh{mark}"] @ about(X, -1.3 * amount)
        turns[f"Foot{mark}"] = turns[f"Shin{mark}"] @ about(X, 0.6 * amount)
        turns[f"Toe{mark}"] = turns[f"Foot{mark}"] @ about(X, 0.5 * amount)
        turns[f"UpperArm{mark}"] = chest @ about(X, -0.7 * amount)
        turns[f"ForeArm{mark}"] = turns[f"UpperArm{mark}"] @ about(X, 1.4 * amount)
        turns[f"Hand{mark}"] = turns[f"ForeArm{mark}"] @ about(X, 0.9 * amount)


def idle(rest):
    feet = standing(rest)

    def pose(t):
        body = Body(rest)
        breath = math.sin(t * math.tau / 1.2)
        body.shift = Vector((0.0, 0.0, -0.004 + 0.003 * breath))
        body.arch = 0.03 * breath
        # Sniffing: quick small lifts of the nose, in bursts.
        sniff = max(0.0, math.sin(t * math.tau / 2.4)) * math.sin(t * math.tau * 4.0)
        body.neck = 0.06 * sniff + 0.05 * math.sin(t * math.tau / 2.4)
        body.head_turn = 0.18 * math.sin(t * math.tau / 2.4 + 0.6)
        body.jaw = 0.08 + 0.04 * max(0.0, sniff)
        body.tail_sway = 0.25
        body.tail_phase = t * math.tau / 2.4
        body.tail_lift = 0.02 * breath
        body.feet = feet
        turns = body.turns()
        reach_feet(body, turns)
        return turns, body.shift

    return pose


def walk(rest):
    standing_feet = standing(rest)
    travel = GROUND_SPEED * STRIDE_SECONDS * ON_FLOOR
    # The pairs that step together, as a trotting animal's diagonals do.
    phases = {"foreL": 0.0, "hindR": 0.0, "foreR": 0.5, "hindL": 0.5}

    def foot_at(name, phase):
        home = standing_feet[name]
        phase = phase % 1.0
        if phase < ON_FLOOR:
            along = phase / ON_FLOOR
            y = -travel * 0.5 + travel * along
            return home + Vector((0.0, y, 0.0)), 0.0
        along = (phase - ON_FLOOR) / (1.0 - ON_FLOOR)
        swing = 0.5 - 0.5 * math.cos(math.pi * along)
        y = travel * 0.5 - travel * swing
        lift = LIFT * math.sin(math.pi * along)
        return home + Vector((0.0, y, lift)), along

    def pose(t):
        body = Body(rest)
        cycle = t / STRIDE_SECONDS
        bounce = math.cos(cycle * math.tau * 2.0)
        body.shift = Vector((0.0, 0.0, -0.02 + 0.012 * bounce))
        body.pitch = -0.05 + 0.03 * math.sin(cycle * math.tau)
        body.roll = 0.04 * math.sin(cycle * math.tau)
        body.arch = 0.05 * math.sin(cycle * math.tau * 2.0)
        body.neck = -0.12 - 0.04 * bounce
        body.jaw = 0.12
        body.tail_sway = 0.45
        body.tail_phase = cycle * math.tau
        body.tail_lift = 0.1
        for name, offset in phases.items():
            position, swinging = foot_at(name, cycle + offset)
            body.feet[name] = position
            # The paw lifts off toes last and reaches forward flat.
            curl = math.sin(math.pi * swinging) * 0.6
            body.feet[f"{name}_tilt"] = about(X, -curl if name.startswith("hind") else curl)
        turns = body.turns()
        reach_feet(body, turns)
        return turns, body.shift

    return pose


def bite(rest):
    feet = standing(rest)

    def pose(t):
        body = Body(rest)
        if t < BITE_LANDS:
            # Drawn back and down, the jaws opening.
            wind = kit.smoothstep(0.0, BITE_LANDS - 0.05, t)
            lunge = 0.0
        else:
            wind = 1.0 - kit.smoothstep(BITE_LANDS - 0.05, BITE_LANDS + 0.02, t)
            lunge = kit.smoothstep(BITE_LANDS - 0.06, BITE_LANDS, t) * (1.0 - kit.smoothstep(BITE_LANDS + 0.08, BITE_SECONDS, t))
        body.shift = Vector((0.0, 0.07 * wind - 0.13 * lunge, -0.03 * wind - 0.02 * lunge))
        body.pitch = 0.1 * wind - 0.12 * lunge
        body.arch = 0.12 * wind - 0.05 * lunge
        body.neck = 0.25 * wind - 0.2 * lunge
        snap = kit.smoothstep(BITE_LANDS - 0.02, BITE_LANDS + 0.03, t)
        body.jaw = 0.12 + 0.55 * wind + 0.5 * lunge * (1.0 - snap)
        body.tail_sway = 0.3
        body.tail_phase = t * 9.0
        body.tail_lift = 0.15 * wind
        body.feet = feet
        turns = body.turns()
        reach_feet(body, turns)
        return turns, body.shift

    return pose


def flinch(rest):
    feet = standing(rest)

    def pose(t):
        body = Body(rest)
        jolt = math.sin(math.pi * kit.smoothstep(0.0, 0.45, t)) * (1.0 - kit.smoothstep(0.2, 0.45, t) * 0.4)
        body.shift = Vector((0.0, 0.06 * jolt, -0.02 * jolt))
        body.pitch = 0.18 * jolt
        body.roll = 0.12 * jolt
        body.neck = 0.35 * jolt
        body.head_turn = 0.3 * jolt
        body.jaw = 0.1 + 0.6 * jolt
        body.tail_sway = 0.6 * jolt
        body.tail_phase = t * 20.0
        body.feet = feet
        turns = body.turns()
        reach_feet(body, turns)
        return turns, body.shift

    return pose


def die(rest):
    feet = standing(rest)

    def pose(t):
        body = Body(rest)
        stagger = kit.smoothstep(0.0, 0.25, t) * (1.0 - kit.smoothstep(0.25, 0.5, t))
        fall = kit.smoothstep(0.3, 0.85, t)
        body.roll = 0.15 * stagger + 1.45 * fall
        body.pitch = 0.25 * stagger - 0.1 * fall
        # On its side, the flank on the floor.
        body.shift = Vector((0.16 * fall, 0.03 * stagger, -0.18 * fall))
        body.neck = 0.4 * stagger - 0.35 * fall
        body.jaw = 0.2 + 0.5 * kit.smoothstep(0.1, 0.4, t)
        body.tail_sway = 0.3 * (1.0 - fall)
        body.tail_phase = t * 10.0
        body.tail_lift = -0.2 * fall
        body.feet = feet
        turns = body.turns()
        if fall < 0.05:
            reach_feet(body, turns)
        else:
            curled(turns, kit.smoothstep(0.35, 1.2, t))
        return turns, body.shift

    return pose


def animate(rig):
    rest = kit.Rest(rig)
    clips = {
        "idle": (2.4, True, idle(rest)),
        "walk": (STRIDE_SECONDS * 2.0, True, walk(rest)),
        "attack": (BITE_SECONDS, False, bite(rest)),
        "hit": (0.45, False, flinch(rest)),
        "death": (1.3, False, die(rest)),
    }
    actions = {}
    for name, (seconds, looping, pose) in clips.items():
        kit.log("animate", name)
        actions[name] = kit.animate(rig, name, seconds, looping, pose)
    notes = {"walk": {"ground_speed": GROUND_SPEED}, "attack": {"strike_time": BITE_LANDS}}
    return actions, notes


# --- Making it ----------------------------------------------------------------------------


def main():
    options = kit.args()
    out = options.get("out", os.path.join("art_review", "_fullres", "models", ID))
    previews = os.path.abspath(options.get("previews", os.path.join("art_review", "creatures", ID)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    body, tail, small = build_high()
    if stage != "high":
        # The game mesh's pieces are taken before the high-poly's are joined into one.
        kit.log("game mesh")
        body_low = kit.game_mesh(body, "RatLow", 9000, voxel=0.008)
        tail_low = kit.game_mesh(tail, "TailLow", 1400)
        small_low = [kit.duplicate(part, part.name + "_low") for part in small]
    high = kit.join([body, tail] + small, "RatHigh")
    kit.set_material(high, kit.surface_material("RatSurface", bump=(900.0, 0.25, 4.0)))
    kit.log("high-poly triangles:", kit.triangles(high))
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=(1.5, -0.55, 0.55), target=(0.0, -0.05, 0.28), lens=42, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=(0.55, -1.55, 0.5), target=(0.0, -0.3, 0.3), lens=50, samples=32)
        return
    low = kit.join([body_low, tail_low] + small_low, ID)
    for attribute in list(low.data.color_attributes):
        low.data.color_attributes.remove(attribute)
    kit.log("game mesh triangles:", kit.triangles(low))
    kit.unwrap(low)
    kit.log("bake")
    images = kit.bake_maps(high, low, size=1024)
    kit.save_images(images, os.path.join(previews, "textures"), ID)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=(1.5, -0.55, 0.55), target=(0.0, -0.05, 0.28), lens=42, samples=32)
    kit.preview([low], os.path.join(previews, "low_front.png"), eye=(0.55, -1.55, 0.5), target=(0.0, -0.3, 0.3), lens=50, samples=32)
    if stage == "low":
        return
    kit.log("rig")
    rig = skeleton().build("RatRig")
    missing = kit.skin(low, rig)
    kit.log("unweighted vertices:", missing)
    kit.limit_weights(low, 4)
    actions, notes = animate(rig)
    kit.export_poses(low, rig, actions, out, notes)
    kit.log("written", out)


if __name__ == "__main__":
    main()
