extends Node
## Directs the game's trailer: shots staged on real floors of every biome, played by the real
## game, with captions, cinema bars and its own music, for Godot's movie maker to record.
##
##     Godot --path game --write-movie <out>.avi --fixed-fps 30 res://tools/trailer/trailer.tscn
##
## Every shot is the game playing itself: the delver is steered by simulated input, swings with
## its own attacks, and the creatures hunt it with their own senses. The delver cannot die and
## hits a little harder than it would, so a fight resolves within a shot. Nothing here is used
## by the game.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const GROUND_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const GOLD_SCENE: String = "res://src/scenes/items/gold_pile.tscn"
const INTRO: String = "res://assets/audio/music/dark_intro.ogg"
const BATTLE: String = "res://assets/audio/music/epic_boss_battle.wav"
const ITEMS: String = "res://src/resources/items/"
const ENEMIES: String = "res://src/resources/enemies/"
const SEED: int = 20261003

## The hero's blows land this much harder than they would, so a fight fits in a shot.
const HERO_DAMAGE: float = 2.2

var _overlay: TrailerOverlay = null
var _music: AudioStreamPlayer = null
var _level: Node2D = null
var _player: Player = null
var _plan: FloorPlan = null
var _fighting: bool = false
var _steer: Vector2 = Vector2.ZERO
var _swing_left: float = 0.0
var _staged: Array[Enemy] = []


func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_overlay = TrailerOverlay.new()
	layer.add_child(_overlay)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	add_child(_music)
	_direct()


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	# The hero does not die and does not tire.
	var health: HealthPool = _player.get_combatant().get_health()
	health.heal(health.get_capacity())
	_player.get_stamina().restore(1000.0)
	_apply_steer()
	if _fighting:
		_fight(delta)


# --- The cut ---------------------------------------------------------------------------


func _direct() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Ambience"), -9.0)
	_play_music(INTRO, -3.0)
	await _into_the_dark()
	await _the_door()
	_play_music(BATTLE, -6.0)
	await _first_blood()
	await _biome(4, &"plague_rat", 5, "FLOOR 4", "THE PLAGUE WARRENS", &"gas")
	await _biome(7, &"royal_footman", 2, "FLOOR 7", "THE BLACK FORTRESS", &"bolts")
	await _biome(10, &"web_weaver", 2, "FLOOR 10", "THE SPIDER ABYSS", &"lurker")
	await _biome(13, &"crypt_drake", 1, "FLOOR 13", "THE DRAGON CRYPT", &"fire")
	await _biome(16, &"hollow_witch", 2, "FLOOR 16", "THE VOID", &"horror")
	await _biome(19, &"revenant_guard", 2, "FLOOR 19", "THE ANCIENT CITY", &"sentinel")
	await _loot()
	await _the_choice()
	await _title()
	get_tree().quit(0)


## Black, then a delver with a torch walking out into a catacomb, the dark closing round.
func _into_the_dark() -> void:
	await _load(1)
	_overlay.caption = "BENEATH THE WORLD"
	_overlay.subcaption = "the dark keeps what it takes"
	await _tween(_overlay, "caption_alpha", 1.0, 1.0)
	await _wait(1.6)
	await _tween(_overlay, "caption_alpha", 0.0, 0.8)
	var door: Door = _first_door()
	_tween(_overlay, "fade", 0.0, 2.0)
	_push_in(22.0, 17.0, 9.0)
	if door != null:
		await _walk_to(door.global_position + _door_normal(door) * 70.0, 5.0)
	else:
		_steer = Vector2.UP * 0.6
		await _wait(4.0)
	_steer = Vector2.ZERO


## The door opens on black, and eyes in it.
func _the_door() -> void:
	var door: Door = _first_door()
	var beyond: Vector2 = _player.global_position + Vector2.UP * 300.0
	if door != null:
		beyond = door.global_position - _door_normal(door) * 260.0
	var warrior: EnemyDefinition = load(ENEMIES + "skeleton_warrior.tres")
	var rattler: EnemyDefinition = load(ENEMIES + "skeleton_rattler.tres")
	_spawn(warrior, beyond, false)
	_spawn(rattler, beyond + Vector2(-70.0, 30.0), false)
	_spawn(rattler, beyond + Vector2(70.0, 30.0), false)
	_face(beyond)
	await _wait(0.6)
	if door != null:
		door.closed = false
	await _wait(1.2)
	_overlay.caption = "THE DARK HIDES EVERYTHING"
	_overlay.subcaption = ""
	await _tween(_overlay, "caption_alpha", 1.0, 0.6)
	await _wait(1.6)
	await _tween(_overlay, "caption_alpha", 0.0, 0.4)


## They come out of the dark, and the delver meets them.
func _first_blood() -> void:
	for enemy in _staged:
		_alert(enemy)
	_fighting = true
	_push_in(18.0, 13.5, 9.0)
	await _wait(9.0)
	_fighting = false


## One biome: its floor, its creatures coming for the delver, and the thing it does that no
## other floor does.
func _biome(
	depth: int, creature: StringName, count: int, floor: String, name: String, signature: StringName
) -> void:
	await _cut_to_black(0.25)
	await _load(depth)
	var at: Vector2 = _player.global_position
	var ahead: Vector2 = at + Vector2(0.0, -135.0)
	var definition: EnemyDefinition = load(ENEMIES + String(creature) + ".tres")
	for index in count:
		var offset: Vector2 = FloorBuilder._pack_offset(index, count) * 1.8
		_spawn(definition, ahead + offset, true)
	_light(at + Vector2(0.0, -90.0), 300.0)
	# The Void swallows light; it needs more of it to be seen in.
	if depth >= 16 and depth < 19:
		_light(at + Vector2(-120.0, -140.0), 260.0)
		_light(at + Vector2(120.0, -140.0), 260.0)
	_push_in(17.0, 13.0, 5.0)
	_overlay.caption_low = true
	_overlay.caption = name
	_overlay.subcaption = floor
	_tween(_overlay, "fade", 0.0, 0.25)
	_tween(_overlay, "caption_alpha", 1.0, 0.4)
	_fighting = true
	await _wait(0.8)
	await _signature(signature, at)
	await _wait(3.4)
	_tween(_overlay, "caption_alpha", 0.0, 0.4)
	await _wait(0.4)
	_fighting = false
	_overlay.caption_low = false


func _signature(kind: StringName, at: Vector2) -> void:
	var parent: Node = _player.get_parent()
	match kind:
		&"gas":
			var vent: Trap = (
				(load("res://src/scenes/interactables/gas_vent.tscn") as PackedScene).instantiate()
			)
			parent.add_child(vent)
			vent.global_position = at + Vector2(-90.0, -60.0)
			vent.spring(null)
		&"bolts":
			var bow: EnemyDefinition = load(ENEMIES + "fortress_crossbowman.tres")
			var archer: Enemy = _spawn(bow, at + Vector2(170.0, -150.0), true)
			for shot in 3:
				Bolt.loose(
					parent,
					at + Vector2(-320.0, -40.0 + 30.0 * shot),
					Vector2(1.0, 0.05),
					720.0,
					700.0,
					bow.attack.make_packet(at),
					&"bolt",
					archer
				)
				await _wait(0.35)
		&"lurker":
			var lurker: Enemy = _spawn(
				load(ENEMIES + "abyss_lurker.tres"), at + Vector2(30.0, -40.0), false
			)
			lurker.set_sense_candidate(_player)
		&"fire":
			var jet: Node2D = (
				(load("res://src/scenes/interactables/flame_jet.tscn") as PackedScene).instantiate()
			)
			parent.add_child(jet)
			jet.global_position = at + Vector2(-110.0, -40.0)
			jet.call(&"spring", null)
			Bolt.loose(
				parent,
				at + Vector2(0.0, -260.0),
				Vector2(0.15, 1.0),
				420.0,
				260.0,
				(
					(
						load("res://src/resources/combat/attacks/drake_breath.tres")
						as AttackDefinition
					)
					. make_packet(at)
				),
				&"ember"
			)
		&"horror":
			# Two rifts torn in the floor, and a horror stepping through the Void to the delver.
			var rift: PackedScene = load("res://src/scenes/interactables/rift.tscn")
			var here: Rift = rift.instantiate()
			var there: Rift = rift.instantiate()
			parent.add_child(here)
			parent.add_child(there)
			here.global_position = at + Vector2(-150.0, -30.0)
			there.global_position = at + Vector2(150.0, -30.0)
			Rift.join(here, there)
			var horror: Enemy = _spawn(
				load(ENEMIES + "rift_horror.tres"), at + Vector2(-240.0, -220.0), true
			)
			await _wait(0.7)
			horror.blink_to(at + Vector2(-70.0, -60.0))
		&"sentinel":
			var sentinel: Enemy = _spawn(
				load(ENEMIES + "ancient_sentinel.tres"), at + Vector2(-120.0, -60.0), false
			)
			sentinel.set_sense_candidate(_player)
			_spawn(load(ENEMIES + "lamplighter.tres"), at + Vector2(180.0, -220.0), true)
			var ward: Trap = (
				(load("res://src/scenes/interactables/alarm_glyph.tscn") as PackedScene)
				. instantiate()
			)
			parent.add_child(ward)
			ward.global_position = at + Vector2(40.0, 10.0)
			await _wait(0.8)
			ward.spring(_player)


## The spoils: what the deep gives up, laid out in torchlight.
func _loot() -> void:
	await _cut_to_black(0.3)
	await _load(19)
	var at: Vector2 = _player.global_position
	var shown: Array[String] = [
		"weapons/sunblade.tres",
		"armour/crown_of_the_last_king.tres",
		"lights/lamp_of_the_ancients.tres",
		"organs/oracle_brain.tres",
		"weapons/drakefang_blade.tres",
		"trophies/gilded_idol.tres",
		"trophies/void_shard.tres",
	]
	for index in shown.size():
		var item: GroundItem = (load(GROUND_SCENE) as PackedScene).instantiate()
		item.setup(
			ItemFactory.roll(
				load(ITEMS + shown[index]),
				ItemRarity.Tier.LEGENDARY,
				19,
				[],
				null,
				DeterministicRng.new(index)
			)
		)
		_player.get_parent().add_child(item)
		var turn: float = TAU * float(index) / float(shown.size()) - PI * 0.5
		item.global_position = at + Vector2(cos(turn) * 130.0, sin(turn) * 90.0 - 40.0)
	for index in 4:
		var gold: GoldPile = (load(GOLD_SCENE) as PackedScene).instantiate()
		gold.setup(60 + index * 25)
		_player.get_parent().add_child(gold)
		gold.global_position = at + Vector2(-60.0 + 40.0 * index, 70.0)
	_light(at, 260.0)
	_push_in(16.0, 13.0, 4.5)
	Input.action_press(&"show_labels")
	_overlay.caption_low = true
	_overlay.caption = "TAKE WHAT YOU CAN CARRY"
	_overlay.subcaption = "deeper floors, better loot"
	_tween(_overlay, "fade", 0.0, 0.4)
	await _tween(_overlay, "caption_alpha", 1.0, 0.6)
	_steer = Vector2.UP * 0.25
	await _wait(3.2)
	_steer = Vector2.ZERO
	Input.action_release(&"show_labels")
	await _tween(_overlay, "caption_alpha", 0.0, 0.4)
	_overlay.caption_low = false


## The choice the whole game turns on: the stairs down, or the way out.
func _the_choice() -> void:
	await _cut_to_black(0.3)
	await _load(1)
	if _plan.descent_index != -1:
		_player.global_position = _plan.descent_position + Vector2(0.0, 90.0)
		_light(_plan.descent_position, 240.0)
		_push_in(16.0, 12.0, 3.5)
		_overlay.caption = "DESCEND DEEPER"
		_overlay.subcaption = "and risk everything you carry"
		_tween(_overlay, "fade", 0.0, 0.4)
		_tween(_overlay, "caption_alpha", 1.0, 0.5)
		_steer = Vector2.UP * 0.5
		await _wait(2.6)
		_steer = Vector2.ZERO
		await _tween(_overlay, "caption_alpha", 0.0, 0.3)
		await _cut_to_black(0.3)
	_player.global_position = _plan.extraction_position + Vector2(0.0, 110.0)
	_light(_plan.extraction_position, 240.0)
	_push_in(16.0, 12.0, 3.5)
	_face(_plan.extraction_position)
	_overlay.caption = "OR GET OUT ALIVE"
	_overlay.subcaption = "die, and it all stays down there"
	_tween(_overlay, "fade", 0.0, 0.4)
	_tween(_overlay, "caption_alpha", 1.0, 0.5)
	_steer = Vector2.UP * 0.4
	await _wait(2.8)
	_steer = Vector2.ZERO
	await _tween(_overlay, "caption_alpha", 0.0, 0.3)


func _title() -> void:
	await _cut_to_black(0.6)
	_unload()
	ViewCamera.view_width = ViewCamera.VIEW_WIDTH
	await _tween(_overlay, "title_alpha", 1.0, 1.4)
	await _wait(4.0)
	_tween(_music, "volume_db", -60.0, 3.0)
	await _tween(_overlay, "title_alpha", 0.0, 2.6)
	await _wait(0.6)


# --- Staging -----------------------------------------------------------------------------


## Loads floor [param depth] with the trailer's seed and clears it of everything that lives
## there, so only what is staged is in the shot.
func _load(depth: int) -> void:
	_unload()
	# The old floor's 3D view must be gone before the new one starts: leaving, it clears the
	# shared drawing state the new one would be using.
	for frame in 3:
		await get_tree().process_frame
	RunState.reset()
	RunState.start_run(SEED)
	for floor in depth - 1:
		RunState.descend()
	_level = (load(FLOOR_SCENE) as PackedScene).instantiate()
	add_child(_level)
	for frame in 3:
		await get_tree().process_frame
	_player = _level.get_node("Player")
	_plan = _level.get("_plan")
	var built: FloorBuilder.Built = _level.get("_built")
	for enemy in built.enemies:
		enemy.queue_free()
	var hud: CanvasLayer = _level.get_node("Hud")
	for child in hud.get_children():
		child.visible = child.name == "FloorLabels"
	var sound: Node = _level.get_node_or_null("FloorAudio")
	if sound != null:
		sound.set_process(false)
	_player.weapon_damage_scale = HERO_DAMAGE
	_player.facing = Facing.Direction.NORTH
	await _wait(0.2)


func _unload() -> void:
	_fighting = false
	_steer = Vector2.ZERO
	_release_steer()
	_staged.clear()
	if _level != null and is_instance_valid(_level):
		_level.queue_free()
	_level = null
	_player = null


func _spawn(definition: EnemyDefinition, where: Vector2, alerted: bool) -> Enemy:
	var enemy: Enemy = (load(ENEMY_SCENE) as PackedScene).instantiate()
	enemy.definition = definition
	_player.get_parent().add_child(enemy)
	enemy.global_position = where
	enemy.set_facing(_player.global_position - where)
	enemy.set_sense_candidate(_player)
	_staged.append(enemy)
	if alerted:
		_alert(enemy)
	return enemy


## Makes [param enemy] see the delver this instant, as if it had stepped into the light.
func _alert(enemy: Enemy) -> void:
	if not is_instance_valid(enemy):
		return
	var lit: Array[LightSource] = [LightSource.new(_player.global_position, 400.0)]
	for tick in 4:
		enemy.get_perception().sense(
			enemy.global_position,
			_player.global_position - enemy.global_position,
			_player.global_position,
			enemy.definition.perception_profile,
			PackedVector2Array(),
			lit,
			1.0
		)


## A light-only fire, so a staged fight is seen.
func _light(at: Vector2, reach: float) -> void:
	var light: Torch = FireLight.kindle(_player.get_parent(), reach)
	light.global_position = at


func _first_door() -> Door:
	var built: FloorBuilder.Built = _level.get("_built")
	var best: Door = null
	var nearest: float = INF
	for door in built.doors:
		if door.locked:
			continue
		var distance: float = door.global_position.distance_to(_plan.entrance_position)
		if distance < nearest:
			nearest = distance
			best = door
	return best


## Which way out of the entrance room [param door] faces, from the room into the door.
func _door_normal(door: Door) -> Vector2:
	var toward: Vector2 = _plan.entrance_position - door.global_position
	if absf(toward.x) > absf(toward.y):
		return Vector2(signf(toward.x), 0.0)
	return Vector2(0.0, signf(toward.y))


func _face(point: Vector2) -> void:
	_player.facing = Facing.from_vector(point - _player.global_position, _player.facing)


# --- The delver, played --------------------------------------------------------------------


## Walks the delver to [param target], giving up after [param seconds].
func _walk_to(target: Vector2, seconds: float) -> void:
	var left: float = seconds
	while left > 0.0 and _player != null:
		var to: Vector2 = target - _player.global_position
		if to.length() < 12.0:
			break
		_steer = to.normalized() * 0.55
		await get_tree().process_frame
		left -= get_process_delta_time()
	_steer = Vector2.ZERO


## Fights whatever is nearest: closes on it, keeps it locked, and swings.
func _fight(delta: float) -> void:
	var target: Enemy = _nearest_living()
	if target == null:
		_steer = Vector2.ZERO
		return
	var lock: LockOn = _player.get_node("LockOn")
	if not lock.is_locked() or lock.get_target() != target:
		lock.release()
		lock.toggle()
	var to: Vector2 = target.global_position - _player.global_position
	_steer = to.normalized() * 0.7 if to.length() > 70.0 else Vector2.ZERO
	_swing_left -= delta
	if _swing_left <= 0.0 and to.length() < 110.0:
		_swing_left = 0.55
		_player._charge_started_at = _player._now() - (0.5 if randf() < 0.3 else 0.0)
		_player._release_swing()


func _nearest_living() -> Enemy:
	var best: Enemy = null
	var nearest: float = INF
	for node: Variant in get_tree().get_nodes_in_group(Enemy.GROUP):
		if not is_instance_valid(node):
			continue
		var enemy: Enemy = node as Enemy
		if enemy == null or enemy.state == Enemy.State.DEAD or enemy.is_hanging():
			continue
		var distance: float = enemy.global_position.distance_to(_player.global_position)
		if distance < nearest:
			nearest = distance
			best = enemy
	return best


func _apply_steer() -> void:
	_set_axis(&"move_right", &"move_left", _steer.x)
	_set_axis(&"move_down", &"move_up", _steer.y)


static func _set_axis(positive: StringName, negative: StringName, value: float) -> void:
	if value > 0.01:
		Input.action_press(positive, value)
		Input.action_release(negative)
	elif value < -0.01:
		Input.action_press(negative, -value)
		Input.action_release(positive)
	else:
		Input.action_release(positive)
		Input.action_release(negative)


func _release_steer() -> void:
	for action in [&"move_up", &"move_down", &"move_left", &"move_right"]:
		Input.action_release(action)


# --- Time, music, fades ---------------------------------------------------------------------


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _tween(target: Object, property: String, to: Variant, seconds: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(target, property, to, seconds)
	await tween.finished


## Moves the camera in from framing [param from] metres across to [param to] over
## [param seconds]: a slow push into the shot.
func _push_in(from: float, to: float, seconds: float) -> void:
	ViewCamera.view_width = from
	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(width: float) -> void: ViewCamera.view_width = width, from, to, seconds)


func _cut_to_black(seconds: float) -> void:
	await _tween(_overlay, "fade", 1.0, seconds)


func _play_music(path: String, volume: float) -> void:
	var stream: AudioStream = load(path)
	_music.stop()
	_music.stream = stream
	_music.volume_db = volume
	_music.play()
