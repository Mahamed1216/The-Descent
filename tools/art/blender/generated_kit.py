"""Creatures modelled by a generator and rigged here (decision 0068).

A creature's body comes from an image-to-3D model (Tripo H3.1, through Higgsfield): a dense,
textured mesh of the concept drawn for it. This kit brings that mesh into the game's terms and
leaves the rest to the creature's own script:

- import_generated: the mesh stood on the floor, facing -y as every rig here does, at the height
  the game draws the creature;
- game_ready: a game mesh brought down from it, with its colour, surface detail, roughness, metal
  and crevice shade baked into the three maps the game draws with;
- what a rig is fitted by: the vertices as an array, slices across the body, the clusters a body
  stands on, and paths traced along the surface, so a skeleton's joints are put where this body's
  are rather than where a hand-built one's were.

The skeleton's bone names and the clips are each creature's own, the same as its hand-built
predecessor's, so the game and its tests see no difference but the look.
"""

import math

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

import descent_kit as kit


def import_generated(path, height, turn=0.0, name="High"):
    """The generated mesh at [path], joined into one, turned [turn] radians about the vertical so
    it faces -y, scaled to stand [height] metres tall, centred over the origin and stood on the
    floor."""
    before = set(bpy.data.objects)
    # Merged where only the unwrapping split them: a generated body comes cut at every seam of its
    # thousands of texture pieces, which would crack apart as it moves.
    bpy.ops.import_scene.gltf(filepath=path, merge_vertices=True)
    new = [obj for obj in bpy.data.objects if obj not in before]
    meshes = [obj for obj in new if obj.type == "MESH"]
    for obj in meshes:
        world = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = world
    for obj in new:
        if obj.type != "MESH":
            bpy.data.objects.remove(obj)
    kit.select_only(*meshes, active=meshes[0])
    if len(meshes) > 1:
        bpy.ops.object.join()
    high = bpy.context.view_layer.objects.active
    high.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    co = vertices(high)
    lo, hi = co.min(0), co.max(0)
    scale = height / max(hi[2] - lo[2], 1e-6)
    centre = Vector(((lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5, lo[2]))
    placed = (
        Matrix.Rotation(turn, 4, "Z") @ Matrix.Scale(scale, 4) @ Matrix.Translation(-centre)
    )
    high.data.transform(placed)
    high.data.update()
    return high


def game_ready(high, name, triangles, size=1024, extrusion=0.015, distance=0.05):
    """A game mesh of about [triangles] brought down from [high], keeping the generator's own
    unwrapping: its colour and its packed occlusion, roughness and metal are the generator's maps
    brought down to [size], and only the surface detail the lost triangles carried is baked, as a
    normal map. Re-unwrapping a generated body cuts it into thousands of slivers. Returns the
    mesh and the maps."""
    low = kit.game_mesh(high, name, triangles)
    maps = generated_maps(high)
    for slot in list(low.material_slots):
        slot.material = None
    bake = bpy.data.materials.new(name + "_bake")
    bake.use_nodes = True
    kit.set_material(low, bake)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    scene.render.bake.use_selected_to_active = True
    scene.render.bake.cage_extrusion = extrusion
    scene.render.bake.max_ray_distance = distance
    normal = bpy.data.images.new(f"{name}_normal", size, size, alpha=False)
    normal.colorspace_settings.name = "Non-Color"
    kit._bake_target(low, normal)
    kit.select_only(high, low, active=low)
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=8)
    images = {"normal": normal}
    for label in ("albedo", "metal_rough"):
        image = maps[label].copy()
        image.name = f"{name}_{label}"
        # Its colour space settled before it is scaled: setting it afterwards reloads the image
        # at its old size.
        if label == "metal_rough":
            image.colorspace_settings.name = "Non-Color"
        image.scale(size, size)
        images[label] = image
    kit.game_material(low, images)
    return low, images


def generated_maps(obj):
    """The generator's own maps on [obj]'s material, by what the game calls them: the colour
    feeding the base colour, and the packed map feeding roughness and metal."""
    material = obj.data.materials[0]
    found = {}
    for node in material.node_tree.nodes:
        if node.type != "TEX_IMAGE" or node.image is None:
            continue
        for link in node.outputs["Color"].links:
            target = link.to_node
            if target.type == "BSDF_PRINCIPLED" and link.to_socket.name == "Base Color":
                found["albedo"] = node.image
            elif target.type in ("SEPCOLOR", "SEPRGB", "SEPARATE_COLOR"):
                found["metal_rough"] = node.image
    if "metal_rough" not in found:
        for image in bpy.data.images:
            if "ORM" in image.name or "metallic" in image.name.lower():
                found["metal_rough"] = image
    return found


# --- Measuring a body ------------------------------------------------------------------------


def vertices(obj):
    """[obj]'s vertices in world space, as an n by 3 array."""
    co = np.empty(len(obj.data.vertices) * 3)
    obj.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    world = np.array(obj.matrix_world)
    return co @ world[:3, :3].T + world[:3, 3]


def slices(co, axis, count, keep=None):
    """[co] cut into [count] slabs across [axis], each as (position, the points in it): only
    the points [keep] allows, where it is given."""
    lo, hi = co[:, axis].min(), co[:, axis].max()
    width = (hi - lo) / count
    found = []
    for index in range(count):
        at = lo + width * (index + 0.5)
        inside = np.abs(co[:, axis] - at) <= width * 0.5
        if keep is not None:
            inside &= keep
        found.append((at, co[inside]))
    return found


def kmeans(points, k, seed=0, rounds=30):
    """[points] in [k] clusters: the centres, and which centre each point went to."""
    rng = np.random.default_rng(seed)
    # Spread starts: each next one the point furthest from those chosen.
    centres = [points[rng.integers(len(points))]]
    for _ in range(1, k):
        gap = np.min([np.linalg.norm(points - c, axis=1) for c in centres], axis=0)
        centres.append(points[np.argmax(gap)])
    centres = np.array(centres, dtype=float)
    labels = np.zeros(len(points), dtype=int)
    for _ in range(rounds):
        gaps = np.stack([np.linalg.norm(points - c, axis=1) for c in centres], axis=1)
        labels = np.argmin(gaps, axis=1)
        moved = np.array(
            [points[labels == i].mean(0) if np.any(labels == i) else centres[i] for i in range(k)]
        )
        if np.allclose(moved, centres):
            break
        centres = moved
    return centres, labels


def ground_feet(co, height, k, floor=0.06):
    """Where a body standing on [k] feet touches the floor: the centre of each cluster of the
    vertices within [floor] of its height of the ground."""
    low = co[co[:, 2] < co[:, 2].min() + floor * height]
    centres, _ = kmeans(low[:, :2], k)
    return [Vector((float(x), float(y), 0.0)) for x, y in centres]


def neighbours(obj):
    """Each vertex's neighbours across [obj]'s edges, as lists by index."""
    links = [[] for _ in obj.data.vertices]
    for edge in obj.data.edges:
        a, b = edge.vertices
        links[a].append(b)
        links[b].append(a)
    return links


def trace(obj, start, allowed, segments):
    """A path along [obj]'s surface from the vertex nearest [start] through the vertices
    [allowed] marks, as far as they reach: [segments] + 1 points, each the middle of the vertices
    at that share of the way along. For a tail, a tentacle or a leg, however it curls."""
    co = vertices(obj)
    links = neighbours(obj)
    first = int(np.argmin(np.linalg.norm(co - np.array(start), axis=1)))
    distance = np.full(len(co), np.inf)
    distance[first] = 0.0
    frontier = [first]
    while frontier:
        reached = []
        for index in frontier:
            for other in links[index]:
                if not allowed[other]:
                    continue
                step = distance[index] + np.linalg.norm(co[other] - co[index])
                if step < distance[other]:
                    distance[other] = step
                    reached.append(other)
        frontier = reached
    found = np.isfinite(distance)
    far = distance[found].max()
    points = [Vector(start)]
    for share in np.linspace(far / segments, far, segments):
        band = found & (np.abs(distance - share) <= far / (segments * 2.0))
        if np.any(band):
            points.append(Vector(co[band].mean(0)))
    return points


def geodesic(obj, start, links=None, co=None):
    """How far along [obj]'s surface each vertex is from the vertex nearest [start]: the
    shortest paths across its edges, as an array (inf where the surface does not reach)."""
    import heapq

    co = vertices(obj) if co is None else co
    links = neighbours(obj) if links is None else links
    first = int(np.argmin(np.linalg.norm(co - np.array(start), axis=1)))
    distance = np.full(len(co), np.inf)
    distance[first] = 0.0
    heap = [(0.0, first)]
    while heap:
        far, index = heapq.heappop(heap)
        if far > distance[index]:
            continue
        for other in links[index]:
            step = far + float(np.linalg.norm(co[other] - co[index]))
            if step < distance[other]:
                distance[other] = step
                heapq.heappush(heap, (step, other))
    return distance


def limb(obj, tip, step, widen=3.0, links=None, co=None, run=3):
    """A limb traced along [obj]'s surface from its [tip] (a foot on the floor, the end of a
    tail) to where it meets the body: the middle of each band of the surface [step] wide by
    distance from the tip, as far as the bands stay about as narrow as the limb has been. [run]
    bands in a row more than [widen] times as wide as the limb's usual width (its width past the
    claw at its very tip) are the body: fewer are a knuckle or a joint. Returns the points from
    the tip, how far along the surface the limb reaches (what lies nearer the tip than that is the
    limb) and every vertex's distance from the tip."""
    co = vertices(obj) if co is None else co
    distance = geodesic(obj, tip, links, co)
    points, spreads, wide = [], [], []
    at = step * 0.5
    far = distance[np.isfinite(distance)].max()
    while at < far:
        band = co[np.abs(distance - at) <= step * 0.5]
        if len(band) < 3:
            at += step
            continue
        middle = band.mean(0)
        spread = float(np.linalg.norm(band - middle, axis=1).max())
        if len(spreads) >= 5 and spread > widen * float(np.median(spreads[2:])):
            wide.append((at, middle, spread))
            if len(wide) == run:
                break
        else:
            for _, held, width in wide:
                points.append(Vector(held))
                spreads.append(width)
            wide = []
            points.append(Vector(middle))
            spreads.append(spread)
        at += step
    # The far edge of the last narrow band.
    reach = at - step * (len(wide) - 0.5) if len(wide) == run else at
    return [Vector(co[int(np.argmin(distance))])] + points, reach, distance


def thickness(obj):
    """How thick [obj] is through each vertex: how far it is from the vertex straight in, against
    its normal, to the surface on the far side (inf where the ray finds none). A leg is thin and
    the body it joins thick, however its toes spread or it runs into the body."""
    from mathutils.bvhtree import BVHTree

    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    scale = obj.matrix_world.to_scale().x
    found = np.full(len(obj.data.vertices), np.inf)
    for vertex in obj.data.vertices:
        inward = -vertex.normal
        hit = tree.ray_cast(vertex.co + inward * 1e-4, inward)
        if hit[0] is not None:
            found[vertex.index] = hit[3] * scale
    return found


def thin_limb(obj, tip, step, thick, body, links=None, co=None, longest=np.inf, below=np.inf):
    """A limb traced along [obj]'s surface from its [tip] until the surface is half as thick as
    the [body] is ([thick] is how thick it is through each vertex): a beast's leg, a tentacle,
    whose toes spread or whose root runs too smoothly into the body for its width to tell where
    it ends. Two thick bands in a row end it, and so does climbing to [below] (a tentacle hangs
    from its body, and where many roots meet a band stays thin); none is traced further than
    [longest]. Returns the middles of the limb's bands from the tip, how far along the surface it
    reaches, and every vertex's distance from the tip."""
    co = vertices(obj) if co is None else co
    distance = geodesic(obj, tip, links, co)
    points = [Vector(tip)]
    run = 0
    at = step * 0.5
    far = min(distance[np.isfinite(distance)].max(), longest)
    while at < far:
        near = np.abs(distance - at) <= step * 0.5
        if near.sum() >= 3:
            points.append(Vector(co[near].mean(0)))
            if points[-1].z >= below:
                break
            run = run + 1 if np.median(thick[near]) > 0.5 * body else 0
            if run == 2:
                points.pop()
                break
        at += step
    return points, at - step, distance


def middle_path(obj, start, goal, step, links=None, co=None):
    """The middle of a body along its surface from [start] to [goal], for a tail, a neck or a
    wing: the centre of each band of the surface [step] wide by distance from [start], as far as
    [goal] is. Returns the points from [start]."""
    co = vertices(obj) if co is None else co
    distance = geodesic(obj, start, links, co)
    far = distance[int(np.argmin(np.linalg.norm(co - np.array(goal), axis=1)))]
    points = [Vector(co[int(np.argmin(distance))])]
    at = step * 0.5
    while at < far:
        band = co[np.abs(distance - at) <= step * 0.5]
        if len(band) >= 3:
            points.append(Vector(band.mean(0)))
        at += step
    return points


def along(points, share):
    """The point [share] of the way along the path through [points], by length."""
    lengths = [0.0]
    for a, b in zip(points, points[1:]):
        lengths.append(lengths[-1] + (b - a).length)
    goal = share * lengths[-1]
    for index in range(1, len(points)):
        if lengths[index] >= goal:
            span = max(lengths[index] - lengths[index - 1], 1e-9)
            return points[index - 1].lerp(points[index], (goal - lengths[index - 1]) / span)
    return points[-1].copy()


def extremities(obj, centre, count, links=None, co=None, keep=None):
    """The [count] ends of a body reaching out from [centre]: the vertex furthest along the
    surface from it, then the furthest of those not on the way to one already found, and so on;
    for the feet of a spider whose legs are not all down, the tips of tentacles, horns and tails.
    Only the vertices [keep] allows are looked at, where it is given (the feet are low; a spine
    on the abdomen is not one). Returns them as points, furthest first."""
    co = vertices(obj) if co is None else co
    links = neighbours(obj) if links is None else links
    distance = geodesic(obj, centre, links, co)
    reachable = np.isfinite(distance)
    taken = ~reachable if keep is None else ~(reachable & keep)
    ends = []
    for _ in range(count):
        if taken.all():
            break
        index = int(np.argmax(np.where(taken, -1.0, distance)))
        ends.append(Vector(co[index]))
        # What lies nearer this end than half its way to the centre is the same limb.
        taken |= geodesic(obj, co[index], links, co) < 0.5 * distance[index]
    return ends


def floor_contacts(co, height, gap, floor=0.04):
    """The separate places a body touches the floor: the vertices within [floor] of its height of
    the ground, gathered into groups no nearer one another than [gap], each as its middle and how
    many vertices it has, the biggest first."""
    low = co[co[:, 2] < co[:, 2].min() + floor * height][:, :2]
    group = np.full(len(low), -1)
    found = []
    for start in range(len(low)):
        if group[start] >= 0:
            continue
        group[start] = len(found)
        stack, members = [start], []
        while stack:
            index = stack.pop()
            members.append(index)
            near = np.where((group < 0) & (np.linalg.norm(low - low[index], axis=1) < gap))[0]
            group[near] = len(found)
            stack.extend(int(n) for n in near)
        found.append(members)
    contacts = [(Vector((*low[m].mean(0), 0.0)), len(m)) for m in found]
    return sorted(contacts, key=lambda c: -c[1])


def show_rig(objects, rig, path, eye, target, size=(900, 700)):
    """[objects] rendered, and then [rig]'s bones alone as thin glowing rods from the same eye,
    to [path] with _body and _bones: laid over each other, they show where the joints sit."""
    kit.preview(objects, path.replace(".png", "_body.png"), eye=eye, target=target, size=size, samples=16)
    for obj in objects:
        obj.hide_render = True
    rods = []
    material = bpy.data.materials.new("RigRod")
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (1.0, 0.1, 0.05, 1.0)
    shader.inputs["Emission Color"].default_value = (1.0, 0.1, 0.05, 1.0)
    shader.inputs["Emission Strength"].default_value = 4.0
    for bone in rig.data.bones:
        head = rig.matrix_world @ bone.head_local
        tail = rig.matrix_world @ bone.tail_local
        rod = kit.cone_mesh("Rod_" + bone.name, head, tail, 0.006, segments=6)
        kit.set_material(rod, material)
        rods.append(rod)
    kit.preview(rods, path.replace(".png", "_bones.png"), eye=eye, target=target, size=size, samples=8)
    for rod in rods:
        bpy.data.objects.remove(rod)
    for obj in objects:
        obj.hide_render = False
    # And the two laid over each other, the brighter of the two at each pixel.
    pictures = [bpy.data.images.load(path.replace(".png", suffix)) for suffix in ("_body.png", "_bones.png")]
    pixels = [np.array(picture.pixels[:]) for picture in pictures]
    together = bpy.data.images.new("RigOver", size[0], size[1], alpha=True)
    together.pixels = np.maximum(pixels[0], pixels[1]).tolist()
    together.filepath_raw = path
    together.file_format = "PNG"
    together.save()
    for picture in pictures + [together]:
        bpy.data.images.remove(picture)
