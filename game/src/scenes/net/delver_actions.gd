class_name DelverActions
extends Node
## What a delver online does besides walking: swinging, guarding and dodging (decision 0055).
##
## By the offline rules: a tap of the attack key is the weapon's light swing and a hold of it the
## heavy one, chosen on release; a swing holds the delver back and drops a guard that is not
## behind a shield; a raised guard slows them and rules out sprinting; a dodge is a committed
## burst bought with stamina, with a cooldown. All of it is part of the delver's rollback state,
## kept here, so its own player feels a swing, a guard or a dodge at once, as the instance server
## will decide it, and winds back with the rest when the server's answer comes.
##
## Where a blow lands, and what it does, is not decided here: the instance server lands each
## swing once, by [member swing_id], when its blow can land.
##
## A bow is drawn by the same hold (decision 0070): the draw costs stamina while it is held and
## slows the archer, and a release before full draw is the snap shot. Whether there is an arrow to
## loose is the server's to say, since the bag is the server's.
##
## A focus casts on a tap (decision 0071): the spell chosen is paid for in mana as the cast begins,
## the cast slows the caster, and a stagger breaks it for half its mana. Holding the meditation
## key standing still with no light burning brings mana back fast and leaves the caster open, no
## guard raised. Mana is part of the rollback state, as stamina is; what the spell does, the
## instance server alone decides, once a cast, when it is done.

enum Swing { NONE, LIGHT, HEAVY }

## Rollback state. Which swing is under way and how many ticks into it; a number counting every
## swing begun, so each lands once; whether it is struck from behind a raised shield.
var swing: int = Swing.NONE
var swing_ticks: int = 0
var swing_id: int = 0
var swing_guarded: bool = false
## How many ticks the attack key has been held, deciding which swing it becomes.
var charge_ticks: int = 0
## Whether the guard is up.
var guard_up: bool = false
## Ticks left of the dodge under way, and before another can begin; and how many dodges the input
## had asked for when last read, so a press is a dodge once.
var dodge_ticks: int = 0
var dodge_cooldown_ticks: int = 0
var dodges_seen: int = 0
## The spell being cast, by its place among the focus's, or below nought for none, and how many
## ticks into it; a number counting every cast begun; and the number and spell of the last cast to
## be done, for the server to land once.
var cast_spell: int = -1
var cast_ticks: int = 0
var cast_id: int = 0
var cast_done_id: int = 0
var cast_done_spell: int = -1
## Ticks before a spell that must wait can be cast again, and which spell it is.
var cooldown_ticks: int = 0
var cooldown_spell: int = -1
## Whether meditating, and whether a blow broke the meditation under way: not taken up again until
## the key is let go and pressed anew.
var meditating: bool = false
var meditation_broken: bool = false


## How a tick of actions leaves the delver's walking.
class Step:
	extends RefCounted

	## How much of its steering it moves by, and whether it may sprint.
	var throttle: float = 1.0
	var may_sprint: bool = true
	## Whether it is mid dodge, carried by its burst rather than its steering; and the velocity a
	## dodge begun this tick sets off at.
	var dodging: bool = false
	var dodge_velocity: Vector2 = Vector2.ZERO


## Runs one tick of [param delta] seconds from what [param input] holds: the attack and block keys,
## and how many dodges have ever been asked for. Its steering and [param facing] say which way a
## dodge goes; [param effects] is what the delver wields; [param stamina] pays, by
## [param stamina_profile]'s prices. [param able] is false while the delver is staggered or dead,
## which cancels everything. [param mana] pays for spells, and [param lit] says whether a light
## burns in hand, which rules out meditating.
func tick(
	input: DelverInput,
	facing: Vector2,
	effects: LoadoutEffects,
	stamina: StaminaPool,
	movement: MovementProfile,
	stamina_profile: StaminaProfile,
	delta: float,
	able: bool = true,
	mana: ManaPool = null,
	lit: bool = false
) -> Step:
	var attack: bool = input.attack
	var block: bool = input.block
	var dodges: int = input.dodges
	var step: Step = Step.new()
	dodge_cooldown_ticks = maxi(0, dodge_cooldown_ticks - 1)
	cooldown_ticks = maxi(0, cooldown_ticks - 1)
	if not able:
		_break_cast(effects, mana)
		cancel()
		dodges_seen = dodges
		step.throttle = 0.0
		step.may_sprint = false
		if mana != null:
			mana.tick(delta)
		return step
	if swing != Swing.NONE:
		_advance_swing(effects, delta)
	if cast_spell >= 0:
		_advance_cast(effects, delta)
	_read_charge(attack, effects, stamina, delta, input.spell, mana)
	_read_meditation(input, lit)
	if mana != null:
		mana.tick(delta, meditating)
	if dodge_ticks > 0:
		dodge_ticks -= 1
		step.dodging = true
		guard_up = false
		dodges_seen = dodges
		return step
	if swing == Swing.NONE:
		guard_up = block and not meditating
	var steering: Vector2 = DelverStep.clean_steering(input.steer)
	var price: float = stamina_profile.dodge_cost * effects.stamina_multiplier
	_read_dodge(dodges, steering, facing, price, stamina, movement, delta, step)
	if step.dodging:
		return step
	if swing != Swing.NONE or is_drawing(effects) or cast_spell >= 0:
		step.throttle = 1.0 if effects.weapon == null else effects.weapon.attack_move_multiplier
		step.may_sprint = false
	elif meditating:
		step.throttle = 0.0
		step.may_sprint = false
	elif guard_up:
		step.throttle = guard_move_multiplier(effects)
		step.may_sprint = false
	return step


## Whether a bow is held drawn: the attack held with a weapon that spends arrows, and no swing
## under way.
func is_drawing(effects: LoadoutEffects) -> bool:
	return charge_ticks > 0 and swing == Swing.NONE and Archery.is_bow(effects.weapon)


## The blow of the swing under way, or null.
func current_attack(effects: LoadoutEffects) -> AttackDefinition:
	if swing == Swing.NONE or effects == null or effects.weapon == null:
		return null
	return effects.weapon.heavy if swing == Swing.HEAVY else effects.weapon.light


## Seconds into the swing under way, at [param delta] seconds a tick.
func swing_seconds(delta: float) -> float:
	return float(swing_ticks) * delta


## Drops everything under way: a stagger, or a death.
func cancel() -> void:
	cast_spell = -1
	cast_ticks = 0
	meditating = false
	swing = Swing.NONE
	swing_ticks = 0
	swing_guarded = false
	charge_ticks = 0
	guard_up = false
	dodge_ticks = 0


## How fast a delver moves with its guard up, as a share of its pace: behind a shield by the
## shield's measure; otherwise by the weapon's, as offline.
static func guard_move_multiplier(effects: LoadoutEffects) -> float:
	if effects.shield != null:
		return effects.shield.block_move_multiplier
	return 1.0 if effects.weapon == null else effects.weapon.block_move_multiplier


func _advance_swing(effects: LoadoutEffects, delta: float) -> void:
	swing_ticks += 1
	var blow: AttackDefinition = current_attack(effects)
	if blow == null or swing_seconds(delta) >= blow.total_duration():
		swing = Swing.NONE
		swing_ticks = 0
		swing_guarded = false


## A blow broke the meditation under way: it is not taken up again until the key is pressed anew.
func break_meditation() -> void:
	if meditating:
		meditation_broken = true
	meditating = false


## The spell of the cast under way, or the last one done, by its place [param index] among the
## focus's in [param effects]; null with no focus.
static func spell_of(effects: LoadoutEffects, index: int) -> SpellDefinition:
	var focus: FocusItem = null if effects == null else effects.weapon as FocusItem
	return null if focus == null or index < 0 else focus.spell_at(index)


func _read_meditation(input: DelverInput, lit: bool) -> void:
	if not input.meditate:
		meditation_broken = false
	var still: bool = DelverStep.clean_steering(input.steer) == Vector2.ZERO
	var busy: bool = swing != Swing.NONE or cast_spell >= 0 or dodge_ticks > 0
	meditating = input.meditate and still and not busy and not lit and not meditation_broken


func _begin_cast(effects: LoadoutEffects, index: int, mana: ManaPool) -> void:
	var focus: FocusItem = effects.weapon as FocusItem
	if focus == null or focus.spells.is_empty() or mana == null:
		return
	var chosen: int = posmod(index, focus.spells.size())
	if cooldown_ticks > 0 and cooldown_spell == chosen:
		return
	if not mana.try_spend(focus.spell_at(chosen).mana):
		return
	cast_spell = chosen
	cast_ticks = 0
	cast_id += 1
	guard_up = false
	meditating = false


func _advance_cast(effects: LoadoutEffects, delta: float) -> void:
	var spell: SpellDefinition = spell_of(effects, cast_spell)
	if spell == null:
		cast_spell = -1
		cast_ticks = 0
		return
	cast_ticks += 1
	if float(cast_ticks) * delta < spell.cast_time:
		return
	cast_done_id = cast_id
	cast_done_spell = cast_spell
	if spell.cooldown > 0.0:
		cooldown_ticks = ceili(spell.cooldown / delta)
		cooldown_spell = cast_spell
	cast_spell = -1
	cast_ticks = 0


## A cast broken under way loses half its mana, and half comes back.
func _break_cast(effects: LoadoutEffects, mana: ManaPool) -> void:
	var spell: SpellDefinition = spell_of(effects, cast_spell)
	if spell != null and mana != null:
		mana.restore(spell.mana * 0.5)


## Holding the key charges a swing; letting go swings it, light or heavy by how long it was held,
## if a swing can begin and the stamina is there. With a focus in hand, a tap casts the spell
## chosen, [param spell] among those it carries, paid for from [param mana].
func _read_charge(
	attack: bool,
	effects: LoadoutEffects,
	stamina: StaminaPool,
	delta: float,
	spell: int = 0,
	mana: ManaPool = null
) -> void:
	if attack:
		charge_ticks += 1
		# Holding a bow drawn costs breath, tick by tick, as offline.
		if is_drawing(effects):
			stamina.drain(effects.weapon.draw_cost_per_second * effects.stamina_multiplier * delta)
		return
	if charge_ticks <= 0:
		return
	var held: float = float(charge_ticks) * delta
	charge_ticks = 0
	if effects.weapon == null or swing != Swing.NONE or dodge_ticks > 0 or cast_spell >= 0:
		return
	if effects.weapon is FocusItem and held < effects.weapon.heavy_hold_time:
		_begin_cast(effects, spell, mana)
		return
	# Behind a raised shield the blade strikes with the guard still up: always the light swing.
	var guarded: bool = effects.shield != null and guard_up
	var blow: AttackDefinition = effects.weapon.swing_for(0.0 if guarded else held)
	if blow == null or not stamina.try_spend(blow.stamina_cost * effects.stamina_multiplier):
		return
	swing = (
		Swing.HEAVY
		if blow == effects.weapon.heavy and blow != effects.weapon.light
		else (Swing.LIGHT)
	)
	swing_ticks = 0
	swing_guarded = guarded
	swing_id += 1
	# Otherwise swinging drops the guard: a weapon cannot be in two places at once.
	if not guarded:
		guard_up = false


func _read_dodge(
	dodges: int,
	steering: Vector2,
	facing: Vector2,
	price: float,
	stamina: StaminaPool,
	movement: MovementProfile,
	delta: float,
	step: Step
) -> void:
	var asked: bool = dodges != dodges_seen
	dodges_seen = dodges
	if not asked or dodge_cooldown_ticks > 0 or swing != Swing.NONE:
		return
	if not stamina.try_spend(price):
		return
	# The dodge commits to a direction: where it steers, or where it faces without steering.
	var direction: Vector2 = steering.normalized() if steering != Vector2.ZERO else facing
	step.dodging = true
	step.dodge_velocity = direction * movement.dodge_speed
	dodge_ticks = maxi(1, ceili(movement.dodge_duration / delta)) - 1
	dodge_cooldown_ticks = ceili(movement.dodge_cooldown / delta)
	guard_up = false
	charge_ticks = 0
