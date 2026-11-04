class_name InstanceThings
extends RefCounted
## The things on one floor of an instance, as players can see them (decisions 0053 and 0055): its
## doors, lamps and furniture, its urns and chests, its creatures and the eyes of those in the
## dark, the gold and keys lying about, its traps, and the ways out and down; and, as the floor is
## played, the items, gold and remains that come to lie on it. Each with where to look for it and
## what a player who sees it is told.
##
## The floor's loot sources are listed here too, in the order the service is told of them (urns,
## then chests, then bodies, then piles of gold, as offline), so a source's place in that list is
## the index the service knows it by.

## Where in a floor's numbering each kind starts.
const DOOR_IDS: int = 10_000
const LIGHT_IDS: int = 20_000
const PROP_IDS: int = 30_000
const CONTAINER_IDS: int = 40_000
const CREATURE_IDS: int = 50_000
const EYES_IDS: int = 60_000
const GOLD_IDS: int = 70_000
const KEY_IDS: int = 80_000
const TRAP_IDS: int = 90_000
const EXIT_ID: int = 100_000
const STAIRS_ID: int = 100_001
## Things that come to lie on the floor as it is played: items, gold tipped out, remains.
const LATER_IDS: int = 200_000
## How many ids a floor has. Each floor's start at its depth times this, so no two floors of an
## instance share one.
const PER_FLOOR: int = 1_000_000

## How close beneath a creature hanging from the ceiling a delver must be to make it out, as
## offline.
const HANGING_SEEN_WITHIN: float = 200.0

## How long an arrow or a bolt that stopped is kept, unseen by anybody, before it is let go, in
## milliseconds: long enough for every viewer who saw it to look again and be told it is gone.
const BOLT_KEPT_MSEC: int = 3000


## One of the floor's loot sources.
class Source:
	extends RefCounted

	## Its place in the floor's list, which is the index the service knows it by.
	var index: int = 0
	## container, creature or gold, as the service names them.
	var kind: String = ""
	## What a container draws on, by the loot table's name.
	var table: String = ""
	## Which creature a body was.
	var creature: String = ""
	## The urn, the chest, the creature or the pile of gold.
	var node: Node = null
	var thing: SightLedger.Thing = null
	## Whether somebody has opened it, or is opening it now.
	var opened: bool = false

	## What the service is told of it.
	func declaration() -> Dictionary:
		if kind == "container":
			return {"kind": kind, "table": table}
		if kind == "creature":
			return {"kind": kind, "creature": creature}
		return {"kind": kind}


## Every thing on the floor.
var things: Array[SightLedger.Thing] = []
## Each door by its id.
var doors: Dictionary = {}
## The floor's loot sources, in the service's order.
var sources: Array[Source] = []
## The source each thing is, by the thing's id.
var source_of: Dictionary = {}
## Each creature by the id of its body, and the eyes of each by the same id.
var creatures: Dictionary = {}
var eyes: Dictionary = {}
## Each key, and each trap, by its id.
var keys: Dictionary = {}
var traps: Dictionary = {}
## The way out and the way down, if the floor has one.
var exit: SightLedger.Thing = null
var stairs: SightLedger.Thing = null

## Arrows and bolts in flight, by the id of their thing, kept as Variants: one that stopped is
## freed. Decision 0070.
var bolts: Dictionary = {}

## Where this floor's ids start.
var base: int = 0
var _by_id: Dictionary = {}
var _next_later: int = LATER_IDS
## When each arrow or bolt that stopped was found stopped, by its thing's id; and the id of each by
## the bolt's instance.
var _bolts_stopped: Dictionary = {}
var _bolt_ids: Dictionary = {}


## Every thing on floor [param depth], [param built] from [param plan], standing [param offset]
## from the origin.
static func of(
	built: FloorBuilder.Built, plan: FloorPlan, depth: int = 0, offset: Vector2 = Vector2.ZERO
) -> InstanceThings:
	var listed: InstanceThings = InstanceThings.new()
	listed.base = depth * PER_FLOOR
	listed._list_doors(built)
	listed._list_lamps(built)
	listed._list_furniture(plan, offset)
	listed._list_sources(built)
	listed._list_keys(built)
	listed._list_traps(built)
	listed._list_ways(built)
	return listed


## The thing [param id], or null.
func thing(id: int) -> SightLedger.Thing:
	return _by_id.get(id, null)


## Lays something new on the floor, as it comes to lie there: an item, gold, remains. The thing.
func add(kind: StringName, at: Vector2, state: Dictionary) -> SightLedger.Thing:
	var made: SightLedger.Thing = SightLedger.Thing.new(base + _next_later, kind, true)
	_next_later += 1
	made.points = PackedVector2Array([at, at + Vector2(0.0, -12.0)])
	made.state = state.duplicate()
	made.state["x"] = at.x
	made.state["y"] = at.y
	_keep(made)
	return made


## Shows [param bolt] in flight: a passing thing, seen only while it is in sight, as a creature
## is, and told where it is and which way and how fast it flies.
func add_bolt(bolt: Bolt) -> SightLedger.Thing:
	var made: SightLedger.Thing = SightLedger.Thing.new(base + _next_later, SightLedger.BOLT, false)
	_next_later += 1
	bolts[made.id] = bolt
	_bolt_ids[bolt.get_instance_id()] = made.id
	_keep(made)
	_refresh_bolt(made.id)
	return made


## Shows [param wisp] burning: a passing thing seen by what its light lights, as a lamp is, told
## where it is and how far and in what colour it lights. Let go as an arrow is once it burns out.
func add_wisp(wisp: Wisp) -> SightLedger.Thing:
	var made: SightLedger.Thing = SightLedger.Thing.new(base + _next_later, SightLedger.WISP, false)
	_next_later += 1
	bolts[made.id] = wisp
	_bolt_ids[wisp.get_instance_id()] = made.id
	_keep(made)
	_refresh_bolt(made.id)
	return made


## Whether [param flying], an arrow, a bolt or a wisp, is shown already.
func shows_bolt(flying: Node) -> bool:
	return _bolt_ids.has(flying.get_instance_id())


## Takes [param id] off the floor for good: whoever sees where it was next is told it is gone,
## and whoever remembers it goes on remembering it until they look again.
func take(id: int) -> void:
	var gone: SightLedger.Thing = thing(id)
	if gone != null:
		gone.state = {"x": gone.state.get("x", 0.0), "y": gone.state.get("y", 0.0), "gone": true}


## Reads again everything that changes by itself: doors, creatures and their eyes, and traps.
func refresh() -> void:
	for id: int in doors.keys():
		var door: Door = doors[id]
		var shown: SightLedger.Thing = _by_id[id]
		shown.state["closed"] = door.closed
		shown.state["locked"] = door.locked
	for id: int in creatures.keys():
		_refresh_creature(id)
	for id: int in traps.keys():
		var trap: Trap = traps[id]
		if is_instance_valid(trap):
			(_by_id[id] as SightLedger.Thing).state["armed"] = trap.is_armed()
	for id: int in bolts.keys():
		_refresh_bolt(id)


## Where the arrow or bolt [param id] is now; or, once it has stopped, nowhere anybody can see,
## so whoever saw it is told it is gone, and in a while it is let go.
func _refresh_bolt(id: int) -> void:
	var shown: SightLedger.Thing = _by_id[id]
	var flying: Variant = bolts[id]
	if is_instance_valid(flying) and (flying as Node) is Wisp:
		var wisp: Wisp = flying as Wisp
		if not wisp.is_queued_for_deletion() and wisp.light != null:
			var lit: LightSource = wisp.light.get_light_source()
			shown.light = lit
			shown.points = PackedVector2Array([wisp.global_position])
			shown.state = {
				"x": wisp.global_position.x,
				"y": wisp.global_position.y,
				"r": wisp.light.radius,
				"c": wisp.light.colour,
			}
			return
	elif is_instance_valid(flying) and not (flying as Bolt).is_queued_for_deletion():
		var bolt: Bolt = flying as Bolt
		var at: Vector2 = bolt.global_position
		shown.points = PackedVector2Array([at])
		shown.state = {
			"x": at.x,
			"y": at.y,
			"dx": bolt.direction.x,
			"dy": bolt.direction.y,
			"v": bolt.speed,
			"look": String(bolt.look),
		}
		return
	shown.points = PackedVector2Array()
	shown.light = null
	var now: int = Time.get_ticks_msec()
	if not _bolts_stopped.has(id):
		_bolts_stopped[id] = now
	elif now - int(_bolts_stopped[id]) > BOLT_KEPT_MSEC:
		things.erase(shown)
		_by_id.erase(id)
		bolts.erase(id)
		_bolts_stopped.erase(id)
		for instance: int in _bolt_ids.keys():
			if _bolt_ids[instance] == id:
				_bolt_ids.erase(instance)


func _refresh_creature(id: int) -> void:
	var creature: Enemy = creatures[id]
	var body: SightLedger.Thing = _by_id[id]
	var glint: SightLedger.Thing = eyes[id]
	if not is_instance_valid(creature):
		return
	var at: Vector2 = creature.global_position
	var tall: float = creature.definition.silhouette_height
	body.points = PackedVector2Array(
		[at, at + Vector2(0.0, -tall * 0.5), at + Vector2(0.0, -tall * 0.9)]
	)
	if creature.state == Enemy.State.DEAD:
		# A body now, remembered where it fell.
		body.lasting = true
		body.near = 0.0
		glint.alert = false
		var source: Source = source_of.get(id, null)
		body.state = {
			"x": at.x,
			"y": at.y,
			"d": String(creature.definition.id),
			"dead": true,
			"searched": source != null and source.opened,
		}
		return
	body.near = (HANGING_SEEN_WITHIN if creature.is_hanging() else creature.definition.seen_within)
	var facing: Vector2 = creature.get_facing_vector()
	body.state = {
		"x": at.x,
		"y": at.y,
		"vx": creature.velocity.x,
		"vy": creature.velocity.y,
		"fx": facing.x,
		"fy": facing.y,
		"st": int(creature.state),
		"d": String(creature.definition.id),
		"h": creature.get_combatant().get_health().get_ratio(),
		"sw": creature.swing_timing,
		"atk": _which_attack(creature),
		"lift": creature.lift,
		"dormant": creature.dormant,
	}
	glint.alert = creature.get_perception().is_alert()
	glint.points = PackedVector2Array([at + Vector2(0.0, -tall * 0.8)])
	glint.state = {"x": at.x, "y": at.y - tall * 0.8, "c": creature.definition.eye_colour}


## Which blow a creature is striking: none, its main one, or its close one.
static func _which_attack(creature: Enemy) -> int:
	var blow: AttackDefinition = creature.current_attack
	if blow == null:
		return 0
	return 2 if blow == creature.definition.close_attack else 1


func _keep(made: SightLedger.Thing) -> void:
	things.append(made)
	_by_id[made.id] = made


func _list_doors(built: FloorBuilder.Built) -> void:
	for index in built.doors.size():
		var door: Door = built.doors[index]
		var made: SightLedger.Thing = SightLedger.Thing.new(
			base + DOOR_IDS + index, SightLedger.DOOR, true
		)
		made.points = door_points(door)
		made.state = {
			"x": door.global_position.x,
			"y": door.global_position.y,
			"side": door.side,
			"panel": door.panel,
			"closed": door.closed,
			"locked": door.locked,
		}
		doors[made.id] = door
		_keep(made)


func _list_lamps(built: FloorBuilder.Built) -> void:
	for index in built.torches.size():
		var lamp: Torch = built.torches[index]
		var made: SightLedger.Thing = SightLedger.Thing.new(
			base + LIGHT_IDS + index, SightLedger.LIGHT, true
		)
		made.light = lamp.get_light_source()
		made.state = {
			"x": lamp.global_position.x,
			"y": lamp.global_position.y,
			"r": lamp.radius,
			"c": lamp.colour,
			"e": lamp.energy,
			"sconce": lamp is WallSconce,
			"lit": lamp.lit,
		}
		_keep(made)


## The furniture that holds nothing: a chest is listed with the floor's sources instead.
func _list_furniture(plan: FloorPlan, offset: Vector2) -> void:
	var index: int = 0
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell) + offset
		for placement in room.definition.prop_points:
			if placement.definition.holds_loot():
				continue
			var made: SightLedger.Thing = SightLedger.Thing.new(
				base + PROP_IDS + index, SightLedger.PROP, true
			)
			var at: Vector2 = origin + placement.position
			made.points = PackedVector2Array([at, at + Vector2(0.0, -12.0)])
			var footprint: Rect2 = placement.footprint()
			if footprint.has_area():
				var area: Rect2 = Rect2(origin + footprint.position, footprint.size).grow(-4.0)
				made.points.append_array([area.position, area.end, area.get_center()])
			made.state = {
				"prop": String(placement.definition.id),
				"x": at.x,
				"y": at.y,
				"flip": placement.flip,
			}
			_keep(made)
			index += 1


## Urns, then chests, then bodies, then piles of gold: the order the service is told of them.
func _list_sources(built: FloorBuilder.Built) -> void:
	var containers: Array[LootSource] = []
	containers.append_array(built.urns)
	containers.append_array(built.containers)
	for index in containers.size():
		var holder: LootSource = containers[index]
		var made: SightLedger.Thing = SightLedger.Thing.new(
			base + CONTAINER_IDS + index, SightLedger.CONTAINER, true
		)
		var at: Vector2 = holder.global_position
		made.points = PackedVector2Array([at, at + Vector2(0.0, -16.0)])
		made.state = {"x": at.x, "y": at.y, "kind": "urn", "searched": false}
		var crate: LootCrate = holder as LootCrate
		if crate != null:
			made.state["kind"] = "crate"
			made.state["prop"] = String(crate.definition.id)
			made.state["flip"] = crate.get_flip()
			made.points.append(at + Vector2(0.0, -32.0))
		_keep(made)
		_add_source("container", made, holder, _table_name(holder.loot_table), "")
	for index in built.enemies.size():
		var creature: Enemy = built.enemies[index]
		var body: SightLedger.Thing = SightLedger.Thing.new(
			base + CREATURE_IDS + index, SightLedger.CREATURE, false
		)
		var glint: SightLedger.Thing = SightLedger.Thing.new(
			base + EYES_IDS + index, SightLedger.EYES, false
		)
		glint.of = body
		creatures[body.id] = creature
		eyes[body.id] = glint
		_keep(body)
		_keep(glint)
		_refresh_creature(body.id)
		_add_source("creature", body, creature, "", String(creature.definition.id))
	for index in built.gold_piles.size():
		var pile: GoldPile = built.gold_piles[index]
		var made: SightLedger.Thing = SightLedger.Thing.new(
			base + GOLD_IDS + index, SightLedger.GOLD, true
		)
		var at: Vector2 = pile.global_position
		made.points = PackedVector2Array([at, at + Vector2(0.0, -8.0)])
		made.state = {"x": at.x, "y": at.y}
		_keep(made)
		_add_source("gold", made, pile, "", "")


func _add_source(
	kind: String, made: SightLedger.Thing, node: Node, table: String, creature: String
) -> void:
	var source: Source = Source.new()
	source.index = sources.size()
	source.kind = kind
	source.table = table
	source.creature = creature
	source.node = node
	source.thing = made
	sources.append(source)
	source_of[made.id] = source


func _list_keys(built: FloorBuilder.Built) -> void:
	for index in built.keys.size():
		var key: DungeonKey = built.keys[index]
		var made: SightLedger.Thing = SightLedger.Thing.new(
			base + KEY_IDS + index, SightLedger.KEY, true
		)
		var at: Vector2 = key.global_position
		made.points = PackedVector2Array([at, at + Vector2(0.0, -8.0)])
		made.state = {"x": at.x, "y": at.y, "key": String(key.key_id)}
		keys[made.id] = key
		_keep(made)


func _list_traps(built: FloorBuilder.Built) -> void:
	for index in built.traps.size():
		var trap: Trap = built.traps[index]
		var made: SightLedger.Thing = SightLedger.Thing.new(
			base + TRAP_IDS + index, SightLedger.TRAP, true
		)
		var at: Vector2 = trap.global_position
		made.points = PackedVector2Array([at, at + Vector2(0.0, -8.0)])
		made.state = {
			"x": at.x,
			"y": at.y,
			"scene": trap.scene_file_path.get_file().get_basename(),
			"armed": trap.is_armed(),
		}
		traps[made.id] = trap
		_keep(made)


func _list_ways(built: FloorBuilder.Built) -> void:
	if built.extraction != null:
		exit = SightLedger.Thing.new(base + EXIT_ID, SightLedger.EXIT, true)
		var at: Vector2 = built.extraction.global_position
		exit.points = PackedVector2Array([at, at + Vector2(0.0, -48.0), at + Vector2(0.0, -96.0)])
		exit.state = {"x": at.x, "y": at.y, "open": built.extraction.open}
		_keep(exit)
	if built.descent != null:
		stairs = SightLedger.Thing.new(base + STAIRS_ID, SightLedger.STAIRS, true)
		var down: Vector2 = built.descent.global_position
		stairs.points = PackedVector2Array([down, down + Vector2(0.0, -16.0)])
		stairs.state = {"x": down.x, "y": down.y}
		_keep(stairs)


static func _table_name(table: LootTable) -> String:
	return "" if table == null else table.resource_path.get_file().get_basename()


## Where a door is looked for: just outside each face, along it. Shut, the panel is solid, and
## nothing inside a solid is ever in sight.
static func door_points(door: Door) -> PackedVector2Array:
	var leaf: Rect2 = Rect2(door.global_position + door.panel.position, door.panel.size)
	var points: PackedVector2Array = PackedVector2Array()
	var across: bool = leaf.size.x > leaf.size.y
	for share: float in [0.2, 0.5, 0.8]:
		if across:
			var x: float = leaf.position.x + leaf.size.x * share
			points.append_array([Vector2(x, leaf.position.y - 2.0), Vector2(x, leaf.end.y + 2.0)])
		else:
			var y: float = leaf.position.y + leaf.size.y * share
			points.append_array([Vector2(leaf.position.x - 2.0, y), Vector2(leaf.end.x + 2.0, y)])
	return points
