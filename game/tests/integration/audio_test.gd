extends GdUnitTestSuite
## The game's sound: a bank where every cue has a take that loads and every creature can
## speak, an audio service that plays from a place and crossfades its music, and a floor that
## turns what happens on it into sound, quieter through walls, with fight music only for a
## fight worth it.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const HULK: String = "res://src/resources/enemies/bone_hulk.tres"
const RAT: String = "res://src/resources/enemies/plague_rat.tres"
const ENEMIES: String = "res://src/resources/enemies/"

var _root: Node2D
var _visibility: VisibilityController


func before_test() -> void:
	RunState.reset()
	RunState.start_run(3333)
	AudioService.forget_gaps()
	_visibility = auto_free(VisibilityController.new())
	_visibility.vision_profile = VisionProfile.new()
	_visibility.track_explored = false
	add_child(_visibility)
	_root = auto_free(Node2D.new())
	add_child(_root)
	var bus: NoiseBus = NoiseBus.new()
	_root.add_child(bus)


func after_test() -> void:
	AudioService.play_music(&"", 0.01)
	AudioService.play_ambience(&"", 0.01)
	RunState.reset()


func _player(at: Vector2) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.global_position = at
	player.input_enabled = false
	return player


func _enemy(path: String, at: Vector2) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(path)
	_root.add_child(enemy)
	enemy.global_position = at
	return enemy


func _floor_audio(listener: Node2D) -> FloorAudio:
	var sound: FloorAudio = FloorAudio.new()
	_root.add_child(sound)
	sound.start(listener, _visibility, &"ambience_dungeon")
	return sound


func _sounds_under(node: Node) -> int:
	var count: int = 0
	for child in node.get_children():
		if child is AudioStreamPlayer2D:
			count += 1
	return count


# --- The bank ------------------------------------------------------------------------


func test_the_bank_is_whole_and_every_take_loads() -> void:
	var bank: SoundBank = SoundBank.load_default()
	assert_array(bank.describe_problems()).is_empty()
	assert_int(bank.cues.size()).is_greater(100)
	for cue in bank.cues:
		for stream in cue.streams:
			(
				assert_object(stream)
				. override_failure_message("%s has a missing take" % cue.id)
				. is_not_null()
			)
			assert_float(stream.get_length()).is_greater(0.0)


func test_every_creature_can_speak() -> void:
	var bank: SoundBank = SoundBank.load_default()
	for file in DirAccess.get_files_at(ENEMIES):
		var definition: EnemyDefinition = load(ENEMIES + file) as EnemyDefinition
		if definition == null:
			continue
		assert_str(String(definition.voice)).is_not_equal("creature")
		for line in SoundBank.VOICE_LINES:
			assert_object(bank.voice_cue(definition.voice, line)).is_not_null()
			assert_bool(bank.has_cue(StringName("%s_%s" % [definition.voice, line]))).is_true()


func test_every_biome_has_an_ambience_and_the_music_loops() -> void:
	var bank: SoundBank = SoundBank.load_default()
	for biome in BiomeLadder.load_default().biomes:
		(
			assert_bool(bank.has_cue(biome.ambience))
			. override_failure_message(biome.biome_name)
			. is_true()
		)
		# Its own fight music, or the first, and looping either way (decision 0067).
		var fight: SoundCue = bank.cue(biome.fight_music)
		assert_object(fight).override_failure_message(biome.biome_name).is_not_null()
		var stream: AudioStream = fight.streams[0]
		var loops: bool = (
			(stream as AudioStreamOggVorbis).loop
			if stream is AudioStreamOggVorbis
			else (stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED
		)
		assert_bool(loops).override_failure_message(String(biome.fight_music)).is_true()
	for id in [&"music_menu", &"music_hub", &"ambience_dungeon", &"ambience_cavern"]:
		var ogg: AudioStreamOggVorbis = bank.cue(id).streams[0] as AudioStreamOggVorbis
		assert_bool(ogg.loop).override_failure_message(String(id)).is_true()
	for id in [&"music_combat", &"fire_loop", &"rift_hum"]:
		var wav: AudioStreamWAV = bank.cue(id).streams[0] as AudioStreamWAV
		assert_int(wav.loop_mode).override_failure_message(String(id)).is_not_equal(
			AudioStreamWAV.LOOP_DISABLED
		)


func test_the_sounds_made_in_code_are_the_same_every_time() -> void:
	var once: PackedFloat32Array = SoundSynth.fire_loop(0.5)
	var again: PackedFloat32Array = SoundSynth.fire_loop(0.5)
	assert_int(once.size()).is_equal(int(0.5 * SoundSynth.MIX_RATE))
	assert_bool(once == again).is_true()
	var stream: AudioStreamWAV = SoundSynth.to_stream(SoundSynth.rift_hum(1.0), true)
	assert_int(stream.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
	assert_int(stream.data.size()).is_equal(SoundSynth.MIX_RATE * 2)


# --- The service ------------------------------------------------------------------------


func test_a_known_cue_plays_and_an_unknown_one_does_not() -> void:
	assert_object(AudioService.play(&"ui_move")).is_not_null()
	assert_object(AudioService.play(&"no_such_sound")).is_null()


func test_a_cue_cannot_play_twice_in_the_same_instant() -> void:
	assert_object(AudioService.play_at(&"hit_flesh", Vector2.ZERO, _root)).is_not_null()
	assert_object(AudioService.play_at(&"hit_flesh", Vector2.ZERO, _root)).is_null()
	AudioService.forget_gaps()
	assert_object(AudioService.play_at(&"hit_flesh", Vector2.ZERO, _root)).is_not_null()


func test_a_sound_in_the_world_plays_from_where_it_was_made() -> void:
	var player: AudioStreamPlayer2D = AudioService.play_at(&"ward", Vector2(300.0, 40.0), _root)
	assert_vector(player.global_position).is_equal(Vector2(300.0, 40.0))
	assert_float(player.max_distance).is_equal(AudioService.bank.cue(&"ward").max_distance)
	assert_str(String(player.bus)).is_equal("Effects")


func test_music_crossfades_and_asking_again_changes_nothing() -> void:
	AudioService.play_music(&"music_menu", 0.01)
	assert_str(String(AudioService.get_music())).is_equal("music_menu")
	AudioService.play_music(&"music_menu", 0.01)
	assert_str(String(AudioService.get_music())).is_equal("music_menu")
	AudioService.play_music(&"music_hub", 0.01)
	assert_str(String(AudioService.get_music())).is_equal("music_hub")
	AudioService.play_music(&"", 0.01)
	assert_str(String(AudioService.get_music())).is_equal("")


# --- The floor ------------------------------------------------------------------------------


func test_a_step_is_heard_where_it_was_taken() -> void:
	var player: Player = _player(Vector2.ZERO)
	_floor_audio(player)
	var before: int = _sounds_under(_root)
	NoiseBus.announce(player, Vector2(10.0, 0.0), 272.0, &"footstep")
	assert_int(_sounds_under(_root)).is_equal(before + 1)


func test_a_floor_starts_its_ambience() -> void:
	var player: Player = _player(Vector2.ZERO)
	_floor_audio(player)
	assert_str(String(AudioService.get_ambience())).is_equal("ambience_dungeon")


func test_a_blow_on_a_creature_sounds_and_it_cries_out() -> void:
	var player: Player = _player(Vector2.ZERO)
	var hulk: Enemy = _enemy(HULK, Vector2(80.0, 0.0))
	_floor_audio(player)
	var before: int = _sounds_under(_root)
	var packet: DamagePacket = DamagePacket.new(5.0, DamageType.Kind.BLUNT, 0.0)
	packet.origin = Vector2(40.0, 0.0)
	hulk.receive_attack(packet)
	# The blow on bone, and the hulk's own cry.
	assert_int(_sounds_under(_root)).is_greater_equal(before + 2)


func test_a_door_is_heard_opening() -> void:
	var player: Player = _player(Vector2.ZERO)
	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	_root.add_child(door)
	_floor_audio(player)
	var before: int = _sounds_under(_root)
	door.open_changed.emit(true)
	assert_int(_sounds_under(_root)).is_equal(before + 1)


func test_a_sound_through_a_wall_is_quieter() -> void:
	WallGeometry.build(_root, [Rect2(100.0, -200.0, 64.0, 400.0)], _visibility)
	var player: Player = _player(Vector2.ZERO)
	var sound: FloorAudio = _floor_audio(player)
	assert_float(sound.call("_walls_db", Vector2(60.0, 0.0))).is_equal(0.0)
	assert_float(sound.call("_walls_db", Vector2(300.0, 0.0))).is_less(0.0)


func test_the_fight_music_comes_up_only_for_a_fight_worth_it() -> void:
	var player: Player = _player(Vector2.ZERO)
	var rat: Enemy = _enemy(RAT, Vector2(100.0, 0.0))
	rat.set_physics_process(false)
	var sound: FloorAudio = _floor_audio(player)
	rat.state = Enemy.State.CHASE
	sound._process(1.0)
	assert_bool(sound.is_in_combat()).is_false()
	var hulk: Enemy = _enemy(HULK, Vector2(200.0, 0.0))
	hulk.set_physics_process(false)
	hulk.state = Enemy.State.CHASE
	sound._process(1.0)
	assert_bool(sound.is_in_combat()).is_true()
	assert_str(String(AudioService.get_music())).is_equal("music_combat")
	# Over, and after a while the music goes.
	hulk.state = Enemy.State.IDLE
	rat.state = Enemy.State.IDLE
	for tick in int(FloorAudio.COMBAT_HOLD / FloorAudio.THREAT_EVERY) + 2:
		sound._process(FloorAudio.THREAT_EVERY + 0.01)
	assert_bool(sound.is_in_combat()).is_false()
	assert_str(String(AudioService.get_music())).is_equal("")


func test_a_creature_is_not_drawn_by_another_creature_s_steps() -> void:
	var listener: Enemy = _enemy(HULK, Vector2.ZERO)
	var walker: Enemy = _enemy(RAT, Vector2(120.0, 0.0))
	listener.set_physics_process(false)
	walker.set_physics_process(false)
	await get_tree().physics_frame
	NoiseBus.announce(walker, walker.global_position, 400.0, &"footstep")
	assert_bool(listener.get("_perception").has_last_known()).is_false()
	NoiseBus.announce(walker, walker.global_position, 600.0, &"death")
	assert_bool(listener.get("_perception").has_last_known()).is_true()
