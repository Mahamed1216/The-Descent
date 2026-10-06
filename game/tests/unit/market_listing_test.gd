extends GdUnitTestSuite
## A Night Market listing as the game reads and says it (decision 0043): the server's answer
## made into a listing, what the viewer may do with it, how it stands, and the item's history.
## The server decides every trade; these only check the game shows it faithfully.

const NOW: String = "2026-10-05T12:00:00"


func _now() -> int:
	return int(Time.get_unix_time_from_datetime_string(NOW))


func _sword() -> ItemInstance:
	return Online.item_from_server(
		{"id": "a1", "definition": "iron_sword", "rarity": 3}, Profile.get_catalogue()
	)


## A fixed listing a day and two and a half hours from its end, with [param overrides] over it
## and the keys in [param dropped] left out, as the server leaves out what is null.
func _row(overrides: Dictionary = {}, dropped: Array = []) -> Dictionary:
	var row: Dictionary = {
		"id": "11111111-1111-1111-1111-111111111111",
		"format": "fixed",
		"status": "open",
		"price": 1200,
		"bids": 0,
		"createdAt": "2026-10-05T10:00:00.000Z",
		"endsAt": "2026-10-06T14:30:00.000Z",
		"mine": false,
		"winning": false,
		"bought": false,
	}
	row.merge(overrides, true)
	for key: Variant in dropped:
		row.erase(key)
	return row


func test_reads_a_fixed_listing() -> void:
	var listing: MarketListing = MarketListing.from_server(_row(), _sword())
	assert_bool(listing.is_auction()).is_false()
	assert_bool(listing.is_open()).is_true()
	assert_int(listing.asking()).is_equal(1200)
	assert_int(listing.seconds_left(_now())).is_equal(26 * 3600 + 30 * 60)
	assert_str(listing.standing(_now())).is_equal("1d 2h left")
	assert_str(String(listing.item.definition.id)).is_equal("iron_sword")
	assert_bool(listing.can_buy_now()).is_true()
	assert_bool(listing.can_bid()).is_false()
	assert_bool(listing.can_withdraw()).is_false()


func test_reads_an_auction_with_its_bids() -> void:
	var listing: MarketListing = (
		MarketListing
		. from_server(
			_row(
				{
					"format": "auction",
					"price": 900,
					"startBid": 100,
					"highBid": 340,
					"bids": 3,
					"leastBid": 357,
					"winning": true,
				}
			),
			_sword()
		)
	)
	assert_bool(listing.is_auction()).is_true()
	assert_int(listing.asking()).is_equal(340)
	assert_int(listing.least_bid).is_equal(357)
	assert_bool(listing.can_bid()).is_true()
	assert_bool(listing.can_buy_now()).is_true()
	assert_str(listing.standing(_now())).is_equal("winning, 1d 2h left")


func test_an_auction_nobody_bid_on_asks_its_opening_bid() -> void:
	var listing: MarketListing = MarketListing.from_server(
		_row({"format": "auction", "startBid": 100, "leastBid": 100}, ["price"]), _sword()
	)
	assert_int(listing.asking()).is_equal(100)
	assert_bool(listing.can_buy_now()).is_false()
	assert_bool(listing.can_bid()).is_true()


func test_the_viewer_neither_buys_nor_bids_on_their_own_listing() -> void:
	var listing: MarketListing = MarketListing.from_server(
		_row({"format": "auction", "startBid": 100, "mine": true}), _sword()
	)
	assert_bool(listing.can_buy_now()).is_false()
	assert_bool(listing.can_bid()).is_false()
	assert_bool(listing.can_withdraw()).is_true()
	listing.bids = 1
	assert_bool(listing.can_withdraw()).is_false()


func test_a_seller_sees_the_highest_bid_on_their_auction() -> void:
	var listing: MarketListing = MarketListing.from_server(
		_row({"format": "auction", "startBid": 300, "highBid": 420, "bids": 2, "mine": true}),
		_sword()
	)
	assert_str(listing.standing(_now())).is_equal("bid 420, 1d 2h left")
	listing.bids = 0
	assert_str(listing.standing(_now())).is_equal("1d 2h left")


func test_says_how_a_listing_ended_for_the_viewer() -> void:
	var sold: MarketListing = MarketListing.from_server(
		_row({"status": "sold", "salePrice": 1200, "mine": true}), _sword()
	)
	assert_str(sold.standing(_now())).is_equal("sold for 1,200")
	assert_bool(sold.can_buy_now()).is_false()
	sold.mine = false
	sold.bought = true
	assert_str(sold.standing(_now())).is_equal("bought")
	var won: MarketListing = MarketListing.from_server(
		_row({"format": "auction", "status": "sold", "bought": true}), _sword()
	)
	assert_str(won.standing(_now())).is_equal("won")
	var expired: MarketListing = MarketListing.from_server(
		_row({"status": "expired", "mine": true}), _sword()
	)
	assert_str(expired.standing(_now())).is_equal("did not sell")
	expired.mine = false
	assert_str(expired.standing(_now())).is_equal("ended")
	var outbid: MarketListing = MarketListing.from_server(
		_row({"format": "auction", "startBid": 100, "myBid": 200}), _sword()
	)
	assert_str(outbid.standing(_now())).is_equal("outbid, 1d 2h left")
	var unbid: MarketListing = MarketListing.from_server(_row({"myBid": null}), _sword())
	assert_int(unbid.my_bid).is_equal(0)


func test_spans_and_amounts_read_short() -> void:
	assert_str(MarketListing.span_text(0)).is_equal("ended")
	assert_str(MarketListing.span_text(30)).is_equal("<1m")
	assert_str(MarketListing.span_text(12 * 60)).is_equal("12m")
	assert_str(MarketListing.span_text(5 * 3600 + 12 * 60)).is_equal("5h 12m")
	assert_str(MarketListing.span_text(2 * 86400 + 4 * 3600 + 59)).is_equal("2d 4h")
	assert_str(MarketListing.amount_text(7)).is_equal("7")
	assert_str(MarketListing.amount_text(1200)).is_equal("1,200")
	assert_str(MarketListing.amount_text(10_000_000)).is_equal("10,000,000")
	assert_str(MarketListing.amount_text(-4500)).is_equal("-4,500")


func test_a_sale_pays_its_price_less_five_percent_exactly() -> void:
	assert_str(MarketListing.proceeds_text(1000)).is_equal("950")
	assert_str(MarketListing.proceeds_text(10)).is_equal("9.5")
	assert_str(MarketListing.proceeds_text(7)).is_equal("6.65")
	assert_str(MarketListing.proceeds_text(1)).is_equal("0.95")
	assert_str(MarketListing.proceeds_text(12_345)).is_equal("11,727.75")
	assert_str(MarketListing.proceeds_text(10_000_000)).is_equal("9,500,000")


func test_a_price_steps_by_a_tenth_of_its_leading_place() -> void:
	assert_int(MarketListing.price_step(40)).is_equal(1)
	assert_int(MarketListing.price_step(400)).is_equal(10)
	assert_int(MarketListing.price_step(4_000)).is_equal(100)
	assert_int(MarketListing.step_up(99)).is_equal(100)
	assert_int(MarketListing.step_up(100)).is_equal(110)
	assert_int(MarketListing.step_down(1_000)).is_equal(990)
	assert_int(MarketListing.step_down(100)).is_equal(99)


func test_tells_an_items_history_without_naming_anyone() -> void:
	var history: Dictionary = {
		"origin": {"kind": "found", "depth": 7, "serial": 3, "at": "2026-10-01T00:00:00.000Z"},
		"events":
		[
			{"kind": "listed", "at": "2026-10-03T12:00:00.000Z", "price": 900},
			{"kind": "sold", "at": "2026-10-04T12:00:00.000Z", "price": 900},
			{"kind": "voided", "at": "2026-10-05T09:00:00.000Z"},
			{"kind": "listed", "at": "2026-10-05T11:30:00.000Z", "price": 1200},
		],
	}
	var listing: MarketListing = MarketListing.from_server(_row({"history": history}), _sword())
	(
		assert_array(Array(listing.history_lines(null, _now())))
		. is_equal(
			[
				"Found on floor 7, copy 3",
				"Listed at 900, 2d ago",
				"Sold for 900, 1d ago",
				"A sale called off, 3h ago",
				"Listed at 1,200, just now",
			]
		)
	)


func test_names_the_recipe_a_crafted_item_was_made_from() -> void:
	var library: RecipeLibrary = Profile.get_catalogue().library
	var crafted: MarketListing = MarketListing.from_server(
		_row(
			{"history": {"origin": {"kind": "crafted", "recipe": "field_dressing"}, "events": []}}
		),
		_sword()
	)
	assert_str(crafted.history_lines(library, _now())[0]).is_equal(
		"Made at the crucible from %s" % library.find_recipe(&"field_dressing").title
	)
	var other: MarketListing = MarketListing.from_server(
		_row({"history": {"origin": {"kind": "other"}, "events": []}}), _sword()
	)
	assert_str(other.history_lines(library, _now())[0]).is_equal("Where it came from is not known")
