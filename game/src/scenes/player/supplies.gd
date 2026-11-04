class_name Supplies
extends Node
## What a delver carries to get through a run and out of it: draughts to drink,
## skeleton keys for locks, and a rope to climb out on.
##
## A part of the [Player] rather than more of it. The player orchestrates moving,
## fighting and reaching for things; using what is in the bag is its own business,
## with its own rules, and it reads the bag through [Equipment] like everything else.
##
## Everything here is told to the player in words, because a key that does nothing
## is a key the player stops trusting.

## Emitted when a climb begins, so the player can drop whatever it was doing.
signal climb_started
## Emitted when the player reaches the top of a rope: out of the floor, as surely as
## through the gate.
signal climbed_out

## How often the rope creaks on the way up, in seconds.
const CREAK_INTERVAL: float = 1.0

## How much of what a draught heals is healed: below one for a body an organ has changed;
## see [OrganItem].
var healing_taken: float = 1.0

var _player: Player = null

## Seconds left of a climb, or below zero when not climbing.
var _climb_left: float = -1.0
var _climb_rope: RopeItem = null
var _creak_left: float = 0.0


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		Log.warn("Supplies", "expected a Player parent")


## Drinks a draught from the bag, if there is one and anything to heal: [param item] when
## it is given, as when a player picks one in the pack, and otherwise the one lent for the
## run first.
##
## Refused at full health rather than wasting the draught, and said so either way.
func drink(item: ItemInstance = null) -> bool:
	if _player == null:
		return false
	var health: HealthPool = _player.get_combatant().get_health()
	var poison: PoisonMeter = _player.get_combatant().get_poison()
	var missing: float = health.get_capacity() - health.get_current()
	var curse: Curse = _player.get_combatant().curse
	if missing <= 0.0 and not poison.is_poisoned() and not curse.is_cursed():
		_player.tell("You are not hurt.")
		return false

	var equipment: Equipment = _equipment()
	var draught: ItemInstance = null
	if equipment != null and item == null:
		draught = equipment.take_draught()
	elif equipment != null and item.definition is DraughtItem and equipment.take_from_bag(item):
		draught = item
	if draught == null:
		_player.tell("You have nothing to drink.")
		return false

	var kind: DraughtItem = draught.definition as DraughtItem
	health.heal(kind.heal_for(health.get_capacity(), missing) * maxf(0.0, healing_taken))
	# A draught clears the blood as it heals; only blessed water lifts a curse.
	poison.cure()
	if kind.lifts_curse:
		curse.lift()
	_player.tell("You drink a %s." % draught.get_display_name().to_lower())
	return true


## Whether [param base] is something a player uses from the pack: a draught to drink, or a
## rope to climb out on. A skeleton key is used on a door, and the door asks for it.
static func is_usable(base: ItemDefinition) -> bool:
	return base is DraughtItem or base is ManaDraughtItem or base is RopeItem


## Uses [param item] from the bag: drinks the draught, or throws up the rope. Anything
## else is not for using, and nothing happens.
func use(item: ItemInstance) -> bool:
	if _player == null or item == null or item.definition == null:
		return false
	if item.definition is DraughtItem:
		return drink(item)
	if item.definition is ManaDraughtItem:
		return quaff(item)
	if item.definition is RopeItem:
		return start_climbing()
	return false


## Drinks [param item], a mana draught, from the bag: half the pool back at once. Refused at full
## mana rather than wasting it (decision 0071).
func quaff(item: ItemInstance) -> bool:
	var draught: ManaDraughtItem = null if item == null else item.definition as ManaDraughtItem
	if _player == null or draught == null or _player.spellcasting == null:
		return false
	var mana: ManaPool = _player.spellcasting.mana
	var missing: float = mana.get_capacity() - mana.get_current()
	if missing <= 0.0:
		_player.tell("Your mana is full.")
		return false
	var equipment: Equipment = _equipment()
	if equipment == null or not equipment.take_from_bag(item):
		return false
	mana.restore(draught.mana_for(mana.get_capacity(), missing))
	_player.tell("You drink a %s." % item.get_display_name().to_lower())
	return true


## Uses the first item of kind [param id] in the bag, as a belt slot's key does. A draught
## lent for the run comes before one the player carried in, since it goes back at the end
## anyway. Says so when there is none.
func use_kind(id: StringName) -> bool:
	var equipment: Equipment = _equipment()
	if _player == null or equipment == null or id == &"":
		return false
	var chosen: ItemInstance = null
	for item in equipment.get_inventory().get_items():
		if item == null or item.definition == null or item.definition.id != id:
			continue
		if chosen == null or (item.issued and not chosen.issued):
			chosen = item
	if chosen == null:
		var base: ItemDefinition = Profile.get_catalogue().find_definition(id)
		var called: String = String(id) if base == null else base.display_name.to_lower()
		_player.tell("You have no %s left." % called)
		return false
	return use(chosen)


## Whether a skeleton key is in the bag, for a locked door deciding what to offer.
func carries_skeleton_key() -> bool:
	return _find(_is_skeleton_key) != null


## Uses up a skeleton key from the bag. Returns whether there was one.
func spend_skeleton_key() -> bool:
	var key: ItemInstance = _find(_is_skeleton_key)
	var equipment: Equipment = _equipment()
	return key != null and equipment != null and equipment.take_from_bag(key)


## Throws a rope up and starts to climb out, if there is a rope in the bag.
##
## Standing still for the rope's whole climb gets the player out of the floor from
## wherever they are. A step, a swing or a blow brings them back down, and the rope
## creaks the whole way up for anything listening.
func start_climbing() -> bool:
	if _player == null or is_climbing() or not _player.get_combatant().can_act():
		return false
	var rope: ItemInstance = _find(_is_rope)
	if rope == null:
		_player.tell("You have no rope to climb.")
		return false
	_climb_rope = rope.definition as RopeItem
	_climb_left = _climb_rope.climb_seconds
	_creak_left = 0.0
	climb_started.emit()
	_player.tell("You throw the rope up and start to climb.")
	return true


## Lets go of the rope, saying why. Nothing happens if the player was not climbing.
func stop_climbing(reason: String) -> void:
	if not is_climbing():
		return
	_climb_left = -1.0
	_climb_rope = null
	if _player != null:
		_player.tell(reason)


## Whether the player is on a rope.
func is_climbing() -> bool:
	return _climb_left >= 0.0 and _climb_rope != null


## How far up the rope the player is, from 0 to 1.
func climb_progress() -> float:
	if not is_climbing() or _climb_rope.climb_seconds <= 0.0:
		return 0.0
	return clampf(1.0 - _climb_left / _climb_rope.climb_seconds, 0.0, 1.0)


## Advances a climb by [param delta] seconds. Any [param steering] is a step off
## the rope.
func process_climb(steering: Vector2, delta: float) -> void:
	if not is_climbing():
		return
	if steering != Vector2.ZERO:
		stop_climbing("You let go of the rope.")
		return

	_climb_left -= delta
	_creak_left -= delta
	if _creak_left <= 0.0:
		_creak_left = CREAK_INTERVAL
		var loudness: float = _climb_rope.climb_loudness * _player.noise_multiplier
		if loudness > 0.0:
			NoiseBus.announce(_player, _player.global_position, loudness, &"rope")

	if _climb_left > 0.0:
		return
	# At the top. The rope stays tied where it was thrown, which is to say it is
	# spent.
	var rope: ItemInstance = _find(_is_rope)
	var equipment: Equipment = _equipment()
	if rope != null and equipment != null:
		equipment.take_from_bag(rope)
	_climb_left = -1.0
	_climb_rope = null
	Log.info("Supplies", "climbed out on floor %d" % RunState.floor_number)
	climbed_out.emit()


func _equipment() -> Equipment:
	return null if _player == null else _player.get_node_or_null("Equipment") as Equipment


func _find(matches: Callable) -> ItemInstance:
	var equipment: Equipment = _equipment()
	return null if equipment == null else equipment.find_in_bag(matches)


static func _is_skeleton_key(base: ItemDefinition) -> bool:
	return base is SkeletonKeyItem


static func _is_rope(base: ItemDefinition) -> bool:
	return base is RopeItem
