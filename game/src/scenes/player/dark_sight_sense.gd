class_name DarkSightSense
extends Node
## Lets the player's eyes adjust to the dark.
##
## Every physics tick it asks three things, what the player is wearing, whether
## they are standing still, and whether any light but their own glow reaches
## them, and reports how far they now see to the level's [VisibilityController].
## The rules themselves live in [DarkSight].
##
## Only for the player the level is seen through. A creature's senses are its
## own business and never go through here.

## Below this speed the player counts as standing still, in pixels per second.
## Twice the footstep threshold, so drifting to a stop counts as stopping.
const STILL_SPEED: float = 48.0

var _sight: DarkSight = DarkSight.new()
var _player: Player = null
var _equipment: Equipment = null


func _ready() -> void:
	_player = get_parent() as Player
	if _player != null:
		_equipment = _player.get_node_or_null("Equipment") as Equipment


func _physics_process(delta: float) -> void:
	var controller: VisibilityController = VisibilityController.find(self)
	if controller == null or _player == null or controller.get_viewer() != _player:
		return

	var profile: VisionProfile = controller.vision_profile
	var in_darkness: bool = controller.get_field().is_viewer_in_darkness()
	var still: bool = _player.velocity.length() < STILL_SPEED
	_sight.advance(delta, in_darkness, still, profile)

	var moving_bonus: float = 1.0
	var still_bonus: float = 1.0
	if _equipment != null:
		var summary: EquipmentSummary = _equipment.get_summary()
		moving_bonus = summary.moving_darkness_sight
		still_bonus = summary.still_darkness_sight

	controller.set_adapted_dark_sight(
		_sight.radius(in_darkness, profile, moving_bonus, still_bonus)
	)


## How adjusted the player's eyes are, from zero to one.
func get_adaptation() -> float:
	return _sight.adaptation
