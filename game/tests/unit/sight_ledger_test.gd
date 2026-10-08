extends GdUnitTestSuite
## What the instance server tells one player (decision 0053), on a floor of two rooms joined by a
## doorway: nothing in the dark, other players only while lit and in sight, ground a tile at a
## time once seen, and doors remembered as last seen.

## Room A spans tiles 0-9 across, room B tiles 12-21, both rows 0-7. The wall between them is
## tiles 10 and 11, with a doorway in rows 3 and 4.
const ROOM_A: Rect2 = Rect2(0, 0, 320, 256)
const ROOM_B: Rect2 = Rect2(384, 0, 320, 256)
const DOORWAY: Rect2 = Rect2(320, 96, 64, 64)
const WALLS: Array[Rect2] = [
	Rect2(-64, -64, 832, 64),
	Rect2(-64, 256, 832, 64),
	Rect2(-64, 0, 64, 256),
	Rect2(704, 0, 64, 256),
	Rect2(320, 0, 64, 96),
	Rect2(320, 160, 64, 96),
]

var _profile: VisionProfile = VisionProfile.new()
var _ground: GroundGrid = GroundGrid.new(
	FloorShape.new(WALLS, [ROOM_A, ROOM_B, DOORWAY], [], [], 32)
)
var _walls: Array[Rect2] = []
var _door_shut: bool = false
var _walls_version: int = 1


## The suite is one object for all its tests, so each test begins on the floor as built.
func before_test() -> void:
	_walls.assign(WALLS)
	_door_shut = false
	_walls_version = 1


func _segments() -> PackedVector2Array:
	var segments: PackedVector2Array = PackedVector2Array()
	for wall in _walls:
		segments.append_array(Occlusion.rect_to_segments(wall))
	if _door_shut:
		segments.append_array(Occlusion.rect_to_segments(DOORWAY))
	return segments


func _glow(at: Vector2) -> LightSource:
	var glow: LightSource = LightSource.new(at, _profile.personal_glow_radius)
	glow.dazzles = false
	return glow


func _delver(id: int, at: Vector2) -> SightLedger.Thing:
	var thing: SightLedger.Thing = SightLedger.Thing.new(id, SightLedger.DELVER)
	thing.points = PackedVector2Array([at, at + Vector2(0, -24)])
	thing.state = {"x": at.x, "y": at.y}
	return thing


func _torch(id: int, at: Vector2) -> SightLedger.Thing:
	var thing: SightLedger.Thing = SightLedger.Thing.new(id, SightLedger.GLOW)
	thing.light = LightSource.new(at, 300.0)
	thing.state = {"x": at.x, "y": at.y, "radius": 300.0}
	return thing


func _door(id: int) -> SightLedger.Thing:
	var thing: SightLedger.Thing = SightLedger.Thing.new(id, SightLedger.DOOR, true)
	# Looked for just outside each face: shut, the panel is solid, and nothing inside a solid is
	# ever in sight.
	var middle: float = DOORWAY.get_center().y
	thing.points = PackedVector2Array(
		[Vector2(DOORWAY.position.x - 2.0, middle), Vector2(DOORWAY.end.x + 2.0, middle)]
	)
	thing.state = {"closed": _door_shut}
	return thing


func _look(
	ledger: SightLedger,
	at: Vector2,
	things: Array[SightLedger.Thing],
	lights: Array[LightSource] = []
) -> SightLedger.News:
	var all: Array[LightSource] = [_glow(at)]
	all.append_array(lights)
	for thing in things:
		if thing.light != null:
			all.append(thing.light)
	return ledger.look(at, _profile, _segments(), all, _walls_version, _ground, things, true)


static func _ids(entries: Array[Dictionary]) -> Array[int]:
	var ids: Array[int] = []
	for entry in entries:
		ids.append(int(entry["id"]))
	return ids


static func _has_tile(news: SightLedger.News, tile: Vector2i) -> bool:
	for index in news.kinds.size():
		if news.tiles[index * 2] == tile.x and news.tiles[index * 2 + 1] == tile.y:
			return true
	return false


func test_in_the_dark_nothing_of_another_player_is_told() -> void:
	var ledger: SightLedger = SightLedger.new()
	# Both carry nothing but their own faint glow, and the other is in line of sight through the
	# doorway. A glow shows its owner their own silhouette and nobody else anything, so the
	# instance server leaves the other's out of this viewer's lights: unlit, they are not seen.
	var other: SightLedger.Thing = _delver(2, Vector2(550, 128))
	var news: SightLedger.News = _look(ledger, Vector2(100, 128), [other])
	assert_array(news.appeared).is_empty()
	assert_bool(ledger.knows(2)).is_false()
	# Of the ground, only what the viewer's own glow lit: nothing of room B.
	assert_bool(_has_tile(news, Vector2i(3, 4))).is_true()
	assert_bool(_has_tile(news, Vector2i(17, 4))).is_false()
	assert_int(ledger.told_tile_count()).is_less(30)


func test_lit_and_in_sight_a_player_appears_and_out_of_sight_vanishes() -> void:
	var ledger: SightLedger = SightLedger.new()
	var body: SightLedger.Thing = _delver(2, Vector2(550, 128))
	var torch: SightLedger.Thing = _torch(3, Vector2(550, 128))
	var news: SightLedger.News = _look(ledger, Vector2(100, 128), [body, torch])
	assert_array(_ids(news.appeared)).contains_exactly_in_any_order([2, 3])
	# Room B's ground, lit by their torch and in sight through the doorway, is told too.
	assert_bool(_has_tile(news, Vector2i(14, 4))).is_true()

	# Still in sight, a passing thing is told every look, so a lost word is soon made good.
	news = _look(ledger, Vector2(100, 128), [body, torch])
	assert_array(_ids(news.changed)).contains_exactly_in_any_order([2, 3])

	# They step behind the wall beside the doorway: their light still spills into sight, but they
	# are not in it.
	body = _delver(2, Vector2(420, 30))
	torch = _torch(3, Vector2(420, 30))
	news = _look(ledger, Vector2(100, 200), [body, torch])
	assert_array(Array(news.vanished)).contains([2])
	assert_bool(ledger.knows(2)).is_false()


func test_a_shut_door_hides_the_lit_room_behind_it() -> void:
	var ledger: SightLedger = SightLedger.new()
	var body: SightLedger.Thing = _delver(2, Vector2(550, 128))
	var torch: SightLedger.Thing = _torch(3, Vector2(550, 128))
	_look(ledger, Vector2(100, 128), [body, torch])
	assert_bool(ledger.knows(2)).is_true()

	_door_shut = true
	_walls_version += 1
	var news: SightLedger.News = _look(ledger, Vector2(100, 128), [body, torch])
	assert_array(Array(news.vanished)).contains_exactly_in_any_order([2, 3])


func test_a_door_is_remembered_as_last_seen_and_told_again_only_when_seen() -> void:
	var ledger: SightLedger = SightLedger.new()
	var brazier: LightSource = LightSource.new(Vector2(200, 128), 400.0)
	var news: SightLedger.News = _look(ledger, Vector2(100, 128), [_door(9)], [brazier])
	assert_array(_ids(news.appeared)).is_equal([9])
	# Seen again unchanged, nothing is said.
	news = _look(ledger, Vector2(100, 128), [_door(9)], [brazier])
	assert_bool(news.is_empty()).is_true()

	# Somebody shuts it while the viewer is round the corner of room A, out of sight of it.
	var corner: Vector2 = Vector2(40, 30)
	_walls.append(Rect2(64, 0, 32, 96))
	_walls_version += 1
	_door_shut = true
	news = _look(ledger, corner, [_door(9)], [brazier])
	assert_bool(ledger.knows(9)).is_true()
	assert_array(news.changed).is_empty()
	assert_array(Array(news.vanished)).is_empty()

	# Back in sight of it, the viewer is told it is shut.
	_walls.pop_back()
	_walls_version += 1
	news = _look(ledger, Vector2(100, 128), [_door(9)], [brazier])
	assert_array(_ids(news.changed)).is_equal([9])
	assert_bool(news.changed[0]["state"]["closed"]).is_true()


func test_ground_is_told_once_with_the_walls_beside_it() -> void:
	var ledger: SightLedger = SightLedger.new()
	var brazier: LightSource = LightSource.new(Vector2(160, 128), 400.0)
	var news: SightLedger.News = _look(ledger, Vector2(100, 128), [], [brazier])
	# Room A's floor, and the wall it faces across the top, but not the doorway's far side.
	assert_bool(_has_tile(news, Vector2i(5, 4))).is_true()
	assert_bool(_has_tile(news, Vector2i(5, -1))).is_true()
	assert_bool(_has_tile(news, Vector2i(5, -2))).is_false()
	var kinds: Dictionary = {}
	for index in news.kinds.size():
		kinds[Vector2i(news.tiles[index * 2], news.tiles[index * 2 + 1])] = news.kinds[index]
	assert_int(kinds[Vector2i(5, -1)]).is_equal(GroundGrid.Kind.WALL)
	assert_int(kinds[Vector2i(5, 4)]).is_equal(GroundGrid.Kind.FLOOR)
	# Nothing told twice.
	news = _look(ledger, Vector2(100, 128), [], [brazier])
	assert_int(news.tiles.size()).is_equal(0)


func test_a_lamp_is_seen_by_what_it_lights() -> void:
	var ledger: SightLedger = SightLedger.new()
	# A lamp tucked into room B's top corner, out of sight from room A through the doorway:
	# the floor it lights in the middle of the room is in sight, so the lamp is told.
	var lamp: SightLedger.Thing = SightLedger.Thing.new(7, SightLedger.LIGHT, true)
	lamp.light = LightSource.new(Vector2(400, 20), 360.0)
	lamp.state = {"x": 400.0, "y": 20.0}
	var news: SightLedger.News = _look(ledger, Vector2(100, 128), [lamp])
	assert_array(_ids(news.appeared)).is_equal([7])
	# Put out, a lamp that is remembered is not taken away.
	lamp.light.enabled = false
	news = _look(ledger, Vector2(100, 128), [lamp])
	assert_bool(ledger.knows(7)).is_true()


func _creature(id: int, at: Vector2) -> SightLedger.Thing:
	var thing: SightLedger.Thing = SightLedger.Thing.new(id, SightLedger.CREATURE)
	thing.points = PackedVector2Array([at, at + Vector2(0, -24)])
	thing.state = {"x": at.x, "y": at.y, "st": 0}
	return thing


func _eyes_of(id: int, body: SightLedger.Thing, alert: bool) -> SightLedger.Thing:
	var eyes: SightLedger.Thing = SightLedger.Thing.new(id, SightLedger.EYES)
	eyes.of = body
	eyes.alert = alert
	eyes.points = PackedVector2Array([body.points[1]])
	eyes.state = {"x": body.points[1].x, "y": body.points[1].y}
	return eyes


func test_a_creature_that_is_a_shadow_is_seen_only_up_close() -> void:
	# Decision 0055: a creature written to be seen only within so far, or one hanging from the
	# ceiling, is not shown however well lit until the viewer is that near.
	var ledger: SightLedger = SightLedger.new()
	var brazier: LightSource = LightSource.new(Vector2(160, 128), 400.0)
	var shadow: SightLedger.Thing = _creature(7, Vector2(280, 128))
	shadow.near = 120.0
	var news: SightLedger.News = _look(ledger, Vector2(40, 128), [shadow], [brazier])
	assert_bool(ledger.knows(7)).is_false()
	news = _look(ledger, Vector2(200, 128), [shadow], [brazier])
	assert_array(_ids(news.appeared)).is_equal([7])


func test_eyes_glint_only_from_a_creature_that_noticed_near_in_sight_and_unseen() -> void:
	# The offline rule for a glint, kept by the server: eyes are told only of a creature that has
	# noticed something, in line of sight and near, and never while its body is seen.
	var ledger: SightLedger = SightLedger.new()
	var body: SightLedger.Thing = _creature(7, Vector2(260, 128))
	var calm: SightLedger.Thing = _eyes_of(8, body, false)
	var news: SightLedger.News = _look(ledger, Vector2(80, 128), [body, calm])
	assert_array(news.appeared).is_empty()

	var watching: SightLedger.Thing = _eyes_of(8, body, true)
	news = _look(ledger, Vector2(80, 128), [body, watching])
	assert_array(_ids(news.appeared)).is_equal([8])
	assert_bool(ledger.knows(7)).is_false()

	# Lit, its body is seen, and its eyes no longer glint: they are on the body that is shown.
	var brazier: LightSource = LightSource.new(Vector2(260, 128), 200.0)
	news = _look(ledger, Vector2(80, 128), [body, watching], [brazier])
	assert_array(_ids(news.appeared)).is_equal([7])
	assert_array(Array(news.vanished)).is_equal([8])

	# Across the floor, or behind a wall, nothing glints however it watches.
	var far_ledger: SightLedger = SightLedger.new()
	var far_body: SightLedger.Thing = _creature(9, Vector2(650, 128))
	news = _look(far_ledger, Vector2(30, 128), [far_body, _eyes_of(10, far_body, true)])
	assert_array(news.appeared).is_empty()
	var hidden_ledger: SightLedger = SightLedger.new()
	var hidden_body: SightLedger.Thing = _creature(11, Vector2(420, 30))
	news = _look(hidden_ledger, Vector2(200, 200), [hidden_body, _eyes_of(12, hidden_body, true)])
	assert_array(news.appeared).is_empty()


func test_a_creature_that_falls_is_remembered_where_it_fell() -> void:
	var ledger: SightLedger = SightLedger.new()
	var brazier: LightSource = LightSource.new(Vector2(200, 128), 400.0)
	var body: SightLedger.Thing = _creature(7, Vector2(250, 128))
	_look(ledger, Vector2(100, 128), [body], [brazier])
	assert_bool(ledger.knows(7)).is_true()

	# It dies in sight: told so, by the reliable channel a lasting thing changes by.
	body.lasting = true
	body.state = {"x": 250.0, "y": 128.0, "dead": true}
	var news: SightLedger.News = _look(ledger, Vector2(100, 128), [body], [brazier])
	assert_array(_ids(news.changed)).is_equal([7])
	assert_bool(news.changed[0]["lasting"]).is_true()

	# Out of sight now, a body is remembered rather than taken away, as a door is.
	var corner: Vector2 = Vector2(40, 30)
	_walls.append(Rect2(64, 0, 32, 96))
	_walls_version += 1
	news = _look(ledger, corner, [body], [brazier])
	assert_array(Array(news.vanished)).is_empty()
	assert_bool(ledger.knows(7)).is_true()


func test_skipping_what_is_too_far_or_unchanged_never_hides_anything_in_sight() -> void:
	# Things everywhere about both rooms and well past them, lasting and passing, some lights:
	# whatever the server leaves unasked is exactly what asking could not have shown (decision
	# 0059).
	var things: Array[SightLedger.Thing] = []
	var id: int = 100
	for x in range(-400, 1200, 70):
		for y in range(-200, 500, 70):
			var thing: SightLedger.Thing = SightLedger.Thing.new(id, SightLedger.PROP, id % 2 == 0)
			thing.points = PackedVector2Array([Vector2(x, y), Vector2(x, y - 20.0)])
			thing.state = {"x": x, "y": y}
			things.append(thing)
			id += 1
	things.append(_torch(id, Vector2(600, 128)))
	var ledger: SightLedger = SightLedger.new()
	var at: Vector2 = Vector2(160, 128)
	for step in 3:
		var news: SightLedger.News = _look(ledger, at + Vector2(float(step) * 60.0, 0.0), things)
		for thing in things:
			var shown: bool = ledger.knows(thing.id)
			# Seen now means known now; a passing thing known is one seen now.
			if ledger.sees(thing):
				assert_bool(shown).is_true()
			elif not thing.lasting:
				assert_bool(shown).is_false()
		assert_object(news).is_not_null()
