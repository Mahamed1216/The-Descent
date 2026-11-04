class_name Spellcasting
extends Node
## A delver's magic: their mana, the spell chosen from the focus in hand, casting it, and
## meditating. Decision 0071.
##
## A part of the [Player], like [Archery]. The player decides when a cast begins: a tap of the
## attack with a focus in hand. What is here is the rest:
##
## - **Mana** ([ManaPool]) is paid as a cast begins. Casting slows the caster to the focus's
##   attack pace and turns them to their aim, and the spell lands when its cast time is up. A
##   stagger breaks a cast, and half its mana is lost.
## - **The spell chosen** is one of those the focus carries, stepped through with its keys.
## - **What a spell does**: a bolt flies as an arrow does, at the aim, struck through whatever it
##   hits and telling the caster nothing the dark hides; a wisp of light is thrown ahead; a ward
##   is raised about the caster; a nova strikes everything near and in sight.
## - **Meditating**: the key held, standing still, with no light burning in hand. Mana returns
##   fast, and the caster is open: any blow breaks it.

## Emitted when a spell lands: for the picture, and for tests.
signal cast(spell: SpellDefinition)

## How loud a spell is as it lands, in pixels: a word said, and what it does.
const CAST_LOUDNESS: float = 280.0

## Where a bolt leaves the caster's hands: chest height, a little ahead.
const MUZZLE_HEIGHT: float = -20.0
const MUZZLE_AHEAD: float = 20.0

## What the caster's mana is.
var mana: ManaPool = ManaPool.new()

## Which of the focus's spells is chosen, counted round.
var chosen: int = 0

## Whether the caster is meditating now.
var meditating: bool = false

var _player: Player = null
var _casting: SpellDefinition = null
var _elapsed: float = 0.0
## Seconds before each spell can be cast again, by its id.
var _cooldowns: Dictionary = {}
## Whether a blow broke the meditation under way: it is not taken up again until the key is let go
## and pressed anew.
var _broken: bool = false


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		Log.warn("Spellcasting", "expected a Player parent")
		return
	var combat: Combatant = _player.get_combatant()
	combat.staggered.connect(break_cast)
	combat.hit_taken.connect(
		func(_outcome: DefenceOutcome, _result: DamageResult) -> void: struck()
	)


## The focus in hand, or null.
func focus() -> FocusItem:
	return null if _player == null else _player.weapon as FocusItem


## The spell chosen from the focus in hand, or null with none.
func chosen_spell() -> SpellDefinition:
	var held: FocusItem = focus()
	return null if held == null else held.spell_at(chosen)


## Steps the choice [param step] spells on, round the focus's, and says which is chosen.
func choose(step: int) -> void:
	var held: FocusItem = focus()
	if held == null or held.spells.is_empty():
		return
	chosen = posmod(chosen + step, held.spells.size())
	_player.tell("%s, %d mana." % [chosen_spell().display_name, roundi(chosen_spell().mana)])


## Whether a cast is under way.
func is_casting() -> bool:
	return _casting != null


## What the hud shows of the spell chosen: its name and price, or nothing with no focus.
func describe() -> String:
	var spell: SpellDefinition = chosen_spell()
	if spell == null:
		return ""
	var waiting: float = float(_cooldowns.get(spell.id, 0.0))
	if waiting > 0.0:
		return "%s  %ds" % [spell.display_name, ceili(waiting)]
	return "%s  %d" % [spell.display_name, roundi(spell.mana)]


## Begins casting the spell chosen, if there is mana for it and it is ready. Whether it began.
func begin() -> bool:
	var spell: SpellDefinition = chosen_spell()
	if spell == null or is_casting():
		return false
	if float(_cooldowns.get(spell.id, 0.0)) > 0.0:
		_player.tell("%s is not ready." % spell.display_name)
		return false
	if not mana.try_spend(spell.mana):
		_player.tell("Not enough mana.")
		return false
	_casting = spell
	_elapsed = 0.0
	meditating = false
	return true


## Runs [param delta] seconds of the cast under way: when its time is up, the spell lands.
func advance(delta: float) -> void:
	if _casting == null:
		return
	_elapsed += delta
	if _elapsed >= _casting.cast_time:
		var landing: SpellDefinition = _casting
		_casting = null
		_land(landing)


## Breaks the cast under way, as a stagger does: half its mana is lost, half comes back.
func break_cast() -> void:
	if _casting == null:
		return
	mana.restore(_casting.mana * 0.5)
	_casting = null
	if _player != null:
		_player.tell("Your spell is broken.")


## Struck: mana is held back from returning, and meditation is broken until the key is pressed
## again.
func struck() -> void:
	mana.interrupt()
	if meditating:
		_broken = true
	meditating = false


## Runs [param delta] seconds of mana and the spells' waiting: meditating while [param kneeling]
## (the key held, standing still) with no light burning in hand.
func tick(delta: float, kneeling: bool) -> void:
	for id: StringName in _cooldowns.keys():
		_cooldowns[id] = maxf(0.0, float(_cooldowns[id]) - delta)
	var light_burning: bool = (
		_player != null and _player.get_torch() != null and _player.get_torch().lit
	)
	if not kneeling:
		_broken = false
	meditating = kneeling and not _broken and not is_casting() and not light_burning
	mana.tick(delta, meditating)


## How far through the cast under way, from nought to one, or below nought with none: for the
## picture to play its casting by.
func progress() -> float:
	if _casting == null:
		return -1.0
	return clampf(_elapsed / maxf(_casting.cast_time, 0.01), 0.0, 1.0)


## How fast the caster may move: not at all while meditating.
func pace() -> float:
	return 0.0 if meditating else 1.0


func _land(spell: SpellDefinition) -> void:
	if spell.cooldown > 0.0:
		_cooldowns[spell.id] = spell.cooldown
	var towards: Vector2 = _player.archery.aim()
	match spell.kind:
		SpellDefinition.Kind.BOLT:
			_loose(spell.blow, towards)
		SpellDefinition.Kind.LIGHT:
			Wisp.throw(_player.get_parent(), _player.global_position, towards, spell)
		SpellDefinition.Kind.WARD:
			_player.get_combatant().barrier.raise(spell.ward_amount, spell.ward_seconds)
		SpellDefinition.Kind.NOVA:
			_nova(spell.blow)
	NoiseBus.announce(_player, _player.global_position, CAST_LOUDNESS, &"cast")
	cast.emit(spell)


func _loose(blow: AttackDefinition, towards: Vector2) -> void:
	var packet: DamagePacket = blow.make_packet(_player.global_position)
	var muzzle: Vector2 = (
		_player.global_position + Vector2(0.0, MUZZLE_HEIGHT) + towards * MUZZLE_AHEAD
	)
	Bolt.loose(
		_player.get_parent(),
		muzzle,
		towards,
		blow.projectile_speed,
		blow.reach,
		packet,
		blow.projectile_look,
		_player
	)


## Strikes everything within [param blow]'s reach that the caster has a line to, with that blow.
func _nova(blow: AttackDefinition) -> void:
	for body in Spellcasting.within(_player, blow.reach):
		body.call(&"receive_attack", blow.make_packet(_player.global_position))


## Every body that can be struck within [param reach] of [param caster], with nothing but open
## floor between: walls and shut doors stop a nova as they stop light. The caster is not among
## them.
static func within(caster: Node2D, reach: float) -> Array[Node2D]:
	var found: Array[Node2D] = []
	var space: PhysicsDirectSpaceState2D = caster.get_world_2d().direct_space_state
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = reach
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, caster.global_position)
	query.collision_mask = 6
	query.collide_with_areas = false
	var controller: VisibilityController = VisibilityController.find(caster)
	var segments: PackedVector2Array = (
		PackedVector2Array() if controller == null else controller.get_segments()
	)
	for hit: Dictionary in space.intersect_shape(query, 64):
		var body: Node2D = hit.get("collider") as Node2D
		if body == null or body == caster or not body.has_method(&"receive_attack"):
			continue
		if (
			found.has(body)
			or Spellcasting._blocked(caster.global_position, body.global_position, segments)
		):
			continue
		found.append(body)
	return found


static func _blocked(from: Vector2, to: Vector2, segments: PackedVector2Array) -> bool:
	for index in range(0, segments.size() - 1, 2):
		if (
			Geometry2D.segment_intersects_segment(from, to, segments[index], segments[index + 1])
			!= null
		):
			return true
	return false
