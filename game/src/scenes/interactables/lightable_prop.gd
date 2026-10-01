class_name LightableProp
extends Interactable
## Candles a player can light with the flame they carry, and snuff again.
##
## A candelabrum was painted with its candles unlit, because lights were the level's to
## place. A player carrying a burning torch or lantern can now light one. Its flames burn,
## and a real light spreads round it that the darkness system counts, so it shows a room
## the way a brazier does, and shows the player standing in it to anything that looks. The
## interact key snuffs it again, for a player who would rather not be seen.
##
## Not concealed, like a brazier: it is part of the room, and in the dark it is as black as
## the floor under it until something lights it.

## What its light is like once lit: a warm, small flame.
const CANDLE_COLOUR: Color = Color(1.0, 0.78, 0.52)
const CANDLE_ENERGY: float = 0.85

## How big each candle's flame is drawn, in pixels.
const FLAME_SIZE: Vector2 = Vector2(8.0, 12.0)

## Where its light stands, as a share of the way up from its anchor to its flames: between
## the foot it stands on and the flames the eye sees, so a candelabrum's light stands among
## its candles and a few candles on the floor light it from just above.
const LIGHT_RISE: float = 0.5

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"

## What this is: its art, its footprint, its flames and how far it lights.
var definition: PropDefinition = null

var _art: Sprite2D = null
var _flames: Node2D = null
var _light: Torch = null


## Makes this the candles [param placement] describes, drawn from [param atlas]. Call
## before adding it to the tree, with the node already where the placement stands.
func setup(placement: PropPlacement, atlas: Texture2D) -> void:
	definition = placement.definition
	prompt = "Light the %s" % definition.noun

	_art = Sprite2D.new()
	_art.name = "Art"
	_art.texture = atlas
	_art.region_enabled = true
	var region: Rect2i = PropPainter.region_of(definition.id)
	_art.region_rect = Rect2(region)
	_art.centered = false
	_art.offset = Vector2(-float(region.size.x) * 0.5, -float(region.size.y))
	_art.flip_h = placement.flip
	add_child(_art)

	var footprint: Rect2 = placement.footprint()
	if footprint.has_area():
		var body: StaticBody2D = StaticBody2D.new()
		body.name = "Footprint"
		body.collision_layer = WallGeometry.WORLD_LAYER
		body.collision_mask = 0
		var shape: RectangleShape2D = RectangleShape2D.new()
		shape.size = footprint.size
		var collider: CollisionShape2D = CollisionShape2D.new()
		collider.shape = shape
		collider.position = footprint.get_center() - placement.position
		body.add_child(collider)
		add_child(body)

	_flames = Node2D.new()
	_flames.name = "Flames"
	_flames.draw.connect(_on_flames_draw)
	add_child(_flames)

	# A torch in all but look: the light, and the light source the darkness system counts,
	# drawing nothing of its own. The flames above are its look.
	_light = load(TORCH_SCENE).instantiate()
	_light.name = "Light"
	_light.fixture = &""
	_light.carried_flame = &""
	_light.carried_icon = &""
	_light.radius = definition.light_radius
	_light.colour = CANDLE_COLOUR
	_light.energy = CANDLE_ENERGY
	_light.lit = false
	_light.position = Vector2(0.0, -definition.flame_height() * LIGHT_RISE)
	add_child(_light)


## Whether its candles are burning.
func is_lit() -> bool:
	return _light != null and _light.lit


## The light it gives once lit.
func get_light() -> Torch:
	return _light


func get_prompt(actor: Node) -> String:
	if is_lit():
		return "Snuff the %s" % definition.noun
	if carries_flame(actor):
		return "Light the %s" % definition.noun
	return "Needs a flame"


## Whether [param actor] carries a light that is burning, to light candles from.
static func carries_flame(actor: Node) -> bool:
	var player: Player = actor as Player
	if player == null or not player.is_carrying_torch():
		return false
	var torch: Torch = player.get_torch()
	return torch != null and torch.lit


func _on_interact(actor: Node) -> void:
	if is_lit():
		_light.lit = false
		_tell(actor, "You snuff the %s." % definition.noun)
	elif carries_flame(actor):
		_light.lit = true
		_tell(actor, "The %s catch." % definition.noun)
	else:
		# Answered rather than ignored, as a locked door answers.
		_tell(actor, "You need a flame to light them.")
	_flames.queue_redraw()


static func _tell(actor: Node, line: String) -> void:
	if actor != null and actor.has_method("tell"):
		actor.call("tell", line)


## A small flame on each candle while they burn, and nothing once they are out: a painted
## flame is a promise of light.
func _on_flames_draw() -> void:
	if not is_lit():
		return
	for point in definition.flames:
		var at: Vector2 = Vector2(-point.x, point.y) if _art.flip_h else point
		FixtureArt.draw_in(
			_flames,
			&"sconce_flame",
			Rect2(at - Vector2(FLAME_SIZE.x * 0.5, FLAME_SIZE.y), FLAME_SIZE)
		)
