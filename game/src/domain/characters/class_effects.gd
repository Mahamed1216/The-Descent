class_name ClassEffects
extends RefCounted
## What a class does to a body: its health, stamina, pace and carrying room, before gear adds to
## them. Decision 0069. The same numbers offline, on the player, and online, on the delver the
## instance server stands for a player, from the class the service says the character is.
##
## A body's authored profiles are kept and every class is applied to them, never to a profile a
## class has already changed, so a body given its class again (a new floor, a rejoin) is not made
## faster twice.

const AUTHORED_MOVEMENT: StringName = &"authored_movement"
const AUTHORED_STAMINA: StringName = &"authored_stamina"


## [param profile] at [param definition]'s pace, as a copy.
static func movement(profile: MovementProfile, definition: ClassDefinition) -> MovementProfile:
	var made: MovementProfile = (
		(profile if profile != null else MovementProfile.new()).duplicate() as MovementProfile
	)
	if definition != null:
		made.base_speed *= definition.move_multiplier
	return made


## [param profile] with [param definition]'s stamina, as a copy.
static func stamina(profile: StaminaProfile, definition: ClassDefinition) -> StaminaProfile:
	var made: StaminaProfile = (
		(profile if profile != null else StaminaProfile.new()).duplicate() as StaminaProfile
	)
	if definition != null:
		made.capacity = definition.stamina
	return made


## Gives the offline [param player] the body of [param definition], at full health and stamina.
static func apply_to_body(player: Player, definition: ClassDefinition) -> void:
	if player == null or definition == null:
		return
	var pace: MovementProfile = _authored(player, AUTHORED_MOVEMENT, player.movement_profile)
	var breath: StaminaProfile = _authored(player, AUTHORED_STAMINA, player.stamina_profile)
	player.movement_profile = movement(pace, definition)
	player.stamina_profile = stamina(breath, definition)
	player.get_stamina().use_profile(player.stamina_profile)
	var combatant: Combatant = player.get_combatant()
	if combatant != null:
		combatant.set_health_capacity(definition.health)
	var equipment: Equipment = player.get_node_or_null("Equipment") as Equipment
	if equipment != null:
		equipment.set_base_carry_capacity(definition.carry_capacity)
	# Every class has some mana; a Mystic five times a Knight's (decision 0071).
	if player.spellcasting != null:
		player.spellcasting.mana.set_capacity(definition.mana)


## Gives [param delver] the body of [param definition]. Called before it is in the tree, so its
## health and stamina are made at the class's size when it is.
static func apply_to_net_delver(delver: NetDelver, definition: ClassDefinition) -> void:
	if delver == null or definition == null:
		return
	var pace: MovementProfile = _authored(delver, AUTHORED_MOVEMENT, delver.movement_profile)
	var breath: StaminaProfile = _authored(delver, AUTHORED_STAMINA, delver.stamina_profile)
	delver.movement_profile = movement(pace, definition)
	delver.stamina_profile = stamina(breath, definition)
	var combatant: Combatant = delver.get_node_or_null("Combatant") as Combatant
	if combatant != null:
		combatant.set_health_capacity(definition.health)
	delver.mana.set_capacity(definition.mana)


## The profile [param body] was authored with, kept the first time a class is applied.
static func _authored(body: Node, key: StringName, current: Resource) -> Resource:
	if not body.has_meta(key):
		body.set_meta(key, current)
	return body.get_meta(key) as Resource
