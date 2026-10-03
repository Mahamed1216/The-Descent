class_name RoomDefinition
extends Resource
## A handcrafted room template.
##
## A template authors only the inside of a room: its pillars, its alcoves, where
## things stand. The perimeter walls and the doorway gaps are generated from the
## connections the floor actually needs, so a doorway can never fail to line up
## with the room next door. That makes door alignment structural rather than
## something to get right by hand in every template.
##
## The design bible asks rooms to communicate their purpose through shape, so
## [member purpose] is recorded and used for placement rather than being
## decoration.

## What the room is for. Placement rules differ: an entrance and an extraction
## chamber are each placed exactly once, the rest are chosen by weight.
enum Purpose { CHAMBER, CHOKE, ARENA, TREASURE, ENTRANCE, EXTRACTION }

## Stable identifier. Recorded in the floor plan and in save data, so it must
## not change once a template ships.
@export var id: StringName = &""

@export var display_name: String = ""

@export var purpose: Purpose = Purpose.CHAMBER

## Sides this template is willing to open. A room whose cell needs a door on a
## side the template forbids is not compatible and will not be placed there.
##
## This is what makes a collapsed corridor a corridor: it allows only north and
## south, so it can only ever appear on a straight run.
@export_flags("North", "East", "South", "West") var allowed_doors: int = RoomSide.ALL

## Fewest connections this template makes sense with. A corridor with one door
## is a dead end rather than a corridor.
@export_range(1, 4, 1) var min_doors: int = 1

## Most connections this template can take.
@export_range(1, 4, 1) var max_doors: int = 4

## Selection weight among compatible templates. Higher appears more often.
@export_range(0.0, 100.0, 0.1) var weight: float = 1.0

## Interior obstacles, in local pixels from the room's top left corner. These
## block movement, light and sight, through the same path as any other wall.
@export var interior_walls: Array[Rect2] = []

## Where creatures may be placed, in local pixels.
@export var enemy_spawns: Array[Vector2] = []

## Where a trap may be armed, in local pixels. A template with no hazard points
## never receives a trap.
@export var hazard_points: Array[Vector2] = []

## Where an urn or other searchable container may stand, in local pixels.
@export var loot_points: Array[Vector2] = []

## Where a torch or brazier may stand. Most are left unlit: an already lit floor
## would undo the darkness rule.
@export var light_points: Array[Vector2] = []

## Where a torch may be mounted on a wall, in local pixels.
##
## Separate from [member light_points] because a sconce is a different thing. It
## marks a wall and a route rather than filling a room, and a corridor carries
## them where it has no floor space for a brazier.
@export var sconce_points: Array[Vector2] = []

## Where the player or an extraction point stands, in local pixels. Defaults to
## the centre of the cell when left at zero.
@export var focal_point: Vector2 = Vector2.ZERO

## Furniture and dressing, in local pixels. Some block movement; none blocks light
## or sight, because only walls and shut doors hide a room.
@export var prop_points: Array[PropPlacement] = []

## Holes in the floor, in local pixels. They block movement and never light or
## sight: a chasm can be seen, and lit, across. Built apart from walls precisely
## so that they cannot occlude anything.
@export var pit_rects: Array[Rect2] = []

## Planked crossings over the chasm, in local pixels. Floor, not pits: a body walks
## a bridge, and the pits are authored around it rather than under it.
@export var bridge_rects: Array[Rect2] = []

## How much of the floor is stained, from none to half.
@export_range(0.0, 0.5, 0.01) var decal_density: float = 0.0

## What those stains are. The catacombs run with blood and grime; the Plague
## Warrens with alchemical slime.
@export var stains: TileLayout.Stains = TileLayout.Stains.BLOOD_AND_GRIME

## What colour this room's braziers burn. Transparent leaves them the torch's own
## warm orange; the alchemy lab lights itself green from its vats.
@export var light_colour: Color = Color(0.0, 0.0, 0.0, 0.0)

## Ways a delver can climb from one place in the room to another, each from (x, y) to
## (z, w) in the cell's pixels: across a chasm or over a wall. See [ClimbEnd].
@export var climbs: Array[Vector4] = []

## What the room's climbs are: web lines, or siege ladders.
@export var climb_kind: StringName = &"web"

## Where the Void's rifts open in the room, in the cell's pixels. Rifts are paired across the
## whole floor when it is built, so where one leads is wherever its twin opened; see [Rift].
@export var rifts: Array[Vector2] = []

## Patches of the Void's gloom, which swallow light, in the cell's pixels; see [Gloom].
@export var gloom_rects: Array[Rect2] = []

## Where inscriptions of the Ancient City's hidden history are cut, in the cell's pixels; which
## one each bears is drawn from the floor's seed. See [Inscription].
@export var inscriptions: Array[Vector2] = []


## Whether this template can fill a cell that opens on exactly [param door_mask].
func accepts(door_mask: int) -> bool:
	# Every side the cell needs must be one this template allows.
	if (door_mask & ~allowed_doors) != 0:
		return false
	var doors: int = RoomSide.count(door_mask)
	return doors >= min_doors and doors <= max_doors


## Centre of the room in local pixels, used when [member focal_point] is unset.
func resolve_focal_point(cell_size: Vector2i) -> Vector2:
	if focal_point != Vector2.ZERO:
		return focal_point
	return Vector2(cell_size) * 0.5


## Problems that would make this template unusable. Empty means sound.
##
## Checked by the test suite rather than trusted, because a template with
## min_doors above max_doors silently never places and the floor quietly loses
## its variety instead of failing.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("template has no id")
	if min_doors > max_doors:
		problems.append("%s: min_doors %d exceeds max_doors %d" % [id, min_doors, max_doors])
	if RoomSide.count(allowed_doors) < min_doors:
		problems.append(
			(
				"%s: allows %s but needs at least %d doors"
				% [id, RoomSide.to_string_mask(allowed_doors), min_doors]
			)
		)
	if weight <= 0.0 and purpose not in [Purpose.ENTRANCE, Purpose.EXTRACTION]:
		problems.append("%s: zero weight would never be chosen" % id)
	return problems
