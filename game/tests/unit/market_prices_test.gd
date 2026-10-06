extends GdUnitTestSuite
## A kind of item's price history at the Night Market, as the game reads and says it (decision
## 0044): how many sold, the median and the span, the latest sales oldest first for the chart, and
## how an asking price compares. The server works it out; these check the game tells it straight.


func _row(overrides: Dictionary = {}) -> Dictionary:
	var row: Dictionary = {
		"definition": "iron_sword",
		"rarity": 3,
		"days": 30,
		"sold": 3,
		"median": 200,
		"low": 100,
		"high": 600,
		"recent":
		[
			{"price": 200, "at": "2026-10-05T12:00:00.000Z"},
			{"price": 600, "at": "2026-10-04T12:00:00.000Z"},
			{"price": 100, "at": "2026-10-03T12:00:00.000Z"},
		],
	}
	row.merge(overrides, true)
	return row


func test_reads_a_kinds_sales() -> void:
	var prices: MarketPrices = MarketPrices.from_server(_row())
	assert_str(String(prices.definition)).is_equal("iron_sword")
	assert_int(prices.rarity).is_equal(3)
	assert_bool(prices.is_empty()).is_false()
	assert_str(prices.summary()).is_equal("3 sold, median 200")
	assert_str(prices.range_text()).is_equal("100 to 600")
	assert_array(prices.oldest_first()).is_equal([100, 600, 200])
	assert_int(int(prices.recent[0]["at"])).is_equal(
		int(Time.get_unix_time_from_datetime_string("2026-10-05T12:00:00"))
	)


func test_says_when_nothing_sold() -> void:
	var prices: MarketPrices = MarketPrices.from_server(
		{"definition": "antidote", "rarity": 1, "days": 30, "sold": 0, "recent": []}
	)
	assert_bool(prices.is_empty()).is_true()
	assert_str(prices.summary()).is_equal("none sold")
	assert_str(prices.range_text()).is_equal("")
	assert_str(prices.compare(500)).is_equal("")
	assert_array(prices.oldest_first()).is_empty()


func test_says_one_price_once() -> void:
	var prices: MarketPrices = MarketPrices.from_server(
		_row({"sold": 2, "median": 1200, "low": 1200, "high": 1200})
	)
	assert_str(prices.range_text()).is_equal("all at 1,200")


func test_compares_an_asking_price_with_the_median() -> void:
	var prices: MarketPrices = MarketPrices.from_server(_row({"median": 1000}))
	assert_str(prices.compare(1000)).is_equal("about the median")
	assert_str(prices.compare(1040)).is_equal("about the median")
	assert_str(prices.compare(880)).is_equal("12% below")
	assert_str(prices.compare(1400)).is_equal("40% above")
	assert_str(prices.compare(3000)).is_equal("3x the median")
	assert_str(prices.compare(2500)).is_equal("2.5x the median")
	assert_str(prices.compare(0)).is_equal("")


func test_a_listing_carries_its_kinds_prices_when_asked_for_alone() -> void:
	var item: ItemInstance = Online.item_from_server(
		{"id": "a1", "definition": "iron_sword", "rarity": 3}, Profile.get_catalogue()
	)
	var listing: MarketListing = MarketListing.from_server(
		{"id": "l1", "format": "fixed", "price": 150, "prices": _row()}, item
	)
	assert_object(listing.prices).is_not_null()
	assert_str(listing.prices.compare(listing.asking())).is_equal("25% below")
	var bare: MarketListing = MarketListing.from_server(
		{"id": "l2", "format": "fixed", "price": 150}, item
	)
	assert_object(bare.prices).is_null()
