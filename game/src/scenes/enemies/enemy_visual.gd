extends Node2D
## Placeholder creature art, plus the eye glint an alerted creature shows in the
## dark.
##
## The art direction asks for readable silhouettes and anticipation frames, and
## says darkness may hide a creature's identity while players still learn eye
## reflections as a cue. The glint is that cue, and it is gated three ways so it
## never becomes a way to see through the darkness rule:
##
## 1. only when the creature is alerted, so nothing that has not noticed you
##    gives away its position,
## 2. only within a short range,
## 3. only when the player has line of sight, so a glint never shines through a
##    wall or a shut door.
##
## Everything else about the creature stays a hidden node, exactly as before.

## Furthest a glint is visible, in pixels.
const GLINT_RANGE: float = 384.0

## Interface layer the glints are drawn on. Above the world, below the HUD.
const GLINT_LAYER: int = 1

## Group naming the shared glint layer.
const GLINT_GROUP: String = "glint_layer"

## The pose each state is drawn in. Anything not here is the idle.
const POSES: Dictionary = {
	Enemy.State.INVESTIGATE: &"walk",
	Enemy.State.CHASE: &"walk",
	Enemy.State.ATTACK: &"attack",
	Enemy.State.STAGGERED: &"hit",
	Enemy.State.DEAD: &"death",
	Enemy.State.FLEE: &"walk",
}

const COLOUR_OUTLINE: Color = Color(0.05, 0.05, 0.07)
const COLOUR_WINDUP: Color = Color(1.0, 0.86, 0.62)
const COLOUR_STAGGERED: Color = Color(0.62, 0.66, 0.80)
const COLOUR_DEAD: Color = Color(0.30, 0.28, 0.27)

var _enemy: Enemy = null
var _sprite: AnimatedSprite2D = null
var _glint: Node2D = null
var _controller: VisibilityController = null
var _viewer: Node2D = null


func _ready() -> void:
	_enemy = get_parent() as Enemy
	_controller = VisibilityController.find(self)

	# The glint has to escape the world canvas entirely, for two separate
	# reasons that each defeat the obvious approach:
	#
	# 1. Concealment hides the creature outright and visibility is inherited, so
	#    a glint beneath it is hidden with it. `top_level` detaches the transform
	#    but not visibility, which is exactly the trap.
	# 2. The darkness is a CanvasModulate, which multiplies every item in its
	#    canvas. An unlit glint in the world canvas is multiplied to black.
	#
	# So it lives on its own CanvasLayer, as the interface does, and is
	# positioned in screen space each frame.
	_glint = Node2D.new()
	_glint.name = "%sGlint" % _enemy.name
	_glint.draw.connect(_on_glint_draw)
	_glint_layer().add_child.call_deferred(_glint)
	_enemy.tree_exiting.connect(_on_enemy_leaving)

	# A creature is drawn from its own sheet once one exists, and from the
	# placeholder silhouette until then. The glint is not art either way: it is a
	# cue the darkness rules allow, and it stays exactly as it is.
	if _enemy.definition != null:
		_sprite = CharacterArt.attach(
			self, _enemy.definition.id, _enemy.definition.silhouette_width
		)
		# A creature with a model and no sheet, whether modelled in Blender or built in code, is
		# named here, for the 3D view to stand its model in.
		var id: StringName = _enemy.definition.id
		if _sprite == null and (CharacterModels.has_model(id) or CreatureModels.has_model(id)):
			set_meta(CharacterArt.CHARACTER, id)


## The shared layer glints are drawn on, created on first use.
func _glint_layer() -> CanvasLayer:
	var existing: Node = get_tree().get_first_node_in_group(GLINT_GROUP)
	if existing != null:
		return existing as CanvasLayer

	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "GlintLayer"
	layer.layer = GLINT_LAYER
	layer.add_to_group(GLINT_GROUP)
	_enemy.get_parent().add_child(layer)
	return layer


func _process(_delta: float) -> void:
	queue_redraw()
	if has_meta(CharacterArt.CHARACTER):
		set_meta(CharacterArt.POSE, _pose())
	if _sprite != null:
		CharacterArt.play(_sprite, _pose(), CharacterArt.facing_of(_enemy.get_facing_vector()))
	if _glint == null or not is_instance_valid(_glint):
		return
	# Screen space, because the glint lives on its own canvas layer, and through whichever
	# camera the floor is drawn with: at the eyes, as high as the creature is drawn.
	_glint.position = WorldView.to_screen(self, global_position, Vector2(0.0, -_eye_height()))
	_glint.visible = _should_glint()
	if _glint.visible:
		_glint.queue_redraw()


## The glint is a sibling, so it has to be cleaned up with its creature.
func _on_enemy_leaving() -> void:
	if _glint != null and is_instance_valid(_glint):
		_glint.queue_free()
		_glint = null


## What the creature is doing, as a pose on its sheet.
func _pose() -> StringName:
	if _enemy == null:
		return &"idle"
	return POSES.get(_enemy.state, &"idle")


func _draw() -> void:
	if _enemy == null or _enemy.definition == null:
		return

	var definition: EnemyDefinition = _enemy.definition
	var size: Vector2 = Vector2(definition.silhouette_width, definition.silhouette_height)

	# The health bar is a readout rather than art, so it is drawn over a sheet as
	# well as over the placeholder.
	# A creature built in code is drawn by its model while the 3D view draws the floor, and
	# as the placeholder when it does not.
	var modelled: bool = has_meta(CharacterArt.CHARACTER) and WorldView.find(self) != null
	if _sprite == null and not modelled:
		var body: Rect2 = Rect2(-size.x * 0.5, -size.y, size.x, size.y)
		LitTexture.draw_flat_rect(self, body.grow(1.0), COLOUR_OUTLINE)
		LitTexture.draw_flat_rect(self, body, _body_colour(definition))
		_draw_eyes(definition, size)
	_draw_health(size)


## Two eyes on the silhouette, and a facing nub so direction reads at this size.
func _draw_eyes(definition: EnemyDefinition, size: Vector2) -> void:
	var eye_y: float = -size.y + 6.0
	LitTexture.draw_flat_rect(self, Rect2(-5.0, eye_y, 4.0, 4.0), definition.eye_colour)
	LitTexture.draw_flat_rect(self, Rect2(1.0, eye_y, 4.0, 4.0), definition.eye_colour)

	var nub: Vector2 = _enemy.get_facing_vector() * 24.0 + Vector2(0.0, -size.y * 0.5)
	LitTexture.draw_flat_rect(
		self, Rect2(nub - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), COLOUR_OUTLINE
	)


func _draw_health(size: Vector2) -> void:
	var ratio: float = _enemy.get_combatant().get_health().get_ratio()
	if ratio >= 1.0 or ratio <= 0.0:
		return
	# Over its head as it is drawn: a model stands lower on screen than its card did.
	var top: float = -WorldView.drawn_height(self, _enemy.definition.id, size.y) - 20.0
	LitTexture.draw_flat_rect(self, Rect2(-24.0, top, 48.0, 8.0), COLOUR_OUTLINE)
	LitTexture.draw_flat_rect(self, Rect2(-24.0, top, 48.0 * ratio, 8.0), Color(0.78, 0.32, 0.30))


func _body_colour(definition: EnemyDefinition) -> Color:
	if _enemy.state == Enemy.State.DEAD:
		return COLOUR_DEAD
	if _enemy.get_combatant().get_stagger().is_staggered():
		return COLOUR_STAGGERED
	# The anticipation frame: a creature winding up is visibly about to swing,
	# which is what makes a parry possible on reaction rather than on guesswork.
	if _enemy.state == Enemy.State.ATTACK:
		return COLOUR_WINDUP
	return definition.body_colour


## Whether the creature should show eyes in the dark right now.
func _should_glint() -> bool:
	if _enemy == null or _enemy.state == Enemy.State.DEAD or _controller == null:
		return false
	# Already drawn in full, so a glint would add nothing.
	if _enemy.visible:
		return false
	var field: VisionField = _controller.get_field()
	var origin: Vector2 = field.get_origin()
	# An organ that senses eyes through stone: every creature near enough, noticing or not,
	# through walls and shut doors. Where its eyes are, and nothing more.
	var sensed: float = _controller.vision_profile.creature_sense_radius
	if sensed > 0.0 and origin.distance_to(global_position) <= sensed:
		return true
	if not _enemy.get_perception().is_alert():
		return false

	if origin.distance_to(global_position) > GLINT_RANGE:
		return false
	# Never through a wall or a shut door.
	return field.has_line_of_sight_to(global_position)


func _on_glint_draw() -> void:
	if _enemy == null or _enemy.definition == null:
		return
	var colour: Color = _enemy.definition.eye_colour
	colour.a = 0.75
	_glint.draw_rect(Rect2(-5.0, -2.0, 4.0, 4.0), colour, true)
	_glint.draw_rect(Rect2(1.0, -2.0, 4.0, 4.0), colour, true)


## How high the creature's eyes are as it is drawn now, in the plane's pixels: as far down
## from the top of its head as the silhouette's eyes are from the top of the silhouette.
func _eye_height() -> float:
	if _enemy == null or _enemy.definition == null:
		return 0.0
	var tall: float = _enemy.definition.silhouette_height
	var drawn: float = WorldView.drawn_height(self, _enemy.definition.id, tall)
	return drawn * (1.0 - 6.0 / maxf(tall, 6.0))
