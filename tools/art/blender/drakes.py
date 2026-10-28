"""The Dragon Crypt's drakes (13 October 2026): a long scaled body on four clawed legs, wings
folded along its back, a horned head on a neck held up and forward, burning eyes, a ridge of
spines and a tail as long as the rest of it, ending in a spade. One script makes both:

    crypt_drakeling   red-brown, the size of a large dog
    crypt_drake       near black, three times as big, more spines, wings half open

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/drakes.py -- --species crypt_drake [--stage high|low|all]
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(__file__))

import descent_kit as kit  # noqa: E402
import humanoid_kit as hk  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Quaternion, Vector  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))

SPECIES = {
    "crypt_drakeling": {
        "size": 1.0,
        "scales": (0.32, 0.09, 0.05),
        "belly": (0.55, 0.36, 0.2),
        "horns": (0.72, 0.64, 0.5),
        "eyes": (1.0, 0.55, 0.08),
        "membrane": (0.22, 0.06, 0.04),
        "spines": 6,
        "spread": 0.0,
    },
    "crypt_drake": {
        "size": 3.0,
        "scales": (0.11, 0.06, 0.05),
        "belly": (0.34, 0.24, 0.17),
        "horns": (0.6, 0.55, 0.45),
        "eyes": (1.0, 0.65, 0.12),
        "membrane": (0.09, 0.04, 0.035),
        "spines": 11,
        "spread": 1.0,
    },
}

TAIL = [(0.0, 0.3, 0.45), (0.0, 0.48, 0.38), (0.03, 0.66, 0.28), (0.06, 0.84, 0.18), (0.06, 1.0, 0.1), (0.03, 1.14, 0.06), (0.0, 1.27, 0.04)]
TAIL_RADII = [0.11, 0.09, 0.07, 0.052, 0.038, 0.026, 0.016]
NECK = [(0.0, -0.3, 0.52), (0.0, -0.4, 0.6), (0.0, -0.47, 0.68), (0.0, -0.53, 0.72)]


def v(x, y, z, k):
    return Vector((x, y, z)) * k


def wing_chain(side, spread, k):
    """The wing's arm, folded along the body or half opened: shoulder, elbow, wrist, finger tip."""
    lift = spread
    return [
        v(side * 0.11, -0.13, 0.6, k),
        v(side * (0.2 + 0.25 * lift), -0.02 - 0.05 * lift, 0.76 + 0.22 * lift, k),
        v(side * (0.22 + 0.45 * lift), 0.32 - 0.12 * lift, 0.7 + 0.2 * lift, k),
        v(side * (0.18 + 0.55 * lift), 0.66 - 0.05 * lift, 0.42 + 0.1 * lift, k),
    ]


def body_clay(spec):
    k = spec["size"]
    clay = kit.Clay("DrakeClay")
    clay.ellipsoid(v(0.0, -0.14, 0.48, k), v(0.17, 0.22, 0.17, k))
    clay.ellipsoid(v(0.0, 0.14, 0.45, k), v(0.15, 0.2, 0.15, k))
    clay.ellipsoid(v(0.0, 0.0, 0.5, k), v(0.155, 0.16, 0.16, k))
    clay.stroke([(v(*p, k), r * k) for p, r in zip(NECK, (0.11, 0.09, 0.075, 0.065))])
    # The head: skull, brow, a long snout over a jaw opened a little, the cheeks.
    clay.ellipsoid(v(0.0, -0.585, 0.73, k), v(0.07, 0.09, 0.06, k))
    clay.stroke([(v(0.0, -0.62, 0.73, k), 0.055 * k), (v(0.0, -0.7, 0.71, k), 0.042 * k), (v(0.0, -0.78, 0.69, k), 0.028 * k)])
    clay.stroke([(v(0.0, -0.6, 0.675, k), 0.042 * k), (v(0.0, -0.69, 0.655, k), 0.03 * k), (v(0.0, -0.765, 0.645, k), 0.018 * k)])
    for side in (-1.0, 1.0):
        clay.ellipsoid(v(side * 0.04, -0.6, 0.765, k), v(0.03, 0.045, 0.018, k), (0.0, 0.0, side * 0.3))
        clay.ball(v(side * 0.05, -0.62, 0.7, k), 0.032 * k)
        clay.ball(v(side * 0.048, -0.635, 0.745, k), 0.016 * k, negative=True)
        clay.ball(v(side * 0.013, -0.785, 0.7, k), 0.007 * k, negative=True)
    clay.ellipsoid(v(0.0, -0.69, 0.67, k), v(0.026, 0.07, 0.01, k), negative=True)
    for side in (-1.0, 1.0):
        # Front legs under the chest, hind legs folded under the haunch.
        clay.stroke([(v(side * 0.14, -0.2, 0.44, k), 0.075 * k), (v(side * 0.17, -0.12, 0.23, k), 0.05 * k), (v(side * 0.155, -0.22, 0.07, k), 0.035 * k)])
        clay.ellipsoid(v(side * 0.155, -0.27, 0.03, k), v(0.05, 0.065, 0.025, k))
        clay.ellipsoid(v(side * 0.13, 0.17, 0.43, k), v(0.08, 0.13, 0.12, k), (0.4, 0.0, 0.0))
        clay.stroke([(v(side * 0.15, 0.12, 0.34, k), 0.07 * k), (v(side * 0.17, 0.06, 0.24, k), 0.055 * k), (v(side * 0.155, 0.24, 0.11, k), 0.035 * k)])
        clay.stroke([(v(side * 0.155, 0.24, 0.1, k), 0.034 * k), (v(side * 0.15, 0.13, 0.03, k), 0.035 * k)])
        clay.ellipsoid(v(side * 0.15, 0.09, 0.025, k), v(0.05, 0.065, 0.022, k))
        chain = wing_chain(side, spec["spread"], k)
        clay.stroke([(chain[0], 0.04 * k), (chain[1], 0.03 * k), (chain[2], 0.024 * k), (chain[3], 0.012 * k)])
    clay.stroke([(v(*p, k), r * k) for p, r in zip(TAIL, TAIL_RADII)])
    return clay.to_mesh("DrakeBody", voxel=0.0045 * k, smooth=6)


def membranes(spec):
    """The wings' skin, stretched from the arm of each wing to the flank, folded along it."""
    k = spec["size"]
    made = []
    for side in (-1.0, 1.0):
        chain = wing_chain(side, spec["spread"], k)
        # The edge along the body: from the shoulder back along the flank to the hip.
        flank = [v(side * 0.15, -0.1, 0.55, k), v(side * 0.16, 0.1, 0.52, k), v(side * 0.14, 0.3, 0.48, k), v(side * 0.12, 0.5, 0.4, k)]
        rings = []
        rows = 9
        for row in range(rows):
            t = row / (rows - 1)
            along = t * 3.0
            index = min(int(along), 2)
            frac = along - index
            arm = chain[index].lerp(chain[index + 1], frac)
            body = flank[index].lerp(flank[index + 1], frac)
            rings.append((arm, body))
        made.append(_sheet(f"Membrane{int(side)}", rings, 12, 0.006 * k, scallop=0.05 * k))
    return made


def _sheet(name, rows, columns, thickness, scallop=0.0):
    """A sheet of skin across [rows] of (outer edge, inner edge) pairs, its outer edge scalloped
    between the wing's fingers as a bat's is."""
    import bmesh

    bm = bmesh.new()
    grid = []
    for index, (outer, inner) in enumerate(rows):
        line = []
        sag = scallop * abs(math.sin(index * math.pi / 2.0))
        for column in range(columns + 1):
            t = column / columns
            point = outer.lerp(inner, t)
            point.z -= sag * (1.0 - t) * 0.6
            line.append(bm.verts.new(point))
        grid.append(line)
    for a, b in zip(grid, grid[1:]):
        for column in range(columns):
            bm.faces.new([a[column], a[column + 1], b[column + 1], b[column]])
    mesh = bpy_mesh(name, bm)
    obj = kit.mesh_object(name, mesh)
    solid = obj.modifiers.new("Thickness", "SOLIDIFY")
    solid.thickness = thickness
    smooth = obj.modifiers.new("Smooth", "SUBSURF")
    smooth.levels = 2
    kit.apply_modifiers(obj)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def bpy_mesh(name, bm):
    import bpy

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    return mesh


def work(obj, spec):
    k = spec["size"]
    p = kit.points(obj) / k
    n = kit.normals(obj)
    belly = kit.ease(0.1, -0.5, n[:, 2]) * kit.ease(0.15, 0.3, p[:, 2]) * (1.0 - kit.ease(-0.35, -0.5, p[:, 1]))
    plates_near, plates_far = kit.cells(p * 55.0, seed=5)
    scale_edge = 1.0 - kit.ease(0.0, 0.12, plates_far - plates_near)
    scutes = np.abs(np.sin(p[:, 1] * 90.0))
    fine = kit.cells(p * 140.0, seed=6)
    amount = (1.0 - belly) * ((plates_far - plates_near) * 0.006 - scale_edge * 0.002 + np.clip(fine[1] - fine[0], 0.0, 0.3) * 0.002)
    amount += belly * (kit.ease(0.8, 1.0, scutes) * -0.002 + 0.001)
    kit.push(obj, amount * k)
    p = kit.points(obj) / k
    shade = kit.fbm(p * 12.0, 3, seed=7)
    colour = kit.mix(spec["scales"], np.array(spec["scales"]) * 0.45, shade)
    colour = kit.mix(colour, np.array(spec["scales"]) * 1.6, (1.0 - scale_edge) * 0.25)
    colour = kit.mix(colour, [0.03, 0.02, 0.02], scale_edge * 0.6)
    colour = kit.mix(colour, spec["belly"], belly * (0.7 + 0.3 * scutes))
    # Soot about the jaws, from the fire.
    jaws = (1.0 - kit.ease(0.04, 0.09, np.linalg.norm(p - np.array([0.0, -0.72, 0.67]), axis=1)))
    colour = kit.mix(colour, [0.02, 0.015, 0.012], jaws * 0.7)
    mouth = (1.0 - kit.ease(0.006, 0.014, np.abs(p[:, 2] - 0.668))) * kit.ease(-0.62, -0.66, p[:, 1])
    colour = kit.mix(colour, [0.3, 0.05, 0.02], mouth)
    kit.paint_array(obj, "colour", colour)
    kit.paint_array(obj, "rough", 0.45 + 0.35 * scale_edge + 0.1 * belly)
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def hard_parts(spec):
    k = spec["size"]
    rng = random.Random(9)
    parts = []
    for side in (-1.0, 1.0):
        parts.append((kit.cone_mesh("Horn", v(side * 0.045, -0.565, 0.775, k), v(side * 0.11, -0.36, 0.9, k), 0.028 * k, 10, v(side * 0.02, 0.0, 0.05, k), 8), spec["horns"], 0.5))
        parts.append((kit.cone_mesh("Horn", v(side * 0.06, -0.55, 0.735, k), v(side * 0.12, -0.42, 0.72, k), 0.016 * k, 8, v(side * 0.01, 0.0, 0.02, k), 6), spec["horns"], 0.5))
        for index in range(3):
            base = v(side * 0.07, -0.56 + index * 0.025, 0.69 - index * 0.012, k)
            parts.append((kit.cone_mesh("Spike", base, base + v(side * 0.05, 0.03, -0.01, k), 0.008 * k, 6, v(0, 0, 0, k), 3), spec["horns"], 0.5))
        parts.append((kit.sphere_mesh("Eye", v(side * 0.047, -0.637, 0.745, k), 0.0125 * k, 12, 8), spec["eyes"], 0.05))
        for index in range(8):
            y = -0.775 + index * 0.02
            parts.append((kit.cone_mesh("Tooth", v(side * (0.022 + index * 0.003), y, 0.69, k), v(side * (0.022 + index * 0.003), y, 0.668, k), 0.0055 * k, 6, v(0, 0, 0, k), 2), (0.7, 0.62, 0.45), 0.35))
            parts.append((kit.cone_mesh("Tooth", v(side * (0.019 + index * 0.003), y + 0.008, 0.652, k), v(side * (0.019 + index * 0.003), y + 0.008, 0.67, k), 0.005 * k, 6, v(0, 0, 0, k), 2), (0.7, 0.62, 0.45), 0.35))
        for toe in range(4):
            spread = (toe - 1.5) * 0.022
            for y, z in ((-0.33, 0.02), (0.03, 0.02)):
                base = v(side * 0.155 + spread, y, z, k)
                parts.append((kit.cone_mesh("Claw", base, base + v(spread * 0.4, -0.04, -0.014, k), 0.009 * k, 6, v(0, 0, 0.004, k), 3), (0.1, 0.08, 0.06), 0.4))
    count = spec["spines"]
    for index in range(count):
        t = index / max(count - 1, 1)
        along = -0.25 + t * 1.25
        if along < 0.3:
            base = v(0.0, along, 0.64 - (along + 0.25) * 0.15, k)
        else:
            u = (along - 0.3) / 0.95
            tail_index = min(int(u * (len(TAIL) - 1)), len(TAIL) - 2)
            frac = u * (len(TAIL) - 1) - tail_index
            point = Vector(TAIL[tail_index]).lerp(Vector(TAIL[tail_index + 1]), frac)
            radius = TAIL_RADII[tail_index] + (TAIL_RADII[tail_index + 1] - TAIL_RADII[tail_index]) * frac
            base = (point + Vector((0.0, 0.0, radius * 0.85))) * k
        height = (0.08 * (1.0 - abs(t - 0.3)) + 0.02) * k
        parts.append((kit.cone_mesh("Spine", base, base + v(0.0, 0.04, 0.0, k) + Vector((0.0, 0.0, height)), 0.022 * k * (1.0 - t * 0.6), 6, v(0.0, 0.015, 0.0, k), 4), spec["horns"], 0.5))
    tip = Vector(TAIL[-1]) * k
    spade = kit.sphere_mesh("Spade", tip + v(0.0, 0.03, 0.0, k), 0.05 * k, 12, 6, scale=(1.0, 1.3, 0.18))
    parts.append((spade, spec["scales"], 0.5))
    made = []
    for obj, colour, rough in parts:
        count_vertices = len(obj.data.vertices)
        kit.paint_array(obj, "colour", np.tile(np.array(colour), (count_vertices, 1)))
        kit.paint_array(obj, "rough", np.full(count_vertices, rough))
        kit.paint_array(obj, "metal", np.zeros(count_vertices))
        made.append(obj)
    return made


def work_membrane(obj, spec):
    p = kit.points(obj) / spec["size"]
    veins = 1.0 - kit.ease(0.0, 0.02, np.abs(kit.fbm(p * 16.0, 3, seed=31) - 0.5))
    kit.push(obj, veins * 0.0012 * spec["size"])
    colour = kit.mix(spec["membrane"], np.array(spec["membrane"]) * 0.5, kit.fbm(p * 10.0, 3, seed=33))
    colour = kit.mix(colour, np.array(spec["scales"]) * 0.6, veins * 0.6)
    kit.paint_array(obj, "colour", colour)
    kit.paint_array(obj, "rough", np.full(len(p), 0.6))
    kit.paint_array(obj, "metal", np.zeros(len(p)))


def skeleton(spec):
    k = spec["size"]
    bones = kit.Skeleton()
    bones.bone("Hips", v(0.0, 0.2, 0.46, k), v(0.0, 0.0, 0.5, k))
    bones.bone("Spine", v(0.0, 0.0, 0.5, k), v(0.0, -0.18, 0.5, k), "Hips")
    bones.bone("Chest", v(0.0, -0.18, 0.5, k), v(0.0, -0.3, 0.52, k), "Spine")
    names = ["Neck1", "Neck2", "Neck3"]
    bones.chain(names, [v(*p, k) for p in NECK], "Chest")
    bones.bone("Head", v(*NECK[-1], k), v(0.0, -0.78, 0.69, k), "Neck3")
    bones.bone("Jaw", v(0.0, -0.6, 0.675, k), v(0.0, -0.765, 0.645, k), "Head")
    tail = [v(0.0, 0.22, 0.46, k)] + [v(*p, k) for p in TAIL[1:]]
    bones.chain([f"Tail{index + 1}" for index in range(len(tail) - 1)], tail, "Hips")
    for mark, side in (("L", 1.0), ("R", -1.0)):
        bones.bone(f"UpperArm{mark}", v(side * 0.14, -0.2, 0.44, k), v(side * 0.17, -0.12, 0.23, k), "Chest")
        bones.bone(f"ForeArm{mark}", v(side * 0.17, -0.12, 0.23, k), v(side * 0.155, -0.22, 0.07, k), f"UpperArm{mark}")
        bones.bone(f"Hand{mark}", v(side * 0.155, -0.22, 0.07, k), v(side * 0.155, -0.32, 0.02, k), f"ForeArm{mark}")
        bones.bone(f"Thigh{mark}", v(side * 0.13, 0.17, 0.43, k), v(side * 0.17, 0.06, 0.24, k), "Hips")
        bones.bone(f"Shin{mark}", v(side * 0.17, 0.06, 0.24, k), v(side * 0.155, 0.24, 0.1, k), f"Thigh{mark}")
        bones.bone(f"Foot{mark}", v(side * 0.155, 0.24, 0.1, k), v(side * 0.15, 0.1, 0.02, k), f"Shin{mark}")
        chain = wing_chain(side, spec["spread"], k)
        bones.chain([f"Wing{mark}1", f"Wing{mark}2", f"Wing{mark}3"], chain, "Chest")
    return bones


X = Vector((1.0, 0.0, 0.0))
Y = Vector((0.0, 1.0, 0.0))
Z = Vector((0.0, 0.0, 1.0))


def pose(rest, spec, shift=Vector(), pitch=0.0, roll=0.0, twist=0.0, neck=0.0, neck_turn=0.0, head=0.0, jaw=0.0, tail_sway=0.0, tail_phase=0.0, tail_lift=0.0, tail_lash=0.0, wings=0.0, feet=None, tilts=None):
    whole = Quaternion(Z, twist) @ Quaternion(Y, -roll) @ Quaternion(X, pitch)
    turns = {"Hips": whole}
    turns["Spine"] = whole @ Quaternion(Z, twist * 0.5)
    turns["Chest"] = turns["Spine"] @ Quaternion(Z, twist * 0.5)
    previous = turns["Chest"]
    for name in ("Neck1", "Neck2", "Neck3"):
        previous = previous @ Quaternion(X, neck / 3.0) @ Quaternion(Z, neck_turn / 3.0)
        turns[name] = previous
    turns["Head"] = previous @ Quaternion(X, head)
    turns["Jaw"] = turns["Head"] @ Quaternion(X, -jaw)
    previous = whole
    for index in range(len(TAIL) - 1):
        bend = Quaternion(Z, tail_sway * math.sin(tail_phase - index * 0.6) * (0.2 + 0.06 * index) - tail_lash * (0.25 + 0.05 * index))
        bend = bend @ Quaternion(X, tail_lift * 0.12)
        previous = previous @ bend
        turns[f"Tail{index + 1}"] = previous
    for mark, side in (("L", 1.0), ("R", -1.0)):
        root = turns["Chest"] @ Quaternion(Y, -side * wings * 0.4) @ Quaternion(X, wings * 0.2)
        turns[f"Wing{mark}1"] = root
        turns[f"Wing{mark}2"] = root @ Quaternion(Y, -side * wings * 0.3)
        turns[f"Wing{mark}3"] = turns[f"Wing{mark}2"]
    if feet:
        for mark, side in (("L", 1.0), ("R", -1.0)):
            kit.reach(rest, turns, f"Thigh{mark}", f"Shin{mark}", feet[f"hind{mark}"], Vector((side * 0.2, -1.0, 0.3)), shift)
            turns[f"Foot{mark}"] = (tilts or {}).get(f"hind{mark}", Quaternion())
            kit.reach(rest, turns, f"UpperArm{mark}", f"ForeArm{mark}", feet[f"fore{mark}"], Vector((side * 0.2, 1.0, 0.2)), shift)
            turns[f"Hand{mark}"] = (tilts or {}).get(f"fore{mark}", Quaternion())
    return turns, shift


def animate(rig, spec):
    rest = kit.Rest(rig)
    k = spec["size"]
    home = {
        "hindL": rest.head["FootL"].copy(), "hindR": rest.head["FootR"].copy(),
        "foreL": rest.head["HandL"].copy(), "foreR": rest.head["HandR"].copy(),
    }
    stride = 0.7 * math.sqrt(k)
    ground = 1.1 * k / math.sqrt(k)
    on_floor = 0.6
    travel = ground * stride * on_floor
    phases = {"foreL": 0.0, "hindR": 0.5, "foreR": 0.5, "hindL": 0.0}

    def idle(t):
        breath = math.sin(t * math.tau / 2.6)
        feet = dict(home)
        return pose(rest, spec, Vector((0.0, 0.0, 0.006 * k * breath)), neck=0.06 * breath, neck_turn=0.35 * math.sin(t * math.tau / 5.2), head=-0.05, jaw=0.06 + 0.04 * breath, tail_sway=0.35, tail_phase=t * math.tau / 5.2, wings=0.05 * breath, feet=feet)

    def walk(t):
        cycle = t / stride
        feet, tilts = {}, {}
        for name, offset in phases.items():
            phase = (cycle + offset) % 1.0
            if phase < on_floor:
                along = phase / on_floor
                feet[name] = home[name] + Vector((0.0, -travel * 0.5 + travel * along, 0.0))
                tilts[name] = Quaternion()
            else:
                along = (phase - on_floor) / (1.0 - on_floor)
                swing = 0.5 - 0.5 * math.cos(math.pi * along)
                feet[name] = home[name] + Vector((0.0, travel * 0.5 - travel * swing, 0.06 * k * math.sin(math.pi * along)))
                tilts[name] = Quaternion(X, (-0.5 if name.startswith("hind") else 0.4) * math.sin(math.pi * along))
        bounce = math.cos(cycle * math.tau * 2.0)
        return pose(rest, spec, Vector((0.0, 0.0, -0.012 * k + 0.01 * k * bounce)), roll=0.04 * math.sin(cycle * math.tau), twist=0.05 * math.sin(cycle * math.tau), neck=-0.05 * bounce, neck_turn=-0.08 * math.sin(cycle * math.tau), tail_sway=0.5, tail_phase=cycle * math.tau, wings=0.04 * bounce, feet=feet, tilts=tilts)

    breathe_at = 0.45

    def breath(t):
        rear = kit.smoothstep(0.0, breathe_at, t) * (1.0 - kit.smoothstep(breathe_at, breathe_at + 0.12, t))
        thrust = kit.smoothstep(breathe_at - 0.08, breathe_at + 0.05, t) * (1.0 - kit.smoothstep(breathe_at + 0.35, 1.0, t))
        return pose(rest, spec, Vector((0.0, 0.05 * k * rear - 0.06 * k * thrust, 0.03 * k * rear)), pitch=0.15 * rear - 0.08 * thrust, neck=0.45 * rear - 0.25 * thrust, head=0.2 * rear - 0.3 * thrust, jaw=0.1 + 0.25 * rear + 0.6 * thrust, tail_sway=0.4, tail_phase=t * 6.0, tail_lift=0.6 * rear, wings=0.35 * rear + 0.2 * thrust, feet=dict(home))

    sweep_at = 0.36

    def sweep(t):
        cock = kit.smoothstep(0.0, sweep_at - 0.06, t) * (1.0 - kit.smoothstep(sweep_at - 0.06, sweep_at, t))
        lash = kit.smoothstep(sweep_at - 0.08, sweep_at + 0.04, t) * (1.0 - kit.smoothstep(sweep_at + 0.15, 0.85, t))
        return pose(rest, spec, Vector(), twist=0.25 * cock - 0.45 * lash, neck_turn=0.3 * cock - 0.4 * lash, tail_lash=-1.2 * cock + 2.2 * lash, wings=0.2 * lash, feet=dict(home))

    def flinch(t):
        jolt = math.sin(math.pi * kit.smoothstep(0.0, 0.5, t))
        return pose(rest, spec, Vector((0.0, 0.05 * k * jolt, 0.0)), pitch=0.15 * jolt, roll=0.08 * jolt, neck=0.4 * jolt, neck_turn=0.3 * jolt, jaw=0.5 * jolt, tail_sway=0.8 * jolt, tail_phase=t * 15.0, wings=0.4 * jolt, feet=dict(home))

    def die(t):
        sag = kit.smoothstep(0.0, 0.4, t)
        fall = kit.smoothstep(0.25, 1.0, t)
        turns, shift = pose(rest, spec, Vector((0.25 * k * fall, 0.0, -0.3 * k * fall)), roll=1.35 * fall, pitch=0.1 * sag, neck=-0.6 * fall, neck_turn=0.4 * fall, head=-0.2 * fall, jaw=0.5 * sag, tail_sway=0.3 * (1.0 - fall), tail_phase=t * 8.0, tail_lift=-0.5 * fall, wings=0.5 * fall)
        whole = turns["Hips"]
        for mark in ("L", "R"):
            turns[f"Thigh{mark}"] = whole @ Quaternion(X, 0.6 * fall)
            turns[f"Shin{mark}"] = turns[f"Thigh{mark}"] @ Quaternion(X, -0.9 * fall)
            turns[f"Foot{mark}"] = turns[f"Shin{mark}"]
            turns[f"UpperArm{mark}"] = turns["Chest"] @ Quaternion(X, -0.5 * fall)
            turns[f"ForeArm{mark}"] = turns[f"UpperArm{mark}"] @ Quaternion(X, 1.0 * fall)
            turns[f"Hand{mark}"] = turns[f"ForeArm{mark}"]
        return turns, shift

    clips = {
        "idle": (5.2, True, idle),
        "walk": (stride * 2.0, True, walk),
        "attack": (1.1, False, breath),
        "sweep": (0.9, False, sweep),
        "hit": (0.5, False, flinch),
        "death": (1.6, False, die),
    }
    actions = {}
    for name, (seconds, looping, make) in clips.items():
        kit.log("animate", name)
        actions[name] = kit.animate(rig, name, seconds, looping, make)
    notes = {"walk": {"ground_speed": ground}, "attack": {"strike_time": breathe_at}, "sweep": {"strike_time": sweep_at}}
    return actions, notes


def main():
    options = kit.args()
    species = options.get("species", "crypt_drakeling")
    spec = SPECIES[species]
    k = spec["size"]
    out = options.get("out", os.path.join(ROOT, "art_review", "_fullres", "models", species))
    previews = os.path.abspath(options.get("previews", os.path.join(ROOT, "art_review", "creatures", species)))
    stage = options.get("stage", "all")
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    kit.log("body", species)
    body = body_clay(spec)
    kit.subdivide(body, 1)
    work(body, spec)
    wings = membranes(spec)
    for wing in wings:
        work_membrane(wing, spec)
    small = hard_parts(spec)
    if stage != "high":
        body_low = kit.game_mesh(body, "DrakeLow", 11000, voxel=0.009 * k)
        wings_low = [kit.game_mesh(wing, wing.name + "_low", 900) for wing in wings]
        small_low = [kit.duplicate(part, part.name + "_low") for part in small]
    high = kit.join([body] + wings + small, "DrakeHigh")
    kit.set_material(high, kit.surface_material("DrakeSurface", metal_layer="metal"))
    kit.log("high-poly triangles:", kit.triangles(high))
    side_eye = Vector((2.0, -0.9, 1.1)) * k
    front_eye = Vector((0.9, -2.3, 1.0)) * k
    target = Vector((0.0, -0.05, 0.45)) * k
    if stage == "high":
        kit.preview([high], os.path.join(previews, "high_side.png"), eye=side_eye, target=target, lens=40, samples=32)
        kit.preview([high], os.path.join(previews, "high_front.png"), eye=front_eye, target=target, lens=40, samples=32)
        return
    low = kit.join([body_low] + wings_low + small_low, species)
    kit.log("game mesh triangles:", kit.triangles(low))
    kit.unwrap(low)
    images = kit.bake_maps(high, low, size=1024, extrusion=0.012 * k, distance=0.03 * k)
    kit.save_images(images, os.path.join(previews, "textures"), species)
    kit.game_material(low, images)
    high.hide_render = True
    high.hide_set(True)
    kit.preview([low], os.path.join(previews, "low_side.png"), eye=side_eye, target=target, lens=40, samples=32)
    kit.preview([low], os.path.join(previews, "low_front.png"), eye=front_eye, target=target, lens=40, samples=32)
    if stage == "low":
        return
    rig = skeleton(spec).build("DrakeRig")
    kit.log("weighted by nearest bone:", kit.skin(low, rig))
    kit.limit_weights(low, 4)
    actions, notes = animate(rig, spec)
    kit.export_poses(low, rig, actions, out, notes)
    kit.log("written", out)


if __name__ == "__main__":
    main()
