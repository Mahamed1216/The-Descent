class_name DuelTactics
extends RefCounted
## What a duelist chooses to do, tick by tick (decision 0073). Chosen by what it holds, never by
## its class's name, as the game's rule is that gear decides what a delver can do: a shield
## fights behind it, a bow keeps its distance, a focus casts, and anything else closes in.
##
## Every choice here is an assumption about how people play, not a measurement, and the report
## says so beside every number it gives. What a duelist knows is what a player could: the other's
## place as it was a reaction ago, and an act the other began only once a reaction has passed.
## It strikes at openings, as players do: a body rocked, out of breath, drawing or casting, or
## still recovering from a swing; and it answers a blow it sees coming with a parry or a dodge.

enum Style { SHIELD, SKIRMISH, ARCHER, CASTER }

## How hurt a duelist must be before it drinks, and the stamina each style keeps back.
const DRINK_BELOW: float = 0.35
const SHIELD_RESERVE: float = 25.0
const RESERVE: float = 10.0
## The distances each style keeps: an archer from 260 to 420, a caster from 180 to 280. Pixels.
const ARCHER_RANGE: Vector2 = Vector2(260.0, 420.0)
const CASTER_RANGE: Vector2 = Vector2(180.0, 280.0)
## Closer than this, an archer looses what it has drawn rather than waiting for a full draw.
const ARCHER_SNAP: float = 150.0
## How long a duelist strafes one way before turning, in seconds.
const STRAFE_SECONDS: Vector2 = Vector2(0.45, 1.1)
## How near a wall counts as having one at the back.
const WALL_NEAR: float = 40.0
## How much a duelist weaves across shots it sees coming while it closes in.
const WEAVE: float = 0.6
## A shield's bearer, in reach with no opening: the chance each tick of a guarded strike, and of
## a heavy blow straight into the other's guard to wear it down.
const PRESS_CHANCE: float = 0.12
const BREAK_CHANCE: float = 0.02
## The share of a quick opening a shield's bearer takes with its guard down, for the full blow,
## rather than behind it.
const OPEN_STRIKE_SHARE: float = 0.5
## How far a step it wants to stand from the other, inside its reach.
const CLOSE_SHARE: float = 0.75


## What a duelist means to do this tick.
class Intent:
	extends RefCounted

	## A direction to move in, of length one or nought.
	var move: Vector2 = Vector2.ZERO
	var sprint: bool = false
	var guard: bool = false
	## The attack key held this tick: a tap is one tick of it.
	var hold: bool = false
	## The spell a tap casts, for a focus.
	var spell: SpellDefinition = null
	var dodge: Vector2 = Vector2.ZERO
	var drink: StringName = &""
	## The point it faces and aims at.
	var aim: Vector2 = Vector2.ZERO


var style: Style = Style.SKIRMISH
## How good it is, nought to one; how soon it sees what the other does; how true it aims; how far
## ahead of a moving target; and how often it parries a blow it sees coming.
var skill: float = 0.5
var reaction: float = 0.24
var aim_error: float = 0.1
var lead: float = 0.5
var parry_chance: float = 0.5

var _rng: DeterministicRng = null
## How long the key is to be held for the act begun, or below nought for none.
var _holding_for: float = -1.0
var _hold_spell: SpellDefinition = null
var _strafe: float = 1.0
var _strafe_left: float = 0.0
var _flank: float = 1.0
## A shield's bearer lowering its guard for a tick, to raise it again into a parry.
var _reraising: bool = false
## The other's swing it has already chosen how to answer, so a parry is tried once a swing.
var _answered: AttackDefinition = null
var _answered_at: float = -1.0
## When the opening now seen was first seen, and how long it takes to be taken this time.
var _open_since: float = -1.0
var _open_wait: float = 0.0


## Tactics for [param duelist] at [param level], from nought (slow, wild) to one (quick, true).
static func for_duelist(duelist: Duelist, level: float, rng: DeterministicRng) -> DuelTactics:
	var tactics: DuelTactics = DuelTactics.new()
	tactics._rng = rng
	tactics.style = style_of(duelist)
	var sure: float = clampf(level, 0.0, 1.0)
	tactics.skill = sure
	tactics.reaction = lerpf(0.32, 0.16, sure)
	tactics.aim_error = deg_to_rad(lerpf(10.0, 3.0, sure))
	tactics.lead = lerpf(0.2, 0.9, sure)
	tactics.parry_chance = lerpf(0.15, 0.65, sure)
	tactics._flank = 1.0 if rng.chance(0.5) else -1.0
	return tactics


## How [param duelist] fights, by what it holds.
static func style_of(duelist: Duelist) -> Style:
	var held: WeaponItem = duelist.weapon()
	if held is FocusItem:
		return Style.CASTER
	if held != null and held.spends_ammo():
		return Style.ARCHER
	if duelist.effects.shield != null:
		return Style.SHIELD
	return Style.SKIRMISH


## What [param me] does this tick against [param them], as side [param side] of [param duel].
func decide(me: Duelist, them: Duelist, side: int, duel: Duel) -> Intent:
	var intent: Intent = Intent.new()
	var seen: Vector2 = duel.seen(1 - side, reaction)
	intent.aim = _aim_at(me, seen, duel.seen_velocity(1 - side, reaction))
	_strafe_left -= Duel.TICK
	if _strafe_left <= 0.0:
		_strafe = -_strafe
		_strafe_left = _rng.next_float(STRAFE_SECONDS.x, STRAFE_SECONDS.y)
	if me.health.get_ratio() < DRINK_BELOW and me.healing_draughts > 0 and not me.is_busy():
		intent.drink = &"healing"
	match style:
		Style.SHIELD:
			_shield(me, them, seen, duel, intent)
		Style.ARCHER:
			_archer(me, them, seen, duel, intent)
		Style.CASTER:
			_caster(me, them, seen, duel, intent)
		_:
			_skirmish(me, them, seen, duel, intent)
	_keep_holding(me, intent)
	return intent


## Behind the shield all the way in; in reach, the guard dropped for a full blow at an opening,
## guarded strikes to press, now and then a heavy blow into the other's guard, and a parry tried
## against a blow seen coming.
func _shield(me: Duelist, them: Duelist, seen: Vector2, duel: Duel, intent: Intent) -> void:
	var gap: float = me.position.distance_to(seen)
	var held: WeaponItem = me.weapon()
	var reach: float = held.light.reach + HitResolver.BODY_RADIUS - 6.0
	intent.guard = true
	intent.move = (seen - me.position).normalized() if gap > reach * CLOSE_SHARE else Vector2.ZERO
	if gap > reach * 1.5 and not _sees_shot_coming(them, duel) and them.swing == null:
		# Far off with nothing coming: the shield down and a run at them, up again at a draw or
		# a cast seen.
		intent.guard = false
		intent.sprint = me.stamina.get_ratio() > 0.4
		return
	if _reraising:
		_reraising = false
	elif _sees_blow_coming(them, me, duel) and _will_parry(them, me, duel):
		# Down for a tick, and up again into the parry.
		intent.guard = false
		_reraising = true
		_holding_for = -1.0
		return
	if _holding_for > 0.0:
		# A full blow is struck with the guard down; a guarded strike keeps it up.
		intent.guard = false
	if gap > reach or _holding_for >= 0.0 or me.is_busy():
		return
	var opening: int = _taken(_opening(them, me, duel), duel)
	var heavy_cost: float = _cost(me, held.heavy)
	if opening == 2 and me.stamina.get_current() > heavy_cost:
		intent.guard = false
		_begin_hold(held.heavy_hold_time + Duel.TICK)
	elif opening == 1 and _rng.chance(OPEN_STRIKE_SHARE):
		intent.guard = false
		_begin_hold(0.0)
	elif me.stamina.get_current() > heavy_cost + SHIELD_RESERVE and _rng.chance(BREAK_CHANCE):
		intent.guard = false
		_begin_hold(held.heavy_hold_time + Duel.TICK)
	elif (
		me.stamina.get_current() > _cost(me, held.light) + SHIELD_RESERVE
		and _rng.chance(PRESS_CHANCE)
	):
		_begin_hold(0.0)


## Closing in fast, weaving across shots, round the side of a raised guard, and blows at openings:
## a heavy one at a big one; a parry or a dodge against a blow seen coming.
func _skirmish(me: Duelist, them: Duelist, seen: Vector2, duel: Duel, intent: Intent) -> void:
	var gap: float = me.position.distance_to(seen)
	var to_them: Vector2 = (seen - me.position).normalized()
	var across: Vector2 = to_them.orthogonal() * _strafe
	var held: WeaponItem = me.weapon()
	var reach: float = held.light.reach + HitResolver.BODY_RADIUS - 6.0
	if _sees_blow_coming(them, me, duel):
		_answer_blow(me, them, duel, intent)
		return
	if gap > reach:
		var weaving: bool = _sees_shot_coming(them, duel)
		intent.move = (to_them + across * (WEAVE if weaving else 0.2)).normalized()
		intent.sprint = gap > 120.0 and me.stamina.get_ratio() > 0.3
		return
	var guarded: bool = (
		them.guard.is_raised()
		and DefenceResolver.faces_attack(them.facing, them.position, me.position, them.block)
	)
	if guarded:
		# Round the side of the guard, where it does not reach.
		intent.move = (to_them.rotated(_flank * 1.9) * 0.9 + to_them * 0.2).normalized()
	elif gap > reach * CLOSE_SHARE:
		intent.move = to_them
	if me.is_busy() or _holding_for >= 0.0:
		return
	var opening: int = _taken(_opening(them, me, duel), duel)
	if opening == 2 and held.heavy != null and me.stamina.get_current() > _cost(me, held.heavy):
		_begin_hold(held.heavy_hold_time + Duel.TICK)
	elif opening >= 1 and me.stamina.get_current() > _cost(me, held.light) + RESERVE:
		_begin_hold(0.0)


## Keeping its distance, drawing to the full and loosing; a snap shot when pressed; out of the way
## of a blow coming.
func _archer(me: Duelist, them: Duelist, seen: Vector2, duel: Duel, intent: Intent) -> void:
	var gap: float = me.position.distance_to(seen)
	var away: Vector2 = (me.position - seen).normalized()
	var across: Vector2 = away.orthogonal() * _strafe
	if _sees_blow_coming(them, me, duel):
		_answer_blow(me, them, duel, intent)
		return
	if gap < ARCHER_RANGE.x:
		intent.move = _slide(me, duel, away * 0.8 + across * 0.5)
		intent.sprint = not me.charging and me.stamina.get_ratio() > 0.3 and gap < ARCHER_SNAP
	elif gap > ARCHER_RANGE.y:
		intent.move = -away
	else:
		intent.move = across
	if me.arrows <= 0 or me.is_busy():
		return
	var cornered: bool = _has_wall_behind(me, duel, away)
	if me.charging:
		if gap < ARCHER_SNAP * 0.7 or (cornered and gap < ARCHER_SNAP):
			_holding_for = 0.0
		return
	if gap < ARCHER_SNAP * 0.7 and not cornered:
		return
	_begin_hold(me.weapon().heavy_hold_time + Duel.TICK)


## A ward before the other closes, bolts while mana lasts, a draught when it does not, the staff
## at an opening, and its distance kept.
func _caster(me: Duelist, them: Duelist, seen: Vector2, duel: Duel, intent: Intent) -> void:
	var gap: float = me.position.distance_to(seen)
	var away: Vector2 = (me.position - seen).normalized()
	var across: Vector2 = away.orthogonal() * _strafe
	var focus: FocusItem = me.weapon() as FocusItem
	var bolt: SpellDefinition = _spell(focus, SpellDefinition.Kind.BOLT)
	var ward: SpellDefinition = _spell(focus, SpellDefinition.Kind.WARD)
	var staff_reach: float = focus.light.reach + HitResolver.BODY_RADIUS - 6.0
	if _sees_blow_coming(them, me, duel):
		_answer_blow(me, them, duel, intent)
		return
	if gap < CASTER_RANGE.x:
		intent.move = _slide(me, duel, away * 0.8 + across * 0.5)
		intent.sprint = gap < 120.0 and me.stamina.get_ratio() > 0.3 and not me.is_busy()
	elif gap > CASTER_RANGE.y:
		intent.move = -away
	else:
		intent.move = across
	if me.is_busy() or _holding_for >= 0.0:
		return
	var spare: float = me.mana.get_current()
	if bolt != null and spare < bolt.mana and me.mana_draughts > 0 and intent.drink.is_empty():
		intent.drink = &"mana"
	elif ward != null and not me.barrier.is_up() and gap < 240.0 and spare >= ward.mana:
		_begin_tap(ward)
	elif bolt != null and spare >= bolt.mana and gap <= bolt.blow.reach * 0.95:
		_begin_tap(bolt)
	elif (
		gap <= staff_reach
		and _taken(_opening(them, me, duel), duel) >= 1
		and me.stamina.get_current() > _cost(me, focus.light) + RESERVE
	):
		_begin_hold(focus.heavy_hold_time + Duel.TICK)


## Answers a blow seen coming, once a swing: a parry if it tries one and the guard has one ready,
## else a dodge out of reach, else the guard for what it blocks.
func _answer_blow(me: Duelist, them: Duelist, duel: Duel, intent: Intent) -> void:
	_holding_for = -1.0
	var away: Vector2 = (me.position - them.position).normalized()
	if _will_parry(them, me, duel) and not me.guard.is_raised():
		intent.guard = true
	elif me.dodge_cooldown <= 0.0 and me.stamina.get_current() > RESERVE * 2.0:
		intent.dodge = _slide(me, duel, away)
	else:
		intent.guard = true


## Whether it tries to parry the swing of [param them] it sees coming: once a swing, by its skill,
## and only if a parry is ready and the blow can be parried.
func _will_parry(them: Duelist, me: Duelist, duel: Duel) -> bool:
	if not me.guard.can_parry_at(duel.now) or not them.swing.parryable:
		return false
	if _answered == them.swing and _answered_at == them.swing_started_at:
		return false
	_answered = them.swing
	_answered_at = them.swing_started_at
	return _rng.chance(parry_chance)


## How open [param them] is to [param me], as seen a reaction late: 2 for a heavy blow's worth
## (rocked, out of breath, drawing or casting, or a long recovery), 1 for a quick one (a short
## recovery, or no guard between them), 0 for none.
func _opening(them: Duelist, me: Duelist, duel: Duel) -> int:
	if them.stagger.is_staggered() or them.stamina.is_exhausted():
		return 2
	if them.casting != null or them.is_drawing():
		return 2
	var held: WeaponItem = me.weapon()
	if them.swing != null and them.swing_landed and not them.swing_guarded:
		var seen_for: float = duel.now - them.swing_started_at - them.swing.windup
		var left: float = them.swing.total_duration() - them.swing_elapsed
		if seen_for >= reaction and held.heavy != null:
			if left > held.heavy_hold_time + held.heavy.windup:
				return 2
		if seen_for >= reaction and left > held.light.windup:
			return 1
	var guarded: bool = (
		them.guard.is_raised()
		and DefenceResolver.faces_attack(them.facing, them.position, me.position, them.block)
	)
	return 0 if guarded or them.swing != null else 1


## [param opening] once it has stood long enough to be taken: a moment's thought after it is first
## seen, longer or shorter each time.
func _taken(opening: int, duel: Duel) -> int:
	if opening <= 0:
		_open_since = -1.0
		return 0
	if _open_since < 0.0:
		_open_since = duel.now
		_open_wait = reaction * _rng.next_float(0.4, 1.0)
	return opening if duel.now - _open_since >= _open_wait else 0


## Holds the key for as long as the act begun takes, then lets it go.
func _keep_holding(me: Duelist, intent: Intent) -> void:
	if _holding_for < 0.0:
		return
	if not intent.dodge.is_zero_approx():
		_holding_for = -1.0
		return
	intent.spell = _hold_spell
	var held: float = me.charge_elapsed if me.charging else 0.0
	intent.hold = not me.charging or held < _holding_for
	if me.charging and not intent.hold:
		_holding_for = -1.0
		_hold_spell = null


func _begin_hold(seconds: float) -> void:
	_holding_for = seconds
	_hold_spell = null


func _begin_tap(spell: SpellDefinition) -> void:
	_holding_for = 0.0
	_hold_spell = spell


## Where to aim: where the other was seen, led by how it was moving and how long a bolt takes to
## get there, and off by the duelist's own unsteadiness.
func _aim_at(me: Duelist, seen: Vector2, moving: Vector2) -> Vector2:
	var flight: float = 0.0
	var held: WeaponItem = me.weapon()
	var bolt: AttackDefinition = null
	if held != null and held.spends_ammo():
		bolt = held.heavy
	elif held is FocusItem:
		var spell: SpellDefinition = _spell(held as FocusItem, SpellDefinition.Kind.BOLT)
		bolt = null if spell == null else spell.blow
	if bolt != null and bolt.projectile_speed > 0.0:
		flight = me.position.distance_to(seen) / bolt.projectile_speed
	var point: Vector2 = seen + moving * flight * lead
	var off: float = _rng.next_float(-1.0, 1.0) * aim_error
	return me.position + (point - me.position).rotated(off)


## Whether a blow of [param them] is coming at [param me], seen in time to answer it: a swing in
## reach, begun at least a reaction ago, that has not yet landed.
func _sees_blow_coming(them: Duelist, me: Duelist, duel: Duel) -> bool:
	var blow: AttackDefinition = them.swing
	if blow == null or blow.is_loosed() or them.swing_landed:
		return false
	if duel.now - them.swing_started_at < reaction:
		return false
	return them.position.distance_to(me.position) <= blow.reach + HitResolver.BODY_RADIUS + 12.0


## Whether [param them] is drawing or casting at this duelist, seen a reaction ago.
func _sees_shot_coming(them: Duelist, duel: Duel) -> bool:
	if them.is_drawing():
		return them.charge_elapsed >= reaction
	if them.casting != null:
		return duel.now - them.cast_started_at >= reaction
	return false


## [param wanted], turned along a wall it would walk into: a duelist backing off slides along the
## stone rather than standing against it.
func _slide(me: Duelist, duel: Duel, wanted: Vector2) -> Vector2:
	var way: Vector2 = wanted.normalized()
	var next: Vector2 = me.position + way * WALL_NEAR
	var room: Rect2 = duel.arena()
	if not room.has_point(next):
		if next.x < room.position.x or next.x > room.end.x:
			way.x = 0.0
		if next.y < room.position.y or next.y > room.end.y:
			way.y = 0.0
		if way.is_zero_approx():
			way = wanted.orthogonal().normalized() * _strafe
	return way.normalized()


func _has_wall_behind(me: Duelist, duel: Duel, away: Vector2) -> bool:
	return not duel.arena().has_point(me.position + away * WALL_NEAR * 1.5)


static func _spell(focus: FocusItem, kind: SpellDefinition.Kind) -> SpellDefinition:
	if focus == null:
		return null
	for spell in focus.spells:
		if spell != null and spell.kind == kind:
			return spell
	return null


static func _cost(me: Duelist, blow: AttackDefinition) -> float:
	return 0.0 if blow == null else blow.stamina_cost * me.effects.stamina_multiplier
