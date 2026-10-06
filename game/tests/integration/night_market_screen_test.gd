extends GdUnitTestSuite
## The Night Market screen (decision 0043) without a server: closed while there is no vault to
## trade through, its pages and filters driven by the mouse and the keys, a purchase or a bid
## taking two clicks, and the sell form set from its chips and fields. Nothing here can trade:
## with no vault, every trade stops at the closed sign, which is the point.

const SCENE: String = "res://src/scenes/ui/night_market_screen.tscn"
const LISTING_ID: String = "33333333-3333-3333-3333-333333333333"


func before_test() -> void:
	SceneRouter.enabled = false
	SceneRouter.last_requested_path = ""
	Profile.reset()
	Profile.data.stash.clear()


func after_test() -> void:
	SceneRouter.enabled = true
	SceneRouter.last_requested_path = ""
	Profile.reset()


func _screen() -> NightMarketScreen:
	var screen: NightMarketScreen = auto_free(load(SCENE).instantiate())
	add_child(screen)
	return screen


func _click(
	screen: NightMarketScreen, at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT
) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = button
	click.pressed = true
	click.position = at
	screen._gui_input(click)


func _key(screen: NightMarketScreen, code: int, letter: String = "", shift: bool = false) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = code as Key
	key.physical_keycode = code as Key
	key.unicode = 0 if letter == "" else letter.unicode_at(0)
	key.shift_pressed = shift
	key.pressed = true
	screen._unhandled_input(key)


func _type(screen: NightMarketScreen, text: String) -> void:
	for letter in text:
		_key(screen, OS.find_keycode_from_string(letter.to_upper()), letter)


func _sword(rarity: int = ItemRarity.Tier.RARE, bound: bool = false) -> ItemInstance:
	return (
		Online
		. item_from_server(
			{
				"id": "44444444-4444-4444-4444-44444444444%d" % rarity,
				"definition": "iron_sword",
				"rarity": rarity,
				"bound": bound,
			},
			Profile.get_catalogue()
		)
	)


func _listings(overrides: Dictionary = {}, dropped: Array = []) -> Array[MarketListing]:
	var row: Dictionary = {
		"id": LISTING_ID,
		"format": "fixed",
		"status": "open",
		"price": 1200,
		"bids": 0,
		"endsAt": "2099-01-01T00:00:00.000Z",
	}
	row.merge(overrides, true)
	for key: Variant in dropped:
		row.erase(key)
	var found: Array[MarketListing] = [MarketListing.from_server(row, _sword())]
	return found


## The point at the right or left end of [param rect], which steps a field up or down.
static func _end_of(rect: Rect2, right: bool) -> Vector2:
	return Vector2(rect.end.x - 5.0 if right else rect.position.x + 5.0, rect.get_center().y)


func test_the_market_is_closed_without_the_vault() -> void:
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	assert_bool(screen.is_trading()).is_false()
	assert_str(screen.get_message()).is_equal(MarketApi.CLOSED)


func test_the_pages_turn_by_click_and_by_key() -> void:
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	_click(screen, screen._tab_rect(NightMarketScreen.Tab.MINE).get_center())
	assert_int(screen.get_tab()).is_equal(NightMarketScreen.Tab.MINE)
	_key(screen, KEY_TAB)
	assert_int(screen.get_tab()).is_equal(NightMarketScreen.Tab.BROWSE)
	_key(screen, KEY_TAB, "", true)
	assert_int(screen.get_tab()).is_equal(NightMarketScreen.Tab.MINE)


func test_the_filter_chips_go_round_and_back() -> void:
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	_click(screen, NightMarketScreen.CHIPS[0].get_center())
	assert_str(screen.get_filters().label_of(MarketFilters.Filter.KIND)).is_equal("weapons")
	_click(screen, NightMarketScreen.CHIPS[0].get_center(), MOUSE_BUTTON_RIGHT)
	assert_str(screen.get_filters().label_of(MarketFilters.Filter.KIND)).is_equal("all kinds")
	_click(screen, NightMarketScreen.CHIPS[3].get_center())
	assert_str(str(screen.get_filters().to_query()["sort"])).is_equal("newest")


func test_typing_goes_into_the_search_and_escape_stops_it_before_leaving() -> void:
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	_click(screen, NightMarketScreen.SEARCH.get_center())
	_type(screen, "bone")
	_key(screen, KEY_BACKSPACE)
	assert_str(screen.get_filters().search).is_equal("bon")
	_key(screen, KEY_ESCAPE)
	assert_str(SceneRouter.last_requested_path).is_equal("")
	_key(screen, KEY_ESCAPE)
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.MAIN_MENU)


func test_a_purchase_takes_two_clicks_and_none_is_made_offline() -> void:
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	screen.show_listings(_listings())
	_click(screen, Vector2(100.0, NightMarketScreen.BROWSE_ROWS_AT + 10.0))
	assert_str(screen.get_chosen().id).is_equal(LISTING_ID)
	var named: String = screen.get_chosen().item.get_display_name()
	_click(screen, MarketPainter.ACTION.get_center())
	assert_str(screen.get_message()).is_equal("Click again to pay 1,200 coin for %s." % named)
	# A click anywhere else between the two disarms it, and takes back the words that armed it.
	_click(screen, Vector2(300.0, 300.0))
	assert_str(screen.get_message()).is_equal("")
	_click(screen, MarketPainter.ACTION.get_center())
	assert_str(screen.get_message()).is_equal("Click again to pay 1,200 coin for %s." % named)
	_click(screen, MarketPainter.ACTION.get_center())
	assert_str(screen.get_message()).is_equal(MarketApi.CLOSED)
	# So does turning the page.
	_click(screen, MarketPainter.ACTION.get_center())
	screen.set_tab(NightMarketScreen.Tab.MINE)
	assert_str(screen.get_message()).is_equal("")


func test_the_bid_starts_at_the_least_and_steps_but_never_below_it() -> void:
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	var found: Array[MarketListing] = _listings(
		{"format": "auction", "startBid": 100, "highBid": 100, "bids": 1, "leastBid": 105},
		["price"]
	)
	screen.show_listings(found)
	screen.choose(found[0])
	assert_int(screen.get_bid()).is_equal(105)
	_click(screen, _end_of(NightMarketScreen.BID_FIELD, true))
	assert_int(screen.get_bid()).is_equal(115)
	_click(screen, _end_of(NightMarketScreen.BID_FIELD, false))
	_click(screen, _end_of(NightMarketScreen.BID_FIELD, false))
	assert_int(screen.get_bid()).is_equal(105)
	# Typed too low, and raised to the least when typing stops.
	_click(screen, NightMarketScreen.BID_FIELD.get_center())
	_type(screen, "5")
	_key(screen, KEY_ENTER)
	assert_int(screen.get_bid()).is_equal(105)
	_click(screen, NightMarketScreen.BID_BUTTON.get_center())
	assert_str(screen.get_message()).contains("Click again to bid 105")
	_click(screen, NightMarketScreen.BID_BUTTON.get_center())
	assert_str(screen.get_message()).is_equal(MarketApi.CLOSED)


func test_the_stash_lists_the_rarest_first_and_a_click_chooses_what_to_sell() -> void:
	var plain: ItemInstance = _sword(ItemRarity.Tier.COMMON)
	var rare: ItemInstance = _sword(ItemRarity.Tier.RARE)
	Profile.data.stash.place_auto(plain)
	Profile.data.stash.place_auto(rare)
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	screen.set_tab(NightMarketScreen.Tab.SELL)
	_click(screen, Vector2(100.0, MarketSellPage.ROWS_AT + 10.0))
	assert_object(screen.get_sell_page().get_form().item).is_same(rare)


func test_the_sell_form_is_set_from_its_chips_and_fields() -> void:
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	screen.set_tab(NightMarketScreen.Tab.SELL)
	var sword: ItemInstance = _sword()
	screen.get_sell_page().choose(sword)
	_click(screen, MarketSellPage.FORMAT_CHIPS[1].get_center())
	assert_bool(screen.get_sell_page().get_form().auction).is_true()
	_click(screen, MarketSellPage.FIELDS[0].get_center())
	_type(screen, "250")
	_key(screen, KEY_ENTER)
	assert_int(screen.get_sell_page().get_form().start_bid).is_equal(250)
	_click(screen, _end_of(MarketSellPage.FIELDS[1], true))
	assert_int(screen.get_sell_page().get_form().buy_now).is_equal(260)
	_click(screen, MarketSellPage.LASTS[2].get_center())
	(
		assert_dict(screen.get_sell_page().get_form().to_payload())
		. is_equal(
			{
				"item": sword.item_id,
				"format": "auction",
				"hours": 72,
				"start_bid": 250,
				"buy_now": 260,
			}
		)
	)
	_click(screen, MarketPainter.ACTION.get_center())
	assert_str(screen.get_message()).is_equal(MarketApi.CLOSED)


func test_a_bound_item_is_refused_before_the_vault_is_asked() -> void:
	var screen: NightMarketScreen = _screen()
	await get_tree().process_frame
	screen.set_tab(NightMarketScreen.Tab.SELL)
	screen.get_sell_page().choose(_sword(ItemRarity.Tier.RARE, true))
	_click(screen, MarketPainter.ACTION.get_center())
	assert_str(screen.get_message()).is_equal(MarketListing.REFUSALS["bound"])
