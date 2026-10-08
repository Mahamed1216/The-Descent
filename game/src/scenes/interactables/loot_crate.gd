class_name LootCrate
extends LootSource
## A crate or a barrel: furniture that holds something, opened with the interact
## key or broken with a weapon.
##
## Playtesting found every crate on a floor to be a picture of a crate: it could
## not be opened and a sword went straight through it. What one holds, how much
## of a beating it takes and what it looks like broken are all on its
## [PropDefinition], so a room template places a crate exactly as it always did
## and the floor builder makes it one of these instead of a sprite.
##
## Two ways in, and they differ in what they cost rather than in what they give. A
## lid prised off is a creak; a crate smashed open is heard through a wall. Either
## way the roll is the same one, drawn once from the run's seed, so choosing
## between them is choosing who hears you, never a better drop.
##
## Concealed like an urn, so a crate in an unlit room is not searched blind: the
## prompt would name it, and the key would open it, in a room nobody can see into.

## How far prising one open carries. A creak: the room hears it and not much more.
const OPEN_LOUDNESS: float = 300.0

## How far breaking one carries. Nearly a sprint's worth, and a wall takes less off
## it than it takes off a sprint.
const BREAK_LOUDNESS: float = 520.0

## How far a blow that did not break it carries.
const KNOCK_LOUDNESS: float = 340.0

## How long a struck crate shudders, in seconds.
const SHAKE_TIME: float = 0.2

## What this is: its art, its footprint, what it holds and how tough it is.
var definition: PropDefinition = null

var _placement: PropPlacement = null
var _damage_taken: float = 0.0
var _broken: bool = false
var _shake_left: float = 0.0
var _art: Sprite2D = null
var _body: HitBody = null

## The ground it stands on, relative to its anchor, where it can be reached from.
var _reach: Rect2 = Rect2()


## Makes this the container [param placement] describes, drawn from
## [param atlas]. Call before adding it to the tree, with the node already where the
## placement stands.
func setup(placement: PropPlacement, atlas: Texture2D) -> void:
	_placement = placement
	definition = placement.definition
	loot_table = definition.loot_table
	loot_kind = definition.id
	prompt = "%s %s" % [definition.verb, definition.noun]
	searched_prompt = "Empty"

	_art = Sprite2D.new()
	_art.name = "Art"
	_art.texture = atlas
	_art.region_enabled = true
	_art.centered = false
	_art.flip_h = placement.flip
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_art)
	_show(definition.id)

	var footprint: Rect2 = placement.footprint()
	if footprint.has_area():
		_reach = Rect2(footprint.position - placement.position, footprint.size)
		_body = HitBody.new()
		_body.name = "Footprint"
		_body.receiver = self
		# Stone and iron are in the way, but a swing does not land on them as on wood.
		_body.collision_layer = WallGeometry.WORLD_LAYER
		if definition.is_breakable():
			_body.collision_layer |= HitBody.BREAKABLE_LAYER
		_body.collision_mask = 0
		var shape: RectangleShape2D = RectangleShape2D.new()
		shape.size = footprint.size
		var collider: CollisionShape2D = CollisionShape2D.new()
		collider.shape = shape
		collider.position = footprint.get_center() - placement.position
		_body.add_child(collider)
		add_child(_body)


## Whether it has been smashed rather than opened.
func is_broken() -> bool:
	return _broken


## Whether it is drawn mirrored, as its placement says.
func get_flip() -> bool:
	return _placement != null and _placement.flip


## The nearest point of what it stands on to [param from]: a tomb is searched from
## whichever side the player comes to it, not only from the middle of its front.
func interaction_point(from: Vector2) -> Vector2:
	if not _reach.has_area():
		return global_position
	var ground: Rect2 = Rect2(global_position + _reach.position, _reach.size)
	return Vector2(
		clampf(from.x, ground.position.x, ground.end.x),
		clampf(from.y, ground.position.y, ground.end.y)
	)


## How much more of a beating it takes before it breaks.
func toughness_left() -> float:
	if definition == null:
		return 0.0
	return maxf(0.0, definition.toughness - _damage_taken)


## What is drawn: the whole thing, or what is left of it once emptied.
func drawn_art() -> StringName:
	if definition == null:
		return &""
	return definition.spent_art if is_searched() else definition.id


## Takes a blow, from [HitBody]. Enough of them break it open.
##
## A blow on one that is already open lands on splinters and does nothing, but it
## still lands: the swing is not refused, so hitting debris is not a way to test
## what is solid in the dark.
func take_blow(packet: DamagePacket) -> DefenceOutcome:
	var outcome: DefenceOutcome = DefenceOutcome.new()
	if is_searched() or definition == null or not definition.is_breakable():
		return outcome

	_damage_taken += maxf(0.0, packet.amount)
	if _damage_taken >= definition.toughness:
		_break_open()
	else:
		NoiseBus.announce(self, global_position, KNOCK_LOUDNESS, &"knock")
		_shake_left = SHAKE_TIME
	return outcome


func _on_interact(actor: Node) -> void:
	NoiseBus.announce(self, global_position, OPEN_LOUDNESS, &"search")
	_empty()
	super._on_interact(actor)


func _on_marked() -> void:
	_empty()


func _process(delta: float) -> void:
	if _shake_left <= 0.0 or _art == null:
		return
	_shake_left = maxf(0.0, _shake_left - delta)
	# A pixel either way, a few times: a crate jolting rather than sliding.
	var jolt: float = (
		0.0 if _shake_left <= 0.0 else (1.0 if int(_shake_left * 40.0) % 2 == 0 else -1.0)
	)
	_art.position.x = jolt


## Smashed open: loud, and the same roll opening it would have given.
func _break_open() -> void:
	_broken = true
	NoiseBus.announce(self, global_position, BREAK_LOUDNESS, &"break")
	_empty()
	# The same search the key does, without anyone to tell: what it gave up lands
	# on the floor where it can be seen.
	super._on_interact(null)


## What is left does not stand in anybody's way, and is drawn as what it is now.
##
## The body goes before the loot is scattered, so the drops are laid on the floor
## where the crate stood rather than pushed out of a footprint that is no longer
## there.
func _empty() -> void:
	# Splinters are no obstacle, but a searched tomb is still a tomb.
	if _body != null and definition.is_breakable():
		_body.collision_layer = 0
		for child in _body.get_children():
			var collider: CollisionShape2D = child as CollisionShape2D
			if collider != null:
				collider.set_deferred("disabled", true)
	_show(definition.spent_art)
	_shake_left = 0.0
	if _art != null:
		_art.position = Vector2.ZERO


func _show(kind: StringName) -> void:
	if _art == null:
		return
	var region: Rect2i = PropPainter.region_of(kind)
	_art.region_rect = Rect2(region)
	# Bottom centre on the origin, so it sorts by where it stands, whole or broken.
	_art.offset = Vector2(-float(region.size.x) * 0.5, -float(region.size.y))
