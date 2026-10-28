"""The deep cast's beasts, generated (decision 0068): the spiders, the drakes and the salamander
whose bodies Tripo made from their concepts, rigged and animated as their hand-built predecessors
were.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/gen_animals.py -- --id cave_spider --stage low|fit|rig|all

- low: the generated mesh brought in, a game mesh made from it and its look baked, saved to
  art_review/_fullres/generated/<id>/low.blend to be rigged from;
- fit: the skeleton fitted to that body and drawn over it, to check the joints, writing nothing;
- rig: the body skinned to that skeleton, the clips made, and each pose written where
  build_character.gd reads it.

Each beast's bones are its predecessor's, by name, so spiders.py, drakes.py and
crypt_salamander.py animate these bodies unchanged; only where each joint sits is measured from
the body: its feet where it stands, its legs traced up from them along the surface to where they
meet the body, its spine down the middle of what is left.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import descent_kit as kit  # noqa: E402
import generated_kit as gen  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))

# Each beast: the generated model, how tall the game draws it (CharacterModels.HEIGHTS), how far
# it is turned to face -y as every rig here does, and how many triangles its game mesh has.
BEASTS = {
    "cave_spider": ("cave_spider_tripo.glb", 0.37, -90.0, 12000),
    "web_weaver": ("web_weaver_tripo.glb", 0.54, 0.0, 12000),
    "abyss_lurker": ("abyss_lurker_tripo.glb", 0.9, -90.0, 14000),
    "crypt_salamander": ("salamander_tripo.glb", 0.17, 0.0, 10000),
    "crypt_drakeling": ("drakeling_tripo.glb", 0.9, 0.0, 14000),
    "crypt_drake": ("drake_tripo.glb", 2.7, 0.0, 18000),
    "rift_horror": ("rift_horror_tripo.glb", 1.85, -90.0, 16000),
}


def paths(ident):
    work = os.path.join(ROOT, "art_review", "_fullres", "generated", ident)
    out = os.path.join(ROOT, "art_review", "_fullres", "models", ident)
    previews = os.path.join(ROOT, "art_review", "creatures", ident)
    return work, out, previews


def low_stage(ident):
    source, height, turn, triangles = BEASTS[ident]
    work, _, previews = paths(ident)
    kit.reset()
    high = gen.import_generated(os.path.join(ROOT, "art_review", "hf_models", source), height, math.radians(turn), name="High")
    kit.log("generated triangles:", kit.triangles(high))
    low, images = gen.game_ready(high, ident, triangles)
    kit.save_images(images, os.path.join(previews, "textures"), ident)
    for image in images.values():
        image.pack()
    bpy.data.objects.remove(high)
    os.makedirs(work, exist_ok=True)
    co = gen.vertices(low)
    size = float(max(np.ptp(co[:, 0]), np.ptp(co[:, 1]), height))
    target = (0.0, 0.0, height * 0.45)
    kit.preview([low], os.path.join(previews, "gen_low_side.png"), eye=(size * 1.9, -size * 0.5, height * 1.2), target=target, lens=40, samples=32)
    kit.preview([low], os.path.join(previews, "gen_low_front.png"), eye=(size * 0.5, -size * 1.9, height * 1.2), target=target, lens=40, samples=32)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(work, "low.blend"))


class Body:
    """A generated body, measured: its vertices, the edges between them, how tall it stands and
    the places it touches the floor."""

    def __init__(self, low):
        self.low = low
        self.co = gen.vertices(low)
        self.links = gen.neighbours(low)
        self.top = float(self.co[:, 2].max())

    def limb(self, tip, step, widen=3.0):
        return gen.limb(self.low, tip, step, widen, self.links, self.co)


# --- Spiders -----------------------------------------------------------------------------------


def fit_spider(low, spec):
    """The spider's skeleton (spiders.skeleton's bones): its eight feet where it touches the floor,
    each leg traced up from its foot to the body, the knee the highest point on the way; the body
    what the legs leave, cut at its waist into the head end and the abdomen."""
    import spiders

    body = Body(low)
    co, top = body.co, body.top
    # The feet are the eight ends furthest along the surface from the middle of its back, down or
    # held up: a generated spider does not always stand with every foot on the floor (the lurker
    # rears its hind pair). They are far out from the middle of the ground it covers, where no palp
    # or fang reaches.
    back = Vector(np.median(co[co[:, 2] > 0.6 * top], axis=0))
    middle = 0.5 * (co[:, :2].min(0) + co[:, :2].max(0))
    out = np.hypot(co[:, 0] - middle[0], co[:, 1] - middle[1])
    feet = gen.extremities(low, back, 8, body.links, co, keep=out > 0.65 * out.max())
    kit.log("feet:", [tuple(round(v, 3) for v in foot) for foot in feet])
    legs = []
    on_leg = np.zeros(len(co), dtype=bool)
    for foot in feet:
        points, reach, distance = body.limb(foot, 0.035 * top)
        on_leg |= distance < reach
        legs.append((foot, points))
        kit.log("leg from", tuple(round(v, 3) for v in foot[:2]), "traced", round(reach, 3), "to", tuple(round(v, 3) for v in points[-1]), "knee", round(max(p.z for p in points), 3))
    trunk = co[~on_leg]
    centre_x = float(np.median(trunk[:, 0]))
    front, rear = float(trunk[:, 1].min()), float(trunk[:, 1].max())
    length = rear - front
    rows = gen.slices(trunk, 1, 24)
    widths = [(at, np.ptp(points[:, 0])) for at, points in rows if len(points) > 10 and front + 0.2 * length < at < front + 0.7 * length]
    waist = min(widths, key=lambda w: w[1])[0]
    head_end = trunk[trunk[:, 1] < waist]
    tail_end = trunk[trunk[:, 1] > waist]
    head_z = float(0.5 * (head_end[:, 2].min() + head_end[:, 2].max()))
    tail_z = float(0.5 * (tail_end[:, 2].min() + tail_end[:, 2].max()))
    reach = waist - front
    kit.log("spider trunk: front", round(front, 3), "waist", round(waist, 3), "rear", round(rear, 3), "heights", round(head_z, 3), round(tail_z, 3))
    # The base spider's head end is 0.215 of its size long: its fangs and palps are placed as on
    # it, scaled to this one's.
    s = reach / 0.215
    bones = kit.Skeleton()
    hips = Vector((centre_x, waist - 0.14 * reach, head_z))
    nose = Vector((centre_x, waist - 0.97 * reach, head_z))
    middle = Vector((centre_x, waist - 0.7 * reach, head_z))
    bones.bone("Hips", hips, middle)
    bones.bone("Head", middle, nose, "Hips")
    for mark, side in (("L", 1.0), ("R", -1.0)):
        x = centre_x + side * 0.024 * s
        bones.bone(f"Fang{mark}", Vector((x, nose.y + 0.01 * s, head_z - 0.025 * s)), Vector((x - side * 0.004 * s, nose.y - 0.005 * s, head_z - 0.08 * s)), "Head")
        x = centre_x + side * 0.04 * s
        bones.bone(f"Palp{mark}", Vector((x, nose.y + 0.03 * s, head_z - 0.01 * s)), Vector((x + side * 0.015 * s, nose.y - 0.06 * s, head_z - 0.11 * s)), "Head")
    bones.bone("Abdomen", Vector((centre_x, waist, tail_z)), Vector((centre_x, waist + 0.85 * (rear - waist), tail_z)), "Hips")
    for mark, side in (("L", 1.0), ("R", -1.0)):
        mine = sorted([leg for leg in legs if (leg[0].x - centre_x) * side > 0], key=lambda leg: leg[0].y)
        for pair, (foot, points) in enumerate(mine[:4]):
            knee_at = max(range(len(points)), key=lambda i: points[i].z)
            lower = points[: knee_at + 1]
            start = points[-1].lerp(Vector((centre_x, points[-1].y, head_z)), 0.5)
            chain = [start, points[knee_at].copy(), gen.along(lower, 0.6), gen.along(lower, 0.14), foot.copy()]
            bones.chain([f"Leg{mark}{pair + 1}{name}" for name in spiders.LEG_NAMES], chain, "Hips")
    return bones


def animate_spider(rig, spec):
    import spiders

    return spiders.animate(rig, spec)


def spider_spec(ident):
    import spiders

    return spiders.SPECIES[ident]


# --- Four-legged beasts ------------------------------------------------------------------------


class Beast(Body):
    """A four-legged body, measured: the tip of its tail (the end furthest along the surface from
    the middle of its back), its four feet (the lowest of the other ends), each leg traced up from
    its foot to where it meets the body, and the ends left over: horns, wing tips, the snout."""

    def __init__(self, low, step):
        super().__init__(low)
        co = self.co
        self.step = step
        self.length = float(max(np.ptp(co[:, 0]), np.ptp(co[:, 1])))
        self.centre = Vector(np.median(co[co[:, 2] > 0.5 * self.top], axis=0))
        ends = gen.extremities(low, self.centre, 10, self.links, co)
        self.tail_tip = ends[0]
        feet = sorted(sorted(ends[1:], key=lambda end: end.z)[:4], key=lambda end: end.y)
        self.others = [end for end in ends[1:] if all((end - foot).length > 1e-6 for foot in feet)]
        # How thick the trunk is: the body at its thickest, leaving out the few thickest places
        # (where the ray found a far wall through a fold). A leg ends where the body is half as
        # thick.
        self.thick = gen.thickness(low)
        self.depth = float(np.percentile(self.thick[np.isfinite(self.thick)], 95))
        kit.log("trunk thickness", round(self.depth, 3))
        self.on_leg = np.zeros(len(co), dtype=bool)
        self.legs = {}
        for index, pair in ((0, "fore"), (2, "hind")):
            two = sorted(feet[index : index + 2], key=lambda foot: foot.x)
            for foot, mark in zip(two, ("R", "L")):
                points, reach, distance = self.leg(foot)
                self.on_leg |= distance < reach
                self.legs[(pair, mark)] = points
                kit.log(pair, mark, "foot", tuple(round(v, 3) for v in foot), "leg traced", round(reach, 3), "to", tuple(round(v, 3) for v in points[-1]))
        kit.log("tail tip", tuple(round(v, 3) for v in self.tail_tip), "other ends", [tuple(round(v, 3) for v in end) for end in self.others])

    def leg(self, foot):
        """The leg standing on [foot], traced up along the surface from it until the surface is
        half as thick as the body's trunk, where a hip or a shoulder turns: a beast's thick legs
        run into its body too smoothly, and its toes spread too wide, for the leg to be told by
        the width of its bands as a spider's is. Returns the middles of the leg's bands from the
        foot up, how far along the surface it reaches, and every vertex's distance from the
        foot."""
        return gen.thin_limb(self.low, foot, self.step, self.thick, self.depth, self.links, self.co, longest=1.3 * self.top)

    def column(self, x, y):
        """The body's own vertices (no leg) in the column standing at ([x], [y])."""
        co = self.co
        near = ~self.on_leg & (np.abs(co[:, 1] - y) < 0.03 * self.length) & (np.abs(co[:, 0] - x) < 0.15 * self.length)
        return co[near] if near.sum() >= 5 else co[(np.abs(co[:, 1] - y) < 0.06 * self.length) & ~self.on_leg]

    def spine_at(self, pair, lift=0.5):
        """The spine over the legs of [pair]: between where they meet the body, [lift] of the way
        up the body there."""
        a, b = self.legs[(pair, "L")][-1], self.legs[(pair, "R")][-1]
        x, y = 0.5 * (a.x + b.x), 0.5 * (a.y + b.y)
        column = self.column(x, y)
        low, high = float(column[:, 2].min()), float(column[:, 2].max())
        return Vector((x, y, low + lift * (high - low)))

    def path(self, near, far):
        """The middle of the body from [near] out to the end at [far]: a tail from the hips, a
        neck from the chest. Measured from the far end, so each band is a ring round the tail or
        the neck rather than a shell round the hips."""
        points = gen.middle_path(self.low, far, near, self.step, self.links, self.co)
        return [near.copy()] + list(reversed(points))[1:]

    def leg_chain(self, pair, mark, spine, shares):
        """Leg [pair] [mark] as joints from where it meets the body (moved halfway in to [spine])
        down to its foot, the joints between at [shares] of the way up from the foot."""
        points = self.legs[(pair, mark)]
        top = points[-1].lerp(Vector((spine.x, points[-1].y, max(spine.z, points[-1].z))), 0.4)
        return [top] + [gen.along(points, share) for share in shares] + [points[0].copy()]


def chain_along(points, count):
    """[count] + 1 joints spaced evenly along the path through [points]."""
    return [gen.along(points, index / count) for index in range(count + 1)]


def fit_salamander(low, spec):
    """The salamander's skeleton (crypt_salamander.skeleton's bones)."""
    body = Beast(low, 0.011)
    co = body.co
    hips, chest = body.spine_at("hind"), body.spine_at("fore")
    snout = Vector(co[np.argmin(co[:, 1])])
    neck = chest + (chest - hips) * 0.26
    neck.z = body.spine_at("fore").z
    bones = kit.Skeleton()
    middle = hips.lerp(chest, 0.63)
    bones.bone("Hips", hips, middle)
    bones.bone("Chest", middle, neck, "Hips")
    bones.bone("Head", neck, snout, "Chest")
    tail = chain_along(body.path(hips, body.tail_tip), 4)
    bones.chain([f"Tail{index + 1}" for index in range(4)], tail, "Hips")
    for pair, kind, parent in (("fore", "Fore", "Chest"), ("hind", "Hind", "Hips")):
        spine = chest if pair == "fore" else hips
        for mark in ("L", "R"):
            joints = body.leg_chain(pair, mark, spine, [0.5])
            bones.chain([f"{kind}Upper{mark}", f"{kind}Lower{mark}"], joints, parent)
    return bones


def fit_drake(low, spec):
    """The drake's skeleton (drakes.skeleton's bones): its legs from its feet, its tail traced
    from its tip to the hips, its neck and head from the chest to the snout, its wings from the
    shoulders to their tips."""
    co = gen.vertices(low)
    body = Beast(low, 0.015 * float(max(np.ptp(co[:, 0]), np.ptp(co[:, 1]))))
    top = body.top
    hips, chest = body.spine_at("hind"), body.spine_at("fore")
    high = ~body.on_leg & (co[:, 2] > 0.45 * top)
    snout = Vector(co[np.where(high)[0][np.argmin(co[high, 1])]])
    # From the chest to the snout, the hand-built drake's chest ends 0.18 of the way along and
    # its skull begins 0.63 of the way.
    neck = body.path(chest, snout)
    bones = kit.Skeleton()
    bones.bone("Hips", hips, hips.lerp(chest, 0.5))
    bones.bone("Spine", hips.lerp(chest, 0.5), chest, "Hips")
    neck_start, skull = gen.along(neck, 0.18), gen.along(neck, 0.63)
    bones.bone("Chest", chest, neck_start, "Spine")
    neck_points = [gen.along(neck, 0.18 + 0.45 * index / 3.0) for index in range(4)]
    bones.chain(["Neck1", "Neck2", "Neck3"], neck_points, "Chest")
    bones.bone("Head", skull, snout, "Neck3")
    head_length = (snout - skull).length
    bones.bone("Jaw", skull.lerp(snout, 0.3) - Vector((0.0, 0.0, 0.12 * head_length)), skull.lerp(snout, 0.95) - Vector((0.0, 0.0, 0.18 * head_length)), "Head")
    tail = chain_along(body.path(hips, body.tail_tip), 6)
    bones.chain([f"Tail{index + 1}" for index in range(6)], tail, "Hips")
    for mark, side in (("L", 1.0), ("R", -1.0)):
        bones.chain([f"UpperArm{mark}", f"ForeArm{mark}", f"Hand{mark}"], body.leg_chain("fore", mark, chest, [0.57, 0.21]), "Chest")
        bones.chain([f"Thigh{mark}", f"Shin{mark}", f"Foot{mark}"], body.leg_chain("hind", mark, hips, [0.63, 0.26]), "Hips")
        column = body.column(chest.x, chest.y)
        mine = column[(column[:, 0] - chest.x) * side > 0]
        shoulder = Vector((chest.x + side * 0.5 * float(np.abs(mine[:, 0] - chest.x).max()), chest.y, chest.z + 0.7 * (float(column[:, 2].max()) - chest.z)))
        tip = max((end for end in body.others if (end.x - chest.x) * side > 0), key=lambda end: abs(end.x - chest.x))
        wing = chain_along(body.path(shoulder, tip), 3)
        bones.chain([f"Wing{mark}1", f"Wing{mark}2", f"Wing{mark}3"], wing, "Chest")
    return bones


# --- The rift horror ---------------------------------------------------------------------------


def fit_horror(low, spec):
    """The rift horror's skeleton (rift_horror.skeleton's bones): its body the thick mass hanging
    in the air, its tentacles traced up from their tips until they thicken into it. The clips
    swing each tentacle by its place round the body, so each is given the number whose place it
    hangs nearest."""
    import rift_horror as horror

    body = Body(low)
    co = body.co
    thick = gen.thickness(low)
    solid = np.isfinite(thick)
    bulk = float(np.percentile(thick[solid], 95))
    core = co[solid & (thick > 0.6 * bulk)]
    centre = Vector(np.median(core, axis=0))
    radius = float(np.median(np.linalg.norm(core - np.array(centre), axis=1)))
    kit.log("horror body at", tuple(round(v, 3) for v in centre), "radius", round(radius, 3), "thickness", round(bulk, 3))
    # The tentacles hang from under the body: their tips are below it, and each ends where it
    # reaches the body's underside.
    underside = centre.z - 0.75 * radius
    tips = gen.extremities(low, centre, horror.TENTACLES, body.links, co, keep=co[:, 2] < centre.z - radius)
    step = 0.03 * body.top
    places = [math.tau * index / horror.TENTACLES + 0.2 for index in range(horror.TENTACLES)]

    def angle(point):
        return math.atan2(point.y - centre.y, point.x - centre.x) % math.tau

    tips.sort(key=angle)
    slots = sorted(range(horror.TENTACLES), key=lambda index: places[index] % math.tau)

    def miss(shift):
        total = 0.0
        for order, tip in enumerate(tips):
            gap = abs(angle(tip) - places[slots[(order + shift) % len(slots)]] % math.tau)
            total += min(gap, math.tau - gap)
        return total

    shift = min(range(len(slots)), key=miss)
    bones = kit.Skeleton()
    bones.bone("Hips", centre - Vector((0.0, 0.0, 0.6 * radius)), centre + Vector((0.0, 0.0, 0.6 * radius)))
    front = Vector(core[np.argmin(core[:, 1])])
    for mark, side in (("L", 1.0), ("R", -1.0)):
        bones.bone(f"Lip{mark}", front + Vector((side * 0.3 * radius, 0.4 * radius, 0.0)), front + Vector((side * 0.3 * radius, -0.1 * radius, 0.0)), "Hips")
    for order, tip in enumerate(tips):
        index = slots[(order + shift) % len(slots)]
        points, reach, _ = gen.thin_limb(low, tip, step, thick, bulk, body.links, co, below=underside)
        root = points[-1].lerp(centre, 0.3)
        tentacle = chain_along([root] + list(reversed(points)), horror.SEGMENTS)
        kit.log("tentacle", index, "tip", tuple(round(v, 3) for v in tip), "traced", round(reach, 3))
        bones.chain([f"Tentacle{index}_{segment}" for segment in range(horror.SEGMENTS)], tentacle, "Hips")
    return bones


def animate_horror(rig, spec):
    import rift_horror

    return rift_horror.animate(rig)


def animate_salamander(rig, spec):
    import crypt_salamander

    return crypt_salamander.animate(rig)


def animate_drake(rig, spec):
    import drakes

    return drakes.animate(rig, spec)


def drake_spec(ident):
    import drakes

    return drakes.SPECIES[ident]


FAMILIES = {
    "rift_horror": (fit_horror, animate_horror, lambda ident: {}),
    "crypt_salamander": (fit_salamander, animate_salamander, lambda ident: {}),
    "crypt_drakeling": (fit_drake, animate_drake, drake_spec),
    "crypt_drake": (fit_drake, animate_drake, drake_spec),
    "cave_spider": (fit_spider, animate_spider, spider_spec),
    "web_weaver": (fit_spider, animate_spider, spider_spec),
    "abyss_lurker": (fit_spider, animate_spider, spider_spec),
}


def rig_stage(ident, write):
    fit, animate, spec_of = FAMILIES[ident]
    work, out, previews = paths(ident)
    spec = spec_of(ident)
    bpy.ops.wm.open_mainfile(filepath=os.path.join(work, "low.blend"))
    low = bpy.data.objects[ident]
    rig = fit(low, spec).build("Rig")
    co = gen.vertices(low)
    size = float(max(np.ptp(co[:, 0]), np.ptp(co[:, 1]), co[:, 2].max()))
    middle = (0.0, 0.0, float(co[:, 2].max()) * 0.4)
    gen.show_rig([low], rig, os.path.join(previews, "gen_rig_side.png"), eye=(size * 1.6, -size * 0.25, size * 0.5), target=middle)
    gen.show_rig([low], rig, os.path.join(previews, "gen_rig_top.png"), eye=(0.0, -0.01, size * 2.0), target=(0.0, 0.0, 0.0))
    if not write:
        return
    kit.log("weighted by nearest bone:", kit.skin(low, rig))
    kit.limit_weights(low, 4)
    actions, notes = animate(rig, spec)
    kit.export_poses(low, rig, actions, out, notes)
    kit.log("written", out)


def main():
    options = kit.args()
    ident = options["id"]
    stage = options.get("stage", "all")
    os.makedirs(paths(ident)[2], exist_ok=True)
    if stage in ("low", "all"):
        low_stage(ident)
    if stage in ("fit", "rig", "all"):
        rig_stage(ident, write=stage != "fit")


if __name__ == "__main__":
    main()
