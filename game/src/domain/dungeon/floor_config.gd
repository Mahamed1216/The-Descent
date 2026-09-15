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
@export var cell_size: Vector2i = Vector2i(192, 144)

## Thickness of the generated perimeter walls, in pixels.
@export_range(2, 32, 1) var wall_thickness: int = 8

## Width of a generated doorway, in pixels. Wide enough to fight through and
## narrow enough that a doorway is still a choke point.
@export_range(8, 96, 1) var door_width: int = 32

## How many rooms a floor has.
@export_range(4, 60, 1) var room_count: int = 12

## Chance per step that growth jumps to another room instead of continuing from
## the current one. Low values produce long winding floors, high values produce
## compact blobs.
@export_range(0.0, 1.0, 0.01) var branch_chance: float = 0.28

## Extra connections added after the spanning tree, creating loops. Loops matter
## in an extraction game: a floor of dead ends has no escape routes.
@export_range(0, 12, 1) var extra_connections: int = 3

## Fewest rooms between the entrance and extraction. A floor where extraction
## sits next door is not a descent.
@export_range(1, 30, 1) var min_route_length: int = 4

## How many traps to arm, subject to available hazard points.
@export_range(0, 12, 1) var trap_count: int = 2

## How many creatures to place, subject to available spawn points.
##
## Sampled rather than filling every authored point. Templates offer more
## positions than a floor should use so that the same room reads differently
## from one run to the next, and so a floor is dangerous rather than crowded.
@export_range(0, 60, 1) var enemy_count: int = 9

## How many light points to actually light. Kept low: an already lit floor would
## undo the darkness rule.
@export_range(0, 20, 1) var lit_point_count: int = 2

## Attempts allowed before generation reports failure. Each attempt uses its own
## derived stream, so retrying stays reproducible.
@export_range(1, 64, 1) var max_attempts: int = 24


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

	return problems
