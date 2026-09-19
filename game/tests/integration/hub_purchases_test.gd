extends GdUnitTestSuite
## Proves the two things in the hub that cost money.
##
## Insurance and the lantern upgrade are the first currency sinks in the game,
## and both have the same failure shape: taking the money and not delivering, or
## delivering and not taking the money. Every test here checks both halves.
##
## No wallet, no chain, no token. The balance is a number in a local save file,
## which is what the token requirements authorise for the vertical slice.

const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const TORCH: StringName = &"pitch_torch"
const LANTERN: StringName = &"bone_lantern"
const SWORD: StringName = &"iron_sword"

var _hub: HubScreen


func before_test() -> void:
	SceneRouter.enabled = false
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	RunState.reset()


func after_test() -> void:
	SceneRouter.enabled = true
	RunState.reset()
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _item(id: StringName, rarity: int = ItemRarity.Tier.COMMON) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(Profile.get_catalogue().find_definition(id))
	item.rarity = rarity
	item.set_condition(1.0)
	return item


func _open() -> HubScreen:
	_hub = auto_free(load(HUB_SCENE).instantiate())
	add_child(_hub)
	await get_tree().process_frame
	return _hub


## Puts [param item] in the stash and picks it up, which is the only way the hub
## ever has something in hand.
func _hold(item: ItemInstance) -> void:
	Profile.data.stash.clear()
	Profile.data.stash.place_auto(item)
	_hub.get_node("%StashView").cell_pressed.emit(Profile.data.stash.get_placements()[0].origin)


# --- What things are worth -----------------------------------------------------


func test_a_rarer_item_is_worth_more() -> void:
	var common: int = ItemValue.market_value(_item(SWORD, ItemRarity.Tier.COMMON))
	var epic: int = ItemValue.market_value(_item(SWORD, ItemRarity.Tier.EPIC))
	assert_int(epic).is_greater(common)


func test_a_superb_rare_can_be_worth_more_than_a_poor_legendary() -> void:
	# The design bible's rule about power, applied to price. If rarity alone set
	# value, the roll on an item would stop mattering the moment it was sold.
	var superb: ItemInstance = _item(SWORD, ItemRarity.Tier.RARE)
	superb.quality = 1.0
	var poor: ItemInstance = _item(SWORD, ItemRarity.Tier.EPIC)
	poor.quality = 0.0
	poor.set_condition(0.25)

	(
		assert_int(ItemValue.market_value(superb))
		. override_failure_message(
			"a flawless Rare in perfect order is worth less than a ruined Epic"
		)
		. is_greater(ItemValue.market_value(poor))
	)


func test_a_worn_item_is_worth_less_than_a_pristine_one() -> void:
	var fresh: ItemInstance = _item(SWORD, ItemRarity.Tier.RARE)
	var battered: ItemInstance = _item(SWORD, ItemRarity.Tier.RARE)
	battered.set_condition(0.1)

	assert_int(ItemValue.market_value(battered)).is_less(ItemValue.market_value(fresh))


func test_a_premium_is_a_fraction_of_what_the_item_is_worth() -> void:
	var item: ItemInstance = _item(SWORD, ItemRarity.Tier.EPIC)
	var premium: int = ItemValue.insurance_premium(item)

	assert_int(premium).is_greater(0)
	(
		assert_int(premium)
		. override_failure_message("insuring something costs more than the thing is worth")
		. is_less(ItemValue.market_value(item))
	)


# --- Insurance -----------------------------------------------------------------


func test_insuring_takes_the_premium_and_writes_the_policy() -> void:
	Profile.data.credit(500)
	await _open()

	var item: ItemInstance = _item(SWORD, ItemRarity.Tier.RARE)
	_hold(item)
	var before: int = Profile.data.balance

	assert_bool(_hub.insure_held()).is_true()

	assert_int(Profile.data.balance).is_less(before)
	(
		assert_object(Profile.data.policy_for(item))
		. override_failure_message("the premium was taken and no policy was written")
		. is_not_null()
	)


func test_insurance_that_cannot_be_afforded_changes_nothing() -> void:
	Profile.data.credit(1)
	await _open()

	var item: ItemInstance = _item(SWORD, ItemRarity.Tier.LEGENDARY)
	_hold(item)

	assert_bool(_hub.insure_held()).is_false()
	(
		assert_int(Profile.data.balance)
		. override_failure_message("a refused policy still took money")
		. is_equal(1)
	)
	assert_array(Profile.data.policies).is_empty()


func test_the_same_item_cannot_be_insured_twice() -> void:
	# Otherwise a player pays repeatedly for cover they already have, and the
	# settlement only ever consumes one policy per item anyway.
	Profile.data.credit(500)
	await _open()

	var item: ItemInstance = _item(SWORD, ItemRarity.Tier.RARE)
	_hold(item)
	_hub.insure_held()
	var after_first: int = Profile.data.balance

	assert_bool(_hub.insure_held()).is_false()
	assert_int(Profile.data.balance).is_equal(after_first)
	assert_int(Profile.data.policies.size()).is_equal(1)


func test_insuring_nothing_is_harmless() -> void:
	Profile.data.credit(500)
	await _open()
	assert_bool(_hub.insure_held()).is_false()
	assert_int(Profile.data.balance).is_equal(500)


func test_a_policy_bought_here_pays_out_on_a_real_death() -> void:
	# End to end: the thing bought in the hub is the thing the settlement reads.
	Profile.data.credit(500)
	await _open()

	var sword: ItemInstance = _item(SWORD, ItemRarity.Tier.RARE)
	_hold(sword)
	_hub.insure_held()
	_hub.get_node("%BagView").cell_pressed.emit(Vector2i.ZERO)
	_hub.descend()

	var result: RunSettlement.Result = RunSettlement.settle(
		RunState.carried, RunOutcome.Kind.DIED, Profile.data.policies
	)

	(
		assert_array(result.returned_by_insurance)
		. override_failure_message("a policy bought in the hub paid nothing when its item was lost")
		. is_not_empty()
	)


# --- The lantern upgrade -------------------------------------------------------


func test_a_torch_knows_what_it_upgrades_into() -> void:
	var torch: ItemInstance = _item(TORCH)
	assert_bool(LightUpgrade.can_upgrade(torch)).is_true()
	assert_int(LightUpgrade.cost_of(torch)).is_greater(0)


func test_a_lantern_cannot_be_upgraded_again() -> void:
	assert_bool(LightUpgrade.can_upgrade(_item(LANTERN))).is_false()


func test_a_sword_is_not_a_torch() -> void:
	assert_bool(LightUpgrade.can_upgrade(_item(SWORD))).is_false()


func test_upgrading_spends_the_cost_and_hands_back_a_lantern() -> void:
	Profile.data.credit(1000)
	await _open()

	var torch: ItemInstance = _item(TORCH)
	_hold(torch)
	var before: int = Profile.data.balance
	var cost: int = LightUpgrade.cost_of(torch)

	assert_bool(_hub.upgrade_held()).is_true()

	assert_int(Profile.data.balance).is_equal(before - cost)
	(
		assert_bool(_hub.is_holding_item())
		. override_failure_message("the torch was consumed and nothing was handed back")
		. is_true()
	)


func test_the_upgrade_really_frees_the_hand() -> void:
	# The entire point of paying for it.
	Profile.data.credit(1000)
	await _open()
	_hold(_item(TORCH))
	_hub.upgrade_held()

	# Put it away, then read what a loadout makes of it.
	_hub.get_node("%BagView").cell_pressed.emit(Vector2i.ZERO)
	var made: ItemInstance = _hub.get_entry_loadout().bag.get_placements()[0].item

	var loadout: Loadout = Loadout.new()
	loadout.equip(made.get_slot(), made)

	assert_int(made.get_slot()).is_equal(ItemSlot.Slot.LIGHT)
	(
		assert_bool(loadout.has_free_hand())
		. override_failure_message("the lantern that was paid for still occupies a hand")
		. is_true()
	)


func test_an_upgrade_that_cannot_be_afforded_changes_nothing() -> void:
	Profile.data.credit(5)
	await _open()

	var torch: ItemInstance = _item(TORCH)
	_hold(torch)

	assert_bool(_hub.upgrade_held()).is_false()
	(
		assert_int(Profile.data.balance)
		. override_failure_message("a refused upgrade still took money")
		. is_equal(5)
	)
	assert_str(String(_hub.get_node("%Held").text)).contains("Torch")


func test_a_battered_torch_makes_a_battered_lantern() -> void:
	# Upgrading is not a repair. Handing back a pristine lantern would make it
	# the cheapest way to fix a worn light rather than a way to free a hand.
	Profile.data.credit(1000)
	await _open()

	var torch: ItemInstance = _item(TORCH)
	torch.set_condition(0.3)
	_hold(torch)
	_hub.upgrade_held()

	_hub.get_node("%BagView").cell_pressed.emit(Vector2i.ZERO)
	var made: ItemInstance = _hub.get_entry_loadout().bag.get_placements()[0].item
	assert_float(made.condition).is_equal_approx(0.3, 0.001)
