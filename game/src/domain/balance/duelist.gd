class_name Duelist
extends RefCounted
## One side of a duel (decision 0073): a character of a class in its kit as it is given, with the
## body's numbers its class sets, under the game's own rules for its guard, stamina, stagger,
## armour, mana and ward. What it chooses to do is [DuelTactics]'; how a fight runs is [Duel]'s.
##
## Built from the pieces the instance server builds a delver from: [ClassKit] for the kit,
## [LoadoutEffects] for what the kit does, [ClassEffects] for the body. A blow is taken as
## [Combatant] takes one: the guard first ([DefenceResolver]), then the ward, then the armour.

const STAMINA_PROFILE: String = "res://src/resources/player/default_stamina_profile.tres"
const MOVEMENT_PROFILE: String = "res://src/resources/player/default_movement_profile.tres"
const BLOCK_PROFILE: String = "res://src/resources/player/default_block_profile.tres"
const HEALING_DRAUGHT: String = "res://src/resources/items/consumables/healing_draught.tres"

## The delver's stagger meter, as `net_delver.tscn` sets it.
const STAGGER_THRESHOLD: float = 60.0
const STAGGER_DECAY: float = 22.0
const STAGGER_SECONDS: float = 0.5

## How close a bolt must pass to strike: its own radius and the delver's body (`bolt.tscn`,
## `net_delver.tscn`).
const BOLT_REACH: float = 28.0

## How much slower a caster moves while casting, and an archer while drawing (decisions 0070
## and 0071): the weapon's attack pace.
const BUSY_PACE_FLOOR: float = 0.3

var definition: ClassDefinition = null
var effects: LoadoutEffects = null
var health: HealthPool = null
var stamina: StaminaPool = null
var stamina_profile: StaminaProfile = null
var movement: MovementProfile = null
var mana: ManaPool = null
var guard: GuardState = null
var block: BlockProfile = null
var stagger: StaggerMeter = null
var barrier: Barrier = Barrier.new()

var position: Vector2 = Vector2.ZERO
var facing: Vector2 = Vector2.RIGHT
var velocity: Vector2 = Vector2.ZERO
var sprinting: bool = false

## What it carries into the fight: its kit's arrows and mana draughts, and the healing draught
## every run is given at the door.
var arrows: int = 0
var mana_draughts: int = 0
var mana_draught_share: float = 0.5
var healing_draughts: int = 1
var healing_share: float = 0.75

## What it is doing: a swing under way, the attack key held, a spell being cast, a dodge.
var swing: AttackDefinition = null
var swing_elapsed: float = 0.0
var swing_landed: bool = false
var swing_guarded: bool = false
var swing_started_at: float = -1.0
var charging: bool = false
var charge_elapsed: float = 0.0
var casting: SpellDefinition = null
var cast_elapsed: float = 0.0
var cast_started_at: float = -1.0
var cooldowns: Dictionary = {}
var dodge_left: float = 0.0
var dodge_cooldown: float = 0.0
var dodge_velocity: Vector2 = Vector2.ZERO
var burning: float = 0.0

## What it did, for the report.
var dealt: float = 0.0
var blocks: int = 0
var parries: int = 0
var hits: int = 0


## A duelist of [param class_definition], in its kit as [ClassKit] makes it, standing at
## [param at].
static func of(class_definition: ClassDefinition, at: Vector2 = Vector2.ZERO) -> Duelist:
	var duelist: Duelist = Duelist.new()
	duelist.definition = class_definition
	duelist.position = at
	var sets: Array[ArmourSet] = []
	for path in DelverPack.ARMOUR_SETS:
		sets.append(load(path) as ArmourSet)
	var loadout: Loadout = Loadout.new(sets, class_definition.carry_capacity)
	var character: Character = Character.new(class_definition.id, 0)
	for item in ClassKit.make(class_definition, character):
		duelist._take_up(loadout, item)
	duelist.effects = LoadoutEffects.of(loadout, 0.0)
	duelist.health = HealthPool.new(class_definition.health)
	duelist.stamina_profile = ClassEffects.stamina(load(STAMINA_PROFILE), class_definition)
	duelist.stamina = StaminaPool.new(duelist.stamina_profile)
	duelist.movement = ClassEffects.movement(load(MOVEMENT_PROFILE), class_definition)
	duelist.mana = ManaPool.new(class_definition.mana)
	duelist.block = (
		duelist.effects.shield.guard if duelist.effects.shield != null else load(BLOCK_PROFILE)
	)
	duelist.guard = GuardState.new(duelist.block)
	duelist.stagger = StaggerMeter.new(STAGGER_THRESHOLD, STAGGER_DECAY, STAGGER_SECONDS)
	var draught: DraughtItem = load(HEALING_DRAUGHT) as DraughtItem
	duelist.healing_share = 0.75 if draught == null else draught.heal_ratio
	return duelist


func is_dead() -> bool:
	return health.is_dead()


func weapon() -> WeaponItem:
	return effects.weapon


## Whether it is swinging, casting, dodging or rocked: anything that stops a new act.
func is_busy() -> bool:
	return swing != null or casting != null or dodge_left > 0.0 or stagger.is_staggered()


## Whether its bow is drawn back, the key held.
func is_drawing() -> bool:
	return charging and weapon() != null and weapon().spends_ammo()


## How fast it moves now, by what it is doing, its armour, its class and its load.
func speed() -> float:
	var pace: float = movement.base_speed * effects.move_multiplier
	var held: WeaponItem = weapon()
	if swing != null and held != null:
		pace *= maxf(BUSY_PACE_FLOOR, held.attack_move_multiplier)
	elif casting != null or is_drawing():
		pace *= maxf(BUSY_PACE_FLOOR, 0.5 if held == null else held.attack_move_multiplier)
	elif guard.is_raised():
		pace *= (
			effects.shield.block_move_multiplier
			if effects.shield != null
			else held.block_move_multiplier
		)
	elif sprinting:
		pace *= movement.sprint_multiplier
	return pace


## Begins the swing a key held [param held] seconds and let go would begin, as the instance
## server does ([method DelverActions._read_charge]): behind a raised shield, the light swing with
## the guard kept up. Whether it began.
func begin_swing(held: float) -> bool:
	var held_weapon: WeaponItem = weapon()
	if held_weapon == null or is_busy():
		return false
	if held_weapon.spends_ammo() and arrows <= 0:
		return false
	var guarded: bool = effects.shield != null and guard.is_raised()
	var blow: AttackDefinition = held_weapon.swing_for(0.0 if guarded else held)
	if blow == null or not stamina.try_spend(blow.stamina_cost * effects.stamina_multiplier):
		return false
	swing = blow
	swing_elapsed = 0.0
	swing_landed = false
	swing_guarded = guarded
	if not guarded:
		guard.lower_guard()
	return true


## Begins casting [param spell], paid for up front, as [method DelverActions._begin_cast] does.
func begin_cast(spell: SpellDefinition) -> bool:
	if spell == null or is_busy() or float(cooldowns.get(spell.id, 0.0)) > 0.0:
		return false
	if not mana.try_spend(spell.mana):
		return false
	casting = spell
	cast_elapsed = 0.0
	guard.lower_guard()
	return true


## Dodges along [param direction], as the delver does: a burst that dies away, no guard, and no
## moment it cannot be struck in.
func dodge(direction: Vector2) -> bool:
	if dodge_cooldown > 0.0 or swing != null or casting != null or stagger.is_staggered():
		return false
	if not stamina.try_spend(stamina_profile.dodge_cost * effects.stamina_multiplier):
		return false
	dodge_velocity = direction.normalized() * movement.dodge_speed
	dodge_left = movement.dodge_duration
	dodge_cooldown = movement.dodge_cooldown
	guard.lower_guard()
	charging = false
	return true


## Drinks the healing draught it has, if it has one. Whether it drank.
func drink_healing() -> bool:
	if healing_draughts <= 0 or health.get_ratio() >= 1.0:
		return false
	healing_draughts -= 1
	health.heal(health.get_capacity() * healing_share)
	return true


## Drinks a mana draught, if it has one and is short of mana. Whether it drank.
func drink_mana() -> bool:
	if mana_draughts <= 0 or mana.get_ratio() >= 1.0:
		return false
	mana_draughts -= 1
	mana.restore(mana.get_capacity() * mana_draught_share)
	return true


## Takes a blow at [param now], as [method Combatant.receive] does: what its guard makes of it,
## then its back, its ward and its armour, the burn and the rocking. What the guard made of it.
func take(packet: DamagePacket, now: float) -> DefenceOutcome:
	var phase: int = guard.phase_at(now) if guard.is_raised() else GuardState.Phase.DOWN
	var outcome: DefenceOutcome = DefenceResolver.resolve(
		phase, facing, position, packet, block, stamina.get_current()
	)
	if outcome.stamina_cost > 0.0:
		stamina.drain(outcome.stamina_cost)
	if outcome.kind == DefenceOutcome.Kind.PARRIED:
		parries += 1
		return outcome
	if outcome.kind == DefenceOutcome.Kind.GUARD_BROKEN:
		stagger.force_stagger()
		_interrupt()
	elif outcome.is_defended():
		blocks += 1
	var landed: DamagePacket = packet.duplicate_packet()
	landed.amount = (
		packet.amount
		* outcome.damage_multiplier
		* (packet.backstab if _is_behind(packet.origin) else 1.0)
	)
	landed.amount = barrier.absorb(landed.amount)
	var result: DamageResult = health.apply(landed, effects.resistances)
	if result.dealt > 0.0:
		hits += 1
	burning += (
		packet.burn
		* outcome.damage_multiplier
		* effects.resistances.multiplier_for(DamageType.Kind.FIRE)
	)
	mana.interrupt()
	if stagger.accumulate(packet.stagger * outcome.damage_multiplier * effects.resistances.stagger):
		_interrupt()
	return outcome


## Rocks it by [param amount], unresisted, as a parried swing rocks whoever swung it.
func rock(amount: float) -> void:
	if stagger.accumulate(amount):
		_interrupt()


## Runs its pools and what it is doing on by [param delta] seconds.
func tick(delta: float) -> void:
	if is_drawing():
		stamina.drain(weapon().draw_cost_per_second * effects.stamina_multiplier * delta)
	elif sprinting and velocity.length() > 1.0:
		stamina.drain(stamina_profile.sprint_cost_per_second * effects.stamina_multiplier * delta)
	stamina.tick(delta)
	mana.tick(delta)
	stagger.tick(delta)
	barrier.tick(delta)
	for spell: Variant in cooldowns.keys():
		cooldowns[spell] = maxf(0.0, float(cooldowns[spell]) - delta)
	if burning > 0.0:
		var burnt: float = minf(burning, Combatant.BURN_RATE * delta)
		burning -= burnt
		var flame: DamagePacket = DamagePacket.new()
		flame.amount = burnt
		flame.kind = DamageType.Kind.FIRE
		health.apply(flame, null)
	dodge_left = maxf(0.0, dodge_left - delta)
	dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
	if swing != null:
		swing_elapsed += delta
	if casting != null:
		cast_elapsed += delta
	if charging:
		charge_elapsed += delta


## Puts the kit's [param item] where it is worn, or counts it among what is carried: a shield
## before a torch in the off hand, as a delver going to fight would.
func _take_up(loadout: Loadout, item: ItemInstance) -> void:
	var base: ItemDefinition = item.definition
	if base is AmmoItem:
		arrows += item.charges_remaining
	elif base is ManaDraughtItem:
		mana_draughts += 1
		mana_draught_share = (base as ManaDraughtItem).mana_ratio
	elif base.is_wearable():
		var slot: int = base.slot
		var held: ItemInstance = loadout.get_item(slot)
		if held == null or not held.definition is ShieldItem:
			loadout.equip(slot, item)


## A swing, a cast and the guard, all stopped by a rocking blow: half a broken cast's mana comes
## back, as [method DelverActions._break_cast] gives it.
func _interrupt() -> void:
	if casting != null:
		mana.restore(casting.mana * 0.5)
	swing = null
	casting = null
	charging = false
	charge_elapsed = 0.0
	guard.lower_guard()


## Whether a blow from [param origin] comes at its back, as [method Combatant.is_behind] judges.
func _is_behind(origin: Vector2) -> bool:
	var from: Vector2 = origin - position
	if from.is_zero_approx() or facing.is_zero_approx():
		return false
	return facing.normalized().dot(from.normalized()) < Combatant.BEHIND
