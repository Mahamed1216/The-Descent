class_name Duel
extends RefCounted
## Two characters fighting in a lit room until one falls (decision 0073), for judging whether any
## class beats every other. The numbers are the game's own and the rules the instance server's:
## its tick, a swing landing once its wind-up is done, a bolt flying until it strikes or its reach
## runs out, a spell landing as its cast ends. The choices are [DuelTactics]'.
##
## Nothing of the dark, doors, corridors or the floor's creatures is here, all of which change a
## real fight; the report says so beside every number.

const TICK: float = 1.0 / 30.0
## The room: eighteen tiles by twelve, a middling chamber; and how far apart the two stand at first.
const ROOM: Rect2 = Rect2(0.0, 0.0, 576.0, 384.0)
const START_GAP: float = 320.0
## How long a duel may run before it is called a draw, in seconds.
const LONGEST: float = 120.0
## A delver's body radius (`net_delver.tscn`), which keeps two bodies apart and off the walls.
const BODY: float = 20.0
## How far either side's skill strays from the duel's, either way.
const SKILL_SPREAD: float = 0.15


## A bolt in flight: an arrow or a spell, judged from where it was loosed.
class Flight:
	extends RefCounted

	var owner: int = 0
	var origin: Vector2 = Vector2.ZERO
	var position: Vector2 = Vector2.ZERO
	var direction: Vector2 = Vector2.RIGHT
	var blow: AttackDefinition = null
	var amount_scale: float = 1.0
	var guard_break: float = 1.0
	var travelled: float = 0.0


var now: float = 0.0
var sides: Array[Duelist] = []
var tactics: Array[DuelTactics] = []
var bolts: Array[Flight] = []

var _history: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var _aims: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _rng: DeterministicRng = null


## A duel of [param first] against [param second], drawn from [param rng_seed], both sides at
## [param skill] (nought to one), or at a skill drawn from the seed when below nought.
static func between(
	first: ClassDefinition, second: ClassDefinition, rng_seed: int, skill: float = -1.0
) -> Duel:
	var duel: Duel = Duel.new()
	duel._rng = DeterministicRng.new(rng_seed)
	var sure: float = skill if skill >= 0.0 else duel._rng.next_float(0.2, 0.9)
	var middle: Vector2 = ROOM.get_center()
	var drift: Vector2 = Vector2(0.0, duel._rng.next_float(-60.0, 60.0))
	duel.sides = [
		Duelist.of(first, middle - Vector2(START_GAP * 0.5, 0.0) + drift),
		Duelist.of(second, middle + Vector2(START_GAP * 0.5, 0.0) - drift),
	]
	for side in 2:
		duel.sides[side].facing = (duel.sides[1 - side].position - duel.sides[side].position)
		duel.sides[side].facing = duel.sides[side].facing.normalized()
		# Each side a little better or worse on the day, so neither is the other's mirror.
		var own: float = clampf(sure + duel._rng.next_float(-SKILL_SPREAD, SKILL_SPREAD), 0.0, 1.0)
		duel.tactics.append(
			DuelTactics.for_duelist(duel.sides[side], own, duel._rng.derive("side %d" % side))
		)
	return duel


func arena() -> Rect2:
	return ROOM


## Fights it out, and says how it went: see [method result].
func run() -> Dictionary:
	while now < LONGEST and not sides[0].is_dead() and not sides[1].is_dead():
		step()
	return result()


## How it went: the winning side (nought or one, or below nought for a draw), how long it took,
## and what each side had left and dealt.
func result() -> Dictionary:
	var winner: int = -1
	if sides[0].is_dead() != sides[1].is_dead():
		winner = 1 if sides[0].is_dead() else 0
	return {
		"winner": winner,
		"seconds": now,
		"health": [sides[0].health.get_ratio(), sides[1].health.get_ratio()],
		"dealt": [sides[0].dealt, sides[1].dealt],
		"blocks": [sides[0].blocks, sides[1].blocks],
		"parries": [sides[0].parries, sides[1].parries],
	}


## One tick of the fight.
func step() -> void:
	now += TICK
	for side in 2:
		_history[side].append(sides[side].position)
	var intents: Array[DuelTactics.Intent] = []
	for side in 2:
		intents.append(tactics[side].decide(sides[side], sides[1 - side], side, self))
	for side in 2:
		_act(side, intents[side])
	for side in 2:
		_move(sides[side], intents[side])
	_part()
	for side in 2:
		sides[side].tick(TICK)
	for side in 2:
		_land(side)
	_fly()


## Where side [param side] stood [param delay] seconds ago.
func seen(side: int, delay: float) -> Vector2:
	var past: PackedVector2Array = _history[side]
	if past.is_empty():
		return sides[side].position
	var back: int = clampi(roundi(delay / TICK), 0, past.size() - 1)
	return past[past.size() - 1 - back]


## How side [param side] was moving [param delay] seconds ago.
func seen_velocity(side: int, delay: float) -> Vector2:
	var span: float = TICK * 3.0
	return (seen(side, delay) - seen(side, delay + span)) / span


func _act(side: int, intent: DuelTactics.Intent) -> void:
	var me: Duelist = sides[side]
	_aims[side] = intent.aim
	if intent.drink == &"healing":
		me.drink_healing()
	elif intent.drink == &"mana":
		me.drink_mana()
	if not intent.dodge.is_zero_approx():
		me.dodge(intent.dodge)
	var open_swing: bool = me.swing != null and not me.swing_guarded
	var free: bool = (
		not open_swing
		and me.casting == null
		and me.dodge_left <= 0.0
		and not me.stagger.is_staggered()
	)
	if intent.guard and free and not me.guard.is_raised():
		me.guard.raise_guard(now)
	elif not intent.guard and me.guard.is_raised() and not (me.swing != null and me.swing_guarded):
		me.guard.lower_guard()
	if intent.hold:
		if not me.charging and not me.is_busy():
			me.charging = true
			me.charge_elapsed = 0.0
	elif me.charging:
		_release(me, intent)
	# Facing where it aims, in the eight ways the instance server keeps.
	var toward: Vector2 = intent.aim - me.position
	if not toward.is_zero_approx():
		me.facing = Vector2.RIGHT.rotated(snappedf(toward.angle(), PI / 4.0))


## Lets go of the attack key: a cast for a focus tapped, otherwise the swing the hold makes.
func _release(me: Duelist, intent: DuelTactics.Intent) -> void:
	var held: float = me.charge_elapsed
	me.charging = false
	me.charge_elapsed = 0.0
	var held_weapon: WeaponItem = me.weapon()
	if held_weapon is FocusItem and held < held_weapon.heavy_hold_time:
		if me.begin_cast(intent.spell):
			me.cast_started_at = now
	elif me.begin_swing(held):
		me.swing_started_at = now


func _move(me: Duelist, intent: DuelTactics.Intent) -> void:
	if me.dodge_left > 0.0:
		me.velocity = me.dodge_velocity
		me.dodge_velocity *= exp(-me.movement.dodge_friction_rate * TICK)
	else:
		me.sprinting = (
			intent.sprint
			and me.swing == null
			and me.casting == null
			and not me.charging
			and not me.guard.is_raised()
			and not me.stamina.is_exhausted()
		)
		var wanted: Vector2 = Vector2.ZERO
		if not me.stagger.is_staggered():
			wanted = intent.move.normalized() * me.speed()
		var rate: float = (
			me.movement.acceleration_rate
			if wanted.length() > me.velocity.length()
			else me.movement.friction_rate
		)
		me.velocity = me.velocity.lerp(wanted, 1.0 - exp(-rate * TICK))
	me.position += me.velocity * TICK
	me.position = me.position.clamp(
		ROOM.position + Vector2.ONE * BODY, ROOM.end - Vector2.ONE * BODY
	)


## Keeps the two bodies from standing in each other.
func _part() -> void:
	var gap: Vector2 = sides[1].position - sides[0].position
	var apart: float = gap.length()
	if apart >= BODY * 2.0:
		return
	var push: Vector2 = (
		(gap / apart if apart > 0.001 else Vector2.RIGHT) * (BODY * 2.0 - apart) * 0.5
	)
	sides[0].position -= push
	sides[1].position += push


## Lands side [param side]'s swing once its wind-up is done, and its spell once cast.
func _land(side: int) -> void:
	var me: Duelist = sides[side]
	if me.swing != null:
		if not me.swing_landed and me.swing_elapsed >= me.swing.windup:
			me.swing_landed = true
			if me.swing.is_loosed():
				_loose(side, me.swing, me.effects.weapon_damage_scale)
				if me.weapon().spends_ammo():
					me.arrows -= 1
			else:
				_strike(side)
		if me.swing != null and me.swing_elapsed >= me.swing.total_duration():
			me.swing = null
	if me.casting != null and me.cast_elapsed >= me.casting.cast_time:
		var spell: SpellDefinition = me.casting
		me.casting = null
		if spell.cooldown > 0.0:
			me.cooldowns[spell.id] = spell.cooldown
		_cast(side, spell)


## A swing's blow, on the other if it connects, as [method NetDelver._land_due_blow] lands one.
func _strike(side: int) -> void:
	var me: Duelist = sides[side]
	var them: Duelist = sides[1 - side]
	var blow: AttackDefinition = me.swing
	var index: int = HitResolver.nearest_connecting_index(
		me.position, me.facing, blow, PackedVector2Array([them.position]), HitResolver.BODY_RADIUS
	)
	if index == HitResolver.NONE:
		return
	var packet: DamagePacket = blow.make_packet(me.position)
	packet.amount *= maxf(0.0, me.effects.weapon_damage_scale)
	packet.guard_break = maxf(0.0, me.effects.weapon_guard_break_scale)
	if me.swing_guarded and me.effects.shield != null:
		packet.amount *= me.effects.shield.guarded_strike_share
		packet.stagger *= me.effects.shield.guarded_strike_share
	_deliver(side, packet)


## A spell landing: a bolt loosed, a ward raised, a nova on whatever is near.
func _cast(side: int, spell: SpellDefinition) -> void:
	var me: Duelist = sides[side]
	match spell.kind:
		SpellDefinition.Kind.BOLT:
			_loose(side, spell.blow, 1.0, 1.0)
		SpellDefinition.Kind.WARD:
			me.barrier.raise(spell.ward_amount, spell.ward_seconds)
		SpellDefinition.Kind.NOVA:
			if me.position.distance_to(sides[1 - side].position) <= spell.blow.reach:
				_deliver(side, spell.blow.make_packet(me.position))


func _loose(side: int, blow: AttackDefinition, scale: float, guard_break: float = -1.0) -> void:
	var me: Duelist = sides[side]
	var bolt: Flight = Flight.new()
	bolt.owner = side
	bolt.origin = me.position
	bolt.position = me.position
	var toward: Vector2 = _aims[side] - me.position
	bolt.direction = toward.normalized() if not toward.is_zero_approx() else me.facing
	bolt.blow = blow
	bolt.amount_scale = maxf(0.0, scale)
	bolt.guard_break = me.effects.weapon_guard_break_scale if guard_break < 0.0 else guard_break
	bolts.append(bolt)


## Bolts fly on; one passing close enough to the other side strikes it, judged from where it was
## loosed, and stone or the end of its reach stops the rest.
func _fly() -> void:
	for bolt in bolts.duplicate():
		var target: Duelist = sides[1 - bolt.owner]
		var travel: Vector2 = bolt.direction * bolt.blow.projectile_speed * TICK
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(
			target.position, bolt.position, bolt.position + travel
		)
		if nearest.distance_to(target.position) <= Duelist.BOLT_REACH:
			var packet: DamagePacket = bolt.blow.make_packet(bolt.origin)
			packet.amount *= bolt.amount_scale
			packet.guard_break = bolt.guard_break
			_deliver(bolt.owner, packet)
			bolts.erase(bolt)
			continue
		bolt.position += travel
		bolt.travelled += travel.length()
		if bolt.travelled >= bolt.blow.reach or not ROOM.has_point(bolt.position):
			bolts.erase(bolt)


## [param packet] from side [param side] on the other, counted, and a parry rocking the striker.
func _deliver(side: int, packet: DamagePacket) -> void:
	var them: Duelist = sides[1 - side]
	var before: float = them.health.get_current()
	var outcome: DefenceOutcome = them.take(packet, now)
	sides[side].dealt += before - them.health.get_current()
	if outcome.kind == DefenceOutcome.Kind.PARRIED:
		sides[side].rock(outcome.attacker_stagger)
