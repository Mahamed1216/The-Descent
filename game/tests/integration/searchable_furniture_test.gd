extends GdUnitTestSuite
## Crypts, racks, armour stands and shelves: searched with the interact key for what the
## floor holds, drawn emptied afterwards, and still in the way, because stone and iron do
## not break.

const CRATE_SCENE: String = "res://src/scenes/interactables/loot_crate.tscn"
const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const PROPS: String = "res://src/resources/props"

## Everything that can be searched, and what its prompt calls it.
const SEARCHABLE: Dictionary = {
	&"sarcophagus": "sarcophagus",
	&"tomb": "tomb",
	&"weapon_rack": "weapon rack",
	&"weapon_table": "weapon bench",
	&"armour_stand": "armour stand",
	&"potion_shelf": "shelf",
	&"bone_shelf": "bone niche",
}

var _root: Node2D = null


func before_test() -> void:
	RunState.reset()
	RunState.start_run(2468)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _definition(id: StringName) -> PropDefinition:
	return load("%s/%s.tres" % [PROPS, id])


## A piece of furniture of [param id] standing at [param at], as the floor builder makes
## one.
func _furniture(id: StringName, at: Vector2 = Vector2.ZERO) -> LootCrate:
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = _definition(id)
	placement.position = at
	var furniture: LootCrate = auto_free(load(CRATE_SCENE).instantiate())
	furniture.position = at
	furniture.setup(placement, LitTexture.load_from(PropPainter.ATLAS))
	_root.add_child(furniture)
	return furniture


func test_every_piece_of_furniture_that_holds_something_is_complete() -> void:
	for id: StringName in SEARCHABLE.keys():
		var definition: PropDefinition = _definition(id)
		assert_array(Array(definition.describe_problems())).is_empty()
		assert_bool(definition.holds_loot()).is_true()
		assert_bool(definition.is_breakable()).is_false()
		assert_str(definition.verb).is_equal("Search")


func test_searching_says_what_it_is_and_leaves_it_emptied() -> void:
	for id: StringName in SEARCHABLE.keys():
		var furniture: LootCrate = _furniture(id)
		assert_str(furniture.get_prompt(null)).is_equal("Search %s" % SEARCHABLE[id])
		furniture.interact(null)
		assert_bool(furniture.is_searched()).is_true()
		assert_str(String(furniture.drawn_art())).is_equal(String(_definition(id).spent_art))


func test_a_searched_tomb_is_still_in_the_way() -> void:
	var tomb: LootCrate = _furniture(&"tomb")
	var body: HitBody = tomb.get_node("Footprint")
	assert_int(body.collision_layer & WallGeometry.WORLD_LAYER).is_not_equal(0)
	tomb.interact(null)
	await get_tree().physics_frame
	assert_int(body.collision_layer & WallGeometry.WORLD_LAYER).is_not_equal(0)


func test_no_blow_breaks_stone() -> void:
	var tomb: LootCrate = _furniture(&"sarcophagus")
	tomb.take_blow(DamagePacket.new(1000.0, DamageType.Kind.BLUNT))
	assert_bool(tomb.is_broken()).is_false()
	assert_bool(tomb.is_searched()).is_false()
	# And a swing does not land on it as it would on a crate.
	var body: HitBody = tomb.get_node("Footprint")
	assert_int(body.collision_layer & HitBody.BREAKABLE_LAYER).is_equal(0)


func test_a_wide_tomb_is_reached_from_its_nearest_edge() -> void:
	var tomb: LootCrate = _furniture(&"tomb", Vector2(400.0, 300.0))
	var footprint: Rect2 = _definition(&"tomb").footprint
	# From off its right end, the nearest point of the stone, not the middle of its front.
	var reached: Vector2 = tomb.interaction_point(Vector2(560.0, 290.0))
	assert_float(reached.x).is_equal_approx(400.0 + footprint.end.x, 0.01)


func test_a_generated_floor_makes_its_furniture_searchable() -> void:
	var config: FloorConfig = load(CONFIG)
	var plan: FloorPlan = FloorGenerator.generate(config, DeterministicRng.new(2468), 1, 2468).plan
	var controller: VisibilityController = auto_free(VisibilityController.new())
	controller.vision_profile = VisionProfile.new()
	add_child(controller)
	var built: FloorBuilder.Built = FloorBuilder.build(plan, config, _root, controller)
	var searchable: int = 0
	for container in built.containers:
		if SEARCHABLE.has(container.definition.id):
			searchable += 1
	assert_int(searchable).is_greater(0)
	# None of them is still a plain picture.
	for prop in built.props:
		for id: StringName in SEARCHABLE.keys():
			assert_object(prop.region_rect).is_not_equal(Rect2(PropPainter.region_of(id)))
