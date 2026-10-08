class_name FloorBuilder
extends RefCounted
## Turns a [FloorPlan] into nodes.
##
## Nothing here decides anything. Every choice was made by the generator and
## checked by the validator, so this walks the plan and builds exactly what it
## says. Keeping the decisions out of the builder is what lets a floor be
## generated and proven correct a hundred times over without building it.
##
## Walls go through [WallGeometry], so a generated floor gets collision, light
## occlusion and visibility segments from the same rectangles, and Phase 2
## darkness applies to procedural floors with no extra work.
##
## Every node is put in place before it enters the tree. Doors register their sight
## segments and torches their light positions in world space as they become ready,
## so a node added first and moved after spent at least its first frame blocking
## sight or casting light at the floor's origin. For doors it was worse than a
## frame; see [Door].

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"

## The creatures a config that names none is peopled with: the catacombs', as a test's
## bare config has nobody of its own. Every biome on the ladder names its own
## ([member FloorConfig.creatures]).
const ENEMY_ROSTER: Array[String] = [
	"res://src/resources/enemies/skeleton_rattler.tres",
	"res://src/resources/enemies/skeleton_warrior.tres",
	"res://src/resources/enemies/bone_hulk.tres",
]

## Weights matching [constant ENEMY_ROSTER]. The elite is rare on purpose: a
## hulk should be a decision about whether to fight at all.
const ENEMY_WEIGHTS: Array[float] = [4.0, 3.0, 0.6]

## How far the rest of a pack stand from its first, in pixels.
const PACK_SPREAD: float = 26.0
const TRAP_SCENE: String = "res://src/scenes/interactables/trap.tscn"
const KEY_SCENE: String = "res://src/scenes/interactables/dungeon_key.tscn"
const URN_SCENE: String = "res://src/scenes/interactables/loot_urn.tscn"
const EXTRACTION_SCENE: String = "res://src/scenes/interactables/extraction_point.tscn"
const DESCENT_SCENE: String = "res://src/scenes/interactables/descent_point.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SCONCE_SCENE: String = "res://src/scenes/vision/wall_sconce.tscn"
const PROP_ATLAS: String = PropPainter.ATLAS
const CRATE_SCENE: String = "res://src/scenes/interactables/loot_crate.tscn"
const LIGHTABLE_SCENE: String = "res://src/scenes/interactables/lightable_prop.tscn"
const GOLD_SCENE: String = "res://src/scenes/items/gold_pile.tscn"
const CLIMB_SCENE: String = "res://src/scenes/interactables/climb_end.tscn"
const RIFT_SCENE: String = "res://src/scenes/interactables/rift.tscn"
const INSCRIPTION_SCENE: String = "res://src/scenes/interactables/inscription.tscn"


## What was built, so the level scene can find the pieces again.
class Built:
	extends RefCounted

	var doors: Array[Door] = []
	var traps: Array[Trap] = []
	var torches: Array[Torch] = []
	var enemies: Array[Enemy] = []
	var extraction: ExtractionPoint = null
	var descent: DescentPoint = null
	var urns: Array[LootUrn] = []
	## Crates and barrels: props that hold something, in the order they were built,
	## which is each one's [member LootSource.source_id].
	var containers: Array[LootCrate] = []
	## Candles a player can light with the flame they carry.
	var lightables: Array[LightableProp] = []
	var gold_piles: Array[GoldPile] = []
	var keys: Array[DungeonKey] = []
	var enemy_spawns: PackedVector2Array = PackedVector2Array()
	var props: Array[Sprite2D] = []
	var pits: StaticBody2D = null
	## Both ends of every web line and siege ladder, in pairs.
	var climbs: Array[ClimbEnd] = []
	## Every rift on the floor, joined in pairs; and every patch of gloom.
	var rifts: Array[Rift] = []
	var glooms: Array[Gloom] = []
	## Every inscription on the floor.
	var inscriptions: Array[Inscription] = []


## Builds [param plan] under [param parent], registering geometry with
## [param controller].
static func build(
	plan: FloorPlan, config: FloorConfig, parent: Node2D, controller: VisibilityController
) -> Built:
	var built: Built = build_structure(plan, config, parent, controller)
	_build_doors(plan, config, parent, built)
	_build_contents(plan, config, parent, built)
	return built


## The floor an instance server runs (decisions 0053 and 0055): everything [method build] makes
## that the game's rules act on, its walls, pits, furniture, doors and lights, its traps,
## containers, gold, creatures and keys, and the ways out and down. Nothing only to be looked at:
## no painted floor, which nobody sees, and none yet of the climbs, rifts, gloom and inscriptions
## of the deeper biomes.
##
## [param parent] stands where the instance keeps this floor, apart from its others, so
## everything is built that far from the origin; the walls are registered with
## [param controller] where they really stand, as everything else registers itself.
static func build_for_instance(
	plan: FloorPlan, config: FloorConfig, parent: Node2D, controller: VisibilityController
) -> Built:
	var built: Built = Built.new()
	var rects: Array[Rect2] = _wall_rects(plan, config)
	var walls: StaticBody2D = WallGeometry.build(parent, rects, null)
	var placed: Array[Rect2] = []
	for rect in rects:
		placed.append(Rect2(rect.position + parent.global_position, rect.size))
	controller.set_blocker(walls, WallGeometry.segments_for(placed), placed)
	_build_pits(plan, parent, built)
	_build_props(plan, parent, built)
	_build_doors(plan, config, parent, built)
	_build_contents(plan, config, parent, built, false)
	return built


## The room itself: walls, the painted floor, pits and props, and nothing that a
## run puts in it.
##
## Split out because a room's shape and dressing are worth looking at on their own.
## `tools/capture_chambers.gd` builds a single template this way rather than
## inventing an extraction point and a key to go with it.
static func build_structure(
	plan: FloorPlan, config: FloorConfig, parent: Node2D, controller: VisibilityController
) -> Built:
	var built: Built = Built.new()

	WallGeometry.build(parent, _wall_rects(plan, config), controller)
	_build_floor_visual(plan, config, parent)
	_build_pits(plan, parent, built)
	_build_props(plan, parent, built)
	return built


## Every wall on the floor: generated perimeters plus authored interiors.
static func _wall_rects(plan: FloorPlan, config: FloorConfig) -> Array[Rect2]:
	var rects: Array[Rect2] = []

	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		var perimeter: Array[Rect2] = RoomGeometry.perimeter_walls(
			room.door_mask, plan.cell_size, config.wall_thickness, config.door_width
		)
		for wall in perimeter:
			rects.append(Rect2(origin + wall.position, wall.size))
		for wall in room.definition.interior_walls:
			rects.append(Rect2(origin + wall.position, wall.size))

	return rects


## Lays the painted tileset over the floor.
##
## From the same rectangles as collision, light and sight, so a tile of wall is
## only ever drawn where a wall actually is. Variants follow the plan's seed, so a
## floor that is regenerated from its seed looks the same as well as plays the same.
static func _build_floor_visual(plan: FloorPlan, config: FloorConfig, parent: Node2D) -> void:
	var stains: Array[TileLayout.DecalArea] = []
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		var interior: Rect2 = RoomGeometry.interior(plan.cell_size, config.wall_thickness)
		stains.append(
			TileLayout.DecalArea.new(
				Rect2(origin + interior.position, interior.size),
				room.definition.decal_density,
				room.definition.stains
			)
		)

	var layout: TileLayout.Layout = TileLayout.build(
		_wall_rects(plan, config),
		_floor_rects(plan, config),
		plan.plan_seed,
		config.tile_size,
		_pit_rects(plan),
		stains,
		_bridge_rects(plan)
	)
	FloorTiles.build(layout, parent)


## Every piece of open ground on the floor, in world pixels: each room's interior
## and the passage through every doorway.
static func _floor_rects(plan: FloorPlan, config: FloorConfig) -> Array[Rect2]:
	var floors: Array[Rect2] = []
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		var interior: Rect2 = RoomGeometry.interior(plan.cell_size, config.wall_thickness)
		floors.append(Rect2(origin + interior.position, interior.size))

		# The passage between two rooms needs floor too, or a doorway reads as a
		# hole in the ground.
		for side in RoomSide.to_array(room.door_mask):
			var centre: Vector2 = origin + RoomGeometry.door_offset(side, plan.cell_size)
			var panel: Rect2 = RoomGeometry.door_panel(
				side, config.wall_thickness, config.door_width
			)
			floors.append(Rect2(centre + panel.position, panel.size))
	return floors


## The floor's architecture: the same walls, ground, pits and bridges the tiles are
## laid over and the collision is built from, for anything else that draws the floor.
static func shape_of(plan: FloorPlan, config: FloorConfig) -> FloorShape:
	var shape: FloorShape = FloorShape.new(
		_wall_rects(plan, config),
		_floor_rects(plan, config),
		_pit_rects(plan),
		_bridge_rects(plan),
		config.tile_size
	)
	if plan.descent_index != -1:
		shape.stairs.append(DescentPoint.footprint(plan.descent_position))
	return shape


## The floor's shape for the map, from [method shape_of], so the map and the floor
## cannot disagree about where a wall is.
static func map_of(plan: FloorPlan, config: FloorConfig) -> FloorMap:
	var shape: FloorShape = shape_of(plan, config)
	return FloorMap.new(shape.walls, shape.floors, shape.pits, shape.bridges, shape.tile_size)


## Every pit on the floor, in world pixels.
static func _pit_rects(plan: FloorPlan) -> Array[Rect2]:
	return _room_rects(plan, &"pit_rects")


## Every planked crossing on the floor, in world pixels.
static func _bridge_rects(plan: FloorPlan) -> Array[Rect2]:
	return _room_rects(plan, &"bridge_rects")


## One authored list of rectangles from every room, moved into world pixels.
static func _room_rects(plan: FloorPlan, property: StringName) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		for rect: Rect2 in room.definition.get(property):
			rects.append(Rect2(origin + rect.position, rect.size))
	return rects


## Collision for the pits, and nothing else.
##
## Not through [WallGeometry], and never registered with the visibility controller:
## a pit stops a body and must not stop light or sight. Built as walls, a chasm
## would black out the far side of every room it crossed.
static func _build_pits(plan: FloorPlan, parent: Node2D, built: Built) -> void:
	var rects: Array[Rect2] = _pit_rects(plan)
	if rects.is_empty():
		return

	var body: StaticBody2D = StaticBody2D.new()
	body.name = "Pits"
	body.collision_layer = WallGeometry.WORLD_LAYER
	body.collision_mask = 0
	for rect in rects:
		_add_box(body, rect)
	parent.add_child(body)
	built.pits = body


## Every prop in the plan, drawn from the painted atlas and sorted by where it
## meets the floor, with collision where it stands in the way.
##
## A prop casts no shadow and hides nothing. It gets no light occluder and no sight
## segments, so what is behind a sarcophagus is exactly as visible as the
## sarcophagus.
static func _build_props(plan: FloorPlan, parent: Node2D, built: Built) -> void:
	var atlas: Texture2D = null

	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		for placement in room.definition.prop_points:
			if atlas == null:
				atlas = LitTexture.load_from(PROP_ATLAS)
			if placement.definition.lightable:
				# Candles a player can light, not a picture of unlit ones.
				var candles: LightableProp = load(LIGHTABLE_SCENE).instantiate()
				candles.name = "Candles%d" % built.lightables.size()
				candles.position = origin + placement.position
				candles.setup(placement, atlas)
				parent.add_child(candles)
				built.lightables.append(candles)
				continue
			if placement.definition.holds_loot():
				# Furniture that holds something is a container, not a picture of one.
				var crate: LootCrate = load(CRATE_SCENE).instantiate()
				crate.name = "Container%d" % built.containers.size()
				crate.source_id = built.containers.size()
				crate.position = origin + placement.position
				crate.setup(placement, atlas)
				parent.add_child(crate)
				built.containers.append(crate)
				continue
			var sprite: Sprite2D = make_prop_sprite(placement, atlas)
			sprite.name = "Prop%d" % built.props.size()
			sprite.position = origin + placement.position
			parent.add_child(sprite)
			built.props.append(sprite)


## A sprite for [param placement] with its anchor at the node's origin, and a body
## for its footprint if it has one. Positioned by the caller.
static func make_prop_sprite(placement: PropPlacement, atlas: Texture2D) -> Sprite2D:
	var kind: StringName = placement.definition.id
	var region: Rect2i = PropPainter.region_of(kind)

	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = atlas
	sprite.region_enabled = true
	sprite.region_rect = Rect2(region)
	sprite.centered = false
	# Bottom centre on the origin, so the sprite sorts by where it stands.
	sprite.offset = Vector2(-float(region.size.x) * 0.5, -float(region.size.y))
	sprite.flip_h = placement.flip

	var footprint: Rect2 = placement.footprint()
	if not footprint.has_area():
		sprite.z_index = FloorTiles.LYING_Z
	else:
		var body: StaticBody2D = StaticBody2D.new()
		body.name = "Footprint"
		body.collision_layer = WallGeometry.WORLD_LAYER
		body.collision_mask = 0
		_add_box(body, Rect2(footprint.position - placement.position, footprint.size))
		sprite.add_child(body)
	return sprite


static func _add_box(body: StaticBody2D, rect: Rect2) -> void:
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = rect.size
	var collider: CollisionShape2D = CollisionShape2D.new()
	collider.shape = shape
	collider.position = rect.get_center()
	body.add_child(collider)


static func _build_doors(
	plan: FloorPlan, config: FloorConfig, parent: Node2D, built: Built
) -> void:
	var scene: PackedScene = load(DOOR_SCENE)

	for index in plan.doors.size():
		var opening: FloorPlan.Doorway = plan.doors[index]
		var room: FloorPlan.PlacedRoom = plan.rooms[opening.room_a]

		var door: Door = scene.instantiate()
		door.name = "Door%d" % index
		door.panel = RoomGeometry.door_panel(
			opening.side_from_a, config.wall_thickness, config.door_width
		)
		door.side = opening.side_from_a
		door.locked = opening.locked
		door.key_id = opening.key_id
		door.prompt = "Unlock" if opening.locked else "Open"
		# Doors start shut. A floor of open doorways would give away its shape
		# the moment a torch reached any of them.
		door.closed = true
		door.position = (
			plan.cell_origin(room.cell)
			+ RoomGeometry.door_offset(opening.side_from_a, plan.cell_size)
		)
		parent.add_child(door)
		built.doors.append(door)


## Lights whatever [param room]'s plan says is burning in it: its braziers, and the
## sconces on its walls.
##
## Sconces go in the same list. Everything downstream, from occlusion to a creature
## noticing it is standing in light, treats them as what they are.
##
## A room can burn in its own colour. The alchemy lab is lit by its vats, and its
## light is green; a template that sets no colour keeps the torch's warm orange.
static func build_lights(
	room: FloorPlan.PlacedRoom, config: FloorConfig, parent: Node2D
) -> Array[Torch]:
	var lights: Array[Torch] = []
	var colour: Color = room.definition.light_colour

	for position in room.lights:
		var torch: Torch = load(TORCH_SCENE).instantiate()
		torch.radius = config.light_radius
		# A room's light stands in a brazier. The carried torch uses the same scene
		# and is drawn by whoever carries it, so it leaves this empty.
		torch.fixture = &"brazier"
		if colour.a > 0.0:
			torch.colour = colour
		torch.add_to_group("torch")
		torch.position = position
		parent.add_child(torch)
		lights.append(torch)

	for position in room.sconces:
		var sconce: WallSconce = load(SCONCE_SCENE).instantiate()
		sconce.radius = config.sconce_radius
		if colour.a > 0.0:
			sconce.colour = colour
		sconce.add_to_group("torch")
		sconce.position = position
		parent.add_child(sconce)
		lights.append(sconce)

	return lights


## Places a creature at every validated spawn point.
##
## Selection is drawn from a stream derived from the recorded run seed, so the
## same seed always produces the same creatures in the same places. Nothing here
## may touch an unseeded random source.
static func _build_enemies(
	plan: FloorPlan, config: FloorConfig, parent: Node2D, built: Built
) -> void:
	var rng: DeterministicRng = DeterministicRng.new(plan.plan_seed).derive("enemies")
	var scene: PackedScene = load(ENEMY_SCENE)

	# The biome's own creatures; a config naming none, as a test's bare one does, is
	# peopled as the catacombs are.
	var roster: Array[EnemyDefinition] = config.creatures.duplicate()
	var weights: PackedFloat32Array = PackedFloat32Array(config.creature_weights)
	if roster.is_empty():
		weights = PackedFloat32Array(ENEMY_WEIGHTS)
		for path in ENEMY_ROSTER:
			roster.append(load(path) as EnemyDefinition)
	# Deeper is worse: health and blows scaled by the biome and how far below its first
	# floor this one is.
	var might: Vector2 = config.creature_scale(plan.depth)

	# The rest of a pack take the loot sources after every spawn's first, so a floor with
	# no packs drops exactly as it always did.
	var next_source: int = built.enemy_spawns.size()
	for index in built.enemy_spawns.size():
		var definition: EnemyDefinition = roster[rng.pick_weighted_index(weights)]
		var leader: Enemy = null
		for member in definition.pack_size:
			var enemy: Enemy = scene.instantiate()
			# The first of a pack leads it; the rest know whom to keep beside.
			enemy.pack_leader = leader
			enemy.pack_slot = member
			enemy.definition = definition
			enemy.health_scale = might.x
			enemy.damage_scale = might.y
			# Spawn order, which the plan fixes, so what a body holds is decided by
			# which body it is. Assigned before the node is ready, because the corpse
			# reads it there. A kill order would make the same seed drop differently
			# depending on how the fight went.
			enemy.loot_source_id = index if member == 0 else next_source
			if member > 0:
				next_source += 1
			enemy.position = built.enemy_spawns[index] + _pack_offset(member, definition.pack_size)
			parent.add_child(enemy)
			built.enemies.append(enemy)
			if member == 0:
				leader = enemy


## The web lines and siege ladders [param room] is written with, a pair of ends each.
static func _build_climbs(
	plan: FloorPlan, room: FloorPlan.PlacedRoom, parent: Node2D, built: Built
) -> void:
	if room.definition.climbs.is_empty():
		return
	var scene: PackedScene = load(CLIMB_SCENE)
	var origin: Vector2 = plan.cell_origin(room.cell)
	for climb in room.definition.climbs:
		var from: Vector2 = origin + Vector2(climb.x, climb.y)
		var to: Vector2 = origin + Vector2(climb.z, climb.w)
		built.climbs.append_array(
			ClimbEnd.pair(parent, scene, from, to, room.definition.climb_kind)
		)


## Every inscription on the floor, each bearing a piece of the hidden history drawn from the
## floor's seed: no two on a floor the same while there are pieces left to tell.
static func _build_inscriptions(plan: FloorPlan, parent: Node2D, built: Built) -> void:
	var points: Array[Vector2] = []
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		for point in room.definition.inscriptions:
			points.append(origin + point)
	if points.is_empty():
		return
	var book: LoreBook = LoreBook.load_default()
	if book == null or book.entries.is_empty():
		return
	var order: Array = book.entries.duplicate()
	DeterministicRng.new(plan.plan_seed).derive("lore").shuffle(order)
	var scene: PackedScene = load(INSCRIPTION_SCENE)
	for index in points.size():
		var inscription: Inscription = scene.instantiate()
		inscription.entry = order[index % order.size()]
		inscription.position = points[index]
		parent.add_child(inscription)
		built.inscriptions.append(inscription)


## The patches of gloom [param room] is written with.
static func _build_gloom(
	plan: FloorPlan, room: FloorPlan.PlacedRoom, parent: Node2D, built: Built
) -> void:
	var origin: Vector2 = plan.cell_origin(room.cell)
	for rect in room.definition.gloom_rects:
		var gloom: Gloom = Gloom.new()
		gloom.size = rect.size
		gloom.position = origin + rect.get_center()
		parent.add_child(gloom)
		built.glooms.append(gloom)


## Every rift on the floor, paired in an order drawn from the floor's seed, so where a rift
## leads is the Void's choice and the same every time the floor is built. One left over when
## there is an odd number is not opened.
static func _build_rifts(plan: FloorPlan, parent: Node2D, built: Built) -> void:
	var points: Array[Vector2] = []
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		for rift in room.definition.rifts:
			points.append(origin + rift)
	if points.size() < 2:
		return
	DeterministicRng.new(plan.plan_seed).derive("rifts").shuffle(points)
	var scene: PackedScene = load(RIFT_SCENE)
	for index in range(0, points.size() - 1, 2):
		var first: Rift = scene.instantiate()
		var second: Rift = scene.instantiate()
		first.position = points[index]
		second.position = points[index + 1]
		parent.add_child(first)
		parent.add_child(second)
		Rift.join(first, second)
		built.rifts.append(first)
		built.rifts.append(second)


## Where member [param member] of a pack of [param size] stands from the spawn point: the
## first on it, the rest in a tight ring round it, close enough to stay clear of the walls
## a spawn point is kept from.
static func _pack_offset(member: int, size: int) -> Vector2:
	if member == 0 or size <= 1:
		return Vector2.ZERO
	var turn: float = TAU * float(member - 1) / float(size - 1)
	return Vector2(cos(turn), sin(turn)) * PACK_SPREAD


## Everything a run puts on the floor. Without [param everything], as an instance builds it,
## only what the game's rules act on online: no climbs, rifts, gloom or inscriptions.
static func _build_contents(
	plan: FloorPlan, config: FloorConfig, parent: Node2D, built: Built, everything: bool = true
) -> void:
	var urn_scene: PackedScene = load(URN_SCENE)
	# The biome's own traps, chosen from a stream of the floor's seed; spike plates for a
	# biome that names none.
	var trap_scenes: Array[PackedScene] = config.traps.duplicate()
	var trap_weights: PackedFloat32Array = PackedFloat32Array(config.trap_weights)
	if trap_scenes.is_empty():
		trap_scenes.append(load(TRAP_SCENE) as PackedScene)
		trap_weights = PackedFloat32Array([1.0])
	var trap_rng: DeterministicRng = DeterministicRng.new(plan.plan_seed).derive("traps")
	if everything:
		_build_rifts(plan, parent, built)
		_build_inscriptions(plan, parent, built)

	for room in plan.rooms:
		for position in room.traps:
			var chosen: int = trap_rng.pick_weighted_index(trap_weights)
			var trap: Trap = trap_scenes[chosen].instantiate()
			trap.position = position
			parent.add_child(trap)
			built.traps.append(trap)

		built.torches.append_array(build_lights(room, config, parent))
		if everything:
			_build_climbs(plan, room, parent, built)
			_build_gloom(plan, room, parent, built)

		for position in room.containers:
			var urn: LootUrn = urn_scene.instantiate()
			# Index in placement order, which the plan fixes. Urns draw from
			# their own loot stream, so urn three and body three can never share
			# a roll however many of either a floor happens to hold.
			urn.source_id = built.urns.size()
			urn.name = "LootUrn%d" % built.urns.size()
			urn.position = position
			parent.add_child(urn)
			built.urns.append(urn)

		for pile_index in room.gold_piles.size():
			var pile: GoldPile = load(GOLD_SCENE).instantiate()
			pile.name = "GoldPile%d" % built.gold_piles.size()
			pile.setup(room.gold_amounts[pile_index])
			pile.position = room.gold_piles[pile_index]
			parent.add_child(pile)
			built.gold_piles.append(pile)

		built.enemy_spawns.append_array(room.enemy_spawns)

	_build_enemies(plan, config, parent, built)

	var extraction: ExtractionPoint = load(EXTRACTION_SCENE).instantiate()
	extraction.name = "ExtractionPoint"
	extraction.position = plan.extraction_position
	parent.add_child(extraction)
	built.extraction = extraction

	if plan.descent_index != -1:
		var descent: DescentPoint = load(DESCENT_SCENE).instantiate()
		descent.name = "DescentPoint"
		descent.position = plan.descent_position
		parent.add_child(descent)
		built.descent = descent

	for drop in plan.keys:
		var key: DungeonKey = load(KEY_SCENE).instantiate()
		# Named after the key it is, so a floor with four of them is readable in
		# the scene tree and in a test failure.
		key.name = String(drop.id).to_pascal_case()
		key.key_id = drop.id
		key.position = drop.position
		parent.add_child(key)
		built.keys.append(key)
