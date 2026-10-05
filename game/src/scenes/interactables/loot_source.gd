class_name LootSource
extends Interactable
## Anything that can be searched once for what it holds.
##
## Corpses and urns are the same act with different fiction, so they are the same
## code: roll a table, scatter the result on the floor, and be visibly spent
## afterwards. The design bible has rival parties reading a floor by its corpses
## and the loot left behind them, which only works if a searched thing stays
## there saying it was searched.
##
## Loot is scattered as [GroundItem] nodes rather than handed over, so a full bag
## cannot silently swallow a drop and every pick up goes through one refusal path.
##
## Determinism: the stream is derived from the recorded run seed, the floor
## number, this source's [member source_id] and its [member loot_kind]. None of
## those is a kill order or a node path, so searching the same floor's bodies in
## any order gives the same drops, and body seven never shares a roll with urn
## seven.

## Emitted the first time this is searched, with whatever it gave up.
signal looted(actor: Node, dropped: Array[ItemInstance])

const GROUND_ITEM_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const GOLD_SCENE: String = "res://src/scenes/items/gold_pile.tscn"

## How far dropped items are spread from the source, in pixels.
const SCATTER_RADIUS: float = 32.0

## What this holds. Null means it was always empty, which is a legitimate result
## rather than an error: an empty body is information too.
@export var loot_table: LootTable

## Prompt shown once this has been searched.
@export var searched_prompt: String = "Searched"

## Which family of searchable this is, so body three and urn three cannot draw
## the same roll from the same floor.
@export var loot_kind: StringName = &"body"

## Stable index assigned when the floor was built. Never a kill order.
var source_id: int = 0

## Which of the floor's declared sources this is, when the server decides what it holds; -1
## offline, where it rolls its own. See decision 0036.
var server_index: int = -1

## The floor's treasure hidden here, offline: placed by [TreasureTable] when the floor was built,
## and given up with whatever this source rolls. Online the server places it. Decision 0042.
var treasure: Array[ItemInstance] = []

var _searched: bool = false


## Whether this has already been searched.
func is_searched() -> bool:
	return _searched


func can_interact(actor: Node) -> bool:
	return not _searched and super.can_interact(actor)


func _on_interact(actor: Node) -> void:
	_searched = true
	prompt = searched_prompt
	if server_index >= 0 and Online.is_online():
		_open_from_server(actor)
		return

	var dropped: Array[ItemInstance] = roll_loot()
	var gold: int = roll_gold()
	_finish_search(actor, dropped, gold)


## What the server says this source held, scattered as if rolled here. Nothing is shown until
## it answers, so nothing can be shown that it did not make.
func _open_from_server(actor: Node) -> void:
	var answer: Dictionary = await Online.claim(server_index)
	if not is_inside_tree():
		return
	if not bool(answer.get("ok", false)):
		_searched = false
		prompt = get_prompt(actor)
		if actor != null and actor.has_method("tell"):
			actor.call("tell", "The vault did not answer. Try again.")
		return
	var dropped: Array[ItemInstance] = []
	dropped.assign(answer.get("items", []))
	_finish_search(actor, dropped, int(answer.get("gold", 0)))


func _finish_search(actor: Node, dropped: Array[ItemInstance], gold: int) -> void:
	_scatter(dropped, gold)
	# Loot shows itself by landing on the floor. Nothing does not, so it is said,
	# or an empty search reads as a key press that did nothing.
	if dropped.is_empty() and gold <= 0 and actor != null and actor.has_method("tell"):
		actor.call("tell", "Nothing of use.")

	(
		Log
		. info(
			"LootSource",
			"%s searched and gave up %d item(s)" % [name, dropped.size()],
		)
	)
	looted.emit(actor, dropped)


## What this source holds: its items, any reagent, and whatever of the floor's treasure lies here.
## Deterministic, and safe to call without searching. Each part has its own stream, so a reagent
## never changes which items a source held.
func roll_loot() -> Array[ItemInstance]:
	var stream: DeterministicRng = RunState.rng_for_floor("loot").derive(String(loot_kind))
	var depth: int = RunState.floor_number
	var dropped: Array[ItemInstance] = LootRoller.roll_for_source(
		loot_table, depth, source_id, stream
	)
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	if catalogue != null and loot_table != null:
		var table_name: StringName = StringName(loot_table.resource_path.get_file().get_basename())
		dropped.append_array(
			LootRoller.reagents_for_source(
				loot_table, table_name, catalogue.reagents(), depth, source_id, stream
			)
		)
	dropped.append_array(treasure)
	return dropped


## How much gold this source holds. Deterministic, from a stream of its own, so the
## coins never change what items it held.
func roll_gold() -> int:
	var stream: DeterministicRng = RunState.rng_for_floor("loot").derive(String(loot_kind))
	return LootRoller.gold_for_source(loot_table, RunState.floor_number, source_id, stream)


## Lays [param items] out around the source, and [param gold] with them when there
## is any.
##
## A fixed ring rather than a random scatter: the arrangement carries no
## information and spending randomness on it would make the loot itself depend
## on how many pieces happened to drop.
func _scatter(items: Array[ItemInstance], gold: int = 0) -> void:
	var scene: PackedScene = load(GROUND_ITEM_SCENE)
	var host: Node = _loot_host()
	if host == null:
		return

	var total: int = items.size() + (1 if gold > 0 else 0)
	for index in items.size():
		var ground: GroundItem = scene.instantiate()
		ground.name = "%s_Drop%d" % [name, index]
		ground.setup(items[index])
		host.add_child(ground)
		ground.global_position = _clear_ground(_offset(index, total))

	if gold > 0:
		var pile: GoldPile = load(GOLD_SCENE).instantiate()
		pile.name = "%s_Gold" % name
		pile.setup(gold)
		host.add_child(pile)
		pile.global_position = _clear_ground(_offset(items.size(), total))


## The nearest open floor to [param offset] from this source.
##
## The ring is fixed, so a body that dies with its back to a wall, or at the edge
## of a chasm, would otherwise put its loot inside the stone or down the pit. The
## ring is pulled in until the point is clear, and if nothing is, the drop lands on
## the source itself, where it can at least be reached.
func _clear_ground(offset: Vector2) -> Vector2:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	query.collision_mask = WallGeometry.WORLD_LAYER

	for step in [1.0, 0.6, 0.3]:
		query.position = global_position + offset * step
		if space.intersect_point(query, 1).is_empty():
			return query.position
	return global_position


## Where dropped items are parented.
##
## The floor rather than the thing the loot came out of. A corpse is a node
## inside its creature's scene, and parenting drops to it would mean clearing a
## body away later took its loot with it. Resolved through [member Node.owner],
## which is the creature for a corpse and null for an urn that is its own scene.
func _loot_host() -> Node:
	var scene_root: Node = self if owner == null else owner
	return scene_root.get_parent()


## Where the [param index]th of [param total] drops lands, relative to the source.
##
## A ring even for a single item, so a drop is never hidden underneath the urn or
## the body it came out of. Loot that cannot be seen might as well not have
## dropped.
func _offset(index: int, total: int) -> Vector2:
	return Vector2.RIGHT.rotated(TAU * float(index) / float(maxi(1, total))) * SCATTER_RADIUS
