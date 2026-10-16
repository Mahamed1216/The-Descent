class_name FloorConfig
extends Resource
## Tuning for one biome's floor generation.
##
## A resource so the Forgotten Catacombs, the Plague Warrens and the rest differ
## by data rather than by branches in the generator. The design bible gives each
## band of floors its own character, and that has to be authorable.

## Templates this biome may draw from. Must include at least one entrance and
## one extraction template, and at least one template that accepts any side.
@export var room_templates: Array[RoomDefinition] = []

## World size of one room cell, in pixels, walls included.
@export var cell_size: Vector2i = Vector2i(768, 576)

## Edge of one floor tile, in pixels. Cells, walls, doorways and every interior
## wall sit on this grid, so tiles never have to straddle a wall's edge.
@export_range(8, 128, 1) var tile_size: int = 32

## Thickness of the generated perimeter walls, in pixels. Two tiles, so a wall
## facing a room shows a whole brick face under its cap.
@export_range(4, 128, 1) var wall_thickness: int = 64

## Width of a generated doorway, in pixels. Wide enough to fight through and
## narrow enough that a doorway is still a choke point.
@export_range(16, 384, 1) var door_width: int = 128

## How many rooms a floor has.
@export_range(4, 60, 1) var room_count: int = 12

## Chance per step that growth jumps to another room instead of continuing from
## the current one. Low values produce long winding floors, high values produce
## compact blobs.
@export_range(0.0, 1.0, 0.01) var branch_chance: float = 0.28

## Chance per step that growth commits to a straight run instead of wandering.
##
## A run of cells in one direction is a corridor: its middle cells have exactly
## two opposite neighbours, which only the passage templates are willing to
## fill. Zero gives the undifferentiated blob the generator used to make.
@export_range(0.0, 1.0, 0.01) var corridor_chance: float = 0.3

## How many cells a run lays before wandering resumes.
@export_range(1, 8, 1) var corridor_length: int = 3

## Extra connections added after the spanning tree, creating loops. Loops matter
## in an extraction game: a floor of dead ends has no escape routes.
##
## Proportional to the floor, not absolute: three loops read as generous on a
## twelve room floor and as nothing on a forty eight room one.
@export_range(0, 40, 1) var extra_connections: int = 3

## Fewest rooms between the entrance and extraction. A floor where extraction
## sits next door is not a descent.
@export_range(1, 30, 1) var min_route_length: int = 4

## How many doors to lock, each with its own key somewhere on the open side.
##
## Proportional to the floor like everything else it is counted against: one
## lock on a forty eight room floor is a lock most runs never meet.
@export_range(0, 12, 1) var locked_door_count: int = 1

## How many traps to arm, subject to available hazard points.
@export_range(0, 40, 1) var trap_count: int = 2

## How many creatures to place, subject to available spawn points.
##
## Sampled rather than filling every authored point. Templates offer more
## positions than a floor should use so that the same room reads differently
## from one run to the next, and so a floor is dangerous rather than crowded.
@export_range(0, 160, 1) var enemy_count: int = 9

## How many searchable containers to place. Scattered loot that nothing had to
## die for, so exploring a floor is worth something on its own; kept below the
## number of authored points so two runs of the same layout differ.
@export_range(0, 80, 1) var container_count: int = 4

## Loose piles of gold on the floor, laid on loot points the containers did not
## take. Fewer than the urns: gold lying in the open is a find, not a carpet.
@export_range(0, 80, 1) var gold_pile_count: int = 0

## How much gold a loose pile holds on the first floor: fewest and most.
@export var gold_pile_range: Vector2i = Vector2i(8, 30)

## How much more a pile holds each floor deeper, as a share of the first floor's.
@export_range(0.0, 2.0, 0.05) var gold_pile_per_depth: float = 0.25

## Chance a room is fully lit, with every brazier in it burning.
##
## Lighting is decided per room rather than as a floor wide count, because a
## fixed count spread across twelve rooms lights nothing recognisable: two
## braziers on a whole floor read as an unbroken black maze. A room that is
## properly lit is a landmark, somewhere to fight on your terms, and somewhere
## another party can see you standing.
@export_range(0.0, 1.0, 0.01) var lit_room_chance: float = 0.25

## Chance a room gets a single brazier, leaving most of it dark.
@export_range(0.0, 1.0, 0.01) var sparse_room_chance: float = 0.3

## Chance each authored sconce position in a corridor is burning.
##
## Corridors are where a torchless player is most lost, so a wall sconce here and
## there gives a route something to be remembered by without lighting the floor.
@export_range(0.0, 1.0, 0.01) var corridor_sconce_chance: float = 0.45

## How far a floor brazier reaches, in pixels.
##
## Shared with [FloorValidator] rather than being set at build time, because the
## validator proves every lit room keeps somewhere dark and that proof is worth
## nothing if it is measuring a different radius from the one that gets built.
@export_range(8.0, 800.0, 1.0) var light_radius: float = 328.0

## How far a wall sconce reaches. Smaller than a brazier: it marks a wall rather
## than filling a room.
@export_range(8.0, 800.0, 1.0) var sconce_radius: float = 232.0

## Smallest unbroken patch of darkness a fully lit room must keep, in square
## pixels.
##
## The design bible's dark corners, made a requirement instead of a hope: a room
## that floods completely leaves a stealth build nowhere to stand, and nothing
## else in the build would ever complain, because a too-bright room looks
## finished.
##
## An area of one connected patch rather than a fraction of the room, because
## that is the actual question. Scattered unlit pixels adding up to a tenth of a
## cell hide nobody; one patch you can stand in does. A player is about twenty
## pixels across, so 1024 square pixels is a thirty two pixel square with room to
## spare, and the number means the same thing in a cramped room as in a hall.
@export_range(0.0, 80000.0, 64.0) var min_dark_patch_area: float = 4096.0

## Attempts allowed before generation reports failure. Each attempt uses its own
## derived stream, so retrying stays reproducible.
@export_range(1, 64, 1) var max_attempts: int = 24

@export_group("Biome")

## What the player is told these floors are, on arriving.
@export var biome_name: String = ""

## The ambience bed its floors play under everything else, by cue id; see [SoundBank].
@export var ambience: StringName = &"ambience_dungeon"

## The music a fight worth it brings up on its floors, by cue id (decision 0067).
@export var fight_music: StringName = &"music_combat"

## The first floor the biome is found on. It holds every floor down to the first floor of
## the next biome on the [BiomeLadder].
@export_range(1, 99, 1) var first_floor: int = 1

## Who lives here, and how often each is chosen, weight for weight.
@export var creatures: Array[EnemyDefinition] = []
@export var creature_weights: Array[float] = []

## How much more health its creatures have, and how much harder they hit, than the same
## creatures in the catacombs, on its first floor.
@export_range(0.1, 10.0, 0.05) var creature_health_scale: float = 1.0
@export_range(0.1, 10.0, 0.05) var creature_damage_scale: float = 1.0

## How much harder again its creatures are on each floor below its first, as a share of
## what they are on its first: deeper is worse, even before the biome changes.
@export_range(0.0, 1.0, 0.01) var hardening_per_floor: float = 0.1

## The colour the biome's stone is tinted in 3D, so it reads as somewhere else.
@export var stone_tint: Color = Color.WHITE

## The traps its hazard points are filled with, and how often each, weight for weight. A
## biome naming none is trapped with the catacombs' spike plates.
@export var traps: Array[PackedScene] = []
@export var trap_weights: Array[float] = []


## How much the health and the blows of this biome's creatures are scaled on floor
## [param depth]: x is health, y is damage.
func creature_scale(depth: int) -> Vector2:
	var deeper: float = 1.0 + hardening_per_floor * float(maxi(0, depth - first_floor))
	return Vector2(creature_health_scale, creature_damage_scale) * deeper


## Templates whose purpose is [param purpose].
func templates_for(purpose: RoomDefinition.Purpose) -> Array[RoomDefinition]:
	var matching: Array[RoomDefinition] = []
	for template in room_templates:
		if template != null and template.purpose == purpose:
			matching.append(template)
	return matching


## Problems that would make this configuration ungenerable.
##
## Reported up front rather than discovered as a mysterious generation failure
## on some unlucky seed.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	if room_templates.is_empty():
		problems.append("no room templates")
	if templates_for(RoomDefinition.Purpose.ENTRANCE).is_empty():
		problems.append("no entrance template")
	if templates_for(RoomDefinition.Purpose.EXTRACTION).is_empty():
		problems.append("no extraction template")

	# Without a template that takes any arrangement of doors, some cell will
	# eventually have no legal filling and generation fails on a random seed.
	var has_fallback: bool = false
	for template in room_templates:
		if template == null:
			problems.append("null entry in room_templates")
			continue
		problems.append_array(template.describe_problems())
		problems.append_array(TemplateGeometry.describe_problems(template, self))
		var general: bool = (
			template.purpose
			not in [RoomDefinition.Purpose.ENTRANCE, RoomDefinition.Purpose.EXTRACTION]
		)
		if general and template.allowed_doors == RoomSide.ALL and template.max_doors >= 4:
			has_fallback = true
	if not has_fallback:
		problems.append("no general template accepts all four sides")

	if min_route_length >= room_count:
		problems.append(
			"min_route_length %d cannot be met with %d rooms" % [min_route_length, room_count]
		)
	if door_width >= cell_size.x - wall_thickness * 2:
		problems.append("door_width %d does not fit the cell" % door_width)

	if creature_weights.size() != creatures.size():
		problems.append(
			"%d creature weights for %d creatures" % [creature_weights.size(), creatures.size()]
		)
	for creature in creatures:
		if creature == null:
			problems.append("null entry in creatures")
	if trap_weights.size() != traps.size():
		problems.append("%d trap weights for %d traps" % [trap_weights.size(), traps.size()])

	return problems
