class_name SeenThings
extends Node2D
## Everything a player's machine has been shown online, as the floor's own nodes (decisions 0053
## and 0055).
##
## Each thing the instance server says is in sight becomes what it is offline: a [Door], a
## brazier or a [WallSconce], a piece of furniture, an urn or a chest, gold, an item or a key on
## the floor, a trap, the gate out, the stairs down, a creature, another player, what a fallen
## delver left. So it blocks the player's own predicted steps, casts its light into their darkness
## and is drawn by the 3D view exactly as it would be offline, with nothing written twice.
## Lasting things stay once shown, as remembered, until they are seen gone; passing things go when
## the server says they are out of sight.
##
## Nothing shown here acts: a trap here never springs and an urn here is never searched by this
## machine. The player asks the server to use what they were shown, and the server decides.
##
## The server's words are read with care: a value of the wrong type is ignored rather than
## trusted, and nothing is ever loaded but the game's own furniture, traps, items and creatures by
## a plain name.

const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SCONCE_SCENE: String = "res://src/scenes/vision/wall_sconce.tscn"
const URN_SCENE: String = "res://src/scenes/interactables/loot_urn.tscn"
const CRATE_SCENE: String = "res://src/scenes/interactables/loot_crate.tscn"
const GOLD_SCENE: String = "res://src/scenes/items/gold_pile.tscn"
const ITEM_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const KEY_SCENE: String = "res://src/scenes/interactables/dungeon_key.tscn"
const EXIT_SCENE: String = "res://src/scenes/interactables/extraction_point.tscn"
const STAIRS_SCENE: String = "res://src/scenes/interactables/descent_point.tscn"
const PROPS: String = "res://src/resources/props/%s.tres"
const TRAPS: String = "res://src/scenes/interactables/%s.tscn"

## A name the server gives for something of the game's own: plain, short, and nothing else.
const PLAIN_NAME: String = "^[a-z0-9_]{1,40}$"

## What a bolt in flight may be drawn as: a bolt or an arrow, an ember, a hex, a lance of light.
const BOLT_LOOKS: Array[String] = ["bolt", "ember", "curse", "lance", "spark"]

## Each thing shown, by its id in the feed.
var _things: Dictionary = {}
## The kind of each, by id.
var _kinds: Dictionary = {}
var _atlas: Texture2D = null
var _plain: RegEx = RegEx.create_from_string(PLAIN_NAME)


## Things seen for the first time, or seen again: [code]{"id", "kind", "state"}[/code] each.
func appear(entries: Array) -> void:
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		var id: int = int((entry as Dictionary).get("id", 0))
		var kind: StringName = StringName(str((entry as Dictionary).get("kind", "")))
		var state: Dictionary = _state_of(entry)
		if _things.has(id):
			_change(id, state, NetworkTime.tick)
			continue
		if state.get("gone", false):
			continue
		var made: Node2D = _make(kind, state)
		if made == null:
			continue
		made.name = "%s%d" % [String(kind).capitalize(), id]
		add_child(made)
		_things[id] = made
		_kinds[id] = kind
		_change(id, state, NetworkTime.tick)


## Lasting things seen changed.
func change(entries: Array) -> void:
	for entry: Variant in entries:
		if entry is Dictionary:
			_change(int((entry as Dictionary).get("id", 0)), _state_of(entry), NetworkTime.tick)


## Where moving things in sight are, as of network tick [param tick].
func move(tick: int, entries: Array) -> void:
	for entry: Variant in entries:
		if entry is Dictionary:
			_change(int((entry as Dictionary).get("id", 0)), _state_of(entry), tick)


## Moving things no longer in sight.
func vanish(ids: PackedInt32Array) -> void:
	for id in ids:
		_forget(id)


## Forgets everything shown, as on going down a floor.
func clear() -> void:
	for id: int in _things.keys():
		_forget(id)


## How many things are shown now.
func count() -> int:
	return _things.size()


## The thing shown as [param id], or null.
func get_thing(id: int) -> Node2D:
	return _things.get(id, null)


## Everything shown now, by id.
func shown() -> Dictionary:
	return _things.duplicate()


## The kind of the thing shown as [param id].
func kind_of(id: int) -> StringName:
	return _kinds.get(id, &"")


## The other players shown now.
func delvers() -> Array[RemoteDelver]:
	var found: Array[RemoteDelver] = []
	for id: int in _things.keys():
		if _kinds[id] == SightLedger.DELVER:
			found.append(_things[id] as RemoteDelver)
	return found


## The id [param thing] was shown by, or -1.
func id_of(thing: Node2D) -> int:
	for id: int in _things.keys():
		if _things[id] == thing:
			return id
	return -1


## The doors shown, by id.
func doors() -> Dictionary:
	var found: Dictionary = {}
	for id: int in _things.keys():
		if _kinds[id] == SightLedger.DOOR:
			found[id] = _things[id]
	return found


## Everything shown that the player could use now, by id: doors, what can be searched, what can
## be picked up, and the ways out and down.
func usable() -> Dictionary:
	var found: Dictionary = {}
	for id: int in _things.keys():
		var thing: Node2D = _things[id]
		match _kinds[id]:
			SightLedger.DOOR, SightLedger.ITEM, SightLedger.GOLD, SightLedger.KEY:
				found[id] = thing
			SightLedger.EXIT, SightLedger.STAIRS:
				found[id] = thing
			SightLedger.CONTAINER:
				if not (thing as LootSource).is_searched():
					found[id] = thing
			SightLedger.CREATURE:
				if (thing as RemoteCreature).can_be_searched():
					found[id] = thing
			SightLedger.REMAINS:
				if not (thing as RemoteRemains).searched:
					found[id] = thing
	return found


func _forget(id: int) -> void:
	var thing: Node2D = _things.get(id, null)
	if thing != null:
		thing.queue_free()
	_things.erase(id)
	_kinds.erase(id)


func _make(kind: StringName, state: Dictionary) -> Node2D:
	var made: Node2D = null
	match kind:
		SightLedger.DELVER:
			made = RemoteDelver.new()
		SightLedger.CREATURE:
			# What it is, known before it comes in: the 3D view reads its look as it enters.
			var creature: RemoteCreature = RemoteCreature.new()
			creature.definition = RemoteCreature.definition_of(str(state.get("d", "")))
			made = _placed(creature, state)
		SightLedger.EYES:
			made = RemoteEyes.new()
		SightLedger.REMAINS:
			made = _placed(RemoteRemains.new(), state)
		SightLedger.GLOW:
			var glow: Torch = (load(TORCH_SCENE) as PackedScene).instantiate()
			# Only the light: whoever carries it is drawn holding it, if they are in sight at all.
			glow.fixture = &""
			glow.carried_icon = &""
			glow.carried_flame = &""
			made = glow
		SightLedger.DOOR:
			made = _make_door(state)
		SightLedger.LIGHT:
			var sconce: bool = bool(state.get("sconce", false))
			var lamp: Torch = (
				(load(SCONCE_SCENE if sconce else TORCH_SCENE) as PackedScene).instantiate()
			)
			if not sconce:
				lamp.fixture = &"brazier"
			lamp.position = _position_of(state)
			made = lamp
		SightLedger.PROP:
			made = _make_prop(state)
		SightLedger.BOLT:
			made = _make_bolt(state)
		SightLedger.WISP:
			made = _make_wisp(state)
		_:
			made = _make_loot(kind, state)
	return made


## An arrow or a bolt in flight, as the server sees it fly: one that only shows, flying on between
## the server's words about it, striking nothing and stopping nowhere. Decision 0070.
func _make_bolt(state: Dictionary) -> Node2D:
	var bolt: Bolt = (load(Bolt.SCENE) as PackedScene).instantiate()
	bolt.inert = true
	var look: String = str(state.get("look", "bolt"))
	bolt.look = StringName(look if BOLT_LOOKS.has(look) else "bolt")
	_aim_bolt(bolt, state)
	bolt.monitoring = false
	return _placed(bolt, state)


## A wisp of light a spell threw, burning where the server says until it says it is gone: its
## light, and its orb. Decision 0071.
func _make_wisp(state: Dictionary) -> Node2D:
	var wisp: Wisp = Wisp.new()
	wisp.seconds_left = INF
	_placed(wisp, state)
	var radius: Variant = state.get("r", 200.0)
	var reach: float = (
		clampf(float(radius), 8.0, 800.0) if (radius is float or radius is int) else 200.0
	)
	var colour: Variant = state.get("c")
	wisp.light = FireLight.kindle(
		wisp, reach, colour if colour is Color else Color(0.72, 0.86, 1.0)
	)
	return wisp


## Which way, and how fast, [param bolt] flies, as [param state] says, within reason.
static func _aim_bolt(bolt: Bolt, state: Dictionary) -> void:
	var dx: Variant = state.get("dx", 1.0)
	var dy: Variant = state.get("dy", 0.0)
	if (dx is float or dx is int) and (dy is float or dy is int):
		var towards: Vector2 = Vector2(float(dx), float(dy))
		if towards.is_finite() and towards.length() > 0.5:
			bolt.direction = towards.normalized()
	var fast: Variant = state.get("v", 0.0)
	bolt.speed = clampf(float(fast), 0.0, 4000.0) if (fast is float or fast is int) else 0.0


func _make_door(state: Dictionary) -> Door:
	var door: Door = (load(DOOR_SCENE) as PackedScene).instantiate()
	var panel: Variant = state.get("panel")
	if panel is Rect2:
		door.panel = panel
	door.side = int(state.get("side", door.side))
	door.position = _position_of(state)
	return door


## What lies on the floor or stands in it to be used: an urn, a chest, gold, an item, a key, a
## trap, the gate, the stairs. Every one inert here.
func _make_loot(kind: StringName, state: Dictionary) -> Node2D:
	var made: Node2D = null
	match kind:
		SightLedger.CONTAINER:
			made = _make_container(state)
		SightLedger.GOLD:
			var pile: GoldPile = (load(GOLD_SCENE) as PackedScene).instantiate()
			# How much, the server alone knows until it is taken, as offline online.
			pile.amount_hidden = true
			pile.setup(1)
			made = pile
		SightLedger.ITEM:
			made = _make_item(state)
		SightLedger.KEY:
			made = (load(KEY_SCENE) as PackedScene).instantiate()
		SightLedger.EXIT:
			made = (load(EXIT_SCENE) as PackedScene).instantiate()
		SightLedger.STAIRS:
			made = (load(STAIRS_SCENE) as PackedScene).instantiate()
		SightLedger.TRAP:
			made = _make_trap(state)
	if made == null:
		return null
	_still(made)
	return _placed(made, state)


func _make_container(state: Dictionary) -> Node2D:
	if str(state.get("kind", "")) != "crate":
		return (load(URN_SCENE) as PackedScene).instantiate()
	var definition: PropDefinition = _prop_named(state.get("prop", ""))
	if definition == null:
		return null
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = definition
	placement.position = _position_of(state)
	placement.flip = bool(state.get("flip", false))
	var crate: LootCrate = (load(CRATE_SCENE) as PackedScene).instantiate()
	crate.position = placement.position
	crate.setup(placement, _prop_atlas())
	return crate


func _make_item(state: Dictionary) -> Node2D:
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var named: String = str(state.get("def", ""))
	if catalogue == null or not _plain.search(named):
		return null
	var definition: ItemDefinition = catalogue.find_definition(StringName(named))
	if definition == null:
		return null
	var shown: ItemInstance = ItemInstance.new(definition)
	shown.rarity = clampi(
		int(state.get("rarity", ItemRarity.Tier.COMMON)),
		ItemRarity.Tier.WORN,
		ItemRarity.Tier.NAMED_UNIQUE
	)
	_count_arrows(shown, state)
	var ground: GroundItem = (load(ITEM_SCENE) as PackedScene).instantiate()
	ground.setup(shown)
	return ground


## How many arrows a bundle lying there holds, as the server says: within its stack.
static func _count_arrows(shown: ItemInstance, state: Dictionary) -> void:
	var ammo: AmmoItem = shown.definition as AmmoItem
	var count: Variant = state.get("n", null)
	if ammo != null and (count is int or count is float):
		shown.charges_remaining = clampi(int(count), 1, ammo.stack)


func _make_trap(state: Dictionary) -> Node2D:
	var named: String = str(state.get("scene", ""))
	if not _plain.search(named) or not ResourceLoader.exists(TRAPS % named):
		return null
	var trap: Trap = (load(TRAPS % named) as PackedScene).instantiate() as Trap
	return trap


## Makes [param made] something that only shows: no trap of it springs, nothing reaches it.
static func _still(made: Node2D) -> void:
	var area: Area2D = made as Area2D
	if area != null:
		area.monitoring = false


func _make_prop(state: Dictionary) -> Node2D:
	var definition: PropDefinition = _prop_named(state.get("prop", ""))
	if definition == null:
		return null
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = definition
	placement.position = _position_of(state)
	placement.flip = bool(state.get("flip", false))
	var sprite: Sprite2D = FloorBuilder.make_prop_sprite(placement, _prop_atlas())
	sprite.position = placement.position
	return sprite


## The game's own furniture called [param id], or null: a plain name and nothing else, so no word
## from the server loads anything but furniture.
func _prop_named(id: Variant) -> PropDefinition:
	var named: String = str(id)
	if not _plain.search(named) or not ResourceLoader.exists(PROPS % named):
		return null
	return load(PROPS % named) as PropDefinition


func _prop_atlas() -> Texture2D:
	if _atlas == null:
		_atlas = LitTexture.load_from(FloorBuilder.PROP_ATLAS)
	return _atlas


func _placed(made: Node2D, state: Dictionary) -> Node2D:
	made.position = _position_of(state, made.position)
	return made


func _change(id: int, state: Dictionary, tick: int) -> void:
	var thing: Node2D = _things.get(id, null)
	if thing == null:
		return
	if state.get("gone", false):
		_forget(id)
		return
	if thing is RemoteDelver:
		(thing as RemoteDelver).take(tick, state)
	elif thing is RemoteCreature:
		(thing as RemoteCreature).take(tick, state)
	elif thing is RemoteEyes:
		(thing as RemoteEyes).take(state)
	elif thing is RemoteRemains:
		(thing as RemoteRemains).take(state)
	elif thing is Door:
		var door: Door = thing
		door.locked = bool(state.get("locked", door.locked))
		door.closed = bool(state.get("closed", door.closed))
	elif thing is Torch:
		_change_light(thing as Torch, state)
	elif thing is LootSource and state.get("searched", false):
		(thing as LootSource).mark_searched()
	elif thing is Trap:
		(thing as Trap).show_armed(bool(state.get("armed", true)))
	elif thing is Bolt:
		thing.position = _position_of(state, thing.position)
		_aim_bolt(thing as Bolt, state)
	elif thing is Wisp:
		thing.position = _position_of(state, thing.position)
	elif thing is GroundItem and (thing as GroundItem).get_item() != null:
		var ground: GroundItem = thing
		_count_arrows(ground.get_item(), state)
		ground.setup(ground.get_item())


func _change_light(light: Torch, state: Dictionary) -> void:
	light.position = _position_of(state, light.position)
	light.radius = clampf(float(state.get("r", light.radius)), 8.0, 800.0)
	var colour: Variant = state.get("c")
	if colour is Color:
		light.colour = colour
	light.energy = clampf(float(state.get("e", light.energy)), 0.0, 4.0)
	light.lit = bool(state.get("lit", true))


static func _state_of(entry: Variant) -> Dictionary:
	var state: Variant = (entry as Dictionary).get("state", {})
	return state if state is Dictionary else {}


static func _position_of(state: Dictionary, otherwise: Vector2 = Vector2.ZERO) -> Vector2:
	var x: Variant = state.get("x", otherwise.x)
	var y: Variant = state.get("y", otherwise.y)
	if not (x is float or x is int) or not (y is float or y is int):
		return otherwise
	var at: Vector2 = Vector2(float(x), float(y))
	return at if at.is_finite() else otherwise
