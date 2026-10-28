"""Makes what a rigged humanoid holds move as one piece with the bone that holds it (decision 0068).

Meshy's rigging weights every vertex to the bones near it, so a spear standing beside a soldier
bends with his hip and knee and a shield curls round his forearm. What is held is found here by a
simple shape in the model's own space, as it stands at rest (a vertical cylinder round a shaft or
a blade, a box round a shield or a crossbow), and every vertex in it is weighted wholly to the bone
that holds it.

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/fix_gear.py -- --input <rigged.glb> --output <idle.glb> \
        --gear '[{"bone": "RightHand", "cylinder": [x, y, radius, z_low, z_high]},
                 {"bone": "LeftForeArm", "box": [x0, y0, z0, x1, y1, z1]}]' [--preview <png>]

or, with the shapes kept in generated_gear.json and the files where the pipeline keeps them
(art_review/_fullres/generated/<id>/rigged.glb in, art_review/_fullres/models/<id>/idle.glb out):

        --python tools/art/blender/fix_gear.py -- --id royal_footman

With --preview the model is drawn with what each shape caught in red, to check the shapes before
anything is written; without --output (or --id) nothing is written.

The generated body is one piece, so what is held is also joined to the body by faces wherever it
touches it, and those are cut (cut_free): a spear's butt on a boot would otherwise stretch a line
across the floor as he walks.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402

import descent_kit as kit  # noqa: E402
import generated_kit as gen  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
# The shapes each generated character's gear is caught by, measured on its rigged model.
GEAR = os.path.join(os.path.dirname(__file__), "generated_gear.json")


def caught(co, shape):
    """Which of [co] the shape catches."""
    if "segment" in shape:
        # A capsule round a shaft that leans: [x0, y0, z0, x1, y1, z1, radius].
        values = shape["segment"]
        a, b, radius = np.array(values[:3]), np.array(values[3:6]), values[6]
        along = b - a
        share = np.clip(((co - a) @ along) / max(float(along @ along), 1e-9), 0.0, 1.0)
        nearest = a + share[:, None] * along
        return np.linalg.norm(co - nearest, axis=1) < radius
    if "cylinder" in shape:
        x, y, radius, low, high = shape["cylinder"]
        return (np.hypot(co[:, 0] - x, co[:, 1] - y) < radius) & (co[:, 2] >= low) & (co[:, 2] <= high)
    x0, y0, z0, x1, y1, z1 = shape["box"]
    return (
        (co[:, 0] >= x0) & (co[:, 0] <= x1) & (co[:, 1] >= y0) & (co[:, 1] <= y1)
        & (co[:, 2] >= z0) & (co[:, 2] <= z1)
    )


def bone_weights(mesh):
    """Each vertex of [mesh]'s weights, as {bone name: weight}."""
    names = {group.index: group.name for group in mesh.vertex_groups}
    return [{names[g.group]: g.weight for g in vertex.groups} for vertex in mesh.data.vertices]


def cut_free(mesh, rig, holder, weights, stray=0.05):
    """Cuts the faces joining what is held to the body anywhere but the hand holding it.

    A generated body is one piece, so a spear's butt resting on a boot is joined to it by faces;
    once the butt follows the hand and the boot the foot, those faces stretch into a line across
    the floor, and a blade's edge left half on the leg fans out into a sheet. [holder] names the
    bone holding each vertex ("" for none) and [weights] each vertex's weights; a face is kept only
    where what is held meets the body at the hand holding it: every vertex not held follows that
    bone, a finger beneath it or the wrist above it, with no more than [stray] on any other.
    Returns how many faces were cut."""
    near = {}
    for bone in rig.data.bones:
        near[bone.name] = {bone.name} | {child.name for child in bone.children_recursive}
        if bone.parent is not None:
            near[bone.name].add(bone.parent.name)
    cut = []
    for polygon in mesh.data.polygons:
        holders = {holder[index] for index in polygon.vertices} - {""}
        if not holders:
            continue
        allowed = set().union(*(near.get(bone, {bone}) for bone in holders))
        for index in polygon.vertices:
            if holder[index]:
                continue
            if sum(w for name, w in weights[index].items() if name not in allowed) > stray:
                cut.append(polygon.index)
                break
    if cut:
        body = bmesh.new()
        body.from_mesh(mesh.data)
        body.faces.ensure_lookup_table()
        bmesh.ops.delete(body, geom=[body.faces[index] for index in cut], context="FACES")
        body.to_mesh(mesh.data)
        body.free()
        mesh.data.update()
    return len(cut)


def main():
    options = kit.args()
    if "id" in options:
        # The shapes kept for the character, and its files where the pipeline keeps them.
        with open(GEAR, encoding="utf-8") as file:
            gear = json.load(file)[options["id"]]
        options.setdefault("input", os.path.join(ROOT, "art_review", "_fullres", "generated", options["id"], "rigged.glb"))
        options.setdefault("output", os.path.join(ROOT, "art_review", "_fullres", "models", options["id"], "idle.glb"))
    else:
        gear = json.loads(options.get("gear", "[]"))
    kit.reset()
    bpy.ops.import_scene.gltf(filepath=options["input"])
    mesh = next(obj for obj in bpy.data.objects if obj.type == "MESH" and len(obj.data.vertices) > 100)
    rig = next(obj for obj in bpy.data.objects if obj.type == "ARMATURE")
    co = gen.vertices(mesh)
    kit.log("model", len(co), "vertices, from", co.min(0).round(3), "to", co.max(0).round(3))
    held = np.zeros(len(co), dtype=bool)
    holder = [""] * len(co)
    for shape in gear:
        inside = caught(co, shape) & ~held
        held |= inside
        kit.log(shape["bone"], "holds", int(inside.sum()), "vertices")
        group = mesh.vertex_groups.get(shape["bone"])
        indices = [int(index) for index in np.where(inside)[0]]
        for index in indices:
            holder[index] = shape["bone"]
        for other in mesh.vertex_groups:
            if other != group:
                other.remove(indices)
        group.add(indices, 1.0, "REPLACE")
    if gear:
        kit.log("faces cut free of the body:", cut_free(mesh, rig, holder, bone_weights(mesh)))
        co = gen.vertices(mesh)
        held = np.zeros(len(co), dtype=bool)
        for shape in gear:
            held |= caught(co, shape)
    if options.get("preview"):
        colours = mesh.data.color_attributes.new("Held", "FLOAT_COLOR", "POINT")
        for index, value in enumerate(held):
            colours.data[index].color = (0.9, 0.05, 0.03, 1.0) if value else (0.55, 0.5, 0.45, 1.0)
        material = bpy.data.materials.new("HeldPreview")
        material.use_nodes = True
        attribute = material.node_tree.nodes.new("ShaderNodeAttribute")
        attribute.attribute_name = "Held"
        material.node_tree.links.new(
            attribute.outputs["Color"], material.node_tree.nodes["Principled BSDF"].inputs["Base Color"]
        )
        saved = list(mesh.data.materials)
        kit.set_material(mesh, material)
        # Drawn as it stands at rest, where the shapes were measured.
        rig.data.pose_position = "REST"
        top = float(co[:, 2].max())
        kit.preview([mesh], options["preview"], eye=(0.8, -3.4, top * 0.6), target=(0.0, 0.0, top * 0.5), lens=40, samples=8)
        rig.data.pose_position = "POSE"
        mesh.data.materials.clear()
        for material in saved:
            mesh.data.materials.append(material)
        mesh.data.color_attributes.remove(mesh.data.color_attributes["Held"])
    if options.get("output"):
        kit.select_only(mesh, rig, active=rig)
        bpy.ops.export_scene.gltf(
            filepath=options["output"],
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=False,
            export_animations=True,
            export_animation_mode="ACTIVE_ACTIONS",
            export_force_sampling=True,
            export_def_bones=True,
            export_skins=True,
            export_all_influences=False,
            export_materials="EXPORT",
            export_image_format="AUTO",
            export_normals=True,
            export_tangents=True,
        )
        kit.log("written", options["output"])


if __name__ == "__main__":
    main()
