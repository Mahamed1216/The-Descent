"""A humanoid of the deep cast, generated (decision 0068): the body Tripo made from its concept,
brought to the game's size and look, and written as a still model to be rigged.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/gen_humanoid.py -- --id royal_footman \
        --source art_review/hf_models/footman_tripo.glb --height 1.8 [--turn 0] [--triangles 16000]

Writes art_review/_fullres/generated/<id>/still.glb, the game mesh with its maps, and previews
in art_review/creatures/<id>/. The still model is then rigged by Meshy (Higgsfield's 3d_rigging,
with its idle), which fits the same humanoid skeleton the catacombs' cast and the delver were
rigged with; that rigged model is the character's idle.glb, and its other clips are the delver's,
the rattler's or the hulk's, which build_character.gd retargets onto it.

A figure is measured from the top of its head, not of whatever it holds up: a spear or a
lamp pole standing above it would otherwise shrink it.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix  # noqa: E402

import descent_kit as kit  # noqa: E402
import generated_kit as gen  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))


def head_top(co):
    """How high the top of the figure's head is: the highest point near the vertical line through
    the middle of its body, leaving out what it holds out to the side or up above it."""
    lo, hi = co[:, 2].min(), co[:, 2].max()
    tall = hi - lo
    middle = co[(co[:, 2] > lo + 0.4 * tall) & (co[:, 2] < lo + 0.65 * tall)]
    centre = np.median(middle[:, :2], axis=0)
    near = np.linalg.norm(co[:, :2] - centre, axis=1) < 0.1 * tall
    return co[near, 2].max() - lo


def main():
    options = kit.args()
    ident = options["id"]
    source = os.path.join(ROOT, options["source"])
    height = float(options["height"])
    turn = math.radians(float(options.get("turn", 0.0)))
    triangles = int(options.get("triangles", 16000))
    work = os.path.join(ROOT, "art_review", "_fullres", "generated", ident)
    previews = os.path.join(ROOT, "art_review", "creatures", ident)
    os.makedirs(work, exist_ok=True)
    os.makedirs(previews, exist_ok=True)
    kit.reset()
    # Stood up at its whole height first, then scaled again so its head is at [height].
    high = gen.import_generated(source, height, turn, name="High")
    co = gen.vertices(high)
    head = head_top(co)
    rescale = height / head
    high.data.transform(Matrix.Scale(rescale, 4))
    high.data.update()
    kit.log("generated triangles:", kit.triangles(high), "head at", round(head, 3), "of", round(co[:, 2].max(), 3))
    low, images = gen.game_ready(high, ident, triangles)
    kit.save_images(images, os.path.join(previews, "textures"), ident)
    bpy.data.objects.remove(high)
    top = gen.vertices(low)[:, 2].max()
    kit.preview([low], os.path.join(previews, "gen_front.png"), eye=(0.9, -3.2, 1.2), target=(0.0, 0.0, height * 0.5), lens=45, samples=32)
    kit.preview([low], os.path.join(previews, "gen_side.png"), eye=(3.2, -0.9, 1.2), target=(0.0, 0.0, height * 0.5), lens=45, samples=32)
    kit.select_only(low)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(work, "still.glb"),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )
    kit.log("written", os.path.join(work, "still.glb"), "top", round(top, 3))


if __name__ == "__main__":
    main()
