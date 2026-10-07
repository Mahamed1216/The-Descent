class_name SeenThings
extends Node2D
## Everything a player's machine has been shown online, as the floor's own nodes (decision 0053).
##
## Each thing the instance server says is in sight becomes what it is offline: a [Door], a
## brazier or a [WallSconce], a piece of furniture, another player. So it blocks the player's own
## predicted steps, casts its light into their darkness and is drawn by the 3D view exactly as it
## would be offline, with nothing written twice. Lasting things stay once shown, as remembered;
## passing things go when the server says they are out of sight.
##
## The server's words are read with care: a value of the wrong type is ignored rather than
## trusted, and furniture is only ever loaded from the game's own props by a plain name.

const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SCONCE_SCENE: String = "res://src/scenes/vision/wall_sconce.tscn"
const PROPS: String = "res://src/resources/props/%s.tres"

## Each thing shown, by its id in the feed.
var _things: Dictionary = {}
## The kind of each, by id.
var _kinds: Dictionary = {}
var _atlas: Texture2D = null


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
		var thing: Node2D = _things.get(id, null)
		if thing != null:
			thing.queue_free()
		_things.erase(id)
		_kinds.erase(id)


## How many things are shown now.
func count() -> int:
	return _things.size()


## The thing shown as [param id], or null.
func get_thing(id: int) -> Node2D:
	return _things.get(id, null)


## The doors shown, by id.
func doors() -> Dictionary:
	var found: Dictionary = {}
	for id: int in _things.keys():
		if _kinds[id] == SightLedger.DOOR:
			found[id] = _things[id]
	return found


func _make(kind: StringName, state: Dictionary) -> Node2D:
	match kind:
		SightLedger.DELVER:
			return RemoteDelver.new()
		SightLedger.GLOW:
			var glow: Torch = (load(TORCH_SCENE) as PackedScene).instantiate()
			# Only the light: whoever carries it is drawn holding it, if they are in sight at all.
			glow.fixture = &""
			glow.carried_icon = &""
			glow.carried_flame = &""
			return glow
		SightLedger.DOOR:
			var door: Door = (load(DOOR_SCENE) as PackedScene).instantiate()
			var panel: Variant = state.get("panel")
			if panel is Rect2:
				door.panel = panel
			door.side = int(state.get("side", door.side))
			door.position = _position_of(state)
			return door
		SightLedger.LIGHT:
			var sconce: bool = bool(state.get("sconce", false))
			var lamp: Torch = (
				(load(SCONCE_SCENE if sconce else TORCH_SCENE) as PackedScene).instantiate()
			)
			if not sconce:
				lamp.fixture = &"brazier"
			lamp.position = _position_of(state)
			return lamp
		SightLedger.PROP:
			return _make_prop(state)
	return null


func _make_prop(state: Dictionary) -> Node2D:
	var id: String = str(state.get("prop", ""))
	# A plain name and nothing else, so no word from the server loads anything but furniture.
	if not RegEx.create_from_string("^[a-z0-9_]{1,40}$").search(id):
		return null
	if not ResourceLoader.exists(PROPS % id):
		return null
	var definition: PropDefinition = load(PROPS % id) as PropDefinition
	if definition == null:
		return null
	if _atlas == null:
		_atlas = LitTexture.load_from(FloorBuilder.PROP_ATLAS)
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = definition
	placement.position = _position_of(state)
	placement.flip = bool(state.get("flip", false))
	var sprite: Sprite2D = FloorBuilder.make_prop_sprite(placement, _atlas)
	sprite.position = placement.position
	return sprite


func _change(id: int, state: Dictionary, tick: int) -> void:
	var thing: Node2D = _things.get(id, null)
	if thing == null:
		return
	if thing is RemoteDelver:
		(thing as RemoteDelver).take(tick, state)
	elif thing is Door:
		var door: Door = thing
		door.locked = bool(state.get("locked", door.locked))
		door.closed = bool(state.get("closed", door.closed))
	elif thing is Torch:
		var light: Torch = thing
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
