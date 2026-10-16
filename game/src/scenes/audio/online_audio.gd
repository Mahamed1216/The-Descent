class_name OnlineAudio
extends FloorAudio
## What a floor played online sounds like on the player's machine (decision 0067).
##
## Offline, a floor hears everything on it through the [NoiseBus] and the bodies' own signals
## ([FloorAudio]). Online all of that happens on the instance server, and this machine is shown only
## what the player can see ([SeenThings]). So the sounds are taken from what changes in what it is
## shown, from one frame to the next: a creature that starts a swing, cries out as it is struck,
## wakes to the chase or dies; another player who swings, is hurt or falls; a door that opens or
## shuts, something searched, an item or gold taken, a trap sprung; the steps of everything that
## walks; and the player's own steps, swings and wounds.
##
## Nothing out of sight is heard, so no sound gives away what the dark hides, and the server is
## asked for nothing it does not already show. The fight music comes up for a fight worth it, and
## walls between the player and a sound muffle it, both as offline.

## How often a walker's steps fall, walking and sprinting, in seconds; how fast it must be going for
## its steps to be heard, and to be a sprint, in pixels a second; and how much louder a sprinting
## step is, in decibels.
const STEP_EVERY: float = 0.52
const SPRINT_STEP_EVERY: float = 0.32
const HEARD_MOVING: float = 24.0
const SPRINTING: float = 150.0
const SPRINT_DB: float = 3.0

## How near somebody must stand to an item, a key or gold seen gone for it to have been taken, in
## pixels, rather than only found gone on looking again.
const TAKEN_NEAR: float = 96.0

## A new swing begun over the last, by how far its time fell back, in seconds.
const SWING_RESTART: float = 0.05

## Where the player's own steps are kept among the walkers'.
const OWN: int = -1

## What the player is shown.
var things: SeenThings = null

## What there was to hear of each thing shown last frame, by its id: {"kind", "at", ...}.
var _was: Dictionary = {}
## How long until each walker's next step, by its id, the player's own under [constant OWN].
var _steps: Dictionary = {}
## The player's own swing and health last frame.
var _own_swing: float = -1.0
var _own_health: float = -1.0


## Starts the floor's sound for [param listener], the player's own delver, from what [param shown]
## shows: the ambience [param ambience_cue] and, for a fight, [param fight_cue].
func start_online(
	listener: Node2D,
	visibility: VisibilityController,
	shown: SeenThings,
	ambience_cue: StringName,
	fight_cue: StringName = FIGHT_MUSIC
) -> void:
	things = shown
	start(listener, visibility, ambience_cue, fight_cue)
	var own: NetDelver = listener as NetDelver
	if own != null:
		_own_health = _health_of(own)


func _process(delta: float) -> void:
	super(delta)
	listen(delta)


## Hears what changed in what is shown since the last frame, [param delta] seconds ago.
func listen(delta: float) -> void:
	if things == null:
		return
	var now: Dictionary = {}
	var shown: Dictionary = things.shown()
	for id: int in shown:
		var thing: Variant = shown[id]
		if not is_instance_valid(thing):
			continue
		var node: Node2D = thing as Node2D
		var state: Dictionary = _state_of(things.kind_of(id), node)
		if state.is_empty():
			continue
		var was: Dictionary = _was.get(id, {})
		if not was.is_empty():
			_changed(id, node, was, state)
		_walk(id, node, state, delta)
		now[id] = state
	for id: int in _was:
		if not now.has(id):
			_gone(_was[id])
			_steps.erase(id)
	_was = now
	_listen_to_self(delta)


## How much creature health is chasing or striking at the player from near enough to count, of the
## creatures shown.
func threat() -> float:
	if things == null or _listener == null or not is_instance_valid(_listener):
		return 0.0
	var total: float = 0.0
	var shown: Dictionary = things.shown()
	for id: int in shown:
		if things.kind_of(id) != SightLedger.CREATURE or not is_instance_valid(shown[id]):
			continue
		var creature: RemoteCreature = shown[id] as RemoteCreature
		if creature.definition == null:
			continue
		if not [Enemy.State.CHASE, Enemy.State.ATTACK].has(creature.state):
			continue
		if creature.global_position.distance_to(_listener.global_position) <= ENGAGED_RANGE:
			total += creature.definition.health
	return total


## Online, nothing is heard by its own signals: a door here is opened by the server's word, which
## sets it the moment it is first shown as much as when it opens.
func _watch(_node: Node) -> void:
	pass


## What there is to hear of [param thing], shown as [param kind]; nothing for what never sounds.
func _state_of(kind: StringName, thing: Node2D) -> Dictionary:
	var state: Dictionary = {"kind": kind, "at": thing.global_position}
	match kind:
		SightLedger.CREATURE:
			var creature: RemoteCreature = thing as RemoteCreature
			state["state"] = creature.state
			state["health"] = creature.health
			state["swing"] = creature.swing_timing.x
			state["searched"] = creature.searched
		SightLedger.DELVER:
			var delver: RemoteDelver = thing as RemoteDelver
			state["pose"] = delver.pose()
			state["swing"] = delver.swing_timing.x
		SightLedger.DOOR:
			state["closed"] = (thing as Door).closed
		SightLedger.CONTAINER:
			state["searched"] = (thing as LootSource).is_searched()
		SightLedger.REMAINS:
			state["searched"] = (thing as RemoteRemains).searched
		SightLedger.TRAP:
			state["armed"] = (thing as Trap).is_armed()
		SightLedger.ITEM, SightLedger.GOLD, SightLedger.KEY:
			pass
		_:
			return {}
	return state


## What changed in the thing shown as [param id] since last frame, from [param was] to [param now].
func _changed(id: int, thing: Node2D, was: Dictionary, now: Dictionary) -> void:
	var at: Vector2 = now["at"]
	match now["kind"]:
		SightLedger.CREATURE:
			_creature_changed(id, thing as RemoteCreature, was, now)
		SightLedger.DELVER:
			_delver_changed(was, now)
		SightLedger.DOOR:
			if now["closed"] != was["closed"]:
				play(&"door_close" if now["closed"] else &"door_open", at)
		SightLedger.CONTAINER, SightLedger.REMAINS:
			if now["searched"] and not was["searched"]:
				play(&"loot_open", at)
		SightLedger.TRAP:
			if was["armed"] and not now["armed"]:
				_on_trap(thing as Trap)


## A creature struck, dying, swinging, waking to the chase, or its body searched.
func _creature_changed(id: int, creature: RemoteCreature, was: Dictionary, now: Dictionary) -> void:
	if creature.definition == null:
		return
	var voice: StringName = creature.definition.voice
	var at: Vector2 = now["at"]
	if now["state"] == Enemy.State.DEAD:
		if was["state"] != Enemy.State.DEAD:
			play(BODIES.get(voice, &"hit_flesh"), at)
			_speak(voice, &"death", at)
		elif now["searched"] and not was["searched"]:
			play(&"loot_open", at)
		return
	if float(now["health"]) < float(was["health"]) - 0.001:
		play(BODIES.get(voice, &"hit_flesh"), at)
		_speak(voice, &"hurt", at)
	if _began_swing(float(was["swing"]), float(now["swing"])):
		play(&"swing", at)
		_speak(voice, &"attack", at)
	var chasing: Array = [Enemy.State.CHASE, Enemy.State.ATTACK]
	if chasing.has(now["state"]) and not chasing.has(was["state"]):
		_alert(id, voice, at)


## Another player swinging, struck or falling.
func _delver_changed(was: Dictionary, now: Dictionary) -> void:
	var at: Vector2 = now["at"]
	if _began_swing(float(was["swing"]), float(now["swing"])):
		play(&"swing", at)
	if now["pose"] == was["pose"]:
		return
	match now["pose"]:
		&"hit":
			play(&"hit_flesh", at)
			play(&"player_hurt", at)
		&"death":
			play(&"hit_flesh", at)
			play(&"player_death", at)


## A creature waking to the chase, crying out no more often than [constant ALERT_GAP] allows.
func _alert(id: int, voice: StringName, at: Vector2) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - float(_alerted.get(id, -100.0)) < ALERT_GAP:
		return
	_alerted[id] = now
	_speak(voice, &"alert", at)


## Whether a swing began between [param before] and [param now], each a swing's time, or below
## nought for none: one begun from rest, or a new one begun over the last.
static func _began_swing(before: float, now: float) -> bool:
	return now >= 0.0 and (before < 0.0 or now < before - SWING_RESTART)


## The steps of [param thing], shown as [param id], as it moves.
func _walk(id: int, thing: Node2D, state: Dictionary, delta: float) -> void:
	var cue: StringName = &""
	match state["kind"]:
		SightLedger.DELVER:
			cue = &"step_player"
		SightLedger.CREATURE:
			var creature: RemoteCreature = thing as RemoteCreature
			if creature.definition == null or creature.state == Enemy.State.DEAD:
				return
			# Hanging from the ceiling, it is not walking.
			if creature.lift > 0.0:
				return
			cue = _voice_or(creature.definition.voice, &"step")
		_:
			return
	var moving: Variant = thing.get(&"velocity")
	_step(id, cue, state["at"], moving if moving is Vector2 else Vector2.ZERO, delta)


## Plays [param cue] at [param at] each time a walker going at [param velocity] puts a foot down,
## its next step kept under [param key].
func _step(key: int, cue: StringName, at: Vector2, velocity: Vector2, delta: float) -> void:
	var speed: float = velocity.length()
	if speed < HEARD_MOVING:
		_steps[key] = 0.0
		return
	var left: float = float(_steps.get(key, 0.0)) - delta
	if left > 0.0:
		_steps[key] = left
		return
	var sprinting: bool = speed >= SPRINTING
	_steps[key] = SPRINT_STEP_EVERY if sprinting else STEP_EVERY
	play(cue, at, SPRINT_DB if sprinting else 0.0)


## What was shown and is not now: an item, a key or gold taken, if somebody stood beside it.
func _gone(was: Dictionary) -> void:
	var cue: StringName = &""
	match was["kind"]:
		SightLedger.ITEM, SightLedger.KEY:
			cue = &"pickup"
		SightLedger.GOLD:
			cue = &"coins"
		_:
			return
	if _someone_near(was["at"]):
		play(cue, was["at"])


## Whether the player or another player shown stands within [constant TAKEN_NEAR] of [param at].
func _someone_near(at: Vector2) -> bool:
	if _listener != null and is_instance_valid(_listener):
		if _listener.global_position.distance_to(at) <= TAKEN_NEAR:
			return true
	for delver in things.delvers():
		if is_instance_valid(delver) and delver.global_position.distance_to(at) <= TAKEN_NEAR:
			return true
	return false


## The player's own steps, swings and wounds, from their own delver.
func _listen_to_self(delta: float) -> void:
	var own: NetDelver = _listener as NetDelver
	if own == null or not is_instance_valid(own):
		return
	if not own.dead:
		_step(OWN, &"step_player", own.global_position, own.velocity, delta)
	var swing: float = own.swing_timing.x
	if _began_swing(_own_swing, swing):
		play(&"swing", own.global_position)
	_own_swing = swing
	var health: float = _health_of(own)
	if _own_health >= 0.0 and health < _own_health - 0.01:
		play(&"hit_flesh", own.global_position)
		play(&"player_death" if health <= 0.0 else &"player_hurt", own.global_position)
	_own_health = health


static func _health_of(delver: NetDelver) -> float:
	return delver.get_combatant().get_health().get_current()


## A creature of [param voice] saying [param line] at [param at].
func _speak(voice: StringName, line: StringName, at: Vector2) -> void:
	if AudioService.bank == null:
		return
	var cue: SoundCue = AudioService.bank.voice_cue(voice, line)
	if cue != null:
		play(cue.id, at)
