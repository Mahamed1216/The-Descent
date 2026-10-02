extends SceneTree
## Prints what a glTF model holds: its nodes, its skeleton's bones, its animations and their
## tracks, and its meshes and materials. For looking at a generated character before it is
## brought into the game.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/inspect_model.gd -- --model=<path to .glb>


func _initialize() -> void:
	var path: String = ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--model="):
			path = argument.trim_prefix("--model=")
	var document: GLTFDocument = GLTFDocument.new()
	var state: GLTFState = GLTFState.new()
	var loaded: Error = document.append_from_file(path, state)
	if loaded != OK:
		push_error("could not read %s: %d" % [path, loaded])
		quit(1)
		return
	var root: Node = document.generate_scene(state)
	_print_tree(root, 0)
	for node in _all(root):
		var skeleton: Skeleton3D = node as Skeleton3D
		if skeleton != null:
			print("SKELETON %s: %d bones" % [skeleton.name, skeleton.get_bone_count()])
			for bone in skeleton.get_bone_count():
				var rest: Transform3D = skeleton.get_bone_global_rest(bone)
				print(
					(
						"  BONE %d %s parent %d at %s"
						% [
							bone,
							skeleton.get_bone_name(bone),
							skeleton.get_bone_parent(bone),
							rest.origin
						]
					)
				)
		var player: AnimationPlayer = node as AnimationPlayer
		if player != null:
			for animation_name in player.get_animation_list():
				var animation: Animation = player.get_animation(animation_name)
				print(
					(
						"ANIMATION %s: %.2fs, %d tracks"
						% [animation_name, animation.length, animation.get_track_count()]
					)
				)
				for track in mini(animation.get_track_count(), 6):
					print(
						(
							"  TRACK %s type %d keys %d"
							% [
								animation.track_get_path(track),
								animation.track_get_type(track),
								animation.track_get_key_count(track)
							]
						)
					)
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh != null and mesh.mesh != null:
			var aabb: AABB = mesh.get_aabb()
			print(
				(
					"MESH %s: %d surfaces, aabb %s, skin %s"
					% [mesh.name, mesh.mesh.get_surface_count(), aabb, mesh.skin != null]
				)
			)
			for surface in mesh.mesh.get_surface_count():
				var material: BaseMaterial3D = (
					mesh.mesh.surface_get_material(surface) as BaseMaterial3D
				)
				var arrays: Array = mesh.mesh.surface_get_arrays(surface)
				var vertices: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				var indices: int = 0
				if arrays[Mesh.ARRAY_INDEX] != null:
					indices = (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
				print("  SURFACE %d: %d vertices, %d triangles" % [surface, vertices, indices / 3])
				if material != null:
					print(
						(
							"    albedo %s normal %s metal_rough %s metallic %.2f roughness %.2f"
							% [
								_size_of(material.albedo_texture),
								_size_of(material.normal_texture),
								_size_of(material.roughness_texture),
								material.metallic,
								material.roughness
							]
						)
					)
	quit(0)


func _size_of(texture: Texture2D) -> String:
	return "none" if texture == null else str(texture.get_size())


func _print_tree(node: Node, depth: int) -> void:
	print("%sNODE %s (%s)" % ["  ".repeat(depth), node.name, node.get_class()])
	for child in node.get_children():
		_print_tree(child, depth + 1)


func _all(node: Node) -> Array[Node]:
	var found: Array[Node] = [node]
	for child in node.get_children():
		found.append_array(_all(child))
	return found
