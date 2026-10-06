extends Node
## Captures the Night Market screen as images (decision 0043): closed, what is for sale with a
## fixed listing and then an auction chosen, the sell page at a price and at auction, and the
## player's own page. There is no server here, so the listings are made up and shown as the
## server would send them; every trade would stop at the closed sign.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_market.tscn -- --output-dir=<folder>

const SCENE: String = "res://src/scenes/ui/night_market_screen.tscn"
const SETTLE_FRAMES: int = 10
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)
const HOUR: int = 3600

var _output_dir: String = "user://market_captures"
var _screen: NightMarketScreen = null
var _made: int = 0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	Profile.reset()
	Profile.data.balance = 12500
	for id: StringName in [&"iron_sword", &"knight_helm", &"eye_of_cthulhu", &"rattler_skull"]:
		Profile.data.stash.place_auto(_item(id, ItemRarity.Tier.RARE))
	Profile.data.stash.place_auto(_item(&"bone_dagger", ItemRarity.Tier.EPIC))
	Profile.data.stash.place_auto(_item(&"book_field_dressing", ItemRarity.Tier.COMMON))
	var bound: ItemInstance = _item(&"grave_shield", ItemRarity.Tier.LEGENDARY)
	bound.bound = true
	Profile.data.stash.place_auto(bound)
	await _capture("01_closed")

	var found: Array[MarketListing] = _for_sale()
	_screen.show_listings(found)
	_screen.choose(found[0])
	await _capture("02_for_sale_fixed")

	_screen.choose(found[1])
	_screen.call(&"_click", NightMarketScreen.BID_BUTTON.get_center(), 1)
	await _capture("03_auction_armed")

	_screen.set_tab(NightMarketScreen.Tab.SELL)
	var page: MarketSellPage = _screen.get_sell_page()
	page.choose(_find(&"bone_dagger"))
	page.get_form().price = 1850
	await _capture("04_sell_fixed")

	page.get_form().auction = true
	page.get_form().start_bid = 400
	page.get_form().buy_now = 2500
	page.get_form().hours = 72
	# What the server would have said of the dagger's kind and of others for sale, as if online.
	page.trading = true
	page.set(&"_alike_known", true)
	page.set(
		&"_prices",
		MarketPrices.from_server(
			_sales(&"bone_dagger", ItemRarity.Tier.EPIC, [520, 610, 450, 700, 580, 640])
		)
	)
	await _capture("05_sell_auction")
	page.trading = false

	_screen.set_tab(NightMarketScreen.Tab.MINE)
	_screen.call(&"_mine_rows_from", _mine())
	_screen.choose(found[1])
	await _capture("06_mine")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


func _item(id: StringName, rarity: int) -> ItemInstance:
	var definition: ItemDefinition = Profile.get_catalogue().find_definition(id)
	var item: ItemInstance = ItemFactory.roll(
		definition, rarity, 6, [], null, DeterministicRng.new(_made + 1)
	)
	_made += 1
	return item


func _find(id: StringName) -> ItemInstance:
	for placement in Profile.data.stash.get_placements():
		if placement.item.definition.id == id:
			return placement.item
	return null


## An ISO time [param hours] from now, as the server writes one.
## A kind's price history as the server would tell it, from [param prices], oldest first, one a
## day up to today.
static func _sales(definition: StringName, rarity: int, prices: Array) -> Dictionary:
	var sorted: Array = prices.duplicate()
	sorted.sort()
	var recent: Array = []
	for index in range(prices.size() - 1, -1, -1):
		recent.append({"price": prices[index], "at": _at(-24.0 * float(prices.size() - index))})
	return {
		"definition": String(definition),
		"rarity": rarity,
		"days": 30,
		"sold": prices.size(),
		"median": sorted[sorted.size() / 2],
		"low": sorted[0],
		"high": sorted[sorted.size() - 1],
		"recent": recent,
	}


static func _at(hours: float) -> String:
	var at: int = int(Time.get_unix_time_from_system()) + int(hours * HOUR)
	return Time.get_datetime_string_from_unix_time(at) + ".000Z"


func _listing(id: StringName, rarity: int, row: Dictionary) -> MarketListing:
	var full: Dictionary = {
		"id": "%08d-0000-0000-0000-000000000000" % (_made + 1),
		"format": "fixed",
		"status": "open",
		"bids": 0,
		"endsAt": _at(30.0),
	}
	full.merge(row, true)
	return MarketListing.from_server(full, _item(id, rarity))


func _for_sale() -> Array[MarketListing]:
	var history: Dictionary = {
		"origin": {"kind": "found", "depth": 9, "at": _at(-90.0)},
		"events":
		[
			{"kind": "listed", "at": _at(-60.0), "price": 900},
			{"kind": "sold", "at": _at(-40.0), "price": 900},
			{"kind": "listed", "at": _at(-0.2), "price": 1200},
		],
	}
	var crafted: Dictionary = {
		"origin": {"kind": "crafted", "recipe": "field_dressing", "serial": 14},
		"events": [{"kind": "listed", "at": _at(-3.0), "price": 340}],
	}
	var cuirass_sales: Dictionary = _sales(
		&"knight_cuirass",
		ItemRarity.Tier.EPIC,
		[1100, 1350, 980, 1500, 1250, 1400, 1150, 1600, 1300]
	)
	var lantern_sales: Dictionary = _sales(
		&"bone_lantern", ItemRarity.Tier.LEGENDARY, [7200, 8800, 6900, 9400, 8100]
	)
	var found: Array[MarketListing] = [
		_listing(
			&"knight_cuirass",
			ItemRarity.Tier.EPIC,
			{"price": 1200, "history": history, "prices": cuirass_sales}
		),
		_listing(
			&"bone_lantern",
			ItemRarity.Tier.LEGENDARY,
			{
				"format": "auction",
				"price": 9000,
				"startBid": 2000,
				"highBid": 3400,
				"bids": 4,
				"leastBid": 3570,
				"myBid": 3200,
				"endsAt": _at(2.4),
				"history": crafted,
				"prices": lantern_sales,
			}
		),
		_listing(&"iron_sword", ItemRarity.Tier.RARE, {"price": 260, "endsAt": _at(50.0)}),
		_listing(
			&"crown_tower_shield",
			ItemRarity.Tier.MYTHIC,
			{"format": "auction", "startBid": 25000, "leastBid": 25000, "endsAt": _at(70.0)}
		),
		_listing(&"oracle_brain", ItemRarity.Tier.RELIC, {"price": 1500000, "endsAt": _at(12.0)}),
		_listing(&"greater_healing_draught", ItemRarity.Tier.COMMON, {"price": 45}),
		_listing(&"book_bitter_remedy", ItemRarity.Tier.COMMON, {"price": 700, "endsAt": _at(0.3)}),
		_listing(&"hulk_jawbone", ItemRarity.Tier.COMMON, {"price": 3, "endsAt": _at(0.005)}),
	]
	return found


func _mine() -> Dictionary:
	var selling: Array[MarketListing] = [
		_listing(&"knight_greaves", ItemRarity.Tier.RARE, {"price": 640, "mine": true}),
		_listing(
			&"miasma_censer",
			ItemRarity.Tier.EPIC,
			{"format": "auction", "startBid": 300, "highBid": 420, "bids": 2, "mine": true}
		),
		_listing(
			&"rusted_axe",
			ItemRarity.Tier.UNCOMMON,
			{"status": "sold", "salePrice": 180, "price": 180, "mine": true, "closedAt": _at(-5.0)}
		),
		_listing(
			&"antidote", ItemRarity.Tier.COMMON, {"status": "expired", "price": 90, "mine": true}
		),
	]
	var bidding: Array[MarketListing] = [
		_listing(
			&"spider_spine",
			ItemRarity.Tier.LEGENDARY,
			{"format": "auction", "startBid": 900, "highBid": 1400, "bids": 3, "winning": true}
		),
		_listing(
			&"bone_lantern",
			ItemRarity.Tier.LEGENDARY,
			{"format": "auction", "startBid": 2000, "highBid": 3400, "bids": 4, "myBid": 3200}
		),
	]
	return {
		"collect":
		[
			{"item": _item(&"pallid_seal", ItemRarity.Tier.RELIC), "reason": "won"},
			{"item": _item(&"iron_hammer", ItemRarity.Tier.RARE), "reason": "returned"},
		],
		"selling": selling,
		"bidding": bidding,
	}


func _capture(label: String) -> void:
	if _screen == null:
		_screen = load(SCENE).instantiate()
		add_child(_screen)
	_screen.queue_redraw()
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
