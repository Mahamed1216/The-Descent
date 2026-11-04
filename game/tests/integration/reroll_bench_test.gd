extends GdUnitTestSuite
## The re-roll bench in the camp (decision 0045), offline, where the mock economy pays and the
## game draws: X opens it over gear in hand, a re-roll takes two clicks and charges the price it
## showed, the result is shown beside what was, and a third re-roll is not for sale.

const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const SWORD: StringName = &"iron_sword"
const SKULL: StringName = &"rattler_skull"

var _hub: HubScreen


func before_test() -> void:
	SceneRouter.enabled = false
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	# A character to go down with, and no kit: what is packed is the test's (decision 0069).
	Profile.data.character = Character.new(&"knight", 0)
	RunState.reset()


func after_test() -> void:
	SceneRouter.enabled = true
	RunState.reset()
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _open() -> HubScreen:
	_hub = auto_free(load(HUB_SCENE).instantiate())
	add_child(_hub)
	await get_tree().process_frame
	return _hub


func _bench() -> RerollPanel:
	return _hub.get_node("%Rerolls") as RerollPanel


## Puts a Rare [param id] in the stash and picks it up.
func _hold(id: StringName) -> ItemInstance:
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var item: ItemInstance = ItemFactory.roll(
		catalogue.find_definition(id),
		ItemRarity.Tier.RARE,
		6,
		catalogue.affixes,
		catalogue.library.rules.rarity_table,
		DeterministicRng.new(23)
	)
	Profile.data.stash.place_auto(item)
	_hub.get_node("%StashView").cell_pressed.emit(Profile.data.stash.get_placements().back().origin)
	return item


func test_it_opens_over_gear_and_not_over_anything_else() -> void:
	await _open()
	assert_bool(_hub.open_rerolls()).is_false()
	_hold(SKULL)
	assert_bool(_hub.open_rerolls()).is_false()
	assert_bool(_bench().is_open()).is_false()


func test_a_re_roll_takes_two_clicks_and_charges_what_it_showed() -> void:
	Profile.data.credit(5000)
	await _open()
	var sword: ItemInstance = _hold(SWORD)
	assert_bool(_hub.open_rerolls()).is_true()
	var price: int = Reroll.price(sword)
	var balance: int = Profile.data.balance

	assert_bool(_bench().press()).is_false()
	assert_bool(_bench().is_armed()).is_true()
	assert_int(Profile.data.balance).is_equal(balance)

	assert_bool(_bench().press()).is_true()
	await get_tree().process_frame
	assert_int(sword.reroll_count).is_equal(1)
	assert_int(Profile.data.balance).is_equal(balance - price)
	assert_int(sword.rarity).is_equal(ItemRarity.Tier.RARE)


func test_a_third_is_not_for_sale() -> void:
	Profile.data.credit(50000)
	await _open()
	var sword: ItemInstance = _hold(SWORD)
	_hub.open_rerolls()
	for attempt in Reroll.MAX_REROLLS:
		_bench().press()
		_bench().press()
		await get_tree().process_frame
	assert_int(sword.reroll_count).is_equal(Reroll.MAX_REROLLS)
	var balance: int = Profile.data.balance
	assert_bool(_bench().press()).is_false()
	assert_bool(_bench().press()).is_false()
	assert_int(Profile.data.balance).is_equal(balance)


func test_a_re_roll_nobody_can_pay_for_changes_nothing() -> void:
	await _open()
	var sword: ItemInstance = _hold(SWORD)
	var quality: float = sword.quality
	_hub.open_rerolls()
	_bench().press()
	_bench().press()
	await get_tree().process_frame
	assert_int(sword.reroll_count).is_equal(0)
	assert_float(sword.quality).is_equal(quality)


func test_escape_closes_it() -> void:
	await _open()
	_hold(SWORD)
	_hub.open_rerolls()
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	_bench()._unhandled_input(escape)
	assert_bool(_bench().is_open()).is_false()
