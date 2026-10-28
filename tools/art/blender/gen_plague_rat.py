"""The plague rat, generated (decision 0068): the body Tripo made from its concept, rigged and
animated as the hand-built rat was.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/gen_plague_rat.py -- --stage low|rig|all

- low: the generated mesh brought in, a game mesh made from it and its look baked, saved to
  art_review/_fullres/generated/plague_rat/low.blend to be rigged from;
- rig: the skeleton fitted to that body, the body skinned, the clips made, and each pose written
  where build_character.gd reads it.

The bones are the hand-built rat's, by name, so plague_rat.py's clips drive this body unchanged;
only where each joint sits is measured from this body.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector  # noqa: E402

import descent_kit as kit  # noqa: E402
import generated_kit as gen  # noqa: E402
import plague_rat as rat  # noqa: E402

ID = "plague_rat"
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SOURCE = os.path.join(ROOT, "art_review", "hf_models", "rat_tripo.glb")
WORK = os.path.join(ROOT, "art_review", "_fullres", "generated", ID)
OUT = os.path.join(ROOT, "art_review", "_fullres", "models", ID)
PREVIEWS = os.path.join(ROOT, "art_review", "creatures", ID)
# Tall at the ears, as the game draws it (CharacterModels.HEIGHTS: 0.5).
HEIGHT = 0.47
TRIANGLES = 14000

# Where along the rat, from the nose (0) to the root of the tail (1), the hand-built rat's spine
# joints were: the same share of this rat's length is used.
JOINTS = {"head": 0.276, "neck": 0.414, "chest": 0.598, "spine": 0.782, "hips": 0.943}


def low_stage():
    kit.reset()
    high = gen.import_generated(SOURCE, HEIGHT, name="RatHigh")
    kit.log("generated triangles:", kit.triangles(high))
    low, images = gen.game_ready(high, ID, TRIANGLES)
    kit.save_images(images, os.path.join(PREVIEWS, "textures"), ID)
    for image in images.values():
        image.pack()
    bpy.data.objects.remove(high)
    os.makedirs(WORK, exist_ok=True)
    kit.preview([low], os.path.join(PREVIEWS, "gen_low_side.png"), eye=(1.5, -0.55, 0.55), target=(0.0, -0.05, 0.25), lens=42, samples=32)
    kit.preview([low], os.path.join(PREVIEWS, "gen_low_front.png"), eye=(0.55, -1.55, 0.5), target=(0.0, -0.2, 0.25), lens=50, samples=32)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, "low.blend"))


class Measure:
    """This rat's body, measured: its nose, the root of its tail, its spine between, and where
    its four feet stand."""

    def __init__(self, low):
        self.co = co = gen.vertices(low)
        self.top = co[:, 2].max()
        self.upper = co[:, 2] > 0.3 * self.top
        nose = co[np.argmin(co[:, 1])]
        self.nose = Vector(nose)
        rows = gen.slices(co, 1, 30, keep=self.upper)
        widths = [(at, np.ptp(points[:, 0]) if len(points) > 20 else 0.0) for at, points in rows]
        widest = max(width for _, width in widths)
        self.rump = max(at for at, width in widths if width > 0.35 * widest)
        self.length = self.rump - self.nose.y
        self.feet = gen.ground_feet(co, self.top, 4)

    def spine(self, share, lift=0.84):
        """The spine at [share] of the way from the nose to the tail's root: in the middle of the
        body across, and [lift] of the way up its back."""
        y = self.nose.y + share * self.length
        band = self.upper & (np.abs(self.co[:, 1] - y) < self.length / 24.0)
        points = self.co[band]
        if len(points) < 10:
            band = np.abs(self.co[:, 1] - y) < self.length / 12.0
            points = self.co[band]
        return Vector((float(np.median(points[:, 0])), y, float(points[:, 2].max()) * lift))

    def leg(self, foot, height):
        """The middle of the leg standing on [foot] at [height] above the floor: of the vertices
        at that height, those nearer this foot than any other."""
        band = np.abs(self.co[:, 2] - height) < 0.03 * self.top
        points = self.co[band]
        feet = np.array([[f.x, f.y] for f in self.feet])
        nearest = np.argmin(np.linalg.norm(points[:, None, :2] - feet[None, :, :], axis=2), axis=1)
        mine = points[nearest == self.feet.index(foot)]
        if len(mine) < 5:
            return Vector((foot.x, foot.y, height))
        return Vector((float(np.median(mine[:, 0])), float(np.median(mine[:, 1])), height))


def fit_skeleton(low):
    body = Measure(low)
    top, length = body.top, body.length
    kit.log("rat measured: length", round(length, 3), "top", round(top, 3), "rump", round(body.rump, 3))
    bones = kit.Skeleton()
    root = body.spine(1.0)
    hips, spine, chest = body.spine(JOINTS["hips"]), body.spine(JOINTS["spine"]), body.spine(JOINTS["chest"])
    neck, head = body.spine(JOINTS["neck"]), body.spine(JOINTS["head"], lift=0.8)
    nose = body.nose
    bones.bone("Hips", hips, spine)
    bones.bone("Spine", spine, chest, "Hips")
    bones.bone("Chest", chest, neck, "Spine")
    bones.bone("Neck", neck, head, "Chest")
    bones.bone("Head", head, nose, "Neck")
    jaw_head = head.lerp(nose, 0.3) - Vector((0.0, 0.0, 0.14 * top))
    bones.bone("Jaw", jaw_head, nose - Vector((0.0, 0.0, 0.1 * top)), "Head")
    # The tail, traced along its surface from where it leaves the rump, wherever it curls: through
    # everything that is neither the body in front of the rump nor a foot.
    co = body.co
    torso = np.zeros(len(co), dtype=bool)
    for at, points in gen.slices(co, 1, 30, keep=body.upper):
        if at > body.rump - 0.02 * length or len(points) < 20:
            continue
        centre = np.median(points[:, 0])
        half = 0.45 * np.ptp(points[:, 0])
        torso |= (
            (np.abs(co[:, 1] - at) <= length / 30.0)
            & (np.abs(co[:, 0] - centre) < half)
            & (co[:, 2] > 0.22 * top)
        )
    near_foot = np.zeros(len(co), dtype=bool)
    for foot in body.feet:
        near_foot |= (np.hypot(co[:, 0] - foot.x, co[:, 1] - foot.y) < 0.09 * length) & (co[:, 2] < 0.45 * top)
    tail = gen.trace(low, root, ~torso & ~near_foot, 7)
    while len(tail) < 8:
        tail.append(tail[-1] + (tail[-1] - tail[-2]))
    bones.chain([f"Tail{index + 1}" for index in range(7)], tail, "Hips")
    middle = 0.5 * (JOINTS["chest"] + JOINTS["hips"])
    fronts = sorted(body.feet, key=lambda f: f.y)[:2]
    hinds = sorted(body.feet, key=lambda f: f.y)[2:]
    for foot in fronts + hinds:
        front = foot in fronts
        middle_x = body.spine(JOINTS["chest"] if front else JOINTS["hips"]).x
        mark = "L" if foot.x > middle_x else "R"
        if front:
            shoulder = body.spine(JOINTS["chest"] - 0.03)
            joint = body.leg(foot, 0.45 * top)
            joint.z = 0.57 * top
            elbow = body.leg(foot, 0.34 * top) + Vector((0.0, 0.03 * length, 0.0))
            wrist = body.leg(foot, 0.1 * top)
            bones.bone(f"Shoulder{mark}", shoulder, joint, "Chest")
            bones.bone(f"UpperArm{mark}", joint, elbow, f"Shoulder{mark}")
            bones.bone(f"ForeArm{mark}", elbow, wrist, f"UpperArm{mark}")
            bones.bone(f"Hand{mark}", wrist, foot + Vector((0.0, -0.05 * length, 0.012)), f"ForeArm{mark}")
        else:
            joint = body.leg(foot, 0.45 * top)
            joint.z = 0.64 * top
            knee = body.leg(foot, 0.32 * top) + Vector((0.0, -0.03 * length, 0.0))
            heel = body.leg(foot, 0.1 * top) + Vector((0.0, 0.04 * length, 0.0))
            bones.bone(f"Thigh{mark}", joint, knee, "Hips")
            bones.bone(f"Shin{mark}", knee, heel, f"Thigh{mark}")
            bones.bone(f"Foot{mark}", heel, foot + Vector((0.0, -0.03 * length, 0.014)), f"Shin{mark}")
            bones.bone(f"Toe{mark}", foot + Vector((0.0, -0.03 * length, 0.014)), foot + Vector((0.0, -0.08 * length, 0.008)), f"Foot{mark}")
    return bones


def rig_stage(write):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(WORK, "low.blend"))
    low = bpy.data.objects[ID]
    rig = fit_skeleton(low).build("RatRig")
    gen.show_rig([low], rig, os.path.join(PREVIEWS, "gen_rig_side.png"), eye=(1.6, -0.2, 0.4), target=(0.0, 0.0, 0.2))
    gen.show_rig([low], rig, os.path.join(PREVIEWS, "gen_rig_top.png"), eye=(0.0, -0.01, 2.0), target=(0.0, 0.0, 0.0))
    if not write:
        return
    missing = kit.skin(low, rig)
    kit.log("unweighted vertices:", missing)
    kit.limit_weights(low, 4)
    actions, notes = rat.animate(rig)
    kit.export_poses(low, rig, actions, OUT, notes)
    kit.log("written", OUT)


def main():
    options = kit.args()
    stage = options.get("stage", "all")
    os.makedirs(PREVIEWS, exist_ok=True)
    if stage in ("low", "all"):
        low_stage()
    if stage in ("fit", "rig", "all"):
        rig_stage(write=stage != "fit")


if __name__ == "__main__":
    main()
