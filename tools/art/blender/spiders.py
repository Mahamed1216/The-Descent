"""The Spider Abyss's spiders (13 October 2026), after the spider of the owner's bestiary: a
small head with its fangs and a cluster of eyes, a swollen abdomen marked across its back, and
eight hairy jointed legs that rise high from its sides and come down to the floor well out from
it. One script makes all three, each its own size and colour:

    cave_spider    brown, spotted tan, red-eyed, the size of a dog
    web_weaver     grey, marked white, amber-eyed, larger
    abyss_lurker   blue-black, marked violet, green-eyed, a row of spines, huge

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/spiders.py -- --species cave_spider [--stage high|low|all]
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

# Each species: how much bigger than the base spider it is built; its body, abdomen, marking and
# eye colours; how hairy its legs are; whether it has spines down its back; the pattern on its
# abdomen.
SPECIES = {
    "cave_spider": {
        "size": 1.0,
        "body": (0.16, 0.12, 0.09),
        "abdomen": (0.13, 0.095, 0.07),
        "marking": (0.5, 0.4, 0.26),
        "eyes": (0.5, 0.03, 0.02),
        "hair": 1.0,
        "spines": False,
        "pattern": "spots",
    },
    "web_weaver": {
        "size": 1.45,
        "body": (0.1, 0.1, 0.11),
        "abdomen": (0.085, 0.085, 0.095),
        "marking": (0.55, 0.53, 0.48),
        "eyes": (0.7, 0.42, 0.06),
        "hair": 0.8,
        "spines": False,
        "pattern": "chevrons",
    },
    "abyss_lurker": {
        "size": 2.45,
        "body": (0.05, 0.055, 0.075),
        "abdomen": (0.045, 0.045, 0.07),
        "marking": (0.38, 0.22, 0.6),
        "eyes": (0.35, 0.75, 0.25),
        "hair": 0.6,
        "spines": True,
        "pattern": "bands",
    },
}

# The base spider, built a little under half a metre tall at the knees of its legs. Each leg pair
# turns out from straight across by so much (towards the front for the first two, the back for
# the last two), and its joints come in this order: where it leaves the body, the knee high above
# it, the end of the shin, the ankle and the foot on the floor, each as (out, up) from the last.
PAIRS = [math.radians(62.0), math.radians(22.0), math.radians(-18.0), math.radians(-52.0)]
LEG = [(0.15, 0.17), (0.15, -0.1), (0.11, -0.18), (0.05, -0.042)]
LEG_NAMES = ["Femur", "Tibia", "Meta", "Tarsus"]

# The walk: alternating fours, how long a stride takes, how much of it a foot is down, how fast
# the floor goes by and how high a foot lifts; and the bite.
STRIDE_SECONDS = 0.42
ON_FLOOR = 0.55
LIFT = 0.07
BITE_SECONDS = 0.8
BITE_LANDS = 0.3


def leg_points(side, pair, size):
    """Where leg [pair] on [side] (+1 its left, -1 its right) has its joints at rest."""
    turn = PAIRS[pair]
    out = Vector((side * math.cos(turn), -math.sin(turn), 0.0))
    start = Vector((side * 0.055, -0.1 - 0.035 * (1.5 - pair), 0.2)) * size
    points = [start]
    for reach, rise in LEG:
        points.append(points[-1] + (out * reach + Vector((0.0, 0.0, rise))) * size)
    points[-1].z = 0.004 * size
    return points, out


def body_clay(spec):
    k = spec["size"]
    clay = kit.Clay("SpiderClay")
    # The head and thorax in one, the eyes' mound at its front, the fangs' bases under it.
    clay.ellipsoid(Vector((0.0, -0.12, 0.2)) * k, Vector((0.088, 0.1, 0.06)) * k)
    clay.ellipsoid(Vector((0.0, -0.19, 0.22)) * k, Vector((0.05, 0.04, 0.04)) * k)
    for side in (-1.0, 1.0):
        clay.ellipsoid(Vector((side * 0.024, -0.215, 0.175)) * k, Vector((0.022, 0.026, 0.03)) * k)
        clay.stroke([(Vector((side * 0.04, -0.2, 0.19)) * k, 0.012 * k), (Vector((side * 0.06, -0.26, 0.15)) * k, 0.01 * k), (Vector((side * 0.055, -0.29, 0.09)) * k, 0.008 * k)])
    # The waist, and the abdomen swollen behind it.
    clay.stroke([(Vector((0.0, -0.04, 0.2)) * k, 0.025 * k), (Vector((0.0, 0.0, 0.21)) * k, 0.03 * k)])
    clay.ellipsoid(Vector((0.0, 0.17, 0.27)) * k, Vector((0.17, 0.215, 0.16)) * k)
    clay.ellipsoid(Vector((0.0, 0.33, 0.23)) * k, Vector((0.08, 0.07, 0.07)) * k)
    for side in (-1.0, 1.0):
        for pair in range(4):
            points, _ = leg_points(side, pair, k)
            radii = [0.017, 0.0135, 0.0105, 0.0075, 0.0045]
            clay.stroke([(points[index], radii[index] * k) for index in range(5)])
            for index in range(1, 4):
                clay.ball(points[index], radii[index] * 1.3 * k)
    return clay.to_mesh("SpiderBody", voxel=0.0028 * k, smooth=4)


def work(obj, spec):
    k = spec["size"]
    p = kit.points(obj) / k
    abdomen = 1.0 - kit.ease(0.9, 1.05, np.linalg.norm((p - np.array([0.0, 0.17, 0.27])) / np.array([0.17, 0.215, 0.16]), axis=1))
    legs = kit.ease(0.04, 0.06, np.linalg.norm(p[:, :2] - np.array([0.0, -0.05]), axis=1)) * (1.0 - abdomen)
    legs = np.maximum(legs, (1.0 - kit.ease(0.17, 0.2, p[:, 2])) * (1.0 - abdomen))
    # Bristles: short stiff hairs standing out of the legs and body, and the abdomen's soft fur.
    bristle = np.clip(kit.value_noise(p * np.array([520.0, 520.0, 520.0]), seed=3) - 0.55, 0.0, 1.0)
    fuzz = kit.value_noise(p * 900.0, seed=4) - 0.5
    plates = kit.cells(p * 60.0, seed=5)
    segments = np.abs(np.sin(p[:, 1] * 120.0))
    amount = legs * bristle * 0.006 * spec["hair"]
    amount += abdomen * (fuzz * 0.0014 + (kit.fbm(p * 30.0, 2, seed=6) - 0.5) * 0.003)
    amount += (1.0 - legs) * (1.0 - abdomen) * (np.clip(plates[1] - plates[0], 0.0, 0.3) * 0.004)
    kit.push(obj, amount * k)
    p = kit.points(obj) / k
    shade = kit.fbm(p * 22.0, 3, seed=7)
    colour = kit.mix(spec["body"], np.array(spec["body"]) * 0.55, shade)
    belly = kit.mix(spec["abdomen"], np.array(spec["abdomen"]) * 0.6, shade)
    pattern = np.zeros(len(p))
    rel = (p - np.array([0.0, 0.17, 0.27])) / np.array([0.17, 0.215, 0.16])
    top = kit.ease(-0.1, 0.4, rel[:, 2])
    if spec["pattern"] == "spots":
        near, far = kit.cells(p * np.array([20.0, 17.0, 20.0]), seed=9)
        pattern = (1.0 - kit.ease(0.22, 0.34, near)) * top
    elif spec["pattern"] == "chevrons":
        chevron = np.abs(np.mod(rel[:, 1] * 3.0 + np.abs(rel[:, 0]) * 2.2, 1.0) - 0.5)
        pattern = (1.0 - kit.ease(0.08, 0.14, chevron)) * top * (1.0 - kit.ease(0.6, 0.9, np.abs(rel[:, 0])))
    else:
        band = np.abs(np.mod(rel[:, 1] * 2.5, 1.0) - 0.5)
        pattern = (1.0 - kit.ease(0.06, 0.1, band)) * top
        pattern = np.maximum(pattern, (1.0 - kit.ease(0.05, 0.09, np.abs(rel[:, 0]))) * top)
    belly = kit.mix(belly, spec["marking"], pattern)
    colour = kit.mix(colour, belly, abdomen)
    # The joints of the legs paler, as a spider's are, and the tips darker.
    bands = kit.ease(0.55, 0.8, np.abs(np.sin(np.linalg.norm(p[:, :2], axis=1) * 30.0))) * legs
    colour = kit.mix(colour, np.array(spec["marking"]) * 0.75, bands * 0.55)
    kit.paint_array(obj, "colour", colour)
    kit.paint_array(obj, "rough", 0.75 - 0.35 * (1.0 - legs) * (1.0 - abdomen) - 0.1 * pattern)
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def hard_parts(spec):
    k = spec["size"]
    parts = []
    eye_places = [  # eight eyes in the spider's way, the two in front largest
        ((-0.018, -0.218, 0.236), 0.012), ((0.018, -0.218, 0.236), 0.012),
        ((-0.034, -0.2, 0.247), 0.0075), ((0.034, -0.2, 0.247), 0.0075),
        ((-0.012, -0.196, 0.258), 0.006), ((0.012, -0.196, 0.258), 0.006),
        ((-0.042, -0.185, 0.238), 0.006), ((0.042, -0.185, 0.238), 0.006),
    ]
    for at, radius in eye_places:
        parts.append((kit.sphere_mesh("Eye", Vector(at) * k, radius * k, 12, 8), spec["eyes"], 0.05))
    for side in (-1.0, 1.0):
        base = Vector((side * 0.024, -0.228, 0.158)) * k
        fang = kit.cone_mesh("Fang", base, base + Vector((-side * 0.012, -0.012, -0.05)) * k, 0.009 * k, 8, Vector((0.0, -0.008, 0.0)) * k, 4)
        parts.append((fang, (0.05, 0.04, 0.035), 0.25))
    if spec["spines"]:
        rng = random.Random(3)
        for index in range(9):
            t = index / 8.0
            base = Vector((0.0, 0.0 + t * 0.26, 0.37 - (t - 0.45) ** 2 * 0.5)) * k
            tip = base + Vector((rng.uniform(-0.01, 0.01), 0.03, 0.07 + 0.03 * math.sin(math.pi * t))) * k
            parts.append((kit.cone_mesh("Spine", base, tip, 0.012 * k, 6, Vector((0.0, 0.01, 0.0)) * k, 4), (0.16, 0.12, 0.2), 0.35))
    made = []
    for obj, colour, rough in parts:
        count = len(obj.data.vertices)
        kit.paint_array(obj, "colour", np.tile(np.array(colour), (count, 1)))
        kit.paint_array(obj, "rough", np.full(count, rough))
        kit.paint_array(obj, "metal", np.zeros(count))
        made.append(obj)
    return made


def skeleton(spec):
    k = spec["size"]
    bones = kit.Skeleton()
    bones.bone("Hips", Vector((0.0, -0.05, 0.2)) * k, Vector((0.0, -0.17, 0.2)) * k)
    bones.bone("Head", Vector((0.0, -0.17, 0.2)) * k, Vector((0.0, -0.23, 0.2)) * k, "Hips")
    for mark, side in (("L", 1.0), ("R", -1.0)):
        bones.bone(f"Fang{mark}", Vector((side * 0.024, -0.22, 0.175)) * k, Vector((side * 0.02, -0.235, 0.12)) * k, "Head")
        bones.bone(f"Palp{mark}", Vector((side * 0.04, -0.2, 0.19)) * k, Vector((side * 0.055, -0.29, 0.09)) * k, "Head")
    bones.bone("Abdomen", Vector((0.0, -0.02, 0.21)) * k, Vector((0.0, 0.28, 0.23)) * k, "Hips")
    for mark, side in (("L", 1.0), ("R", -1.0)):
        for pair in range(4):
            points, _ = leg_points(side, pair, k)
            names = [f"Leg{mark}{pair + 1}{name}" for name in LEG_NAMES]
            bones.chain(names, points, "Hips")
    return bones


X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))


def leg_out(rest, mark, pair):
    """Which way leg [pair] on side [mark] reaches out across the floor, as it rests: from where
    it leaves the body to its foot. Read from the skeleton, so a body whose legs were measured
    (gen_animals.py) is walked as one built from PAIRS."""
    names = [f"Leg{mark}{pair + 1}{name}" for name in LEG_NAMES]
    out = rest.tail[names[3]] - rest.head[names[0]]
    out.z = 0.0
    return out.normalized()


def legs_to(rest, turns, feet, shift, spec):
    """Bends every leg so its foot is where [feet] says: the femur and tibia reach for the ankle,
    the knee always up, and the last two segments come down to the foot, the ankle and the end of
    the shin standing over the foot as they do at rest."""
    for (mark, pair), foot in feet.items():
        names = [f"Leg{mark}{pair + 1}{name}" for name in LEG_NAMES]
        out = leg_out(rest, mark, pair)
        ankle = foot + rest.head[names[3]] - rest.tail[names[3]]
        shin_end = ankle + rest.head[names[2]] - rest.head[names[3]]
        kit.reach(rest, turns, names[0], names[1], shin_end, Vector((0.0, 0.0, 1.0)) + out * 0.2, shift)
        heads, tails, wholes = kit.posed_points(rest, turns, shift)
        start = tails[names[1]]
        turns[names[2]] = rest.direction(names[2]).rotation_difference((ankle - start).normalized())
        turns[names[3]] = rest.direction(names[3]).rotation_difference((foot - ankle).normalized())


def standing_feet(rest):
    feet = {}
    for mark in ("L", "R"):
        for pair in range(4):
            feet[(mark, pair)] = rest.tail[f"Leg{mark}{pair + 1}Tarsus"].copy()
    return feet


def body_turns(pitch=0.0, roll=0.0, abdomen=0.0, head=0.0, fangs=0.0, palps=0.0):
    whole = Quaternion(Y, -roll) @ Quaternion(X, pitch)
    turns = {"Hips": whole}
    turns["Head"] = whole @ Quaternion(X, head)
    turns["Abdomen"] = whole @ Quaternion(X, abdomen)
    for mark, side in (("L", 1.0), ("R", -1.0)):
        turns[f"Fang{mark}"] = turns["Head"] @ Quaternion(Z, side * fangs) @ Quaternion(X, fangs * 0.5)
        turns[f"Palp{mark}"] = turns["Head"] @ Quaternion(X, palps)
    return turns


def animate(rig, spec):
    rest = kit.Rest(rig)
    k = spec["size"]
    feet = standing_feet(rest)
    ground_speed = 1.6 * k
    travel = ground_speed * STRIDE_SECONDS * ON_FLOOR
    groups = {("L", 0): 0.0, ("R", 1): 0.0, ("L", 2): 0.0, ("R", 3): 0.0, ("R", 0): 0.5, ("L", 1): 0.5, ("R", 2): 0.5, ("L", 3): 0.5}

    def idle(t):
        breath = math.sin(t * math.tau / 2.0)
        shift = Vector((0.0, 0.0, 0.004 * k * breath))
        turns = body_turns(abdomen=0.04 * breath, fangs=0.08 * max(0.0, math.sin(t * math.tau * 1.5)), palps=0.15 * math.sin(t * math.tau / 1.0))
        moved = dict(feet)
        # One leg now and then shifts its footing.
        lift = max(0.0, math.sin(t * math.tau / 2.0 - 1.0)) ** 4.0
        moved[("L", 0)] = feet[("L", 0)] + Vector((0.0, -0.02 * k, 0.03 * k)) * lift
        legs_to(rest, turns, moved, shift, spec)
        return turns, shift

    def walk(t):
        cycle = t / STRIDE_SECONDS
        bob = math.cos(cycle * math.tau * 2.0)
        shift = Vector((0.0, 0.0, 0.006 * k * bob))
        turns = body_turns(roll=0.03 * math.sin(cycle * math.tau), abdomen=0.05 * math.sin(cycle * math.tau * 2.0), palps=0.3 * math.sin(cycle * math.tau))
        placed = {}
        for key, home in feet.items():
            phase = (cycle + groups[key]) % 1.0
            if phase < ON_FLOOR:
                along = phase / ON_FLOOR
                placed[key] = home + Vector((0.0, -travel * 0.5 + travel * along, 0.0))
            else:
                along = (phase - ON_FLOOR) / (1.0 - ON_FLOOR)
                swing = 0.5 - 0.5 * math.cos(math.pi * along)
                placed[key] = home + Vector((0.0, travel * 0.5 - travel * swing, LIFT * k * math.sin(math.pi * along)))
        legs_to(rest, turns, placed, shift, spec)
        return turns, shift

    def bite(t):
        rear = kit.smoothstep(0.0, BITE_LANDS - 0.05, t) * (1.0 - kit.smoothstep(BITE_LANDS - 0.05, BITE_LANDS, t))
        lunge = kit.smoothstep(BITE_LANDS - 0.06, BITE_LANDS, t) * (1.0 - kit.smoothstep(BITE_LANDS + 0.1, BITE_SECONDS, t))
        shift = Vector((0.0, 0.04 * k * rear - 0.08 * k * lunge, 0.05 * k * rear - 0.03 * k * lunge))
        turns = body_turns(pitch=0.35 * rear - 0.25 * lunge, abdomen=-0.2 * rear, head=0.1 * rear - 0.2 * lunge, fangs=0.5 * rear - 0.3 * lunge)
        moved = dict(feet)
        for mark in ("L", "R"):
            moved[(mark, 0)] = feet[(mark, 0)] + Vector((0.0, -0.06 * k * lunge, 0.18 * k * rear + 0.05 * k * lunge))
        legs_to(rest, turns, moved, shift, spec)
        return turns, shift

    def flinch(t):
        jolt = math.sin(math.pi * kit.smoothstep(0.0, 0.45, t))
        shift = Vector((0.0, 0.05 * k * jolt, -0.015 * k * jolt))
        turns = body_turns(pitch=0.25 * jolt, roll=0.1 * jolt, abdomen=0.2 * jolt, fangs=0.4 * jolt)
        legs_to(rest, turns, feet, shift, spec)
        return turns, shift

    def die(t):
        # Thrown over onto its back, the legs curling in over the body.
        over = kit.smoothstep(0.1, 0.65, t)
        curl = kit.smoothstep(0.3, 1.1, t)
        shift = Vector((0.0, 0.0, 0.12 * k * math.sin(math.pi * over) + 0.07 * k * over))
        whole = Quaternion(Y, math.pi * over) @ Quaternion(X, 0.2 * math.sin(math.pi * over))
        turns = {"Hips": whole, "Head": whole, "Abdomen": whole @ Quaternion(X, 0.15 * curl)}
        for mark, side in (("L", 1.0), ("R", -1.0)):
            turns[f"Fang{mark}"] = whole
            turns[f"Palp{mark}"] = whole @ Quaternion(X, -0.6 * curl)
            for pair in range(4):
                names = [f"Leg{mark}{pair + 1}{name}" for name in LEG_NAMES]
                previous = whole
                out = leg_out(rest, mark, pair)
                for index, name in enumerate(names):
                    axis = Vector((-out.y, out.x, 0.0)).normalized() * side
                    bend = Quaternion(axis, -curl * (0.5 + 0.35 * index) * side)
                    previous = previous @ bend
                    turns[name] = previous
        return turns, shift

    clips = {
        "idle": (2.0, True, idle),
        "walk": (STRIDE_SECONDS * 2.0, True, walk),
        "attack": (BITE_SECONDS, False, bite),
        "hit": (0.45, False, flinch),
        "death": (1.3, False, die),
    }
    actions = {}
    for name, (seconds, looping, pose) in clips.items():
        kit.log("animate", name)
        actions[name] = kit.animate(rig, name, seconds, looping, pose)
    notes = {"walk": {"ground_speed": ground_speed}, "attack": {"strike_time": BITE_LANDS}}
    return actions, notes


def main():
    options = kit.args()
    species = options.get("species", "cave_spider")
    spec = SPECIES[species]
    out = options.get("out", os.path.join(ROOT, "art_review", "_fullres", "models", species))
    previews = os.path.abspath(options.get("previews", os.path.join(ROOT, "art_review", "creatures", species)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    k = spec["size"]
    kit.reset()
    kit.log("body", species)
    body = body_clay(spec)
    kit.subdivide(body, 1)
    work(body, spec)
    small = hard_parts(spec)
    if stage != "high":
        body_low = kit.game_mesh(body, "SpiderLow", 9000, voxel=0.006 * k)
        small_low = [kit.duplicate(part, part.name + "_low") for part in small]
    high = kit.join([body] + small, "SpiderHigh")
    kit.set_material(high, kit.surface_material("SpiderSurface", metal_layer="metal"))
    kit.log("high-poly triangles:", kit.triangles(high))
    side_eye = Vector((1.3, -0.6, 0.6)) * k
    front_eye = Vector((0.5, -1.4, 0.55)) * k
    target = Vector((0.0, -0.05, 0.16)) * k
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=40, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=40, samples=32)
        return
    low = kit.join([body_low] + small_low, species)
    kit.log("game mesh triangles:", kit.triangles(low))
    kit.unwrap(low)
    images = kit.bake_maps(high, low, size=1024, extrusion=0.01 * k, distance=0.025 * k)
    kit.save_images(images, os.path.join(previews, "textures"), species)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=side_eye, target=target, lens=40, samples=32)
    kit.preview([low], os.path.join(previews, "low_front.png"), eye=front_eye, target=target, lens=40, samples=32)
    if stage == "low":
        return
    rig = skeleton(spec).build("SpiderRig")
    kit.log("weighted by nearest bone:", kit.skin(low, rig))
    kit.limit_weights(low, 4)
    actions, notes = animate(rig, spec)
    kit.export_poses(low, rig, actions, out, notes)
    kit.log("written", out)


if __name__ == "__main__":
    main()
