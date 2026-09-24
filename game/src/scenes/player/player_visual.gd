extends Node2D
## Placeholder player art.
##
## Drawn in code rather than imported, so Phase 1 can be reviewed without
## committing sprites that would then have to match a scale and animation
## standard chosen later. `docs/ART_DIRECTION.md` requires production sprites to
## share one pixel scale, so real art arrives as a deliberate asset pass.
##
## Everything here is on whole pixels to stay on the 320x180 grid. It reads the
## actor's state and facing so the eight directions and the state machine are
## visible while playing.

const BODY_SIZE: Vector2 = Vector2(36.0, 52.0)
const NUB_SIZE: Vector2 = Vector2(12.0, 12.0)
const NUB_DISTANCE: float = 28.0

## The node origin sits at the actor's feet so depth sorting works once rooms
## and walls exist. The body is drawn upward from there.
const BODY_CENTRE: Vector2 = Vector2(0.0, -26.0)

const COLOUR_IDLE: Color = Color(0.74, 0.72, 0.68)
const COLOUR_WALK: Color = Color(0.85, 0.83, 0.78)
const COLOUR_SPRINT: Color = Color(0.96, 0.80, 0.52)
const COLOUR_DODGE: Color = Color(0.56, 0.78, 0.94)
const COLOUR_EXHAUSTED: Color = Color(0.80, 0.42, 0.40)
const COLOUR_OUTLINE: Color = Color(0.07, 0.07, 0.09)
const COLOUR_NUB: Color = Color(0.98, 0.96, 0.90)

## Which character sheet the player is drawn from, once one exists.
const SHEET: StringName = &"player"

## The pose each state is drawn in. Anything not here is the idle.
const POSES: Dictionary = {
	Player.State.WALK: &"walk",
	Player.State.SPRINT: &"walk",
	Player.State.DODGE: &"walk",
	Player.State.ATTACK: &"attack",
	Player.State.BLOCK: &"block",
	Player.State.STAGGERED: &"hit",
	Player.State.DEAD: &"death",
}

var _player: Player = null
var _sprite: AnimatedSprite2D = null


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		Log.warn("PlayerVisual", "expected a Player parent")
		return
	_player.state_changed.connect(_on_state_changed)
	_player.stamina_changed.connect(_on_stamina_changed)
	# The placeholder is what runs until the sheet exists; see [CharacterArt].
	_sprite = CharacterArt.attach(self, SHEET, BODY_SIZE.x)


func _process(_delta: float) -> void:
	# Facing has no signal because it can change every frame while steering.
	if _sprite != null:
		CharacterArt.play(_sprite, _pose(), CharacterArt.facing_of(_player.get_facing_vector()))
		return
	queue_redraw()


## What the player is doing, as a pose on the sheet.
##
## Sprinting and dodging are the walk: at this scale they read as speed rather
## than as different animations, and the game already says which is which through
## stamina and through how fast the character is crossing the floor.
func _pose() -> StringName:
	if _player == null:
		return &"idle"
	return POSES.get(_player.state, &"idle")


func _draw() -> void:
	if _sprite != null:
		return

	var body: Rect2 = Rect2(BODY_CENTRE - BODY_SIZE * 0.5, BODY_SIZE)
	LitTexture.draw_flat_rect(self, body.grow(1.0), COLOUR_OUTLINE)
	LitTexture.draw_flat_rect(self, body, _body_colour())

	# A nub marks the facing, so all eight directions are readable at this size.
	var offset: Vector2 = BODY_CENTRE
	if _player != null:
		offset += _player.get_facing_vector() * NUB_DISTANCE
	var nub: Rect2 = Rect2((offset - NUB_SIZE * 0.5).round(), NUB_SIZE)
	LitTexture.draw_flat_rect(self, nub.grow(1.0), COLOUR_OUTLINE)
	LitTexture.draw_flat_rect(self, nub, COLOUR_NUB)


func _body_colour() -> Color:
	if _player == null:
		return COLOUR_IDLE
	var stamina: StaminaPool = _player.get_stamina()
	if stamina != null and stamina.is_exhausted():
		return COLOUR_EXHAUSTED

	match _player.state:
		Player.State.DODGE:
			return COLOUR_DODGE
		Player.State.SPRINT:
			return COLOUR_SPRINT
		Player.State.WALK:
			return COLOUR_WALK
		_:
			return COLOUR_IDLE


func _on_state_changed(_new_state: Player.State) -> void:
	queue_redraw()


func _on_stamina_changed(_current: float, _capacity: float) -> void:
	queue_redraw()
