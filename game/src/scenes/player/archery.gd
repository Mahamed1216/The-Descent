class_name Archery
extends Node
## A delver's bow: holding a draw, loosing an arrow from the bag, and the arrows that fall whole.
## Decision 0070.
##
## A part of the [Player], like [Supplies] and [LockOn]. The player decides when a shot is drawn
## and loosed, by the same tap and hold as a swing: let go before the bow is fully drawn and it is
## the bow's snap shot, hold it to full draw and it is the full one. Holding costs stamina and
## slows the archer. What is here is the rest:
##
## - **Aim.** A shot goes at the creature locked on to, or else at the floor under the pointer,
##   or else the way the archer faces. The pointer may be over the dark: a shot loosed into it
##   hits what is there.
## - **Into the dark.** An arrow is a [Bolt], hidden where the dark hides, and what it strikes is
##   struck as any blow is, through the target's [Combatant]. The archer is told nothing of it:
##   no hit is reported back, so a bow is no way to find what the dark hides. They learn of a hit
##   only by seeing it, or hearing it by the hearing rule.
## - **Arrows** come out of the bag one a shot ([Quiver]), and a shot with none is no shot. About
##   a third of those loosed fall whole where they stopped, to be picked up again.

## Emitted when an arrow loosed stopped whole: [param bundle], a bundle of one, lying at
## [param at]. The floor lays it there.
signal arrow_fell(bundle: ItemInstance, at: Vector2)

## Where an arrow leaves the bow: chest height, a little ahead of the archer.
const MUZZLE_HEIGHT: float = -20.0
const MUZZLE_AHEAD: float = 20.0

## How far loosing is heard, in pixels: a bowstring is quieter than a crossbow.
const LOOSE_LOUDNESS: float = 300.0

## Decides which arrows fall whole: the run's own stream, so a seed decides it the same way every
## time. Set by a test to decide it for itself.
var rng: DeterministicRng = null

var _player: Player = null


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		Log.warn("Archery", "expected a Player parent")
	if rng == null and RunState.run_seed != 0:
		rng = RunState.rng_for_floor("arrows")


## Whether [param weapon] is a bow: it spends something on every shot.
static func is_bow(weapon: WeaponItem) -> bool:
	return weapon != null and weapon.spends_ammo()


## Whether the bag holds something for [param weapon] to loose. Always, for a blade.
func has_ammo(weapon: WeaponItem) -> bool:
	if not is_bow(weapon):
		return true
	return Quiver.arrows_in(_bag(), weapon.ammo) > 0


## Which way a shot goes, as a unit vector: at the creature locked on to, else at the floor under
## the pointer, else the way the archer faces.
func aim() -> Vector2:
	if _player == null:
		return Vector2.RIGHT
	var lock: LockOn = _player.get_node_or_null("%LockOn") as LockOn
	if lock != null and lock.is_locked():
		return _or_facing(lock.aim())
	if _player.is_inside_tree() and WorldView.find(_player) != null:
		var pointer: Vector2 = _player.get_viewport().get_mouse_position()
		var floor_point: Vector2 = WorldView.to_plane_from_screen(_player, pointer)
		return _or_facing(floor_point - _player.global_position)
	return _player.get_facing_vector()


## Looses [param attack]'s blow, [param packet], as an arrow out of the bag, the way [method aim]
## says, as far as the blow reaches. The arrow loosed, or null when there was none to loose.
func loose(attack: AttackDefinition, packet: DamagePacket) -> Bolt:
	var weapon: WeaponItem = null if _player == null else _player.weapon
	if attack == null or packet == null or not is_bow(weapon):
		return null
	var spent: ItemInstance = Quiver.spend(_bag(), weapon.ammo)
	if spent == null:
		_player.tell("You have no arrows.")
		return null
	_notify_bag()
	var towards: Vector2 = aim()
	var parent: Node = _player.get_parent()
	var muzzle: Vector2 = (
		_player.global_position + Vector2(0.0, MUZZLE_HEIGHT) + towards * MUZZLE_AHEAD
	)
	var arrow: Bolt = Bolt.loose(
		parent,
		muzzle,
		towards,
		attack.projectile_speed,
		attack.reach,
		packet,
		attack.projectile_look,
		_player
	)
	var kind: AmmoItem = spent.definition as AmmoItem
	arrow.stopped.connect(func(at: Vector2) -> void: _on_arrow_stopped(kind, at))
	NoiseBus.announce(_player, _player.global_position, LOOSE_LOUDNESS, &"loose")
	return arrow


## An arrow of [param kind] stopped at [param at]: left lying whole, by its share, or broken.
func _on_arrow_stopped(kind: AmmoItem, at: Vector2) -> void:
	if kind != null and Quiver.falls_whole(rng, kind):
		arrow_fell.emit(Quiver.fallen(kind, 1), at)


func _or_facing(towards: Vector2) -> Vector2:
	if towards.length() < 1.0:
		return _player.get_facing_vector()
	return towards.normalized()


func _bag() -> InventoryGrid:
	var equipment: Equipment = _equipment()
	return null if equipment == null else equipment.get_inventory().get_grid()


## Tells the equipment its bag changed: an arrow fewer is weight and a picture to redraw.
func _notify_bag() -> void:
	var equipment: Equipment = _equipment()
	if equipment != null:
		equipment.get_inventory().notify_changed()


func _equipment() -> Equipment:
	return null if _player == null else _player.get_node_or_null("Equipment") as Equipment
