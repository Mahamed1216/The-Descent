extends GdUnitTestSuite
## Arrows online (decision 0070): a bow drawn by the online rules costs stamina and slows; an arrow
## in flight on an instance's floor is shown as a passing thing, told only to those who see it and
## told gone once it stops; a bundle lying there is told with its count; and a player's machine
## draws what it is shown, an arrow that flies on between the server's words and strikes nothing.

const TICK: float = 1.0 / 30.0
const BOW: String = "res://src/resources/items/weapons/hunting_bow.tres"
const ARROWS: String = "res://src/resources/items/ammo/arrows.tres"

## Room A spans 0-320 across and room B 384-704, both 0-256 down, a doorway between them; as the
## sight ledger's own tests lay them out.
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

var _movement: MovementProfile = load("res://src/resources/player/default_movement_profile.tres")
var _stamina_profile: StaminaProfile = load(
	"res://src/resources/player/default_stamina_profile.tres"
)
var _profile: VisionProfile = VisionProfile.new()
var _ground: GroundGrid = GroundGrid.new(
	FloorShape.new(WALLS, [ROOM_A, ROOM_B, DOORWAY], [], [], 32)
)


func _bow() -> LoadoutEffects:
	var effects: LoadoutEffects = LoadoutEffects.new()
	effects.weapon = load(BOW) as WeaponItem
	return effects


func _look(
	ledger: SightLedger, at: Vector2, things: Array[SightLedger.Thing], lit: Array
) -> SightLedger.News:
	var lights: Array[LightSource] = []
	var glow: LightSource = LightSource.new(at, _profile.personal_glow_radius)
	glow.dazzles = false
	lights.append(glow)
	for light: LightSource in lit:
		lights.append(light)
	var segments: PackedVector2Array = PackedVector2Array()
	for wall in WALLS:
		segments.append_array(Occlusion.rect_to_segments(wall))
	return ledger.look(at, _profile, segments, lights, 1, _ground, things, true)


func _arrow_thing(id: int, at: Vector2) -> SightLedger.Thing:
	var thing: SightLedger.Thing = SightLedger.Thing.new(id, SightLedger.BOLT)
	thing.points = PackedVector2Array([at])
	thing.state = {"x": at.x, "y": at.y, "dx": 1.0, "dy": 0.0, "v": 1100.0, "look": "bolt"}
	return thing


func _floor() -> InstanceFloor:
	var built: InstanceFloor = auto_free(InstanceFloor.new()) as InstanceFloor
	add_child(built)
	assert_str(built.build(4242, 1, 0, true, 6)).is_empty()
	return built


func test_a_bow_drawn_online_costs_stamina_slows_and_looses_heavy_at_full_draw() -> void:
	var actions: DelverActions = auto_free(DelverActions.new())
	var input: DelverInput = auto_free(DelverInput.new())
	input.scripted = true
	var stamina: StaminaPool = StaminaPool.new(_stamina_profile)
	var bow: WeaponItem = load(BOW) as WeaponItem
	input.attack = true
	var step: DelverActions.Step = null
	for tick in 27:
		step = actions.tick(input, Vector2.DOWN, _bow(), stamina, _movement, _stamina_profile, TICK)
	assert_bool(actions.is_drawing(_bow())).is_true()
	assert_float(step.throttle).is_equal_approx(bow.attack_move_multiplier, 0.001)
	assert_bool(step.may_sprint).is_false()
	assert_float(stamina.get_current()).is_less(stamina.get_capacity() - 5.0)
	input.attack = false
	actions.tick(input, Vector2.DOWN, _bow(), stamina, _movement, _stamina_profile, TICK)
	assert_int(actions.swing).is_equal(DelverActions.Swing.HEAVY)
	assert_object(actions.current_attack(_bow())).is_same(bow.heavy)


func test_an_arrow_in_the_dark_is_told_to_nobody_and_a_lit_one_only_while_seen() -> void:
	var ledger: SightLedger = SightLedger.new()
	# Flying across room B, unlit: the viewer in room A is told nothing of it.
	var arrow: SightLedger.Thing = _arrow_thing(7, Vector2(550, 128))
	var news: SightLedger.News = _look(ledger, Vector2(100, 128), [arrow], [])
	assert_array(news.appeared).is_empty()
	# Lit, and in sight through the doorway: told, with which way and how fast it flies.
	news = _look(ledger, Vector2(100, 128), [arrow], [LightSource.new(Vector2(550, 128), 200.0)])
	assert_int(news.appeared.size()).is_equal(1)
	assert_float(float(news.appeared[0]["state"]["v"])).is_equal(1100.0)
	# Stopped: nowhere anybody can see, so told gone.
	arrow.points = PackedVector2Array()
	news = _look(ledger, Vector2(100, 128), [arrow], [LightSource.new(Vector2(550, 128), 200.0)])
	assert_array(Array(news.vanished)).contains([7])


func test_the_floor_shows_an_arrow_while_it_flies_and_lets_it_go_once_stopped() -> void:
	var built: InstanceFloor = _floor()
	var from: Vector2 = built.entrances[0]
	var packet: DamagePacket = DamagePacket.new(10.0, DamageType.Kind.PIERCE, 5.0)
	var arrow: Bolt = Bolt.loose(built, from, Vector2.RIGHT, 600.0, 60.0, packet)
	built.watch_bolts()
	assert_int(built.things.bolts.size()).is_equal(1)
	var id: int = built.things.bolts.keys()[0]
	built.things.refresh()
	var shown: SightLedger.Thing = built.things.thing(id)
	assert_str(String(shown.kind)).is_equal(String(SightLedger.BOLT))
	assert_float(float(shown.state["dx"])).is_equal(1.0)
	assert_int(shown.points.size()).is_equal(1)
	# Shown once, however often the floor looks.
	built.watch_bolts()
	assert_int(built.things.bolts.size()).is_equal(1)
	# It flies its reach and stops: nobody can see it now.
	for frame in 20:
		await get_tree().physics_frame
	assert_bool(is_instance_valid(arrow)).is_false()
	built.things.refresh()
	assert_int(shown.points.size()).is_equal(0)
	# And once every viewer has had time to be told it is gone, it is let go.
	built.things._bolts_stopped[id] = Time.get_ticks_msec() - InstanceThings.BOLT_KEPT_MSEC - 1
	built.things.refresh()
	assert_object(built.things.thing(id)).is_null()
	assert_bool(built.things.things.has(shown)).is_false()


func test_arrows_lying_on_the_floor_are_told_with_their_count() -> void:
	var built: InstanceFloor = _floor()
	var arrows: AmmoItem = load(ARROWS) as AmmoItem
	var lying: ItemInstance = Quiver.fallen(arrows, 3)
	var thing: SightLedger.Thing = built.lay_item(lying, built.entrances[0])
	assert_int(int(thing.state["n"])).is_equal(3)
	assert_bool(Quiver.merge(lying, Quiver.fallen(arrows, 1))).is_true()
	built.recount(thing.id)
	assert_int(int(thing.state["n"])).is_equal(4)


func test_a_player_s_machine_draws_an_arrow_that_flies_on_and_strikes_nothing() -> void:
	var seen: SeenThings = auto_free(SeenThings.new())
	add_child(seen)
	(
		seen
		. appear(
			[
				{
					"id": 9,
					"kind": "bolt",
					"state":
					{"x": 10.0, "y": 20.0, "dx": 0.0, "dy": 1.0, "v": 300.0, "look": "bolt"},
				},
				{
					"id": 10,
					"kind": "item",
					"state": {"x": 40.0, "y": 20.0, "def": "arrows", "rarity": 1, "n": 7},
				},
			]
		)
	)
	var arrow: Bolt = seen.get_thing(9) as Bolt
	assert_object(arrow).is_not_null()
	assert_bool(arrow.inert).is_true()
	assert_bool(arrow.monitoring).is_false()
	for frame in 10:
		await get_tree().physics_frame
	# Flown on between the server's words, the way it was going.
	assert_float(arrow.position.y).is_greater(20.0)
	assert_float(arrow.position.x).is_equal_approx(10.0, 0.01)
	# What the server says next is where it is.
	seen.change([{"id": 9, "state": {"x": 10.0, "y": 90.0, "dx": 0.0, "dy": 1.0, "v": 300.0}}])
	assert_float(arrow.position.y).is_equal_approx(90.0, 0.01)
	var bundle: GroundItem = seen.get_thing(10) as GroundItem
	assert_int(bundle.get_item().charges_remaining).is_equal(7)
	# A look the server never sent is drawn as a bolt, and a count beyond the stack is held to it.
	(
		seen
		. appear(
			[
				{"id": 11, "kind": "bolt", "state": {"x": 0.0, "y": 0.0, "look": "../../evil"}},
				{
					"id": 12,
					"kind": "item",
					"state": {"x": 0.0, "y": 0.0, "def": "arrows", "n": 500}
				},
			]
		)
	)
	assert_str(String((seen.get_thing(11) as Bolt).look)).is_equal("bolt")
	assert_int((seen.get_thing(12) as GroundItem).get_item().charges_remaining).is_equal(20)
	seen.vanish(PackedInt32Array([9]))
	assert_object(seen.get_thing(9)).is_null()


func test_the_server_s_delver_looses_an_arrow_from_the_bag_at_its_aim_among_the_walls() -> void:
	var built: InstanceFloor = _floor()
	var delver: NetDelver = auto_free(load("res://src/scenes/net/net_delver.tscn").instantiate())
	delver.peer_id = multiplayer.get_unique_id()
	delver.account_id = "acct-1"
	delver.position = built.entrances[0]
	delver.set_meta(VisibilityController.SCOPE, built.visibility)
	delver.set_meta(NoiseBus.SCOPE, built.bus)
	delver.equip(_bow())
	var arrows: AmmoItem = load(ARROWS) as AmmoItem
	var spent: Array[int] = [0]
	delver.spend_ammo = func() -> AmmoItem:
		spent[0] += 1
		return arrows
	var stopped: Array = []
	delver.arrow_stopped.connect(func(kind: AmmoItem, at: Vector2) -> void: stopped.append(kind))
	# Apart from the floor, as the instance server stands its delvers.
	add_child(delver)
	await get_tree().process_frame
	# Aimed down and to the right, at a length no unit has: made one again by the server.
	delver.get_input().aim = Vector2(3.0, 3.0)
	var actions: DelverActions = delver.get_node("Actions")
	actions.swing = DelverActions.Swing.HEAVY
	actions.swing_ticks = 10
	actions.swing_id = 1
	delver.after_ticks(TICK)
	assert_int(spent[0]).is_equal(1)
	var flying: Array[Node] = built.find_children("*", "Bolt", true, false)
	assert_int(flying.size()).is_equal(1)
	var arrow: Bolt = flying[0] as Bolt
	assert_vector(arrow.direction).is_equal_approx(
		Vector2(1, 1).normalized(), Vector2(0.001, 0.001)
	)
	assert_str(arrow.packet.source).is_equal("player:acct-1")
	assert_bool(arrow.shooter == delver).is_true()
	# Landed once: the same swing looses nothing more.
	delver.after_ticks(TICK)
	assert_int(spent[0]).is_equal(1)
	# With no arrow in the bag, nothing flies.
	delver.spend_ammo = func() -> AmmoItem: return null
	actions.swing_id = 2
	delver.after_ticks(TICK)
	assert_int(built.find_children("*", "Bolt", true, false).size()).is_equal(1)
	for frame in 60:
		await get_tree().physics_frame
	assert_array(stopped).contains([arrows])
