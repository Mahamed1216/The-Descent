extends SceneTree
## Brings a generated 3D character into the game: its model, its textures, and one animation
## library made of the clips it was rigged with.
##
## Each clip comes as a whole rigged model with one animation on it, named for the pose it
## plays, as [CharacterModels] names them: `idle.glb`, `walk.glb`, `attack.glb` and so on.
## Those are kept out of the repository (`art_review/_fullres/models/<id>`), because every one
## repeats the whole mesh and its textures at full size. What the game needs is written here:
##
## - `assets/characters/models/<id>/<id>.scn`: the skeleton, the skinned mesh and every clip
##   as an animation named for its pose, in the `moves` library of an [AnimationPlayer];
## - `assets/characters/models/<id>/<id>_albedo.png`, `_normal.png` and `_metal_rough.png`:
##   its textures at [constant TEXTURE_SIZE] square, compressed for the graphics card when
##   they are imported. The scene holds no material: the 3D view gives it one that keeps the
##   darkness rule; see [WorldMaterials].
##
## Every clip was rigged on its own, and each rigging fits its own skeleton to the mesh: the
## same bones, but resting a few centimetres apart, and some turned right round (the head of
## the player's rested at a hundred and sixty degrees from one rigging to the next). Played as
## they are on the model's skeleton, a clip's rotations would twist the mesh by those
## differences. So each clip is retargeted: every bone turns so it bends the mesh exactly as
## it did on the skeleton the clip was made for.
##
## The game moves its characters itself, so a clip that travels across the floor is held in
## place: its hips keep their height and their sway but lose their travel. How fast they
## travelled is kept on the clip as its ground speed, in metres a second, so the game can play
## a walk as fast as the character is really moving and its feet do not slide. A death keeps
## its fall. An attack notes the moment its blow lands, when a hand moves fastest, and a
## guard the moment a hand is highest, which is the pose it is held in.
##
## A creature modelled in Blender (`tools/art/blender`) comes the same way, one file a pose, with
## a `notes.json` beside them saying what each clip would otherwise be measured for: its ground
## speed, when its blow lands, when its guard is fullest. A rat has no hands to time a bite by,
## and a spider no two feet to take a stride from, so what is noted is taken as given.
##
## Run from the repository root, then import (`--import`) so the textures are compressed:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/build_character.gd -- --id=<character> \
##       --source=<folder of clip .glb files> [--model=idle]

## How many pixels square each texture is kept at. A character is seldom two hundred pixels
## tall on screen; the generated textures are eight times that.
const TEXTURE_SIZE: int = 1024

## The poses that keep where their hips go: a body falls where it falls.
const TRAVELLING: Array[StringName] = [&"death"]

## The poses held at their peak rather than played through: a raised guard.
const HELD: Array[StringName] = [&"block", &"guard"]

## The bone that carries a clip across the floor.
const ROOT_BONE: String = "Hips"

## The bones whose speed says when a blow lands and whose height says when a guard is up.
const HANDS: Array[String] = ["LeftHand", "RightHand"]

## The bones that meet the floor, whose sliding back says how fast a walk walks.
const FEET: Array[String] = ["LeftToeBase", "RightToeBase"]

## How often a clip is sampled to find its blow or its guard, a second.
const SAMPLE_RATE: float = 60.0

## Each texture the model is painted with: what it is called, and whether it is a normal map.
const TEXTURES: Array = [["albedo", false], ["normal", true], ["metal_rough", false]]

## What the clips note about themselves, from `notes.json` beside them, by pose: nothing for a
## generated character, whose clips are measured.
var _notes: Dictionary = {}


func _initialize() -> void:
	var id: String = ""
	var source: String = ""
	var model_pose: String = "idle"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--id="):
			id = argument.trim_prefix("--id=")
		elif argument.begins_with("--source="):
			source = argument.trim_prefix("--source=")
		elif argument.begins_with("--model="):
			model_pose = argument.trim_prefix("--model=")
	if id == "" or source == "":
		push_error("usage: --id=<character> --source=<folder> [--model=idle]")
		quit(1)
		return
	quit(_build(StringName(id), source, model_pose))


func _build(id: StringName, source: String, model_pose: String) -> int:
	var root: Node3D = _load("%s/%s.glb" % [source, model_pose]) as Node3D
	if root == null:
		push_error("no model in %s/%s.glb" % [source, model_pose])
		return 1
	var skeleton: Skeleton3D = root.find_child("Skeleton3D", true, false) as Skeleton3D
	var body: MeshInstance3D = _mesh_of(root)
	var player: AnimationPlayer = root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skeleton == null or body == null or player == null:
		push_error("%s: the model needs a skeleton, a skinned mesh and an animation player" % id)
		return 1
	DirAccess.make_dir_recursive_absolute(CharacterModels.folder_of(id))
	if not _save_textures(id, body):
		return 1
	_notes = _read_notes(source)

	for library in player.get_animation_library_list():
		player.remove_animation_library(library)
	var moves: AnimationLibrary = AnimationLibrary.new()
	var metres: float = _metres_per_unit(skeleton)
	for pose in CharacterModels.POSES:
		var path: String = "%s/%s.glb" % [source, pose]
		if not FileAccess.file_exists(path):
			continue
		var clip: Animation = _clip_for(pose, path, skeleton, metres)
		if clip != null:
			moves.add_animation(pose, clip)
	player.add_animation_library(CharacterModels.LIBRARY, moves)

	root.name = String(id).to_pascal_case()
	_own(root, root)
	var scene: PackedScene = PackedScene.new()
	var packed: Error = scene.pack(root)
	var saved: Error = (
		ResourceSaver.save(scene, CharacterModels.scene_path(id)) if packed == OK else packed
	)
	root.free()
	if saved != OK:
		push_error("could not save %s: %d" % [CharacterModels.scene_path(id), saved])
		return 1
	print(
		(
			"%s: %d clips in %s"
			% [id, moves.get_animation_list().size(), CharacterModels.scene_path(id)]
		)
	)
	return 0


## The clip for [param pose] in the file at [param path], retargeted onto [param skeleton]
## and marked up for the game, or null when the file holds none.
func _clip_for(pose: StringName, path: String, skeleton: Skeleton3D, metres: float) -> Animation:
	var root: Node = _load(path)
	var player: AnimationPlayer = (
		null if root == null else root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	)
	if player == null or player.get_animation_list().is_empty():
		push_error("  %s: no animation in %s" % [pose, path])
		if root != null:
			root.free()
		return null
	var clip: Animation = player.get_animation(player.get_animation_list()[0]).duplicate(true)
	var rigged: Skeleton3D = root.find_child("Skeleton3D", true, false) as Skeleton3D
	print(
		(
			"  %s: %s, rigged %s"
			% [pose, player.get_animation_list()[0], _difference(rigged, skeleton)]
		)
	)
	_retarget(clip, rigged, skeleton)
	root.free()

	var looping: bool = CharacterModels.LOOPING.has(pose)
	clip.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
	if not TRAVELLING.has(pose):
		_hold_in_place(clip, skeleton, looping)
	# Held in place, a body's planted foot slides back under it exactly as fast as it would
	# have walked: that is its ground speed, whether or not the clip travelled.
	var noted: Dictionary = _notes.get(String(pose), {})
	var speed: float = _stride_of(clip, skeleton) * metres if looping else 0.0
	speed = float(noted.get("ground_speed", speed))
	clip.set_meta(CharacterModels.GROUND_SPEED, speed)
	var notes: String = "%.2fs, ground speed %.2f m/s" % [clip.length, speed]
	if pose == &"attack" or pose == &"sweep":
		var strike: float = float(noted.get("strike_time", -1.0))
		if strike < 0.0:
			strike = _strike_of(clip, skeleton)
		clip.set_meta(CharacterModels.STRIKE_TIME, strike)
		notes += ", blow lands at %.2fs" % strike
	if HELD.has(pose):
		var hold: float = float(noted.get("hold_time", -1.0))
		if hold < 0.0:
			hold = _guard_of(clip, skeleton)
		clip.set_meta(CharacterModels.HOLD_TIME, hold)
		notes += ", held at %.2fs" % hold
	print("    %s" % notes)
	return clip


## Turns every bone of [param clip], made for [param from], so it bends the mesh on
## [param to] exactly as it bent it on [param from].
##
## A bone's skinning is its pose times the inverse of its rest, so the mesh bends alike on
## both skeletons when, for every bone b with parent p and global rests R, the local pose L
## on [param to] is R_to(p)^-1 * R_from(p) * L_from * R_from(b)^-1 * R_to(b). Positions are
## moved by the difference between the rests, so the hips stand as high on the new skeleton
## as the old ones stood on theirs.
func _retarget(clip: Animation, from: Skeleton3D, to: Skeleton3D) -> void:
	# Positions first, while the rotations they are turned by are still the clip's own.
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
			_retarget_positions(clip, track, from, to)
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var source: int = from.find_bone(_bone_of(clip, track))
		var target: int = to.find_bone(_bone_of(clip, track))
		if source < 0 or target < 0:
			continue
		var before: Quaternion = (
			_global_rest_turn(to, to.get_bone_parent(target)).inverse()
			* _global_rest_turn(from, from.get_bone_parent(source))
		)
		var after: Quaternion = (
			_global_rest_turn(from, source).inverse() * _global_rest_turn(to, target)
		)
		for key in clip.track_get_key_count(track):
			var turn: Quaternion = clip.track_get_key_value(track, key)
			clip.track_set_key_value(track, key, (before * turn * after).normalized())


func _retarget_positions(clip: Animation, track: int, from: Skeleton3D, to: Skeleton3D) -> void:
	var source: int = from.find_bone(_bone_of(clip, track))
	var target: int = to.find_bone(_bone_of(clip, track))
	if source < 0 or target < 0:
		return
	if from.get_bone_parent(source) >= 0:
		# Below the root a bone's place is its own rest on the new skeleton, moved as the clip
		# moved it from its rest on the old one.
		var parent_turn: Quaternion = (
			_global_rest_turn(to, to.get_bone_parent(target)).inverse()
			* _global_rest_turn(from, from.get_bone_parent(source))
		)
		var rest_from: Vector3 = from.get_bone_rest(source).origin
		var rest_to: Vector3 = to.get_bone_rest(target).origin
		for key in clip.track_get_key_count(track):
			var at: Vector3 = clip.track_get_key_value(track, key)
			clip.track_set_key_value(track, key, rest_to + parent_turn * (at - rest_from))
		return
	# The root: where it stands carries the difference between the rests, turned as the root
	# is turned at that moment.
	var shift: Vector3 = (
		to.get_bone_global_rest(target).origin - from.get_bone_global_rest(source).origin
	)
	var rest_turn: Quaternion = _global_rest_turn(from, source)
	var turns: int = clip.find_track(clip.track_get_path(track), Animation.TYPE_ROTATION_3D)
	for key in clip.track_get_key_count(track):
		var turn: Quaternion = rest_turn
		if turns >= 0:
			turn = clip.rotation_track_interpolate(turns, clip.track_get_key_time(track, key))
		var at: Vector3 = clip.track_get_key_value(track, key)
		clip.track_set_key_value(track, key, at + (turn * rest_turn.inverse()) * shift)


## Holds [param clip] in place: the root bone keeps its height and sway and loses its
## travel. A looping clip sways about where the root rests, so a walk stays over the spot the
## game says the character stands on; one that plays once starts where it starts.
func _hold_in_place(clip: Animation, skeleton: Skeleton3D, looping: bool) -> void:
	var track: int = clip.find_track(
		NodePath("%s:%s" % [_skeleton_path(clip), ROOT_BONE]), Animation.TYPE_POSITION_3D
	)
	if track < 0 or clip.track_get_key_count(track) < 2:
		return
	var keys: int = clip.track_get_key_count(track)
	var first: Vector3 = clip.track_get_key_value(track, 0)
	var last: Vector3 = clip.track_get_key_value(track, keys - 1)
	var travel: Vector3 = Vector3(last.x - first.x, 0.0, last.z - first.z)
	var length: float = maxf(clip.length, 0.001)
	var held: Array[Vector3] = []
	var middle: Vector3 = Vector3.ZERO
	for key in keys:
		var at: Vector3 = clip.track_get_key_value(track, key)
		var gone: Vector3 = travel * (clip.track_get_key_time(track, key) / length)
		held.append(at - gone)
		middle += held[key] / float(keys)
	var centre: Vector3 = Vector3.ZERO
	if looping:
		var rest: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(ROOT_BONE)).origin
		centre = Vector3(middle.x - rest.x, 0.0, middle.z - rest.z)
	for key in keys:
		clip.track_set_key_value(track, key, held[key] - centre)


## How fast the planted foot of [param clip] slides backwards, in the skeleton's units a
## second: at each moment the lower foot is the one on the floor, and a body walking in place
## draws it back under itself as fast as it would have walked.
func _stride_of(clip: Animation, skeleton: Skeleton3D) -> float:
	var feet: Array[int] = []
	for name in FEET:
		var bone: int = skeleton.find_bone(name)
		if bone >= 0:
			feet.append(bone)
	if feet.size() < 2:
		return 0.0
	var step: float = 1.0 / SAMPLE_RATE
	var drawn_back: float = 0.0
	var time: float = 0.0
	while time + step <= clip.length:
		var lower: int = feet[0]
		var lowest: float = INF
		for foot in feet:
			var height: float = _global_pose(clip, skeleton, foot, time).origin.y
			if height < lowest:
				lowest = height
				lower = foot
		var now: Vector3 = _global_pose(clip, skeleton, lower, time).origin
		var next: Vector3 = _global_pose(clip, skeleton, lower, time + step).origin
		# The character faces south, plus z, so a foot on the floor slides towards minus z.
		drawn_back += maxf(0.0, now.z - next.z)
		time += step
	return drawn_back / maxf(time, step)


## When the blow of [param clip] lands, in seconds: when a hand moves fastest.
func _strike_of(clip: Animation, skeleton: Skeleton3D) -> float:
	var best: float = 0.0
	var fastest: float = -1.0
	var before: Array[Vector3] = _hands_at(clip, skeleton, 0.0)
	var step: float = 1.0 / SAMPLE_RATE
	var time: float = step
	while time <= clip.length:
		var now: Array[Vector3] = _hands_at(clip, skeleton, time)
		for hand in now.size():
			var speed: float = now[hand].distance_to(before[hand])
			if speed > fastest:
				fastest = speed
				best = time - step * 0.5
		before = now
		time += step
	return best


## When a hand of [param clip] is highest, in seconds: a guard at its fullest.
func _guard_of(clip: Animation, skeleton: Skeleton3D) -> float:
	var best: float = 0.0
	var highest: float = -INF
	var time: float = 0.0
	while time <= clip.length:
		for hand in _hands_at(clip, skeleton, time):
			if hand.y > highest:
				highest = hand.y
				best = time
		time += 1.0 / SAMPLE_RATE
	return best


## Where each of [constant HANDS] is at [param time] in [param clip] on [param skeleton], in
## the skeleton's space.
func _hands_at(clip: Animation, skeleton: Skeleton3D, time: float) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for name in HANDS:
		var bone: int = skeleton.find_bone(name)
		found.append(Vector3.ZERO if bone < 0 else _global_pose(clip, skeleton, bone, time).origin)
	return found


## [param bone]'s pose at [param time] in [param clip], in [param skeleton]'s space: its
## own tracks where it has them, its rest where it has none, up through every parent.
func _global_pose(clip: Animation, skeleton: Skeleton3D, bone: int, time: float) -> Transform3D:
	var pose: Transform3D = skeleton.get_bone_rest(bone)
	var path: String = "%s:%s" % [_skeleton_path(clip), skeleton.get_bone_name(bone)]
	var turns: int = clip.find_track(NodePath(path), Animation.TYPE_ROTATION_3D)
	var moves: int = clip.find_track(NodePath(path), Animation.TYPE_POSITION_3D)
	var basis: Basis = pose.basis
	var origin: Vector3 = pose.origin
	if turns >= 0:
		basis = Basis(clip.rotation_track_interpolate(turns, time)).scaled(basis.get_scale())
	if moves >= 0:
		origin = clip.position_track_interpolate(moves, time)
	var local: Transform3D = Transform3D(basis, origin)
	var parent: int = skeleton.get_bone_parent(bone)
	if parent < 0:
		return local
	return _global_pose(clip, skeleton, parent, time) * local


## How far apart [param rigged]'s bones rest from [param model]'s: the furthest any bone's
## rest is moved and turned, for the report.
func _difference(rigged: Skeleton3D, model: Skeleton3D) -> String:
	var moved: float = 0.0
	var turned: float = 0.0
	var missing: int = 0
	for bone in model.get_bone_count():
		var other: int = rigged.find_bone(model.get_bone_name(bone))
		if other < 0:
			missing += 1
			continue
		var a: Transform3D = model.get_bone_global_rest(bone)
		var b: Transform3D = rigged.get_bone_global_rest(other)
		moved = maxf(moved, a.origin.distance_to(b.origin))
		turned = maxf(
			turned,
			rad_to_deg(_global_rest_turn(model, bone).angle_to(_global_rest_turn(rigged, other)))
		)
	return "%.1f apart, %.0f degrees turned, %d bones missing" % [moved, turned, missing]


## Writes the textures [param body] is painted with at [constant TEXTURE_SIZE], each with
## the import settings that compress it for the graphics card, and takes them off the mesh.
func _save_textures(id: StringName, body: MeshInstance3D) -> bool:
	var material: BaseMaterial3D = body.mesh.surface_get_material(0) as BaseMaterial3D
	if material == null:
		push_error("%s: the mesh has no material to take textures from" % id)
		return false
	var textures: Dictionary = {
		"albedo": material.albedo_texture,
		"normal": material.normal_texture,
		"metal_rough": material.roughness_texture,
	}
	for entry in TEXTURES:
		var map: String = entry[0]
		var texture: Texture2D = textures[map]
		if texture == null:
			print("  %s: no %s texture" % [id, map])
			continue
		var image: Image = texture.get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGB8)
		image.resize(TEXTURE_SIZE, TEXTURE_SIZE, Image.INTERPOLATE_LANCZOS)
		var path: String = CharacterModels.texture_path(id, map)
		if image.save_png(path) != OK:
			push_error("could not save %s" % path)
			return false
		# Settings already made are kept, and Godot reimports a changed image by them.
		if not FileAccess.file_exists(path + ".import"):
			_write_import(path, entry[1])
		print("  %s: %s texture from %s" % [id, map, texture.get_size()])
	for surface in body.mesh.get_surface_count():
		body.mesh.surface_set_material(surface, null)
	return true


## Compressed for the graphics card with mipmaps, as every texture of the 3D floor is; a
## normal map in two channels. Godot fills in the rest when it imports.
func _write_import(path: String, normal: bool) -> void:
	var file: FileAccess = FileAccess.open(path + ".import", FileAccess.WRITE)
	(
		file
		. store_string(
			(
				"\n"
				. join(
					[
						"[remap]",
						"",
						'importer="texture"',
						'type="CompressedTexture2D"',
						"",
						"[params]",
						"",
						"compress/mode=2",
						"compress/high_quality=true",
						"compress/normal_map=%d" % (1 if normal else 2),
						"mipmaps/generate=true",
						"process/fix_alpha_border=true",
						"detect_3d/compress_to=1",
						"",
					]
				)
			)
		)
	)


## How many metres one of [param skeleton]'s own units is: the scale of everything above it.
func _metres_per_unit(skeleton: Skeleton3D) -> float:
	var scale: float = 1.0
	var node: Node = skeleton
	while node != null:
		var spatial: Node3D = node as Node3D
		if spatial != null:
			scale *= spatial.scale.y
		node = node.get_parent()
	return scale


func _global_rest_turn(skeleton: Skeleton3D, bone: int) -> Quaternion:
	if bone < 0:
		return Quaternion.IDENTITY
	return skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()


## The bone [param track] of [param clip] moves.
func _bone_of(clip: Animation, track: int) -> String:
	return String(clip.track_get_path(track).get_concatenated_subnames())


## The path to the skeleton the clip's tracks name, as the first track gives it.
func _skeleton_path(clip: Animation) -> String:
	if clip.get_track_count() == 0:
		return ""
	return String(clip.track_get_path(0).get_concatenated_names())


func _mesh_of(root: Node) -> MeshInstance3D:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.mesh != null and mesh.skin != null:
			return mesh
	return null


## Makes [param owner] the owner of everything under [param node], so it is all saved.
func _own(node: Node, owner: Node) -> void:
	for child in node.get_children():
		child.owner = owner
		_own(child, owner)


## What `notes.json` in [param source] says of each pose, or nothing when there is none.
func _read_notes(source: String) -> Dictionary:
	var path: String = "%s/notes.json" % source
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("%s is not a dictionary of poses" % path)
		return {}
	print("  notes from %s" % path)
	return parsed


func _load(path: String) -> Node:
	var document: GLTFDocument = GLTFDocument.new()
	var state: GLTFState = GLTFState.new()
	if document.append_from_file(path, state) != OK:
		return null
	return document.generate_scene(state)
