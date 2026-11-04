extends GdUnitTestSuite
## What a player's machine builds online from what the instance server shows it (decision 0053):
## the known stone, a piece at a time, and the things in sight as the floor's own nodes, with
## nothing the server sends taken on trust.

const WALL: int = GroundGrid.Kind.WALL

var _root: Node2D = null
var _controller: VisibilityController = null


func before_test() -> void:
	_root = auto_free(Node2D.new())
	_controller = VisibilityController.new()
	# No viewer and no glow of its own, so the lights it counts are only those shown.
	var profile: VisionProfile = VisionProfile.new()
	profile.personal_glow_radius = 0.0
	_controller.vision_profile = profile
	_root.add_child(_controller)
	add_child(_root)


func _stone() -> KnownStone:
	var stone: KnownStone = KnownStone.new()
	_root.add_child(stone)
	return stone


func _things() -> SeenThings:
	var things: SeenThings = SeenThings.new()
	_root.add_child(things)
	return things


static func _tiles(from: Vector2i, size: Vector2i) -> PackedInt32Array:
	var flat: PackedInt32Array = PackedInt32Array()
	for y in range(from.y, from.y + size.y):
		for x in range(from.x, from.x + size.x):
			flat.append_array([x, y])
	return flat


static func _kinds(count: int, kind: int) -> PackedByteArray:
	var kinds: PackedByteArray = PackedByteArray()
	kinds.resize(count)
	kinds.fill(kind)
	return kinds


func test_shown_walls_block_sight_and_a_piece_shown_more_is_built_again_cleanly() -> void:
	var stone: KnownStone = _stone()
	assert_int(_controller.get_segments().size()).is_equal(0)
	stone.learn(_tiles(Vector2i(2, 2), Vector2i(4, 1)), _kinds(4, WALL))
	stone.build_waiting()
	# One wall, four edges, two points each.
	assert_int(_controller.get_segments().size()).is_equal(8)
	assert_bool(stone.known_bounds().has_point(Vector2(100, 80))).is_true()

	# More of the same piece: built again, and the first build's sight lines are not left behind.
	stone.learn(_tiles(Vector2i(2, 6), Vector2i(4, 1)), _kinds(4, WALL))
	stone.build_waiting()
	assert_int(_controller.get_segments().size()).is_equal(16)
	var walls: Array[Node] = stone.find_children("Walls", "StaticBody2D", true, false)
	await get_tree().process_frame
	walls = stone.find_children("Walls", "StaticBody2D", true, false)
	assert_int(walls.size()).is_equal(1)


func test_a_shown_door_is_a_door_that_blocks_sight_until_it_is_seen_open() -> void:
	var things: SeenThings = _things()
	var panel: Rect2 = Rect2(-32, -64, 64, 128)
	(
		things
		. appear(
			[
				{
					"id": 10_003,
					"kind": "door",
					"state":
					{
						"x": 400.0,
						"y": 300.0,
						"side": 1,
						"panel": panel,
						"closed": true,
						"locked": false
					},
				}
			]
		)
	)
	var door: Door = things.get_thing(10_003) as Door
	assert_object(door).is_not_null()
	assert_vector(door.position).is_equal(Vector2(400, 300))
	assert_bool(door.closed).is_true()
	assert_int(_controller.get_segments().size()).is_greater(0)
	things.change([{"id": 10_003, "kind": "door", "state": {"closed": false, "locked": false}}])
	assert_bool(door.closed).is_false()
	assert_int(_controller.get_segments().size()).is_equal(0)


func test_a_shown_lamp_lights_the_dark_and_furniture_stands_where_it_was_shown() -> void:
	var things: SeenThings = _things()
	(
		things
		. appear(
			[
				{
					"id": 20_000,
					"kind": "light",
					"state":
					{
						"x": 100.0,
						"y": 100.0,
						"r": 232.0,
						"c": Color.ORANGE,
						"e": 1.0,
						"sconce": true
					},
				},
				{"id": 20_001, "kind": "light", "state": {"x": 300.0, "y": 100.0, "r": 328.0}},
				{"id": 30_000, "kind": "prop", "state": {"prop": "barrel", "x": 64.0, "y": 96.0}},
			]
		)
	)
	assert_object(things.get_thing(20_000)).is_instanceof(WallSconce)
	assert_str(String((things.get_thing(20_001) as Torch).fixture)).is_equal("brazier")
	assert_int(_controller.get_lights().size()).is_equal(2)
	var barrel: Sprite2D = things.get_thing(30_000) as Sprite2D
	assert_object(barrel).is_not_null()
	assert_vector(barrel.position).is_equal(Vector2(64, 96))


func test_nothing_the_server_says_is_loaded_or_trusted_beyond_what_it_may_be() -> void:
	var things: SeenThings = _things()
	(
		things
		. appear(
			[
				{"id": 1, "kind": "prop", "state": {"prop": "../../src/autoload/online", "x": 0.0}},
				{"id": 2, "kind": "prop", "state": {"prop": "no_such_prop", "x": 0.0}},
				{"id": 3, "kind": "nonsense", "state": {}},
				{"id": 4, "kind": "door", "state": "not a dictionary"},
				"not an entry",
			]
		)
	)
	# The door is built where it can be, at the origin; nothing else is built at all.
	assert_int(things.count()).is_equal(1)
	assert_object(things.get_thing(4)).is_instanceof(Door)
	# A position that is not a number is no position.
	things.appear([{"id": 5, "kind": "light", "state": {"x": "far", "y": NAN, "r": 9e9}}])
	var lamp: Torch = things.get_thing(5) as Torch
	assert_vector(lamp.position).is_equal(Vector2.ZERO)
	assert_float(lamp.radius).is_less_equal(800.0)


func test_another_player_comes_and_goes_and_a_late_word_is_ignored() -> void:
	var things: SeenThings = _things()
	things.appear(
		[{"id": 1_000_000, "kind": "delver", "state": {"x": 50.0, "y": 60.0, "name": "Birch"}}]
	)
	var other: RemoteDelver = things.get_thing(1_000_000) as RemoteDelver
	assert_object(other).is_not_null()
	assert_vector(other.position).is_equal(Vector2(50, 60))
	assert_str(other.username).is_equal("Birch")
	things.move(40, [{"id": 1_000_000, "kind": "delver", "state": {"x": 90.0, "y": 60.0}}])
	things.move(30, [{"id": 1_000_000, "kind": "delver", "state": {"x": 9999.0, "y": 60.0}}])
	assert_int(other.get("_words").size()).is_equal(2)
	things.vanish(PackedInt32Array([1_000_000]))
	assert_object(things.get_thing(1_000_000)).is_null()
	assert_int(things.count()).is_equal(0)


func test_another_player_is_drawn_as_their_class_s_body_in_their_look() -> void:
	# Decision 0072: the server says the class and four choices; anything else is drawn as the
	# plain body in its own colours, never as something the game does not offer.
	var things: SeenThings = _things()
	(
		things
		. appear(
			[
				{
					"id": 1_000_001,
					"kind": "delver",
					"state":
					{
						"x": 10.0,
						"y": 10.0,
						"cls": "mystic",
						"lk": {"cloth": 2, "leather": 0, "metal": 1, "skin": 5},
						"at": 0.4,
					},
				},
				{
					"id": 1_000_002,
					"kind": "delver",
					"state":
					{
						"x": 20.0,
						"y": 10.0,
						"cls": "../../dragon",
						"lk": {"cloth": 99, "metal": "gold"},
						"at": 7,
					},
				},
			]
		)
	)
	var mystic: RemoteDelver = things.get_thing(1_000_001) as RemoteDelver
	assert_str(String(mystic.body)).is_equal("mystic_delver")
	assert_dict(mystic.look.to_dictionary()).is_equal(
		{"cloth": 2, "leather": 0, "metal": 1, "skin": 5}
	)
	assert_float(mystic.action_timing).is_equal_approx(0.4, 0.0001)
	var odd: RemoteDelver = things.get_thing(1_000_002) as RemoteDelver
	assert_str(String(odd.body)).is_equal("player")
	assert_bool(odd.look.is_own()).is_true()
	assert_float(odd.action_timing).is_equal(1.0)


func test_a_body_lies_the_way_it_fell_and_one_found_dead_was_never_seen_to_fall() -> void:
	var things: SeenThings = _things()
	var east: int = Facing.Direction.EAST
	var rattler: String = "skeleton_rattler"
	(
		things
		. appear(
			[
				{
					"id": 3_000_000,
					"kind": "remains",
					"state":
					{"x": 10.0, "y": 20.0, "name": "Wren", "f": east, "fell": NetworkTime.tick},
				},
				{"id": 3_000_001, "kind": "remains", "state": {"x": 30.0, "y": 20.0}},
				{"id": 4_000_000, "kind": "creature", "state": {"d": rattler, "dead": true}},
				{"id": 4_000_001, "kind": "creature", "state": {"d": rattler, "st": 0}},
			]
		)
	)
	# Laid as its delver fell: facing as they faced, and fallen for as long as since then.
	var wren: RemoteRemains = things.get_thing(3_000_000) as RemoteRemains
	assert_vector(wren.get_facing_vector()).is_equal_approx(Vector2.RIGHT, Vector2.ONE * 0.001)
	assert_float(wren.fallen_for()).is_equal_approx(0.0, 0.001)
	# Nobody said when: down long ago.
	assert_float((things.get_thing(3_000_001) as RemoteRemains).fallen_for()).is_equal(INF)
	# A creature dead in the first word of it lies still; one seen to die falls from its feet.
	var found: RemoteCreature = things.get_thing(4_000_000) as RemoteCreature
	assert_bool(found.found_dead).is_true()
	assert_float(CharacterArt.fallen_for(found)).is_equal(INF)
	var seen: RemoteCreature = things.get_thing(4_000_001) as RemoteCreature
	things.move(
		NetworkTime.tick + 1, [{"id": 4_000_001, "kind": "creature", "state": {"dead": true}}]
	)
	assert_int(seen.state).is_equal(Enemy.State.DEAD)
	assert_float(CharacterArt.fallen_for(seen)).is_equal(0.0)
