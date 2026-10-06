extends GdUnitTestSuite
## What the Night Market sends the server and makes of its answers (decision 0043), without a
## server: the query string, the refusals in words, and listings read from the server's rows.

const MARKET_SOURCE: String = "res://../services/game-api/src/market/market.ts"
const RULES_SOURCE: String = "res://../services/game-api/src/market/rules.ts"


func test_sends_only_the_filters_the_server_knows_and_escapes_them() -> void:
	assert_str(MarketApi.query_of({})).is_equal("")
	var query: String = MarketApi.query_of(
		{"sort": "ending", "q": "bone saw's", "limit": 40, "offset": 0, "seller": "someone"}
	)
	assert_str(query).is_equal("?q=bone%20saw%27s&sort=ending&limit=40&offset=0")


func test_tells_a_refusal_in_words() -> void:
	var refused: GameApi.Response = GameApi.Response.new()
	refused.status = 409
	refused.body = {"error": "store_goods"}
	assert_str(MarketApi.words_for(refused)).is_equal(MarketListing.REFUSALS["store_goods"])
	refused.body = {"error": "something_new"}
	assert_str(MarketApi.words_for(refused)).is_equal("The market would not take that.")
	assert_str(MarketApi.words_for(GameApi.Response.new())).contains("Could not reach")


## Read from the service's own list, so a refusal added there without words here fails.
func test_every_refusal_the_server_makes_has_words() -> void:
	var source: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path(MARKET_SOURCE)
	)
	assert_str(source).is_not_empty()
	var block: String = source.get_slice("export type MarketRefusal =", 1).get_slice(";", 0)
	var codes: Array[RegExMatch] = RegEx.create_from_string("'([a-z_]+)'").search_all(block)
	assert_int(codes.size()).is_greater(10)
	for code in codes:
		(
			assert_bool(MarketListing.REFUSALS.has(code.get_string(1)))
			. override_failure_message("no words for %s" % code.get_string(1))
			. is_true()
		)


## The numbers the game shows a seller are the service's own, read from its rules, so the fee or
## a limit changed there without here fails.
func test_the_numbers_the_game_shows_are_the_services_own() -> void:
	var rules: String = FileAccess.get_file_as_string(ProjectSettings.globalize_path(RULES_SOURCE))
	assert_str(rules).is_not_empty()
	assert_int(_number_in(rules, "FEE_BASIS_POINTS")).is_equal(MarketListing.FEE_BASIS_POINTS)
	assert_int(_number_in(rules, "LEAST_PRICE")).is_equal(MarketSellForm.LEAST_PRICE)
	assert_int(_number_in(rules, "MOST_PRICE")).is_equal(MarketSellForm.MOST_PRICE)
	assert_int(_number_in(rules, "MOST_OPEN_LISTINGS")).is_equal(MarketListing.MOST_OPEN_LISTINGS)
	var durations: RegExMatch = (
		RegEx.create_from_string("export const DURATIONS[^=]*= \\[([0-9, ]+)\\]").search(rules)
	)
	assert_object(durations).is_not_null()
	var hours: Array[int] = []
	for part in durations.get_string(1).split(","):
		hours.append(part.strip_edges().to_int())
	assert_array(hours).is_equal(MarketListing.DURATIONS)


## The whole number a constant of the service's rules is set to, its underscores and its bigint
## mark taken off.
static func _number_in(source: String, name: String) -> int:
	var found: RegExMatch = (
		RegEx.create_from_string("export const %s(?::[^=]+)? = ([0-9_]+)n?;" % name).search(source)
	)
	return -1 if found == null else found.get_string(1).replace("_", "").to_int()


func test_reads_listings_and_leaves_out_an_item_it_does_not_know() -> void:
	var rows: Array = [
		{
			"id": "a",
			"format": "fixed",
			"price": 5,
			"item": {"id": "i1", "definition": "iron_sword"}
		},
		{"id": "b", "format": "fixed", "price": 5, "item": {"id": "i2", "definition": "no_such"}},
		"not a row",
	]
	var found: Array[MarketListing] = MarketApi.listings_from(rows)
	assert_int(found.size()).is_equal(1)
	assert_str(found[0].id).is_equal("a")
	assert_array(MarketApi.listings_from(null)).is_empty()
