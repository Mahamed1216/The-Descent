extends GdUnitTestSuite
## A floor played online, heard on the player's machine (decision 0067): every sound taken from
## what changes in what the player is shown, from the second time it is seen, none from what they
## are not shown, and fight music for a fight worth it.

const RAT: String = "plague_rat"
const HULK: String = "bone_hulk"

var _root: Node2D = null
var _listener: Node2D = null
var _things: SeenThings = null
var _audio: OnlineAudio = null
var _tick: int = 0


func before_test() -> void:
	AudioService.forget_gaps()
	_tick = 0
	_root = auto_free(Node2D.new())
	add_child(_root)
	var visibility: VisibilityController = VisibilityController.new()
	visibility.vision_profile = VisionProfile.new()
	visibility.track_explored = false
	_root.add_child(visibility)
	_things = SeenThings.new()
	_root.add_child(_things)
	_listener = Node2D.new()
	_root.add_child(_listener)
	_audio = OnlineAudio.new()
	_root.add_child(_audio)
	_audio.set_process(false)
	_audio.start_online(_listener, visibility, _things, &"ambience_cavern")


func after_test() -> void:
	AudioService.play_music(&"", 0.01)
	AudioService.play_ambience(&"", 0.01)


func _sounds() -> int:
	var count: int = 0
	for child in _root.get_children():
		if child is AudioStreamPlayer2D:
			count += 1
	return count


## Hears one frame, and how many sounds it started.
func _heard() -> int:
	AudioService.forget_gaps()
	var before: int = _sounds()
	_audio.listen(1.0 / 60.0)
	return _sounds() - before


## The server's next word on [param id], a moving thing of [param kind].
func _word(id: int, kind: String, state: Dictionary) -> void:
	_tick += 1
	_things.move(_tick, [{"id": id, "kind": kind, "state": state}])


func _creature(id: int, creature: String, state: Dictionary) -> RemoteCreature:
	var said: Dictionary = {"d": creature, "x": 60.0, "y": 0.0}
	said.merge(state, true)
	_things.appear([{"id": id, "kind": "creature", "state": said}])
	return _things.get_thing(id) as RemoteCreature


func _delver(id: int, state: Dictionary) -> RemoteDelver:
	var said: Dictionary = {"x": 40.0, "y": 0.0, "name": "Birch"}
	said.merge(state, true)
	_things.appear([{"id": id, "kind": "delver", "state": said}])
	return _things.get_thing(id) as RemoteDelver


func test_it_starts_the_floor_s_ambience() -> void:
	assert_str(String(AudioService.get_ambience())).is_equal("ambience_cavern")


func test_a_creature_shown_swinging_is_heard_but_not_one_first_seen_mid_swing() -> void:
	_creature(2_000_000, RAT, {"sw": Vector3(0.2, 0.3, 0.6)})
	assert_int(_heard()).is_equal(0)
	_word(2_000_000, "creature", {"x": 60.0, "y": 0.0, "sw": Vector3(0.3, 0.3, 0.6)})
	assert_int(_heard()).is_equal(0)
	# A new swing begun: the blade, and the rat's own cry.
	_word(2_000_000, "creature", {"x": 60.0, "y": 0.0, "sw": Vector3(0.0, 0.3, 0.6)})
	assert_int(_heard()).is_equal(2)


func test_a_creature_struck_cries_out_and_one_killed_dies_aloud() -> void:
	_creature(2_000_001, HULK, {"h": 1.0})
	assert_int(_heard()).is_equal(0)
	_word(2_000_001, "creature", {"x": 60.0, "y": 0.0, "h": 0.6})
	assert_int(_heard()).is_equal(2)
	_word(2_000_001, "creature", {"x": 60.0, "y": 0.0, "dead": true})
	assert_int(_heard()).is_equal(2)
	# Lying there, it says nothing more.
	assert_int(_heard()).is_equal(0)


func test_a_body_found_lying_makes_no_sound() -> void:
	_creature(2_000_002, HULK, {"dead": true})
	assert_int(_heard()).is_equal(0)
	assert_int(_heard()).is_equal(0)


func test_a_creature_waking_to_the_chase_cries_out_and_not_again_at_once() -> void:
	_creature(2_000_003, RAT, {"st": Enemy.State.IDLE})
	_heard()
	_word(2_000_003, "creature", {"x": 60.0, "y": 0.0, "st": Enemy.State.CHASE})
	assert_int(_heard()).is_equal(1)
	_word(2_000_003, "creature", {"x": 60.0, "y": 0.0, "st": Enemy.State.IDLE})
	_heard()
	_word(2_000_003, "creature", {"x": 60.0, "y": 0.0, "st": Enemy.State.CHASE})
	assert_int(_heard()).is_equal(0)


func test_another_player_swinging_struck_and_falling_is_heard() -> void:
	_delver(1_000_000, {"p": "idle"})
	assert_int(_heard()).is_equal(0)
	_word(1_000_000, "delver", {"x": 40.0, "y": 0.0, "p": "attack", "sw": Vector3(0.0, 0.3, 0.6)})
	assert_int(_heard()).is_equal(1)
	_word(1_000_000, "delver", {"x": 40.0, "y": 0.0, "p": "hit"})
	assert_int(_heard()).is_equal(2)
	_word(1_000_000, "delver", {"x": 40.0, "y": 0.0, "p": "death"})
	assert_int(_heard()).is_equal(2)


func test_steps_are_heard_as_a_walker_moves_and_not_while_it_stands() -> void:
	var other: RemoteDelver = _delver(1_000_001, {})
	assert_int(_heard()).is_equal(0)
	other.velocity = Vector2(110.0, 0.0)
	assert_int(_heard()).is_equal(1)
	# Not another until the next foot comes down.
	assert_int(_heard()).is_equal(0)
	other.velocity = Vector2.ZERO
	for frame in 40:
		assert_int(_heard()).is_equal(0)


func test_a_door_is_heard_as_it_opens_but_not_when_first_seen_open() -> void:
	(
		_things
		. appear(
			[
				{
					"id": 10_000,
					"kind": "door",
					"state": {"x": 64.0, "y": 0.0, "closed": false, "locked": false},
				}
			]
		)
	)
	assert_int(_heard()).is_equal(0)
	_things.change([{"id": 10_000, "kind": "door", "state": {"closed": true, "locked": false}}])
	assert_int(_heard()).is_equal(1)


func test_gold_taken_beside_somebody_clinks_and_gold_found_gone_far_off_does_not() -> void:
	(
		_things
		. appear(
			[
				{"id": 50_000, "kind": "gold", "state": {"x": 30.0, "y": 0.0}},
				{"id": 50_001, "kind": "gold", "state": {"x": 700.0, "y": 0.0}},
			]
		)
	)
	_heard()
	_things.change([{"id": 50_000, "kind": "gold", "state": {"x": 30.0, "y": 0.0, "gone": true}}])
	assert_int(_heard()).is_equal(1)
	_things.change([{"id": 50_001, "kind": "gold", "state": {"x": 700.0, "y": 0.0, "gone": true}}])
	assert_int(_heard()).is_equal(0)


func test_nothing_is_heard_of_a_creature_gone_out_of_sight() -> void:
	_creature(2_000_004, HULK, {"h": 1.0, "st": Enemy.State.CHASE})
	_heard()
	_things.vanish(PackedInt32Array([2_000_004]))
	assert_int(_heard()).is_equal(0)


func test_the_floor_s_own_fight_music_comes_up_only_for_a_fight_worth_it() -> void:
	_audio.fight_music = &"music_hub"
	_creature(2_000_005, RAT, {"st": Enemy.State.CHASE})
	_audio._process(1.0)
	assert_bool(_audio.is_in_combat()).is_false()
	_creature(2_000_006, HULK, {"st": Enemy.State.CHASE, "x": 120.0})
	_audio._process(1.0)
	assert_bool(_audio.is_in_combat()).is_true()
	assert_str(String(AudioService.get_music())).is_equal("music_hub")


func test_a_swing_begins_from_rest_or_over_the_last() -> void:
	assert_bool(OnlineAudio._began_swing(-1.0, 0.0)).is_true()
	assert_bool(OnlineAudio._began_swing(0.2, 0.3)).is_false()
	assert_bool(OnlineAudio._began_swing(0.4, 0.0)).is_true()
	assert_bool(OnlineAudio._began_swing(0.2, -1.0)).is_false()
