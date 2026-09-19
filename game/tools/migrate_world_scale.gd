extends SceneTree
## Doubles the world's spatial scale in authored resources and entity scenes.
##
## The art pass moves the game to 480x270 with 16 pixel tiles and characters about
## 32 pixels tall. At the old scale a character that size would stand a fifth of
## a room high, so every length in the world doubles instead: rooms, walls,
## speeds, reach, sight, light, hearing. Durations, rates, stamina, damage and
## stagger do not change, and areas quadruple.
##
## A text rewrite rather than a load and save. Saving through [ResourceSaver]
## would drop the comments several resources carry, which explain why their
## numbers are what they are.
##
## Dry run by default, printing every value it would change. Run from the
## repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/migrate_world_scale.gd -- [--apply]
##
## One shot per scale change: it doubles whatever it finds, so running it twice
## quadruples. Constants in scripts are changed by hand in the same change, and
## `world_scale_invariants_test.gd` checks that the two halves still agree.
##
## Run for 0009 (320x180 to 480x270) and again for 0011 (480x270 to 960x540).
## Before the second run it grew five rules it had been missing, each of which
## would have left something at half the scale of everything around it: the
## template furniture anchors, pit and bridge rectangles, `FloorConfig.tile_size`,
## every prop's footprint, and two scenes absent from the list. The lesson for a
## third time: anything authored in pixels after the last scale change is invisible
## to this tool until someone adds it, so audit the resource classes against it
## before trusting the run.

const LENGTH: float = 2.0
const AREA: float = 4.0

## Fields to scale, by the script class a resource declares.
const RESOURCE_FIELDS: Dictionary = {
	"AttackDefinition": {"reach": LENGTH, "knockback": LENGTH},
	"MovementProfile": {"base_speed": LENGTH, "stop_threshold": LENGTH, "dodge_speed": LENGTH},
	"EnemyDefinition":
	{
		"body_radius": LENGTH,
		"silhouette_height": LENGTH,
		"silhouette_width": LENGTH,
		"footstep_loudness": LENGTH,
	},
	"PerceptionProfile":
	{"sight_range": LENGTH, "dark_sight_range": LENGTH, "hearing_wall_penalty": LENGTH},
	"VisionProfile":
	{"view_distance": LENGTH, "dark_vision_radius": LENGTH, "personal_glow_radius": LENGTH},
	"LightItem": {"light_radius": LENGTH},
	"OrganItem": {"dark_vision_radius": LENGTH},
	"FloorConfig":
	{
		"cell_size": LENGTH,
		"tile_size": LENGTH,
		"wall_thickness": LENGTH,
		"door_width": LENGTH,
		"light_radius": LENGTH,
		"sconce_radius": LENGTH,
		"min_dark_patch_area": AREA,
	},
	"RoomDefinition":
	{
		"interior_walls": LENGTH,
		"enemy_spawns": LENGTH,
		"hazard_points": LENGTH,
		"loot_points": LENGTH,
		"light_points": LENGTH,
		"sconce_points": LENGTH,
		"focal_point": LENGTH,
		"pit_rects": LENGTH,
		"bridge_rects": LENGTH,
		# A template's furniture is a [PropPlacement] sub-resource inside the same
		# file, and its anchor is a bare `position` line. Without this rule the
		# header says RoomDefinition, the sub-resources are scanned with the
		# template's rules, and every prop in the game is silently left at half
		# scale while everything around it doubles.
		"position": LENGTH,
	},
	"PropDefinition": {"footprint": LENGTH},
}

## Entity scenes, whose shapes, offsets and sample radii are all world lengths.
## Interface scenes are deliberately absent: their positions are screen layout.
const SCENES: Array[String] = [
	"res://src/scenes/player/player.tscn",
	"res://src/scenes/enemies/enemy.tscn",
	"res://src/scenes/interactables/debug_plinth.tscn",
	"res://src/scenes/interactables/descent_point.tscn",
	"res://src/scenes/interactables/door.tscn",
	"res://src/scenes/interactables/dungeon_key.tscn",
	"res://src/scenes/interactables/extraction_point.tscn",
	"res://src/scenes/interactables/loot_urn.tscn",
	"res://src/scenes/interactables/trap.tscn",
	"res://src/scenes/items/ground_item.tscn",
	"res://src/scenes/combat/practice_dummy.tscn",
	"res://src/scenes/vision/wall_sconce.tscn",
	"res://src/scenes/vision/torch.tscn",
	"res://src/scenes/sandbox/sandbox.tscn",
	"res://src/scenes/sandbox/debug_shade.tscn",
]

const SCENE_FIELDS: Array[String] = ["radius", "size", "position", "sample_radius"]

var _apply: bool = false
var _changes: int = 0
var _numbers: RegEx = RegEx.new()


func _initialize() -> void:
	_apply = OS.get_cmdline_user_args().has("--apply")
	# A number standing alone, or inside a constructor's parentheses. The
	# lookbehind is what keeps the 2 in "Vector2" and "Rect2" out of it.
	_numbers.compile("(?<=^|[(\\s,])-?\\d+(?:\\.\\d+)?(?=$|[,)\\s])")

	for path in _files_under("res://src/resources", ".tres"):
		_migrate_resource(path)
	for path in SCENES:
		_migrate_lines(path, _scene_rules())

	print("%d value(s) %s" % [_changes, "changed" if _apply else "would change (dry run)"])
	quit(0)


func _migrate_resource(path: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var header: RegExMatch = RegEx.create_from_string('script_class="(\\w+)"').search(text)
	if header == null or not RESOURCE_FIELDS.has(header.get_string(1)):
		return
	_migrate_lines(path, RESOURCE_FIELDS[header.get_string(1)])


func _scene_rules() -> Dictionary:
	var rules: Dictionary = {}
	for field in SCENE_FIELDS:
		rules[field] = LENGTH
	return rules


## Rewrites every "field = value" line whose field has a rule. Comments and
## everything else pass through untouched, including the line endings.
func _migrate_lines(path: String, rules: Dictionary) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	var newline: String = "\r\n" if text.contains("\r\n") else "\n"
	var lines: PackedStringArray = text.split(newline)
	var touched: bool = false

	for index in lines.size():
		var line: String = lines[index]
		var split: int = line.find(" = ")
		if split <= 0 or line.begins_with(";") or line.begins_with("["):
			continue
		var field: String = line.substr(0, split)
		if not rules.has(field):
			continue
		var value: String = line.substr(split + 3)
		var scaled: String = _scale_numbers(value, rules[field])
		if scaled == value:
			continue
		print("%s  %s: %s -> %s" % [path, field, value, scaled])
		lines[index] = "%s = %s" % [field, scaled]
		touched = true
		_changes += 1

	if touched and _apply:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(newline.join(lines))
		file.close()


func _scale_numbers(value: String, factor: float) -> String:
	var result: String = ""
	var cursor: int = 0
	for found in _numbers.search_all(value):
		result += value.substr(cursor, found.get_start() - cursor)
		result += _format(found.get_string(), factor)
		cursor = found.get_end()
	return result + value.substr(cursor)


## Keeps the number's own form: an integer stays an integer, a float keeps a
## decimal point.
func _format(original: String, factor: float) -> String:
	var scaled: float = float(original) * factor
	if not original.contains("."):
		return str(roundi(scaled))
	if is_equal_approx(scaled, roundf(scaled)):
		return "%d.0" % roundi(scaled)
	return str(snappedf(scaled, 0.0001))


func _files_under(folder: String, extension: String) -> Array[String]:
	var found: Array[String] = []
	var directory: DirAccess = DirAccess.open(folder)
	if directory == null:
		return found
	for file in directory.get_files():
		if file.ends_with(extension):
			found.append(folder.path_join(file))
	for child in directory.get_directories():
		found.append_array(_files_under(folder.path_join(child), extension))
	return found
