class_name NetDelver
extends CharacterBody2D
## A player's delver in an instance (decision 0053).
##
## The instance server decides where it is. It moves only in Netfox's rollback tick, by
## [DelverStep] from the input its player sent, against the same walls, doors and furniture as
## offline. The player's own machine runs the same tick ahead of the server's answer, so moving
## feels immediate, and winds back to the answer when it comes.
##
## Its state goes to the server and to its own player only: Netfox's visibility filter keeps it
## from everyone else. Other players learn of it through what they can see ([SightLedger]), as a
## [RemoteDelver], never as this.
##
## The 3D view draws it as it draws the offline delver: it answers the same questions about
## facing and what it holds.

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const LIGHT: String = "res://src/resources/items/lights/pitch_torch.tres"

## Where a carried torch sits: chest height, as offline.
const TORCH_OFFSET: Vector2 = Vector2(0.0, -24.0)

## Where another player looks for this delver, from its feet: it is seen when any of these is,
## so it is not revealed or hidden by one pixel straddling a doorway.
const SIGHT_POINTS: PackedVector2Array = [
	Vector2(0.0, 0.0),
	Vector2(0.0, -20.0),
	Vector2(0.0, -40.0),
	Vector2(-14.0, -20.0),
	Vector2(14.0, -20.0),
]

## How far a delver reaches to open a door, as offline.
const REACH: float = 88.0

@export var movement_profile: MovementProfile
@export var stamina_profile: StaminaProfile

## The peer who steers it.
var peer_id: int = 1
## Whose it is and the name other players see, from the ticket that let them in.
var account_id: String = ""
var username: String = ""

## Rollback state: how it faces, how much stamina it has, and whether its torch burns.
var facing: Facing.Direction = Facing.Direction.SOUTH
var torch_lit: bool = true
var stamina_state: Vector3:
	get:
		return _pool().to_vector()
	set(value):
		_pool().from_vector(value)

## Whether it sprinted on its last tick, for the picture.
var sprinting: bool = false

## What it holds, for the 3D view, which asks the offline delver the same.
var light_item: LightItem = null
var weapon: ItemDefinition = null
var shield: ItemDefinition = null
var held_dyes: Dictionary = {}
var climb_height: float = 0.0
var swing_timing: Vector3 = Vector3(-1.0, 0.0, 0.0)

## Its own faint glow: lets its own player see their silhouette, and shows it to nobody else.
var glow: LightSource = null

var _stamina: StaminaPool = null
var _torch: Torch = null

@onready var _input: DelverInput = $Input
@onready var _rollback: RollbackSynchronizer = $RollbackSynchronizer


func _enter_tree() -> void:
	# Before the synchronizer reads who owns what: the input is the player's, the rest the
	# server's.
	$Input.set_multiplayer_authority(peer_id)


func _ready() -> void:
	light_item = load(LIGHT) as LightItem
	_torch = (load(TORCH_SCENE) as PackedScene).instantiate()
	_torch.name = "Torch"
	_torch.position = TORCH_OFFSET
	_torch.radius = light_item.light_radius
	_torch.colour = light_item.light_colour
	_torch.energy = light_item.light_energy
	_torch.carried_icon = light_item.id
	_torch.carried_flame = &"sconce_flame"
	add_child(_torch)
	var profile: VisionProfile = VisionProfile.new()
	glow = LightSource.new(global_position, profile.personal_glow_radius)
	glow.dazzles = false
	# Drawn only where something draws: the instance server draws nothing.
	if not multiplayer.is_server():
		var look: DelverLook = DelverLook.new()
		look.name = "Look"
		add_child(look)
	# Only its own player and the server hear of its state.
	_rollback.visibility_filter.default_visibility = false
	_rollback.visibility_filter.set_visibility_for(peer_id, true)
	_rollback.visibility_filter.update_visibility()


## Whether this machine steers it.
func is_mine() -> bool:
	return peer_id == multiplayer.get_unique_id()


## The input its player fills.
func get_input() -> DelverInput:
	return _input


func get_stamina() -> StaminaPool:
	return _pool()


func get_torch() -> Torch:
	return _torch


## Where another player looks for it, in world space.
func sight_points() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for offset in SIGHT_POINTS:
		points.append(global_position + offset)
	return points


func get_facing_vector() -> Vector2:
	return Facing.to_vector(facing)


func is_carrying_torch() -> bool:
	return true


func is_guarding() -> bool:
	return false


## The pose to draw: walking while it moves, standing otherwise.
func pose() -> StringName:
	return &"walk" if velocity.length() > movement_profile.stop_threshold else &"idle"


func _rollback_tick(delta: float, _tick: int, _is_fresh: bool) -> void:
	var step: DelverStep.Result = DelverStep.step(
		velocity,
		facing,
		_pool(),
		_input.steer,
		_input.sprint,
		movement_profile,
		stamina_profile,
		delta
	)
	velocity = step.velocity
	facing = step.facing
	sprinting = step.sprinting
	torch_lit = _input.torch_on
	# move_and_slide steps by the physics frame, not the network tick: scaled for the one and
	# back, as Netfox asks.
	velocity *= NetworkTime.physics_factor
	move_and_slide()
	velocity /= NetworkTime.physics_factor


func _process(_delta: float) -> void:
	if _torch != null and _torch.lit != torch_lit:
		_torch.lit = torch_lit
	if glow != null:
		glow.position = global_position


func _pool() -> StaminaPool:
	if _stamina == null:
		_stamina = StaminaPool.new(
			stamina_profile if stamina_profile != null else StaminaProfile.new()
		)
	return _stamina
