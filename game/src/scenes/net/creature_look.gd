class_name CreatureLook
extends Node2D
## How a creature online is drawn (decision 0055): its own sheet, or the model the 3D view stands
## in for one built in code, posed as its [RemoteCreature] says, with its health bar over it while
## it is hurt, as offline (see `enemy_visual.gd`). Its eyes in the dark are not drawn here: those
## the instance server shows only where the dark allows, as [RemoteEyes].

## The pose each state is drawn in, as offline. Anything not here is the idle.
const POSES: Dictionary = {
	Enemy.State.INVESTIGATE: &"walk",
	Enemy.State.CHASE: &"walk",
	Enemy.State.ATTACK: &"attack",
	Enemy.State.STAGGERED: &"hit",
	Enemy.State.DEAD: &"death",
	Enemy.State.FLEE: &"walk",
}

const COLOUR_OUTLINE: Color = Color(0.05, 0.05, 0.07)
const COLOUR_HEALTH: Color = Color(0.78, 0.32, 0.30)

var _creature: RemoteCreature = null
var _sprite: AnimatedSprite2D = null
var _shown: EnemyDefinition = null


func _ready() -> void:
	_creature = get_parent() as RemoteCreature
	# Dressed at once when what it is is known, before the 3D view looks for its pictures.
	if _creature != null and _creature.definition != null:
		_dress(_creature.definition)


func _process(_delta: float) -> void:
	queue_redraw()
	if _creature == null or _creature.definition == null:
		return
	if _shown != _creature.definition:
		_dress(_creature.definition)
	var pose: StringName = POSES.get(_creature.state, &"idle")
	if has_meta(CharacterArt.CHARACTER):
		set_meta(CharacterArt.POSE, pose)
	if _sprite != null:
		var facing: StringName = CharacterArt.facing_of(_creature.get_facing_vector())
		CharacterArt.play(_sprite, pose, facing, false, CharacterArt.fallen_for(_creature))


func _dress(definition: EnemyDefinition) -> void:
	_shown = definition
	_sprite = CharacterArt.attach(self, definition.id, definition.silhouette_width)
	# A creature built in code is named here, for the 3D view to stand its model in.
	if _sprite == null and CreatureModels.has_model(definition.id):
		set_meta(CharacterArt.CHARACTER, definition.id)


func _draw() -> void:
	if _creature == null or _creature.definition == null:
		return
	var ratio: float = _creature.health
	if ratio >= 1.0 or ratio <= 0.0 or _creature.state == Enemy.State.DEAD:
		return
	var tall: float = _creature.definition.silhouette_height
	var top: float = -WorldView.drawn_height(self, _creature.definition.id, tall) - 20.0
	LitTexture.draw_flat_rect(self, Rect2(-24.0, top, 48.0, 8.0), COLOUR_OUTLINE)
	LitTexture.draw_flat_rect(self, Rect2(-24.0, top, 48.0 * ratio, 8.0), COLOUR_HEALTH)
