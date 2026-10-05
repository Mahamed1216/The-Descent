class_name ItemAbilities
extends Node
## Makes the worn gear's abilities happen: listens to the delver's fights and applies each
## ability when its trigger fires, and holds each held ability's boost for as long as its
## condition does. The rules are [ItemAbility]'s; this only watches and applies them.
##
## Boosts are pushed to the delver as plain multipliers ([member Player.ability_damage_scale],
## [member Player.ability_move_scale], [member Player.ability_noise_scale], and the body's
## [member Combatant.ward]), so the swing, the step and the sound they change never need to
## know an ability exists. See decision 0034.

## Emitted each time an event ability fires, for the delver to say and for tests.
signal fired(ability: ItemAbility)

## How long a flash of light lasts, in seconds, and its colour.
const FLASH_SECONDS: float = 0.6
const FLASH_COLOUR: Color = Color(1.0, 0.92, 0.7)

var _player: Player = null
var _held: Array[ItemAbility] = []
var _events: Array[ItemAbility] = []
var _cooldowns: Dictionary = {}
var _boosts: Array[Array] = []


## Watches [param player]'s fights.
func bind(player: Player) -> void:
	_player = player
	player.attack_landed.connect(_on_attack_landed)
	player.state_changed.connect(_on_state_changed)
	var combat: Combatant = player.get_combatant()
	if combat != null:
		combat.hit_taken.connect(_on_hit_taken)
		combat.parried.connect(func(_stagger: float) -> void: fire(ItemAbility.Trigger.ON_PARRY))
	_push()


## Puts [param abilities] in force, replacing whatever was; boosts already running carry on.
func set_abilities(abilities: Array[ItemAbility]) -> void:
	_held.clear()
	_events.clear()
	for ability in abilities:
		if ability == null:
			continue
		if ability.is_held():
			_held.append(ability)
		else:
			_events.append(ability)
	_push()


## The abilities in force, held and event alike.
func get_abilities() -> Array[ItemAbility]:
	var all: Array[ItemAbility] = _held.duplicate()
	all.append_array(_events)
	return all


## Fires every event ability on [param trigger], against [param target] for one that strikes.
func fire(trigger: ItemAbility.Trigger, target: Node = null) -> void:
	for ability in _events:
		if ability.trigger != trigger or _cooling(ability):
			continue
		if ability.chance < 1.0 and randf() >= ability.chance:
			continue
		if ability.strikes_target() and not _alive(target):
			continue
		_apply(ability, target)


func _process(delta: float) -> void:
	for key: Variant in _cooldowns.keys():
		_cooldowns[key] = float(_cooldowns[key]) - delta
		if float(_cooldowns[key]) <= 0.0:
			_cooldowns.erase(key)
	for boost in _boosts:
		boost[1] = float(boost[1]) - delta
	_boosts = _boosts.filter(func(boost: Array) -> bool: return float(boost[1]) > 0.0)
	_push()


func _apply(ability: ItemAbility, target: Node) -> void:
	if ability.cooldown > 0.0:
		_cooldowns[ability.get_instance_id()] = ability.cooldown
	match ability.effect:
		ItemAbility.Effect.HEAL:
			_player.get_combatant().get_health().heal(ability.amount)
		ItemAbility.Effect.STAMINA:
			_player.get_stamina().restore(ability.amount)
		ItemAbility.Effect.BURN:
			_combat_of(target).take_fire(ability.amount)
		ItemAbility.Effect.POISON:
			_combat_of(target).take_poison(ability.amount)
		ItemAbility.Effect.CURSE:
			_combat_of(target).curse.lay(ability.amount)
		ItemAbility.Effect.STAGGER:
			_combat_of(target).get_stagger().accumulate(ability.amount)
		ItemAbility.Effect.FLASH:
			_flash(ability.amount)
		_:
			_boosts.append([ability, ability.duration])
	_push()
	fired.emit(ability)


## Works out every multiplier from what holds now and what is still running, and hands them
## to the delver.
func _push() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var scales: Dictionary = {
		ItemAbility.Effect.DAMAGE: 1.0,
		ItemAbility.Effect.SPEED: 1.0,
		ItemAbility.Effect.WARD: 1.0,
		ItemAbility.Effect.QUIET: 1.0,
	}
	for ability in _held:
		if _holds(ability) and scales.has(ability.effect):
			scales[ability.effect] = float(scales[ability.effect]) * ability.amount
	for boost in _boosts:
		var ability: ItemAbility = boost[0]
		if scales.has(ability.effect):
			scales[ability.effect] = float(scales[ability.effect]) * ability.amount
	_player.ability_damage_scale = scales[ItemAbility.Effect.DAMAGE]
	_player.ability_move_scale = scales[ItemAbility.Effect.SPEED]
	_player.ability_noise_scale = scales[ItemAbility.Effect.QUIET]
	var combat: Combatant = _player.get_combatant()
	if combat != null:
		combat.ward = scales[ItemAbility.Effect.WARD]


## Whether a held ability's condition is true this instant.
func _holds(ability: ItemAbility) -> bool:
	match ability.trigger:
		ItemAbility.Trigger.ALWAYS:
			return true
		ItemAbility.Trigger.LOW_HEALTH:
			var health: HealthPool = _player.get_combatant().get_health()
			return health.get_ratio() < ItemAbility.LOW_HEALTH
		ItemAbility.Trigger.NO_LIGHT:
			return not _carries_light()
		ItemAbility.Trigger.CARRYING_LIGHT:
			return _carries_light()
	return false


## Whether the delver has a light burning: a torch or lantern lit, or a blade that shines.
func _carries_light() -> bool:
	if _player.weapon_light != null and is_instance_valid(_player.weapon_light):
		return true
	var torch: Torch = _player.get_torch()
	return _player.is_carrying_torch() and torch != null and torch.lit


func _cooling(ability: ItemAbility) -> bool:
	return _cooldowns.has(ability.get_instance_id())


func _flash(reach: float) -> void:
	var parent: Node = _player.get_parent()
	if parent == null:
		return
	var light: Torch = FireLight.kindle(parent, reach, FLASH_COLOUR)
	light.global_position = _player.global_position
	get_tree().create_timer(FLASH_SECONDS).timeout.connect(light.queue_free)


func _on_attack_landed(target: Node, outcome: DefenceOutcome) -> void:
	if outcome == null or outcome.kind == DefenceOutcome.Kind.PARRIED:
		return
	if outcome.kind == DefenceOutcome.Kind.BLOCKED:
		return
	fire(ItemAbility.Trigger.ON_HIT, target)
	var combat: Combatant = _combat_of(target)
	if combat != null and combat.is_dead():
		fire(ItemAbility.Trigger.ON_KILL, target)


func _on_hit_taken(outcome: DefenceOutcome, result: DamageResult) -> void:
	if outcome == null:
		return
	if outcome.kind == DefenceOutcome.Kind.BLOCKED:
		fire(ItemAbility.Trigger.ON_BLOCK)
	elif outcome.kind != DefenceOutcome.Kind.PARRIED and (result == null or result.dealt > 0.0):
		fire(ItemAbility.Trigger.ON_HURT)


func _on_state_changed(new_state: int) -> void:
	if new_state == Player.State.DODGE:
		fire(ItemAbility.Trigger.ON_DODGE)


static func _combat_of(target: Node) -> Combatant:
	if target == null or not is_instance_valid(target) or not target.has_method(&"get_combatant"):
		return null
	return target.call(&"get_combatant") as Combatant


static func _alive(target: Node) -> bool:
	var combat: Combatant = _combat_of(target)
	return combat != null and not combat.is_dead()
