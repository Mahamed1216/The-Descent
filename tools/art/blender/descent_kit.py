"""The Descent's creature kit for Blender (13 October 2026).

Builds the deeper floors' creatures as sculpted, textured, rigged and animated models, the
way the catacombs' cast was generated: a detailed high-poly body is modelled like clay (balls
and strokes of metaballs fused into one surface, then worked with displacement for fur, skin,
scales and wear), a game mesh is made from it, and the high-poly's detail and colour are baked
into the game mesh's textures. A skeleton is fitted, the mesh is weighted to it, and each pose
the game plays is animated and written as its own glTF file, the layout
`game/tools/art/build_character.gd` reads.

Run by each creature's own script, from the repository root:

    tools/blender/blender-5.2.2-windows-x64/blender.exe -b --factory-startup \
        --python tools/art/blender/<creature>.py -- --out art_review/_fullres/models/<id>

Blender's axes: up is +Z and a creature faces -Y, so it faces +Z (south) once the glTF
exporter turns it Y-up, as the game's models do. Its left is +X. Units are metres.

Nothing here is used by the game at run time.
"""

import json
import math
import os
import random
import sys
import time

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector, noise

FPS = 60

_STARTED = time.time()


def log(*words):
    """Says how far the build has got, and when, straight away."""
    print(f"[{time.time() - _STARTED:7.1f}s]", *words, flush=True)


# --- The scene ------------------------------------------------------------------------------


def reset():
    """An empty scene in metres at the game's frame rate."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = FPS
    scene.frame_start = 0
    return scene


def args():
    """The script's own arguments, after Blender's `--`."""
    found = {}
    if "--" in sys.argv:
        rest = sys.argv[sys.argv.index("--") + 1 :]
        index = 0
        while index < len(rest):
            key = rest[index].lstrip("-")
            if index + 1 < len(rest) and not rest[index + 1].startswith("--"):
                found[key] = rest[index + 1]
                index += 2
            else:
                found[key] = True
                index += 1
    return found


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def select_only(*objects, active=None):
    for obj in bpy.context.view_layer.objects:
        obj.select_set(False)
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = active or (objects[0] if objects else None)


def apply_modifiers(obj):
    """Bakes every modifier on [obj] into its mesh."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = obj.evaluated_get(depsgraph)
    mesh = bpy.data.meshes.new_from_object(evaluated)
    old = obj.data
    obj.modifiers.clear()
    obj.data = mesh
    if old.users == 0:
        bpy.data.meshes.remove(old)
    return obj


def set_material(obj, material):
    """[obj] painted with [material] alone, whatever slots it had."""
    obj.data.materials.clear()
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.material_index = 0
    return material


def mesh_object(name, mesh):
    return link(bpy.data.objects.new(name, mesh))


def triangles(obj):
    return sum(len(polygon.vertices) - 2 for polygon in obj.data.polygons)


# --- Clay ----------------------------------------------------------------------------------


class Clay:
    """A body modelled like clay: balls, ellipsoids and coils laid over one another, then fused
    into one surface by a voxel remesh and smoothed where they meet, as a sculptor builds up a
    form and remeshes it. Every piece is a closed shell; where shells overlap they are one."""

    def __init__(self, name, resolution=0.006, threshold=0.6):
        self.name = name
        self.bm = bmesh.new()
        # What is carved away once the clay is fused: the inside of a mouth, an eye's socket.
        self.carved = bmesh.new()

    def _sphere(self, matrix, detail=16, negative=False):
        bmesh.ops.create_uvsphere(
            self.carved if negative else self.bm,
            u_segments=detail,
            v_segments=max(6, detail // 2),
            radius=1.0,
            matrix=matrix,
        )

    def ball(self, at, radius, stiffness=2.0, negative=False):
        detail = 12 if radius < 0.015 else 18
        self._sphere(Matrix.Translation(Vector(at)) @ Matrix.Scale(radius, 4), detail, negative)

    def ellipsoid(self, at, size, rotation=(0.0, 0.0, 0.0), stiffness=2.0, negative=False):
        """An ellipsoid of half-sizes [size] (x, y, z), turned by [rotation] (Euler, radians)."""
        scale = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        turn = Euler(rotation).to_matrix().to_4x4()
        self._sphere(Matrix.Translation(Vector(at)) @ turn @ scale, 24, negative)

    def stroke(self, points, spacing=0.4, stiffness=2.0, negative=False, sides=14):
        """A coil laid through [points], each (position, radius), its thickness easing from one
        point's to the next and its path bending smoothly through them, capped round."""
        path = _smooth_path([(Vector(p), r) for p, r in points], 6)
        frames = _frames([p for p, _ in path])
        bm = self.carved if negative else self.bm
        previous = None
        first_loop = None
        for (centre, radius), (tangent, normal, binormal) in zip(path, frames):
            loop = []
            for step in range(sides):
                angle = math.tau * step / sides
                offset = normal * math.cos(angle) + binormal * math.sin(angle)
                loop.append(bm.verts.new(centre + offset * radius))
            if previous is not None:
                for step in range(sides):
                    bm.faces.new(
                        [previous[step], previous[(step + 1) % sides], loop[(step + 1) % sides], loop[step]]
                    )
            else:
                first_loop = loop
            previous = loop
        bm.faces.new(list(reversed(first_loop)))
        bm.faces.new(previous)
        for centre, radius in (path[0], path[-1]):
            self.ball(centre, radius, negative=negative)

    def to_mesh(self, name, voxel=0.004, smooth=6):
        """The clay fused into one closed surface of [voxel]-sized faces, its seams smoothed
        [smooth] times."""
        mesh = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(mesh)
        self.bm.free()
        obj = mesh_object(name, mesh)
        remesh(obj, voxel, smooth)
        if len(self.carved.verts):
            cut_mesh = bpy.data.meshes.new(name + "_carved")
            self.carved.to_mesh(cut_mesh)
            cutter = mesh_object(name + "_carved", cut_mesh)
            cut = obj.modifiers.new("Carve", "BOOLEAN")
            cut.operation = "DIFFERENCE"
            cut.solver = "MANIFOLD" if "MANIFOLD" in [item.identifier for item in cut.bl_rna.properties["solver"].enum_items] else "FLOAT"
            cut.object = cutter
            apply_modifiers(obj)
            bpy.data.objects.remove(cutter)
            # The carve leaves an empty material slot behind, which would hide any given later.
            obj.data.materials.clear()
            remesh(obj, voxel, 2)
        self.carved.free()
        return obj


def _smooth_path(points, steps):
    """[points] (position, radius) with [steps] more between each pair along a Catmull-Rom curve
    through them, so a coil bends rather than kinks."""
    if len(points) < 2:
        return points
    found = []
    last = len(points) - 1
    for index in range(last):
        p0 = points[max(0, index - 1)][0]
        p1, r1 = points[index]
        p2, r2 = points[index + 1]
        p3 = points[min(last, index + 2)][0]
        for step in range(steps):
            t = step / steps
            t2, t3 = t * t, t * t * t
            at = 0.5 * (
                (2.0 * p1)
                + (-p0 + p2) * t
                + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
            )
            found.append((at, r1 + (r2 - r1) * t))
    found.append(points[-1])
    return found


def _frames(points):
    """A frame (tangent, normal, binormal) at each of [points], carried along the path without
    twisting."""
    tangents = []
    for index in range(len(points)):
        a = points[max(0, index - 1)]
        b = points[min(len(points) - 1, index + 1)]
        tangent = b - a
        tangents.append(tangent.normalized() if tangent.length > 1e-9 else Vector((0, 0, 1)))
    normal = tangents[0].orthogonal().normalized()
    frames = []
    for tangent in tangents:
        normal = (normal - tangent * normal.dot(tangent))
        if normal.length < 1e-9:
            normal = tangent.orthogonal()
        normal.normalize()
        frames.append((tangent, normal, tangent.cross(normal).normalized()))
    return frames


# --- Working the surface ---------------------------------------------------------------------


def remesh(obj, voxel, smooth=0):
    """Fuses [obj] into one closed surface of even [voxel]-sized faces, smoothed [smooth]
    times: what a sculptor's remesh does after building up the clay."""
    log("remesh", obj.name, "at", voxel)
    modifier = obj.modifiers.new("Remesh", "REMESH")
    modifier.mode = "VOXEL"
    modifier.voxel_size = voxel
    modifier.adaptivity = 0.0
    modifier.use_smooth_shade = True
    if smooth:
        relax = obj.modifiers.new("Relax", "SMOOTH")
        relax.factor = 0.6
        relax.iterations = smooth
    return apply_modifiers(obj)


def subdivide(obj, levels=1):
    modifier = obj.modifiers.new("Subdivide", "SUBSURF")
    modifier.levels = levels
    modifier.render_levels = levels
    return apply_modifiers(obj)


def texture(name, kind, **settings):
    """A procedural texture of [kind] (CLOUDS, VORONOI, MUSGRAVE, STUCCI, MARBLE, WOOD, ...)."""
    found = bpy.data.textures.get(name)
    if found is not None and found.type == kind:
        tex = found
    else:
        tex = bpy.data.textures.new(name, kind)
    for key, value in settings.items():
        setattr(tex, key, value)
    return tex


def displace(obj, tex, strength, midlevel=0.5, group=None, coords_object=None, direction="NORMAL"):
    """Pushes [obj]'s surface along its normals by [tex], [strength] metres at full; only where
    the vertex group [group] says, when given. [coords_object] scales, turns and moves the
    texture's space, to stretch it along a flow."""
    log("displace", obj.name, "by", tex.name)
    modifier = obj.modifiers.new("Displace", "DISPLACE")
    modifier.texture = tex
    modifier.strength = strength
    modifier.mid_level = midlevel
    modifier.direction = direction
    if coords_object is not None:
        modifier.texture_coords = "OBJECT"
        modifier.texture_coords_object = coords_object
    else:
        modifier.texture_coords = "LOCAL"
    if group is not None:
        modifier.vertex_group = group
    return apply_modifiers(obj)


def texture_space(name, location=(0, 0, 0), rotation=(0, 0, 0), scale=(1, 1, 1)):
    """An empty whose space a texture is read in: scaled to stretch it, turned to align it."""
    empty = link(bpy.data.objects.new(name, None))
    empty.location = location
    empty.rotation_euler = rotation
    empty.scale = scale
    return empty


def vertex_group(obj, name, weigh):
    """A vertex group on [obj] weighted by [weigh](position, normal) from nought to one."""
    group = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
    for vertex in obj.data.vertices:
        weight = weigh(vertex.co, vertex.normal)
        if weight > 0.0:
            group.add([vertex.index], min(1.0, weight), "REPLACE")
    return name


def sculpt(obj, push):
    """Moves every vertex of [obj] by [push](position, normal) -> offset, in metres."""
    mesh = obj.data
    for vertex in mesh.vertices:
        vertex.co += Vector(push(vertex.co.copy(), vertex.normal.copy()))
    mesh.update()


def smoothstep(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0))) if edge1 != edge0 else 0.0
    return t * t * (3.0 - 2.0 * t)


def segment_distance(p, a, b):
    """How far [p] is from the segment [a]-[b], and how far along it the nearest point is."""
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-12)))
    return (p - (a + ab * t)).length, t


# --- Fields: noise and paint over every vertex at once ----------------------------------------
#
# A creature's high-poly has hundreds of thousands of vertices; painting or pushing them one at a
# time in Python takes minutes. These work on all of them at once, as arrays.

import numpy as np  # noqa: E402


def points(obj):
    """[obj]'s vertex positions, an N x 3 array."""
    found = np.empty(len(obj.data.vertices) * 3, dtype=np.float64)
    obj.data.vertices.foreach_get("co", found)
    return found.reshape(-1, 3)


def normals(obj):
    """[obj]'s vertex normals, an N x 3 array."""
    mesh = obj.data
    found = np.empty(len(mesh.vertices) * 3, dtype=np.float64)
    mesh.vertex_normals.foreach_get("vector", found)
    return found.reshape(-1, 3)


def set_points(obj, positions):
    obj.data.vertices.foreach_set("co", np.ascontiguousarray(positions, dtype=np.float64).ravel())
    obj.data.update()


def push(obj, amounts):
    """Moves each vertex of [obj] out along its normal by [amounts] (N), in metres."""
    set_points(obj, points(obj) + normals(obj) * np.asarray(amounts)[:, None])


def swell(obj, centres, radii, heights):
    """Raises a smooth swelling at each of [centres] on [obj]'s surface, [radii] wide and
    [heights] high, as a sculptor's inflate brush raises a boil out of the skin rather than
    sticking a ball on it. Returns how swollen each vertex is, nought to one, for painting."""
    p = points(obj)
    n = normals(obj)
    amount = np.zeros(len(p))
    swollen = np.zeros(len(p))
    for centre, radius, height in zip(centres, radii, heights):
        d = np.linalg.norm(p - np.asarray(centre), axis=1)
        inside = np.clip(1.0 - (d / radius) ** 2, 0.0, 1.0)
        amount += height * inside ** 1.5
        swollen = np.maximum(swollen, inside)
    set_points(obj, p + n * amount[:, None])
    return swollen


def surface_spots(obj, count, where, seed=0, spacing=0.0):
    """[count] vertices of [obj] chosen at random where [where](positions, normals) is true,
    at least [spacing] apart: the places boils, warts or studs go."""
    p = points(obj)
    n = normals(obj)
    candidates = np.nonzero(where(p, n))[0]
    rng = np.random.default_rng(seed)
    rng.shuffle(candidates)
    chosen = []
    for index in candidates:
        if all(np.linalg.norm(p[index] - p[other]) >= spacing for other in chosen):
            chosen.append(index)
        if len(chosen) >= count:
            break
    return [p[index].copy() for index in chosen]


def paint_array(obj, layer, colours):
    """A colour attribute [layer] on [obj] from [colours], N x 3 or N x 4, nought to one."""
    mesh = obj.data
    attribute = mesh.color_attributes.get(layer) or mesh.color_attributes.new(layer, "FLOAT_COLOR", "POINT")
    colours = np.asarray(colours, dtype=np.float32)
    if colours.ndim == 1:
        colours = np.repeat(colours[:, None], 3, axis=1)
    if colours.shape[1] == 3:
        colours = np.concatenate([colours, np.ones((len(colours), 1), dtype=np.float32)], axis=1)
    attribute.data.foreach_set("color", np.clip(colours, 0.0, 1.0).ravel())
    return layer


def _hash(ix, iy, iz, seed):
    h = (ix.astype(np.int64) * 73856093) ^ (iy.astype(np.int64) * 19349663) ^ (iz.astype(np.int64) * 83492791)
    h = (h ^ (seed * 2654435761)) & 0xFFFFFFFF
    h = (h ^ (h >> 15)) * 2246822519 & 0xFFFFFFFF
    h = (h ^ (h >> 13)) * 3266489917 & 0xFFFFFFFF
    h = h ^ (h >> 16)
    return (h & 0xFFFFFF).astype(np.float64) / float(0x1000000)


def value_noise(p, seed=0):
    """Smooth noise from nought to one at points [p] (N x 3), one wave a unit."""
    p = np.asarray(p, dtype=np.float64)
    cell = np.floor(p)
    f = p - cell
    u = f * f * (3.0 - 2.0 * f)
    i = cell.astype(np.int64)
    total = np.zeros(len(p))
    for dx in (0, 1):
        wx = u[:, 0] if dx else 1.0 - u[:, 0]
        for dy in (0, 1):
            wy = u[:, 1] if dy else 1.0 - u[:, 1]
            for dz in (0, 1):
                wz = u[:, 2] if dz else 1.0 - u[:, 2]
                total += wx * wy * wz * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return total


def fbm(p, octaves=4, seed=0, lacunarity=2.03, gain=0.5):
    """Layered noise from about nought to one: big shapes with smaller ones over them."""
    p = np.asarray(p, dtype=np.float64)
    total, amplitude, weight = np.zeros(len(p)), 1.0, 0.0
    for octave in range(octaves):
        total += amplitude * value_noise(p * (lacunarity ** octave), seed + octave * 17)
        weight += amplitude
        amplitude *= gain
    return total / weight


def cells(p, seed=0):
    """The distance from each of [p] to the nearest of a scatter of points, one a unit cube, and
    to the second nearest: cells, scales and pores."""
    p = np.asarray(p, dtype=np.float64)
    base = np.floor(p).astype(np.int64)
    first = np.full(len(p), 9.0)
    second = np.full(len(p), 9.0)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = base + np.array([dx, dy, dz])
                jitter = np.stack(
                    [_hash(c[:, 0], c[:, 1], c[:, 2], seed + k * 101) for k in range(3)], axis=1
                )
                d = np.linalg.norm(c + jitter - p, axis=1)
                closer = d < first
                second = np.where(closer, first, np.minimum(second, d))
                first = np.where(closer, d, first)
    return first, second


def ease(edge0, edge1, x):
    """Smoothstep over arrays."""
    t = np.clip((np.asarray(x) - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def distance_to_segment(p, a, b):
    """How far each of [p] is from the segment [a]-[b], and how far along it is nearest."""
    a, b = np.asarray(a, dtype=np.float64), np.asarray(b, dtype=np.float64)
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(float(ab @ ab), 1e-12), 0.0, 1.0)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1), t


def distance_to_path(p, path):
    """How far each of [p] is from the polyline [path], and the distance along it to the nearest
    point."""
    best = np.full(len(p), 1e9)
    along = np.zeros(len(p))
    total = 0.0
    for a, b in zip(path, path[1:]):
        d, t = distance_to_segment(p, a, b)
        length = float(np.linalg.norm(np.asarray(b) - np.asarray(a)))
        closer = d < best
        best = np.where(closer, d, best)
        along = np.where(closer, total + t * length, along)
        total += length
    return best, along


def mix(a, b, t):
    """[a] towards [b] by [t] (N), each a colour (3) or N x 3."""
    a = np.broadcast_to(np.asarray(a, dtype=np.float64), (len(t), 3)) if np.ndim(a) == 1 else a
    b = np.broadcast_to(np.asarray(b, dtype=np.float64), (len(t), 3)) if np.ndim(b) == 1 else b
    return a + (b - a) * np.asarray(t)[:, None]


# --- Small hard parts ----------------------------------------------------------------------


def cone_mesh(name, base, tip, radius, segments=8, bend=Vector((0, 0, 0)), rings=4):
    """A curved horn, tooth or claw from [base] to [tip], [radius] wide at the base, bowed by
    [bend] at its middle."""
    bm = bmesh.new()
    base, tip, bend = Vector(base), Vector(tip), Vector(bend)
    axis = (tip - base).normalized()
    side = axis.orthogonal().normalized()
    other = axis.cross(side).normalized()
    previous = None
    for ring in range(rings + 1):
        t = ring / rings
        centre = base.lerp(tip, t) + bend * math.sin(math.pi * t)
        r = radius * (1.0 - t) ** 0.8
        if ring == rings:
            r = 0.0
        loop = []
        for step in range(segments):
            angle = math.tau * step / segments
            loop.append(bm.verts.new(centre + (side * math.cos(angle) + other * math.sin(angle)) * r))
        if previous is not None:
            for step in range(segments):
                bm.faces.new(
                    [previous[step], previous[(step + 1) % segments], loop[(step + 1) % segments], loop[step]]
                )
        else:
            bm.faces.new(list(reversed(loop)))
        previous = loop
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    return mesh_object(name, mesh)


def sphere_mesh(name, at, radius, segments=16, rings=10, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=radius)
    for vertex in bm.verts:
        vertex.co = Vector((vertex.co.x * scale[0], vertex.co.y * scale[1], vertex.co.z * scale[2]))
        vertex.co += Vector(at)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    return mesh_object(name, mesh)


def join(objects, name):
    """One object of [objects], the first keeping its name as [name]."""
    select_only(*objects, active=objects[0])
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    joined.data.name = name
    return joined


def duplicate(obj, name):
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.name = name
    copy.data.name = name
    return link(copy)


# --- Colour painted onto the high-poly ------------------------------------------------------


def paint(obj, layer, colour_of):
    """A colour attribute [layer] on [obj]'s corners, from [colour_of](position, normal) ->
    (r, g, b) or (r, g, b, a)."""
    log("paint", layer, "on", obj.name, len(obj.data.vertices), "vertices")
    mesh = obj.data
    attribute = mesh.color_attributes.get(layer) or mesh.color_attributes.new(layer, "FLOAT_COLOR", "POINT")
    for vertex in mesh.vertices:
        colour = tuple(colour_of(vertex.co.copy(), vertex.normal.copy()))
        if len(colour) == 3:
            colour = colour + (1.0,)
        attribute.data[vertex.index].color = colour
    return layer


def surface_material(name, colour_layer="colour", rough_layer="rough", metal_layer=None, bump=None):
    """The high-poly's material: its colour, roughness and metal read from the colour
    attributes painted on it, and fine bump from a procedural texture, for baking."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes["Principled BSDF"]
    colour = nodes.new("ShaderNodeVertexColor")
    colour.layer_name = colour_layer
    links.new(colour.outputs["Color"], shader.inputs["Base Color"])
    rough = nodes.new("ShaderNodeVertexColor")
    rough.layer_name = rough_layer
    separate = nodes.new("ShaderNodeSeparateColor")
    links.new(rough.outputs["Color"], separate.inputs["Color"])
    links.new(separate.outputs["Red"], shader.inputs["Roughness"])
    if metal_layer:
        metal = nodes.new("ShaderNodeVertexColor")
        metal.layer_name = metal_layer
        split = nodes.new("ShaderNodeSeparateColor")
        links.new(metal.outputs["Color"], split.inputs["Color"])
        links.new(split.outputs["Red"], shader.inputs["Metallic"])
    else:
        shader.inputs["Metallic"].default_value = 0.0
    if bump is not None:
        scale, strength, detail = bump
        tex = nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = scale
        tex.inputs["Detail"].default_value = detail
        bumped = nodes.new("ShaderNodeBump")
        bumped.inputs["Strength"].default_value = strength
        bumped.inputs["Distance"].default_value = 0.002
        links.new(tex.outputs["Fac"], bumped.inputs["Height"])
        links.new(bumped.outputs["Normal"], shader.inputs["Normal"])
    return material


# --- The game mesh ---------------------------------------------------------------------------


def game_mesh(high, name, target_triangles, voxel=None):
    """A copy of [high] brought down to about [target_triangles], smooth shaded: what the game
    draws, with the high-poly's detail to be baked into its textures."""
    low = duplicate(high, name)
    for attribute in list(low.data.color_attributes):
        low.data.color_attributes.remove(attribute)
    if voxel:
        remesh(low, voxel, smooth=2)
    count = triangles(low)
    if count > target_triangles:
        modifier = low.modifiers.new("Decimate", "DECIMATE")
        modifier.decimate_type = "COLLAPSE"
        modifier.ratio = target_triangles / count
        modifier.use_collapse_triangulate = True
        apply_modifiers(low)
    for polygon in low.data.polygons:
        polygon.use_smooth = True
    return low


def unwrap(obj, margin=0.004):
    """Cuts [obj] open and lays its skin flat for painting."""
    select_only(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(72.0), island_margin=margin, area_weight=0.8)
    bpy.ops.object.mode_set(mode="OBJECT")


# --- Baking ----------------------------------------------------------------------------------


def _bake_target(low, image):
    material = low.data.materials[0]
    nodes = material.node_tree.nodes
    node = nodes.get("BakeTarget") or nodes.new("ShaderNodeTexImage")
    node.name = "BakeTarget"
    node.image = image
    nodes.active = node
    for other in nodes:
        other.select = other == node


def bake_maps(high, low, size=1024, extrusion=0.012, distance=0.03, samples=24):
    """Bakes [high]'s colour, surface detail, roughness, metal and the shade of its crevices
    onto [low]: albedo, a tangent normal map, and metal_rough packed as glTF packs it (green
    roughness, blue metal). Returns the three images."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.render.bake.use_selected_to_active = True
    scene.render.bake.cage_extrusion = extrusion
    scene.render.bake.max_ray_distance = distance
    scene.render.bake.margin = 8
    if not low.data.materials or low.data.materials[0] is None:
        bake_material = bpy.data.materials.new(low.name + "_bake")
        bake_material.use_nodes = True
        set_material(low, bake_material)

    def new_image(label, non_colour=False):
        image = bpy.data.images.new(f"{low.name}_{label}", size, size, alpha=False, float_buffer=non_colour)
        if non_colour:
            image.colorspace_settings.name = "Non-Color"
        return image

    select_only(high, low, active=low)
    images = {}

    albedo = new_image("albedo")
    _bake_target(low, albedo)
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=8)
    images["albedo"] = albedo

    shade = new_image("ao", True)
    _bake_target(low, shade)
    bpy.ops.object.bake(type="AO", margin=8)

    normal = new_image("normal", True)
    _bake_target(low, normal)
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=8)
    images["normal"] = normal

    rough = new_image("rough", True)
    _bake_target(low, rough)
    bpy.ops.object.bake(type="ROUGHNESS", margin=8)

    metal = new_image("metal", True)
    _with_metal_as_emission(high, lambda: (_bake_target(low, metal), bpy.ops.object.bake(type="EMIT", margin=8)))

    # Crevices darken the colour, as dirt and shadow gather there.
    width = size * size
    a = list(albedo.pixels)
    s = list(shade.pixels)
    for index in range(0, width * 4, 4):
        occlusion = 0.55 + 0.45 * s[index]
        a[index] *= occlusion
        a[index + 1] *= occlusion
        a[index + 2] *= occlusion
    albedo.pixels = a
    r = list(rough.pixels)
    m = list(metal.pixels)
    packed = [0.0] * (width * 4)
    for index in range(0, width * 4, 4):
        packed[index] = s[index]
        packed[index + 1] = r[index]
        packed[index + 2] = m[index]
        packed[index + 3] = 1.0
    metal_rough = bpy.data.images.new(f"{low.name}_metal_rough", size, size, alpha=False, float_buffer=True)
    metal_rough.colorspace_settings.name = "Non-Color"
    metal_rough.pixels = packed
    images["metal_rough"] = metal_rough
    for image in (shade, rough, metal):
        bpy.data.images.remove(image)
    return images


def _with_metal_as_emission(high, bake):
    """Bakes with every material on [high] showing its metal as emitted light, then puts them
    back."""
    saved = []
    for material in high.data.materials:
        nodes = material.node_tree.nodes
        links = material.node_tree.links
        shader = nodes.get("Principled BSDF")
        output = next(node for node in nodes if node.type == "OUTPUT_MATERIAL")
        emission = nodes.new("ShaderNodeEmission")
        metal_in = shader.inputs["Metallic"]
        if metal_in.links:
            links.new(metal_in.links[0].from_socket, emission.inputs["Color"])
        else:
            value = metal_in.default_value
            emission.inputs["Color"].default_value = (value, value, value, 1.0)
        previous = output.inputs["Surface"].links[0].from_socket
        links.new(emission.outputs["Emission"], output.inputs["Surface"])
        saved.append((material, emission, previous, output))
    bake()
    for material, emission, previous, output in saved:
        material.node_tree.links.new(previous, output.inputs["Surface"])
        material.node_tree.nodes.remove(emission)


def save_images(images, folder, prefix):
    os.makedirs(folder, exist_ok=True)
    paths = {}
    for label, image in images.items():
        path = os.path.join(folder, f"{prefix}_{label}.png")
        image.filepath_raw = path
        image.file_format = "PNG"
        image.save()
        paths[label] = path
    return paths


def game_material(low, images):
    """[low]'s material as glTF carries it: the albedo, the normal map, and metal and roughness
    read from the packed map's blue and green."""
    material = bpy.data.materials.new(low.name + "_material")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    shader = nodes["Principled BSDF"]
    albedo = nodes.new("ShaderNodeTexImage")
    albedo.image = images["albedo"]
    links.new(albedo.outputs["Color"], shader.inputs["Base Color"])
    normal_tex = nodes.new("ShaderNodeTexImage")
    normal_tex.image = images["normal"]
    _non_colour(normal_tex.image)
    normal_map = nodes.new("ShaderNodeNormalMap")
    links.new(normal_tex.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    packed = nodes.new("ShaderNodeTexImage")
    packed.image = images["metal_rough"]
    _non_colour(packed.image)
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(packed.outputs["Color"], split.inputs["Color"])
    links.new(split.outputs["Green"], shader.inputs["Roughness"])
    links.new(split.outputs["Blue"], shader.inputs["Metallic"])
    set_material(low, material)
    return material


def _non_colour(image):
    """[image] read as data, not colour; only if it is not already, since setting it reloads the
    image, and a baked or scaled one would lose what was done to it."""
    if image.colorspace_settings.name != "Non-Color":
        image.colorspace_settings.name = "Non-Color"


# --- The skeleton ----------------------------------------------------------------------------


class Skeleton:
    """Bones as (name, head, tail, parent, deform) in Blender's axes; built into an armature."""

    def __init__(self):
        self.bones = []

    def bone(self, name, head, tail, parent=None, deform=True, roll=0.0):
        self.bones.append((name, Vector(head), Vector(tail), parent, deform, roll))
        return name

    def chain(self, names, points, parent=None):
        """Bones [names] joining [points] one to the next, each the child of the one before."""
        previous = parent
        for name, head, tail in zip(names, points, points[1:]):
            self.bone(name, head, tail, previous)
            previous = name
        return previous

    def build(self, name="Armature"):
        data = bpy.data.armatures.new(name)
        rig = link(bpy.data.objects.new(name, data))
        select_only(rig)
        bpy.ops.object.mode_set(mode="EDIT")
        for bone_name, head, tail, parent, deform, roll in self.bones:
            edit = data.edit_bones.new(bone_name)
            edit.head = head
            edit.tail = tail
            edit.roll = roll
            edit.use_deform = deform
        for bone_name, head, tail, parent, deform, roll in self.bones:
            if parent:
                edit = data.edit_bones[bone_name]
                edit.parent = data.edit_bones[parent]
                edit.use_connect = (data.edit_bones[parent].tail - head).length < 1e-5
        bpy.ops.object.mode_set(mode="OBJECT")
        return rig


def skin(low, rig, rigid=False, body_vertices=None):
    """Weights [low] to [rig]'s deforming bones by bone heat, as a rigger's automatic weights;
    whatever bone heat cannot reach (a claw, a tooth, a quill standing apart from the body) goes
    wholly to the bone nearest it. [rigid] weights every piece wholly to its nearest bone, for a
    thing of stone or iron that does not bend. With [body_vertices], only the first so many
    vertices (the body, joined first) keep the weights bone heat gave them; everything worn or
    held over it takes the body's. Returns how many vertices were weighted that way."""
    select_only(low, rig, active=rig)
    bpy.ops.object.parent_set(type="ARMATURE_NAME" if rigid else "ARMATURE_AUTO")
    if body_vertices is not None:
        worn = [v.index for v in low.data.vertices if v.index >= body_vertices]
        for group in low.vertex_groups:
            group.remove(worn)
    unweighted = [v.index for v in low.data.vertices if not v.groups]
    weighted = [v.index for v in low.data.vertices if v.groups]
    if unweighted and weighted and not rigid:
        # Clothing, armour and what is held take their weights from the body nearest them, as a
        # rigger transfers a body's weights to the clothes over it: a vertex is moved as the four
        # weighted vertices nearest it are, the nearer counting the more.
        from mathutils import kdtree

        tree = kdtree.KDTree(len(weighted))
        for index in weighted:
            tree.insert(low.data.vertices[index].co, index)
        tree.balance()
        names = {group.index: group.name for group in low.vertex_groups}
        found = {}
        for index in unweighted:
            mix = {}
            total = 0.0
            for co, other, distance in tree.find_n(low.data.vertices[index].co, 4):
                share = 1.0 / max(distance, 1e-4)
                total += share
                for element in low.data.vertices[other].groups:
                    mix[element.group] = mix.get(element.group, 0.0) + element.weight * share
            found[index] = {group: weight / total for group, weight in mix.items()}
        for index, mix in found.items():
            for group, weight in mix.items():
                low.vertex_groups[names[group]].add([index], weight, "REPLACE")
        return len(unweighted)
    if unweighted:
        to_rig = rig.matrix_world.inverted() @ low.matrix_world
        bones = [
            (bone.name, bone.head_local.copy(), bone.tail_local.copy())
            for bone in rig.data.bones
            if bone.use_deform
        ]
        for name, _, _ in bones:
            if low.vertex_groups.get(name) is None:
                low.vertex_groups.new(name=name)
        # A part moves whole with one bone, so it is not torn between two: each connected piece
        # of what is left goes to the bone nearest its middle.
        left = set(unweighted)
        neighbours = {index: [] for index in left}
        for edge in low.data.edges:
            a, b = edge.vertices
            if a in left and b in left:
                neighbours[a].append(b)
                neighbours[b].append(a)
        while left:
            start = left.pop()
            piece, queue = [start], [start]
            while queue:
                for other in neighbours[queue.pop()]:
                    if other in left:
                        left.remove(other)
                        piece.append(other)
                        queue.append(other)
            middle = sum((low.data.vertices[i].co for i in piece), Vector()) / len(piece)
            at = to_rig @ middle
            nearest = min(bones, key=lambda bone: segment_distance(at, bone[1], bone[2])[0])
            low.vertex_groups[nearest[0]].add(piece, 1.0, "REPLACE")
    return len(unweighted)


def limit_weights(low, most=4):
    """At most [most] bones move any one vertex, as the game's skinning takes, normalised."""
    groups = {group.index: group for group in low.vertex_groups}
    for vertex in low.data.vertices:
        weights = sorted(((g.weight, g.group) for g in vertex.groups), reverse=True)
        kept = weights[:most]
        total = sum(weight for weight, _ in kept) or 1.0
        for weight, group in weights[most:]:
            groups[group].remove([vertex.index])
        for weight, group in kept:
            groups[group].add([vertex.index], weight / total, "REPLACE")


# --- Posing ----------------------------------------------------------------------------------
#
# A pose is said the way an animator thinks of it: each bone turned by so much about axes of
# the creature's own space (x across it to its left, y from its nose to its tail, z up), as a
# whole turn from where the bone rests, whatever its parents do. Those whole turns are made into
# the bone-by-bone turns Blender keeps, each relative to its parent: a bone turned W whose parent
# is turned P is keyed as Rest^-1 * P^-1 * W * Rest.


class Rest:
    """Where each bone of [rig] rests, in the armature's space: its head, its tail, its turn,
    its parent, in an order that has every parent before its children."""

    def __init__(self, rig):
        self.rig = rig
        self.order = []
        self.head = {}
        self.tail = {}
        self.turn = {}
        self.parent = {}

        def visit(bone):
            self.order.append(bone.name)
            self.head[bone.name] = bone.head_local.copy()
            self.tail[bone.name] = bone.tail_local.copy()
            self.turn[bone.name] = bone.matrix_local.to_quaternion()
            self.parent[bone.name] = bone.parent.name if bone.parent else None
            for child in bone.children:
                visit(child)

        for bone in rig.data.bones:
            if bone.parent is None:
                visit(bone)

    def length(self, name):
        return (self.tail[name] - self.head[name]).length

    def direction(self, name):
        return (self.tail[name] - self.head[name]).normalized()


def whole_turn(axis_angles):
    """One turn from turns about the creature's x, y and z, taken in that order: [axis_angles]
    is (x, y, z) in radians."""
    x, y, z = axis_angles
    return (
        Quaternion(Vector((0.0, 0.0, 1.0)), z)
        @ Quaternion(Vector((0.0, 1.0, 0.0)), y)
        @ Quaternion(Vector((1.0, 0.0, 0.0)), x)
    )


def posed_points(rest, turns, shift=Vector()):
    """Where each bone's head and tail are once posed by [turns] (bone -> whole turn) with the
    root moved by [shift]: forward kinematics, for legs to be reached to the floor."""
    heads, tails, wholes = {}, {}, {}
    for name in rest.order:
        whole = turns.get(name, None)
        parent = rest.parent[name]
        if parent is None:
            head = rest.head[name] + shift
            if whole is None:
                whole = Quaternion()
        else:
            parent_whole = wholes[parent]
            head = heads[parent] + parent_whole @ (rest.head[name] - rest.head[parent])
            if whole is None:
                whole = parent_whole
        wholes[name] = whole
        heads[name] = head
        tails[name] = head + whole @ (rest.tail[name] - rest.head[name])
    return heads, tails, wholes


def reach(rest, turns, upper, lower, target, pole, shift=Vector()):
    """Turns [upper] and [lower], two bones in a chain, so the end of [lower] reaches [target]
    with the joint between them bending towards [pole]: the knee of a leg reaching for the
    floor. Writes their whole turns into [turns]."""
    heads, _, _ = posed_points(rest, turns, shift)
    start = heads[upper]
    a, b = rest.length(upper), rest.length(lower)
    to_target = Vector(target) - start
    distance = max(1e-5, min(to_target.length, (a + b) * 0.9995))
    along = to_target.normalized()
    side = Vector(pole) - along * Vector(pole).dot(along)
    if side.length < 1e-6:
        side = along.orthogonal()
    side.normalize()
    cos_angle = max(-1.0, min(1.0, (a * a + distance * distance - b * b) / (2.0 * a * distance)))
    angle = math.acos(cos_angle)
    joint = start + (along * math.cos(angle) + side * math.sin(angle)) * a
    end = start + along * distance
    turns[upper] = rest.direction(upper).rotation_difference((joint - start).normalized())
    turns[lower] = rest.direction(lower).rotation_difference((end - joint).normalized())
    return joint, end


def key_pose(rig, rest, frame, turns, shift=Vector()):
    """Keys [rig] at [frame] in the pose [turns] (bone -> whole turn; a bone not named keeps its
    parent's) with its root moved [shift] metres in the armature's space."""
    wholes = {}
    for name in rest.order:
        parent = rest.parent[name]
        parent_whole = wholes[parent] if parent else Quaternion()
        whole = turns.get(name, parent_whole)
        wholes[name] = whole
        bone_rest = rest.turn[name]
        local = bone_rest.inverted() @ parent_whole.inverted() @ whole @ bone_rest
        pose_bone = rig.pose.bones[name]
        pose_bone.rotation_mode = "QUATERNION"
        pose_bone.rotation_quaternion = local
        if parent is None:
            pose_bone.location = bone_rest.inverted() @ Vector(shift)
        else:
            pose_bone.location = Vector()
        pose_bone.keyframe_insert("rotation_quaternion", frame=frame)
        pose_bone.keyframe_insert("location", frame=frame)


def animate(rig, name, seconds, looping, pose_at):
    """An action [name] of [seconds], keyed every frame from [pose_at](t) -> (turns, shift);
    a looping one ends on the frame it began on."""
    rest = Rest(rig)
    action = bpy.data.actions.new(name)
    if rig.animation_data is None:
        rig.animation_data_create()
    rig.animation_data.action = action
    count = int(round(seconds * FPS))
    for frame in range(count + 1):
        t = frame / FPS
        if looping and frame == count:
            t = 0.0
        turns, shift = pose_at(t)
        key_pose(rig, rest, frame, turns, shift)
    action.use_fake_user = True
    return action


# --- Animation -------------------------------------------------------------------------------


class Clip:
    """One pose's animation: a function of time giving each bone's turn (and the root's
    shift), keyed every frame into an action of its own."""

    def __init__(self, name, seconds, looping):
        self.name = name
        self.seconds = seconds
        self.looping = looping
        self.notes = {}

    def frames(self):
        count = int(round(self.seconds * FPS))
        return count + (0 if self.looping else 1)


def key_clip(rig, clip, pose_at):
    """Keys [clip] on [rig]: [pose_at](t) returns {bone: Quaternion or Euler or
    (Quaternion, Vector)} for t seconds in; bones not named rest."""
    action = bpy.data.actions.new(clip.name)
    if rig.animation_data is None:
        rig.animation_data_create()
    rig.animation_data.action = action
    names = [bone.name for bone in rig.data.bones if bone.use_deform or True]
    count = int(round(clip.seconds * FPS))
    for frame in range(count + 1):
        t = frame / FPS
        if clip.looping:
            t = (frame % max(count, 1)) / FPS
        posed = pose_at(t)
        for name in names:
            pose_bone = rig.pose.bones[name]
            pose_bone.rotation_mode = "QUATERNION"
            value = posed.get(name)
            turn, shift = Quaternion(), Vector()
            if isinstance(value, tuple):
                turn, shift = _as_quaternion(value[0]), Vector(value[1])
            elif value is not None:
                turn = _as_quaternion(value)
            pose_bone.rotation_quaternion = turn
            pose_bone.location = shift
            pose_bone.keyframe_insert("rotation_quaternion", frame=frame)
            pose_bone.keyframe_insert("location", frame=frame)
    action.use_fake_user = True
    return action


def _as_quaternion(value):
    if isinstance(value, Quaternion):
        return value
    if isinstance(value, Euler):
        return value.to_quaternion()
    return Euler(value).to_quaternion()


def turn(x=0.0, y=0.0, z=0.0):
    """A bone's turn about its own x (bend), y (twist along it) and z (side to side) axes,
    in radians."""
    return Euler((x, y, z), "XYZ").to_quaternion()


# --- Export ----------------------------------------------------------------------------------


def export_poses(low, rig, actions, folder, notes):
    """Writes one glTF binary per pose in [actions] (pose -> action) into [folder], each the
    whole rigged model with that one animation, and [notes] (pose -> ground_speed, strike_time,
    hold_time) beside them as notes.json."""
    os.makedirs(folder, exist_ok=True)
    for pose, action in actions.items():
        rig.animation_data.action = action
        scene = bpy.context.scene
        frames = int(round(action.frame_range[1]))
        scene.frame_start = 0
        scene.frame_end = frames
        select_only(low, rig, active=rig)
        bpy.ops.export_scene.gltf(
            filepath=os.path.join(folder, f"{pose}.glb"),
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=False,
            export_animations=True,
            export_animation_mode="ACTIVE_ACTIONS",
            export_force_sampling=True,
            export_frame_range=True,
            export_def_bones=True,
            export_skins=True,
            export_all_influences=False,
            export_image_format="AUTO",
            export_materials="EXPORT",
            export_normals=True,
            export_tangents=True,
        )
    with open(os.path.join(folder, "notes.json"), "w", encoding="utf-8") as handle:
        json.dump(notes, handle, indent=2)


# --- Looking at it ---------------------------------------------------------------------------


def preview(objects, path, eye=(1.6, -2.2, 1.1), target=(0.0, 0.0, 0.35), lens=50, size=(960, 720), samples=48):
    """Renders [objects] lit by a warm torch from the front and a cold rim from behind, against
    black, for review."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.film_transparent = False
    world = bpy.data.worlds.get("Preview") or bpy.data.worlds.new("Preview")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.004, 0.004, 0.005, 1.0)
    scene.world = world
    scene.view_settings.view_transform = "AgX"
    camera = bpy.data.objects.get("PreviewCamera")
    if camera is None:
        camera = link(bpy.data.objects.new("PreviewCamera", bpy.data.cameras.new("PreviewCamera")))
        key = link(bpy.data.objects.new("PreviewKey", bpy.data.lights.new("PreviewKey", "POINT")))
        key.data.energy = 80.0
        key.data.color = (1.0, 0.72, 0.45)
        key.data.shadow_soft_size = 0.25
        key.location = (1.2, -1.8, 1.4)
        rim = link(bpy.data.objects.new("PreviewRim", bpy.data.lights.new("PreviewRim", "POINT")))
        rim.data.energy = 60.0
        rim.data.color = (0.55, 0.62, 1.0)
        rim.location = (-1.4, 1.6, 1.2)
        fill = link(bpy.data.objects.new("PreviewFill", bpy.data.lights.new("PreviewFill", "POINT")))
        fill.data.energy = 10.0
        fill.location = (-1.5, -1.2, 0.6)
    camera.data.lens = lens
    camera.location = Vector(eye)
    direction = Vector(target) - Vector(eye)
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = camera
    hidden = []
    for obj in scene.objects:
        if obj.type in {"MESH", "META", "CURVE"} and obj not in objects:
            if not obj.hide_render:
                obj.hide_render = True
                hidden.append(obj)
    scene.render.filepath = path
    log("render", path)
    bpy.ops.render.render(write_still=True)
    for obj in hidden:
        obj.hide_render = False
