extends GdUnitTestSuite
## Relationships between numbers that live in different files.
##
## The art pass doubled every length in the world. Most tests assert behaviour
## inside one system, so a value missed in one file and doubled in another would
## change how the game plays while every one of them still passed: a sensor that
## no longer reaches the range it serves, a torch as wide as a room, a dark patch
## no player fits in. These assert the relationships themselves, so the next
## change of scale has something to catch it.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const PLAYER_MOVEMENT: String = "res://src/resources/player/default_movement_profile.tres"
const VISION: String = "res://src/resources/vision/default_vision_profile.tres"
const TORCH: String = "res://src/resources/items/lights/pitch_torch.tres"
const LANTERN: String = "res://src/resources/items/lights/bone_lantern.tres"
const SKELETON_PERCEPTION: String = "res://src/resources/perception/skeleton_perception.tres"

var _player: Node
var _enemy: Node
var _config: FloorConfig


func before() -> void:
	_player = auto_free(load(PLAYER_SCENE).instantiate())
	_enemy = auto_free(load(ENEMY_SCENE).instantiate())
	_config = load(CONFIG) as FloorConfig


func _radius(scene: Node, path: String) -> float:
	return ((scene.get_node(path) as CollisionShape2D).shape as CircleShape2D).radius


func _player_body_radius() -> float:
	return _radius(_player, "Body")


## Every creature a floor can be peopled with: the catacombs' roster and every biome's.
func _enemy_definitions() -> Array[EnemyDefinition]:
	var definitions: Array[EnemyDefinition] = []
	for path in FloorBuilder.ENEMY_ROSTER:
		definitions.append(load(path) as EnemyDefinition)
	for biome in BiomeLadder.load_default().biomes:
		for creature in biome.creatures:
			if not definitions.has(creature):
				definitions.append(creature)
	return definitions


func _weapon_attacks() -> Array[AttackDefinition]:
	var attacks: Array[AttackDefinition] = []
	for definition in Profile.get_catalogue().definitions:
		var weapon: WeaponItem = definition as WeaponItem
		if weapon == null:
			continue
		for attack in [weapon.light, weapon.heavy]:
			if attack != null:
				attacks.append(attack)
	return attacks


# --- Sensors reach what they serve --------------------------------------------


func test_the_interaction_sensor_reaches_the_interaction_range() -> void:
	# The sensor finds candidates and the selector decides. A sensor smaller than
	# the range silently shortens every reach in the game.
	var sensor: float = _radius(_player, "InteractionSensor/SensorShape")
	assert_float(sensor).is_greater_equal(Player.INTERACTION_RANGE)


func test_the_players_attack_sensor_reaches_every_weapon() -> void:
	var sensor: float = _radius(_player, "AttackSensor/AttackShape")
	var attacks: Array[AttackDefinition] = _weapon_attacks()
	assert_array(attacks).is_not_empty()
	for attack in attacks:
		# A bow's shot lands where its arrow does, not on what the sensor holds (decision 0070).
		if attack.is_loosed():
			continue
		(
			assert_float(sensor)
			. override_failure_message(
				"%s reaches %.0f but the sensor stops at %.0f" % [attack.id, attack.reach, sensor]
			)
			. is_greater_equal(attack.reach + HitResolver.BODY_RADIUS)
		)


func test_a_creatures_attack_sensor_reaches_its_attack() -> void:
	var sensor: float = _radius(_enemy, "AttackSensor/AttackShape")
	for definition in _enemy_definitions():
		# A loosed attack lands where its bolt does, not on what the sensor holds.
		if definition.attack.is_loosed():
			continue
		# A creature whose blow reaches further is given a wider sensor as it is made.
		var given: float = maxf(sensor, Enemy.sensor_reach(definition))
		(
			assert_float(given)
			. override_failure_message("%s reaches past its sensor" % definition.id)
			. is_greater_equal(definition.attack.reach + HitResolver.BODY_RADIUS)
		)


# --- Light and sight ------------------------------------------------------------


func test_carried_lights_are_smaller_than_a_room() -> void:
	# A torch shows you the room you are in, not the one after it.
	var interior: Rect2 = RoomGeometry.interior(_config.cell_size, _config.wall_thickness)
	var shortest: float = minf(interior.size.x, interior.size.y)
	for path in [TORCH, LANTERN]:
		var light: LightItem = load(path) as LightItem
		assert_float(light.light_radius).is_less(shortest)


func test_room_lights_are_larger_than_carried_ones_and_sconces_smaller() -> void:
	var torch: LightItem = load(TORCH) as LightItem
	assert_float(_config.light_radius).is_greater(torch.light_radius)
	assert_float(_config.sconce_radius).is_less(_config.light_radius)


func test_the_player_can_see_past_the_edge_of_their_own_torch() -> void:
	# Otherwise a lit corridor ending in black would be sight giving out, not
	# darkness, and the two are meant to be told apart.
	var vision: VisionProfile = load(VISION) as VisionProfile
	var torch: LightItem = load(TORCH) as LightItem
	assert_float(vision.view_distance).is_greater(torch.light_radius)


func test_the_personal_glow_outlines_the_body_and_no_more() -> void:
	# The art direction allows a readable silhouette and forbids the glow from
	# revealing the room around it.
	var glow: float = (load(VISION) as VisionProfile).personal_glow_radius
	assert_float(glow).is_greater(_player_body_radius())
	assert_float(glow).is_less(_player_body_radius() * 3.0)


func test_a_creature_senses_a_body_pressed_against_it_in_the_dark() -> void:
	# Not its whole reach: the Bone Hulk swings further than it can see in the
	# dark, on purpose. But nothing may stand touching a creature unnoticed.
	for definition in _enemy_definitions():
		var touching: float = definition.body_radius + _player_body_radius()
		assert_float(definition.perception_profile.dark_sight_range).is_greater(touching)
		assert_float(definition.perception_profile.sight_range).is_greater(
			definition.perception_profile.dark_sight_range
		)


# --- The dungeon ----------------------------------------------------------------


func test_a_dark_patch_is_big_enough_to_hide_in() -> void:
	# The area requirement is the one number that scales by four. Doubled with the
	# lengths, it would fail this.
	var side: float = sqrt(_config.min_dark_patch_area)
	assert_float(side).is_greater_equal(_player_body_radius() * 2.0)


func test_a_doorway_fits_the_largest_creature() -> void:
	var widest: float = 0.0
	for definition in _enemy_definitions():
		widest = maxf(widest, definition.body_radius * 2.0)
	assert_float(float(_config.door_width)).is_greater(widest)


func test_spawn_clearance_keeps_a_body_out_of_the_wall() -> void:
	assert_float(FloorValidator.SPAWN_CLEARANCE).is_greater_equal(_player_body_radius())


func test_rooms_walls_and_doors_sit_on_the_tile_grid() -> void:
	# Tiles are laid on a sixteen pixel grid. A room edge off the grid would put
	# half a tile of floor under a wall.
	var tile: int = TilePainter.TILE
	assert_int(_config.tile_size).is_equal(tile)
	assert_int(_config.cell_size.x % tile).is_equal(0)
	assert_int(_config.cell_size.y % tile).is_equal(0)
	assert_int(_config.wall_thickness % tile).is_equal(0)
	assert_int(_config.door_width % tile).is_equal(0)


func test_a_wall_facing_a_room_is_two_tiles_deep() -> void:
	# One tile of cap lip and first course, one of brick face down to the floor.
	# Thinner and the face loses its top; thicker and every room shrinks for it.
	assert_int(_config.wall_thickness).is_equal(_config.tile_size * 2)


func test_the_screen_shows_about_one_room() -> void:
	var width: int = int(ProjectSettings.get_setting("display/window/size/viewport_width", 0))
	assert_int(width).is_greater_equal(_config.cell_size.x)
	assert_int(width).is_less(_config.cell_size.x * 2)


# --- Noise and movement ---------------------------------------------------------


func test_a_sprint_carries_through_a_wall_and_a_walk_does_not() -> void:
	var perception: PerceptionProfile = load(SKELETON_PERCEPTION) as PerceptionProfile
	var through_wall: float = Player.SPRINT_LOUDNESS - perception.hearing_wall_penalty
	(
		assert_float(through_wall)
		. override_failure_message("a sprint no longer reaches past a pair of walls")
		. is_greater(float(_config.wall_thickness) * 2.0)
	)
	assert_float(Player.WALK_LOUDNESS - perception.hearing_wall_penalty).is_less_equal(0.0)
	# And a walk is still heard across a room with nothing in the way.
	assert_float(Player.WALK_LOUDNESS).is_greater(Player.INTERACTION_RANGE * 2.0)


func test_a_dodge_outruns_a_sprint() -> void:
	var movement: MovementProfile = load(PLAYER_MOVEMENT) as MovementProfile
	assert_float(movement.dodge_speed).is_greater(movement.base_speed * movement.sprint_multiplier)


func test_dropped_loot_lands_within_reach() -> void:
	assert_float(LootSource.SCATTER_RADIUS).is_less(Player.INTERACTION_RANGE)
