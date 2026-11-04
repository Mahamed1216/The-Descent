class_name InstanceFloor
extends Node2D
## One floor of an instance, as its instance server runs it (decision 0055).
##
## Built from the instance's seed and its depth, everything on it that the game's rules act on:
## walls, doors and lights, traps, urns and chests, creatures, gold, keys, and the ways out and
## down. It has its own light and sight ([VisibilityController]) and its own sound ([NoiseBus]),
## named on this node for everything beneath it to find, so a floor sees and hears only itself.
##
## Floors of one instance share one physics world, kept apart by standing each in a slot of its
## own, far from the others; a delver who goes down a floor is moved to the next one's slot. Its
## creatures are only run while somebody is on it.
##
## What comes to lie on the floor as it is played is kept here too: items, gold tipped out of
## what was opened, and what fallen delvers left.

## How far apart floors stand, in pixels: further than any floor is wide.
const SLOT_SPAN: float = 65536.0
## How many slots there are, in a square: floors in use at once never number more.
const SLOTS_ACROSS: int = 4
## How far round a source what it held is laid, in pixels, as offline.
const SCATTER_RADIUS: float = 32.0

var depth: int = 1
var slot: int = 0
var config: FloorConfig = null
var plan: FloorPlan = null
var built: FloorBuilder.Built = null
var ground: GroundGrid = null
var things: InstanceThings = null
## Where parties come in, in the world.
var entrances: PackedVector2Array = PackedVector2Array()
## Which rooms they are in, for the roster.
var entrance_rooms: PackedInt32Array = PackedInt32Array()
## Whether the service has been told of this floor's sources, so they can be opened.
var declared: bool = false
## The delvers standing on this floor now, alive or held; whatever its creatures may perceive.
var delvers: Array[NetDelver] = []

## What lies here by the id of its thing: items, gold tipped out (by the service's name for the
## pile, with its amount where the service is not asked), and remains not yet searched.
var items: Dictionary = {}
var piles: Dictionary = {}
var pile_gold: Dictionary = {}
var remains: Dictionary = {}

var visibility: VisibilityController = null
var bus: NoiseBus = null
var _geometry: Node2D = null


## Builds floor [param number] of the instance seeded [param run_seed] in [param slot_index], with
## [param entrance_count] entrances, its lamps lit unless [param lamps_lit] is false. What went
## wrong, or nothing. Call once this is in the tree.
func build(
	run_seed: int, number: int, slot_index: int, lamps_lit: bool, entrance_count: int
) -> String:
	depth = number
	slot = slot_index
	name = "Floor%d" % number
	config = BiomeLadder.load_default().config_for(number)
	var result: FloorGenerator.Result = FloorGenerator.generate(
		config, DeterministicRng.new(run_seed).derive("dungeon"), number, run_seed
	)
	if not result.is_ok():
		return "floor %d would not generate: %s" % [number, ", ".join(result.problems)]
	plan = result.plan
	visibility = VisibilityController.new()
	visibility.name = "Visibility"
	# It only keeps the floor's walls and lights: it has no viewer, and no glow of its own to light
	# the floor's origin with.
	var no_glow: VisionProfile = VisionProfile.new()
	no_glow.personal_glow_radius = 0.0
	visibility.vision_profile = no_glow
	visibility.track_explored = false
	add_child(visibility)
	bus = NoiseBus.new()
	bus.name = "NoiseBus"
	add_child(bus)
	set_meta(VisibilityController.SCOPE, visibility)
	set_meta(NoiseBus.SCOPE, bus)
	_geometry = Node2D.new()
	_geometry.name = "Geometry"
	_geometry.position = offset()
	add_child(_geometry)
	built = FloorBuilder.build_for_instance(plan, config, _geometry, visibility)
	if not lamps_lit:
		for lamp in built.torches:
			lamp.lit = false
	ground = GroundGrid.new(_shape_in_world())
	things = InstanceThings.of(built, plan, number, offset())
	entrance_rooms = EntrancePicker.pick(plan, entrance_count)
	for at in EntrancePicker.positions(plan, entrance_rooms):
		entrances.append(at + offset())
	for creature in built.enemies:
		creature.set_sense_candidates(living_delvers)
	set_running(false)
	return ""


## Where this floor stands in the world.
func offset() -> Vector2:
	return Vector2(float(slot % SLOTS_ACROSS), float(slot / SLOTS_ACROSS)) * SLOT_SPAN


## The living delvers on this floor: what its creatures may try to perceive.
func living_delvers() -> Array:
	var living: Array = []
	for delver in delvers:
		if is_instance_valid(delver) and not delver.dead:
			living.append(delver)
	return living


## Runs its creatures, traps and doors while somebody is on it, and stills them while nobody is.
func set_running(running: bool) -> void:
	_geometry.process_mode = Node.PROCESS_MODE_INHERIT if running else Node.PROCESS_MODE_DISABLED


## What the service is told this floor holds: each source, in order.
func declaration() -> Array:
	var sources: Array = []
	for source in things.sources:
		sources.append(source.declaration())
	return sources


## Lays [param item] on the floor at [param at]. Its thing.
func lay_item(item: ItemInstance, at: Vector2) -> SightLedger.Thing:
	var lying: SightLedger.Thing = (
		things
		. add(
			SightLedger.ITEM,
			at,
			{
				"def": "" if item.definition == null else String(item.definition.id),
				"rarity": item.rarity,
			}
		)
	)
	items[lying.id] = item
	recount(lying.id)
	return lying


## Tells again how many arrows the bundle lying as [param id] holds, when it is arrows: whoever
## sees it next sees the count it has now. Decision 0070.
func recount(id: int) -> void:
	var item: ItemInstance = items.get(id, null)
	var lying: SightLedger.Thing = things.thing(id)
	if item == null or lying == null or not Quiver.is_ammo(item):
		return
	var state: Dictionary = lying.state.duplicate()
	state["n"] = Quiver.count_of(item)
	lying.state = state


## Shows every arrow and bolt now flying on this floor to those who see it, as they fly: loosed by
## its creatures, or by the delvers on it (decision 0070); and every wisp of light a spell threw
## (decision 0071).
func watch_bolts() -> void:
	for node: Node in get_tree().get_nodes_in_group(Bolt.GROUP):
		var bolt: Bolt = node as Bolt
		if bolt != null and is_ancestor_of(bolt) and not things.shows_bolt(bolt):
			things.add_bolt(bolt)
	for node: Node in get_tree().get_nodes_in_group(Wisp.GROUP):
		var wisp: Wisp = node as Wisp
		if wisp != null and is_ancestor_of(wisp) and not things.shows_bolt(wisp):
			things.add_wisp(wisp)


## Lays gold tipped out of something at [param at]: [param pile] is the service's name for it,
## and [param amount] how much, where nothing is asked of a service.
func lay_gold(pile: String, amount: int, at: Vector2) -> SightLedger.Thing:
	var lying: SightLedger.Thing = things.add(SightLedger.GOLD, at, {})
	piles[lying.id] = pile
	pile_gold[lying.id] = amount
	return lying


## Lays what a fallen delver called [param username] left at [param at]: [param left], to be
## scattered when somebody searches it. The body lies facing [param facing], a
## [enum Facing.Direction], and fell from network tick [param fell].
func lay_remains(
	username: String, left: Array[ItemInstance], at: Vector2, facing: int, fell: int
) -> SightLedger.Thing:
	var lying: SightLedger.Thing = things.add(
		SightLedger.REMAINS, at, {"name": username, "searched": false, "f": facing, "fell": fell}
	)
	remains[lying.id] = left
	return lying


## Takes [param id] off the floor: whatever lay there is gone.
func take(id: int) -> void:
	items.erase(id)
	piles.erase(id)
	pile_gold.erase(id)
	things.take(id)


## Where the [param count] things that came out of something at [param around] are laid: a ring,
## each pulled in until it is clear of stone, as offline.
func scatter(around: Vector2, count: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	query.collision_mask = WallGeometry.WORLD_LAYER
	for index in count:
		var ring: Vector2 = (
			Vector2.RIGHT.rotated(TAU * float(index) / float(maxi(1, count))) * SCATTER_RADIUS
		)
		var chosen: Vector2 = around
		for share: float in [1.0, 0.6, 0.3]:
			query.position = around + ring * share
			if space.intersect_point(query, 1).is_empty():
				chosen = query.position
				break
		points.append(chosen)
	return points


## The floor's shape where it stands in the world, for the ground a player is told of.
func _shape_in_world() -> FloorShape:
	var shape: FloorShape = FloorBuilder.shape_of(plan, config)
	var moved: Vector2 = offset()
	for rects: Array[Rect2] in [shape.floors, shape.pits, shape.bridges, shape.stairs, shape.walls]:
		for index in rects.size():
			rects[index] = Rect2(rects[index].position + moved, rects[index].size)
	return shape
