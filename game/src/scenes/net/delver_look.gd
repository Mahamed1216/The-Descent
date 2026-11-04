class_name DelverLook
extends Node2D
## How a delver online is drawn (decision 0053): the player's character sheet, posed and turned
## as its parent says, which the 3D view stands up as the same model the offline delver is.
##
## The parent answers [code]pose()[/code] and [code]get_facing_vector()[/code], as both
## [NetDelver] and [RemoteDelver] do; a body that may have begun to fall before it came into
## sight, as [RemoteRemains] does, also answers [code]fallen_for()[/code].

## The sheet the offline delver is drawn from.
const SHEET: StringName = &"player"
const WIDTH: float = 36.0

var _sprite: AnimatedSprite2D = null


func _ready() -> void:
	_sprite = CharacterArt.attach(self, SHEET, WIDTH)


func _process(_delta: float) -> void:
	var body: Node = get_parent()
	if _sprite == null or body == null:
		return
	var pose: StringName = body.call(&"pose") if body.has_method(&"pose") else &"idle"
	# Drawn as its class's body in 3D, as the server says it is (decision 0072).
	var drawn_as: Variant = body.get(&"body")
	if drawn_as is StringName and _sprite.get_meta(CharacterArt.CHARACTER, SHEET) != drawn_as:
		_sprite.set_meta(CharacterArt.CHARACTER, drawn_as)
	var facing: Vector2 = (
		body.call(&"get_facing_vector") if body.has_method(&"get_facing_vector") else Vector2.DOWN
	)
	CharacterArt.play(
		_sprite, pose, CharacterArt.facing_of(facing), false, CharacterArt.fallen_for(body)
	)
