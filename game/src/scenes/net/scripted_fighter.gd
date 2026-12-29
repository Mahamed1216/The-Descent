class_name ScriptedFighter
extends RefCounted
## Fights the nearest creature for a scripted player, the way its weapon is meant to be fought
## with, for playtests and films of the game online (Phase 13). It fills a delver's input as a
## keyboard would, a tick at a time, and the instance server decides everything that comes of it.
##
## By what is held, as the duel table's tactics choose (decision 0073):
## - a bow keeps its distance, draws to the full and looses, and snaps a shot when pressed;
## - a focus wards when something closes, casts sparks while mana lasts, asks for a mana draught
##   when it runs out, and swings the staff when cornered;
## - a shield goes in behind it, strikes from behind it, and now and then drops it for a full blow;
## - anything else closes in, strikes twice and steps back.
## A healing draught is asked for when the health its runner tells it falls below a third.

## Asked for a draught of [param kind]: empty for healing, a definition's id otherwise.
signal drink_wanted(kind: String)

## Health below this share asks for a healing draught, once a fight.
const DRINK_BELOW: float = 0.35
## The distances a bow and a focus keep from what they fight, in pixels.
const BOW_RANGE: Vector2 = Vector2(150.0, 320.0)
const FOCUS_RANGE: Vector2 = Vector2(130.0, 260.0)
## Spells on the ash staff, by place: Spark, Wisp Light, Ward.
const SPARK: int = 0
const WARD: int = 2

## The health its runner last told it, as a share of the whole.
var health_ratio: float = 1.0

var _left: float = 0.0
var _clock: float = 0.0
var _next_act: float = 0.0
var _hold_for: float = -1.0
var _held: float = 0.0
var _strafe: float = 1.0
var _turn_at: float = 0.0
var _ward_until: float = 0.0
var _strikes: int = 0
var _back_until: float = 0.0
var _drank: bool = false
var _drank_mana: bool = false


## Fights for [param seconds] more.
func begin(seconds: float) -> void:
	_left = seconds
	_hold_for = -1.0


func is_fighting() -> bool:
	return _left > 0.0


## Fills [param input] for [param delver] for one frame of [param delta], against the creature at
## [param target] ([constant Vector2.INF] for none in sight).
func step(delta: float, delver: NetDelver, input: DelverInput, target: Vector2) -> void:
	_left -= delta
	_clock += delta
	input.sprint = false
	if health_ratio < DRINK_BELOW and not _drank:
		_drank = true
		drink_wanted.emit("")
	if target == Vector2.INF or _left <= 0.0:
		input.steer = Vector2.ZERO
		input.attack = false
		input.block = false
		return
	var gap: Vector2 = target - delver.global_position
	var far: float = gap.length()
	var toward: Vector2 = gap.normalized()
	input.aim = toward
	if _clock >= _turn_at:
		_strafe = -_strafe
		_turn_at = _clock + randf_range(0.6, 1.2)
	var held: WeaponItem = delver.effects.weapon
	if held is FocusItem:
		_cast(delver, input, far, toward)
	elif held != null and held.spends_ammo():
		_shoot(input, far, toward, held)
	elif delver.effects.shield != null:
		_guard(input, far, toward, held)
	else:
		_skirmish(input, far, toward, held)
	_hold(delta, input)


func _shoot(input: DelverInput, far: float, toward: Vector2, bow: WeaponItem) -> void:
	if far < BOW_RANGE.x:
		input.steer = (-toward + toward.orthogonal() * _strafe * 0.4).normalized()
		input.sprint = _hold_for < 0.0 and far < BOW_RANGE.x * 0.6
		if _hold_for >= 0.0 and far < BOW_RANGE.x * 0.5:
			_hold_for = 0.0
	elif far > BOW_RANGE.y:
		input.steer = toward
	else:
		input.steer = toward.orthogonal() * _strafe * 0.5
	if _hold_for < 0.0 and _clock >= _next_act and far >= BOW_RANGE.x * 0.5:
		_press(bow.heavy_hold_time + 0.1, 0.2)


func _cast(delver: NetDelver, input: DelverInput, far: float, toward: Vector2) -> void:
	var focus: FocusItem = delver.effects.weapon as FocusItem
	if far < FOCUS_RANGE.x:
		input.steer = (-toward + toward.orthogonal() * _strafe * 0.5).normalized()
	elif far > FOCUS_RANGE.y:
		input.steer = toward
	else:
		input.steer = toward.orthogonal() * _strafe * 0.6
	if _hold_for >= 0.0 or _clock < _next_act:
		return
	var mana: float = delver.mana.get_current()
	var ward: SpellDefinition = focus.spell_at(WARD)
	var spark: SpellDefinition = focus.spell_at(SPARK)
	if ward != null and far < FOCUS_RANGE.x * 1.2 and _clock >= _ward_until and mana >= ward.mana:
		input.spell = WARD
		_ward_until = _clock + ward.ward_seconds
		_press(0.05, ward.cast_time + 0.15)
	elif spark != null and mana >= spark.mana:
		input.spell = SPARK
		_press(0.05, spark.cast_time + 0.2)
	elif not _drank_mana:
		_drank_mana = true
		drink_wanted.emit("mana_draught")
		_next_act = _clock + 0.4
	elif far < 110.0:
		_press(focus.heavy_hold_time + 0.08, 0.5)


func _guard(input: DelverInput, far: float, toward: Vector2, blade: WeaponItem) -> void:
	var reach: float = blade.light.reach + 12.0
	input.steer = toward if far > reach * 0.7 else Vector2.ZERO
	# The guard is down only for a full blow, held and swung.
	input.block = _hold_for <= 0.05
	if _hold_for >= 0.0 or _clock < _next_act or far > reach:
		return
	_strikes += 1
	if _strikes % 4 == 0 and blade.heavy != null:
		input.block = false
		_press(blade.heavy_hold_time + 0.08, 0.9)
	else:
		_press(0.05, 0.6)


func _skirmish(input: DelverInput, far: float, toward: Vector2, blade: WeaponItem) -> void:
	var reach: float = blade.light.reach + 10.0
	if _clock < _back_until:
		input.steer = (-toward + toward.orthogonal() * _strafe).normalized()
		return
	input.steer = toward if far > reach * 0.6 else toward.orthogonal() * _strafe * 0.4
	input.sprint = far > 160.0
	if _hold_for >= 0.0 or _clock < _next_act or far > reach:
		return
	_strikes += 1
	if _strikes % 3 == 0:
		if blade.heavy != null:
			_press(blade.heavy_hold_time + 0.06, 0.5)
		_back_until = _clock + 0.9
	else:
		_press(0.05, 0.35)


## Holds the attack key for [param seconds], then waits [param after] more before the next act.
func _press(seconds: float, after: float) -> void:
	_hold_for = seconds
	_held = 0.0
	_next_act = _clock + seconds + after


func _hold(delta: float, input: DelverInput) -> void:
	if _hold_for < 0.0:
		input.attack = false
		return
	_held += delta
	input.attack = _held <= maxf(_hold_for, delta)
	if not input.attack:
		_hold_for = -1.0
