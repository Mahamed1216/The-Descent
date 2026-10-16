class_name FloorAudio
extends Node
## What a floor sounds like: it listens to what happens on it and plays the cue for each thing,
## from where it happened.
##
## It touches no rule. Everything it hears is already announced: steps, swings, impacts and
## alarms on the [NoiseBus] that creatures hear by; blows, guards and deaths on each
## [Combatant]; doors, loot, traps and gold on their own signals. So the sound a player hears
## is the same noise a creature hears, and plate is louder than leather to both.
##
## A sound from beyond a wall is quieter, so a fight in the next room is heard through the
## stone, muffled. Creatures speak through their [member EnemyDefinition.voice]. The music
## comes up only for a fight worth it, by how much is chasing the player, and goes back down
## once it is over. See decision 0033.

## How much creature health must be chasing the player before the fight music comes up, how
## near it must be, and how long a fight must be over before the music goes.
const COMBAT_THREAT: float = 120.0
const ENGAGED_RANGE: float = 640.0
const COMBAT_HOLD: float = 8.0
const THREAT_EVERY: float = 0.5

## The fight music of a floor that names none of its own (decision 0067).
const FIGHT_MUSIC: StringName = &"music_combat"

## How much quieter a sound is for each wall between it and the listener, and the most.
const WALL_DB: float = -6.0
const WALLS_HEARD: int = 3

## The least time between two alerts from one creature, so one that loses and finds the
## player again does not shout every time.
const ALERT_GAP: float = 6.0

## The loudness a walking step is announced at, which plays at the cue's own volume; louder
## steps (sprinting, plate) play louder, quieter ones quieter.
const STEP_REFERENCE: float = 272.0

## Which cue each kind of noise on the bus plays, when the noise is not a creature's or the
## player's own step or swing.
const NOISES: Dictionary = {
	&"impact": &"impact_heavy",
	&"landing": &"thud",
	&"drop": &"thud",
	&"loose": &"loose",
	&"blink": &"blink",
	&"roar": &"fire_roar",
	&"knock": &"knock",
	&"alarm": &"ward",
	&"rift": &"rift",
	&"search": &"search",
	&"rope": &"rope",
	&"break": &"break",
}

## Which cue each kind of trap plays as it is sprung, by its script's class.
const TRAPS: Dictionary = {
	&"Trap": &"trap_spikes",
	&"GasVent": &"trap_gas",
	&"WebSnare": &"trap_web",
	&"Caltrops": &"trap_caltrops",
	&"CurseSigil": &"curse",
}

## What a blow sounds like landing on each voice: bone, stone, plate or flesh.
const BODIES: Dictionary = {
	&"skeleton": &"hit_bone",
	&"stone": &"hit_stone",
	&"soldier": &"hit_metal",
	&"revenant": &"hit_metal",
}

## The floor's ambience bed and fight music, set when the floor is entered.
var ambience: StringName = &""
var fight_music: StringName = FIGHT_MUSIC

var _listener: Node2D = null
var _visibility: VisibilityController = null
var _calm_left: float = 0.0
var _threat_left: float = 0.0
var _in_combat: bool = false
var _alerted: Dictionary = {}


## Starts the floor's sound: its ambience, and listening to everything on it from where
## [param listener] stands, with [param fight_cue] for a fight worth it.
func start(
	listener: Node2D,
	visibility: VisibilityController,
	ambience_cue: StringName,
	fight_cue: StringName = FIGHT_MUSIC
) -> void:
	_listener = listener
	_visibility = visibility
	ambience = ambience_cue
	fight_music = fight_cue
	AudioService.play_music(&"")
	AudioService.play_ambience(ambience)
	var bus: NoiseBus = NoiseBus.find(self)
	if bus != null and not bus.noise_emitted.is_connected(_on_noise):
		bus.noise_emitted.connect(_on_noise)
	get_tree().node_added.connect(_watch)
	_watch_all(get_tree().current_scene if get_tree().current_scene != null else get_parent())


func _exit_tree() -> void:
	if get_tree() != null and get_tree().node_added.is_connected(_watch):
		get_tree().node_added.disconnect(_watch)


func _process(delta: float) -> void:
	_threat_left -= delta
	if _threat_left > 0.0:
		return
	_threat_left = THREAT_EVERY
	var engaged: bool = threat() >= COMBAT_THREAT
	if engaged:
		_calm_left = COMBAT_HOLD
	else:
		_calm_left -= THREAT_EVERY
	if engaged and not _in_combat:
		_in_combat = true
		AudioService.play_music(fight_music, 1.0)
	elif _in_combat and _calm_left <= 0.0:
		_in_combat = false
		AudioService.play_music(&"", 4.0)


## How much creature health is chasing or striking at the listener from near enough to count.
func threat() -> float:
	if _listener == null or not is_instance_valid(_listener):
		return 0.0
	var total: float = 0.0
	for node: Variant in get_tree().get_nodes_in_group(Enemy.GROUP):
		if not is_instance_valid(node):
			continue
		var enemy: Enemy = node as Enemy
		if enemy == null or not [Enemy.State.CHASE, Enemy.State.ATTACK].has(enemy.state):
			continue
		if enemy.global_position.distance_to(_listener.global_position) <= ENGAGED_RANGE:
			total += enemy.definition.health
	return total


## Whether the fight music is up.
func is_in_combat() -> bool:
	return _in_combat


## Plays cue [param id] from [param at], quieter for every wall between it and the listener.
func play(id: StringName, at: Vector2, volume_offset: float = 0.0) -> AudioStreamPlayer2D:
	# Beyond earshot it would play silent: not played at all, and no walls counted for it.
	var cue: SoundCue = null if AudioService.bank == null else AudioService.bank.cue(id)
	if cue == null:
		return null
	if _listener != null and is_instance_valid(_listener):
		if _listener.global_position.distance_to(at) > cue.max_distance:
			return null
	return AudioService.play_at(id, at, get_parent(), volume_offset + _walls_db(at))


## How much quieter a sound at [param at] is for the walls between it and the listener.
func _walls_db(at: Vector2) -> float:
	if _visibility == null or _listener == null or not is_instance_valid(_listener):
		return 0.0
	var from: Vector2 = _listener.global_position
	var segments: PackedVector2Array = _visibility.get_segments()
	var walls: int = 0
	for index in range(0, segments.size() - 1, 2):
		if Geometry2D.segment_intersects_segment(from, at, segments[index], segments[index + 1]):
			walls += 1
			if walls >= WALLS_HEARD:
				break
	return WALL_DB * float(walls)


func _watch_all(root: Node) -> void:
	if root == null:
		return
	_watch(root)
	for child in root.get_children():
		_watch_all(child)


## Listens to whatever [param node] is, if it is anything that makes a sound.
func _watch(node: Node) -> void:
	if node is Combatant:
		_watch_body(node as Combatant)
	elif node is Enemy:
		var enemy: Enemy = node as Enemy
		_connect(enemy.state_changed, _on_enemy_state.bind(enemy))
	elif node is Door:
		var door: Door = node as Door
		_connect(door.open_changed, _on_door.bind(door))
		_connect(
			door.refused, func(_actor: Node) -> void: play(&"door_locked", door.global_position)
		)
	elif node is Trap:
		var trap: Trap = node as Trap
		_connect(trap.triggered, func(_victim: Node) -> void: _on_trap(trap))
	elif node is LootSource:
		var source: LootSource = node as LootSource
		_connect(source.looted, func(_a: Node, _d: Array[ItemInstance]) -> void: _opened(source))
	elif node is GroundItem:
		var item: GroundItem = node as GroundItem
		_connect(item.taken, func(_a: Node, _i: ItemInstance) -> void: _picked_up(item))
	elif node is GoldPile:
		var gold: GoldPile = node as GoldPile
		_connect(gold.interacted, func(_a: Node) -> void: _coins(gold))
	elif node is LightableProp:
		var prop: LightableProp = node as LightableProp
		_connect(prop.interacted, func(_a: Node) -> void: _lit(prop))
	elif node is Rift or node is FirePatch:
		_loop_on(node as Node2D, &"rift_hum" if node is Rift else &"fire_loop")


func _watch_body(combat: Combatant) -> void:
	_connect(combat.hit_taken, _on_hit.bind(combat))
	_connect(combat.guard_broken, func() -> void: _at_body(combat, &"guard_break"))
	_connect(combat.parried, func(_stagger: float) -> void: _at_body(combat, &"parry"))
	_connect(combat.died, _on_died.bind(combat))


static func _connect(source: Signal, handler: Callable) -> void:
	if not source.is_connected(handler):
		source.connect(handler)


func _on_noise(event: NoiseEvent) -> void:
	var source: Node = event.source
	var loud: float = clampf(linear_to_db(event.loudness / STEP_REFERENCE), -9.0, 6.0)
	if source is Player:
		match event.kind:
			&"footstep":
				play(&"step_player", event.position, loud)
			&"swing":
				play(&"swing", event.position)
			_:
				_play_noise(event)
		return
	if source is Enemy:
		var voice: StringName = (source as Enemy).definition.voice
		match event.kind:
			&"footstep":
				play(_voice_or(voice, &"step"), event.position, loud)
				return
			&"swing":
				play(&"swing", event.position)
				_say(source as Enemy, &"attack")
				return
			&"waking":
				_say(source as Enemy, &"alert")
				return
			&"death":
				return
	_play_noise(event)


func _play_noise(event: NoiseEvent) -> void:
	var cue: StringName = NOISES.get(event.kind, &"")
	if cue != &"":
		play(cue, event.position)


func _on_enemy_state(new_state: int, enemy: Enemy) -> void:
	if new_state != Enemy.State.CHASE or not is_instance_valid(enemy):
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	var key: int = enemy.get_instance_id()
	if now - float(_alerted.get(key, -100.0)) < ALERT_GAP:
		return
	_alerted[key] = now
	_say(enemy, &"alert")


func _on_hit(outcome: DefenceOutcome, result: DamageResult, combat: Combatant) -> void:
	var body: Node2D = combat.get_parent() as Node2D
	if body == null:
		return
	match outcome.kind:
		DefenceOutcome.Kind.BLOCKED:
			play(&"block", body.global_position)
			return
		DefenceOutcome.Kind.PARRIED, DefenceOutcome.Kind.GUARD_BROKEN:
			return
	if result != null and result.dealt <= 0.0:
		return
	var enemy: Enemy = body as Enemy
	if enemy != null:
		play(BODIES.get(enemy.definition.voice, &"hit_flesh"), body.global_position)
		if result == null or not result.killed:
			_say(enemy, &"hurt")
	else:
		play(&"hit_flesh", body.global_position)
		if result == null or not result.killed:
			play(&"player_hurt", body.global_position)


func _on_died(combat: Combatant) -> void:
	var body: Node2D = combat.get_parent() as Node2D
	if body is Enemy:
		_say(body as Enemy, &"death")
	elif body != null:
		play(&"player_death", body.global_position)


func _on_door(open: bool, door: Door) -> void:
	play(&"door_open" if open else &"door_close", door.global_position)


func _on_trap(trap: Trap) -> void:
	var script: Script = trap.get_script()
	var kind: StringName = &"Trap" if script == null else script.get_global_name()
	var cue: StringName = TRAPS.get(kind, &"")
	if cue != &"":
		play(cue, trap.global_position)


func _opened(source: LootSource) -> void:
	play(&"loot_open", source.global_position)


func _picked_up(item: GroundItem) -> void:
	play(&"pickup", item.global_position)


func _coins(gold: GoldPile) -> void:
	play(&"coins", gold.global_position)


func _lit(prop: LightableProp) -> void:
	play(&"light" if prop.is_lit() else &"snuff", prop.global_position)


func _at_body(combat: Combatant, cue: StringName) -> void:
	var body: Node2D = combat.get_parent() as Node2D
	if body != null:
		play(cue, body.global_position)


## A creature saying [param line] in its own voice.
func _say(enemy: Enemy, line: StringName) -> void:
	if enemy == null or not is_instance_valid(enemy) or AudioService.bank == null:
		return
	var cue: SoundCue = AudioService.bank.voice_cue(enemy.definition.voice, line)
	if cue != null:
		play(cue.id, enemy.global_position)


## [param voice]'s own cue for [param line] if it has one, else the generic creature's.
func _voice_or(voice: StringName, line: StringName) -> StringName:
	var own: StringName = StringName("%s_%s" % [voice, line])
	if AudioService.bank != null and AudioService.bank.has_cue(own):
		return own
	return StringName("creature_%s" % line)


## A sound that keeps going for as long as [param node] is there: a fire's crackle, a rift's
## hum. Heard only near it.
func _loop_on(node: Node2D, id: StringName) -> void:
	if AudioService.bank == null or node.has_node(^"Loop"):
		return
	var cue: SoundCue = AudioService.bank.cue(id)
	if cue == null or cue.streams.is_empty():
		return
	var player: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
	player.name = "Loop"
	player.stream = cue.pick(randf())
	player.bus = cue.bus
	player.volume_db = cue.volume_db
	player.max_distance = cue.max_distance
	player.autoplay = true
	node.add_child.call_deferred(player)
