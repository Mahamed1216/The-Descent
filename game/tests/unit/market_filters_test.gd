extends GdUnitTestSuite
## The Night Market's filters (decision 0043): each chip going round its list, the pages, the
## search taking only what a name can hold, and what the server is asked for.


func test_asks_for_everything_ending_soonest_at_first() -> void:
	var filters: MarketFilters = MarketFilters.new()
	assert_dict(filters.to_query()).is_equal({"sort": "ending", "limit": 40, "offset": 0})
	assert_str(filters.label_of(MarketFilters.Filter.KIND)).is_equal("all kinds")
	assert_str(filters.label_of(MarketFilters.Filter.FORMAT)).is_equal("any sale")
	assert_str(filters.label_of(MarketFilters.Filter.RARITY)).is_equal("any rarity")
	assert_str(filters.label_of(MarketFilters.Filter.SORT)).is_equal("ending")


func test_each_chip_goes_round_its_list_both_ways() -> void:
	var filters: MarketFilters = MarketFilters.new()
	filters.cycle(MarketFilters.Filter.KIND, 1)
	assert_str(filters.label_of(MarketFilters.Filter.KIND)).is_equal("weapons")
	filters.cycle(MarketFilters.Filter.KIND, -2)
	assert_str(filters.label_of(MarketFilters.Filter.KIND)).is_equal("draughts")
	filters.cycle(MarketFilters.Filter.RARITY, 2)
	assert_str(filters.label_of(MarketFilters.Filter.RARITY)).is_equal("Rare+")
	filters.cycle(MarketFilters.Filter.FORMAT, 2)
	filters.cycle(MarketFilters.Filter.SORT, 3)
	(
		assert_dict(filters.to_query())
		. is_equal(
			{
				"sort": "price_high",
				"limit": 40,
				"offset": 0,
				"kind": "draught",
				"format": "auction",
				"rarity_min": ItemRarity.Tier.RARE,
			}
		)
	)


func test_a_change_goes_back_to_the_first_page() -> void:
	var filters: MarketFilters = MarketFilters.new()
	assert_bool(filters.turn_page(-1)).is_false()
	assert_bool(filters.turn_page(2)).is_true()
	assert_int(int(filters.to_query()["offset"])).is_equal(80)
	filters.cycle(MarketFilters.Filter.SORT, 1)
	assert_int(filters.page).is_equal(0)
	for turn in 100:
		filters.turn_page(1)
	assert_int(filters.page).is_equal(MarketFilters.LAST_PAGE)
	assert_int(int(filters.to_query()["offset"])).is_less_equal(1000)


func test_the_search_takes_only_what_a_name_can_hold() -> void:
	var filters: MarketFilters = MarketFilters.new()
	for letter in "Bone Saw":
		filters.type_letter(letter)
	assert_bool(filters.type_letter("$")).is_false()
	assert_bool(filters.type_letter("&")).is_false()
	assert_str(filters.search).is_equal("Bone Saw")
	filters.erase_letter()
	assert_str(str(filters.to_query()["q"])).is_equal("Bone Sa")
	for letter in "x".repeat(40):
		filters.type_letter(letter)
	assert_int(filters.search.length()).is_equal(MarketFilters.MOST_SEARCH)
	filters.search = "   "
	assert_bool(filters.to_query().has("q")).is_false()
