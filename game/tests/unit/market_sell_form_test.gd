extends GdUnitTestSuite
## The Night Market's sell form (decision 0043): the terms a seller sets, what is wrong with
## them, what a sale would pay, and what the server is asked for. The server checks the terms
## again and charges the fee; the form only helps a seller ask for something it will take.

const ITEM_ID: String = "22222222-2222-2222-2222-222222222222"


func _sword(bound: bool = false) -> ItemInstance:
	return Online.item_from_server(
		{"id": ITEM_ID, "definition": "iron_sword", "rarity": 3, "bound": bound},
		Profile.get_catalogue()
	)


func test_asks_for_a_fixed_price() -> void:
	var form: MarketSellForm = MarketSellForm.new()
	assert_str(form.refusal()).is_equal("Choose something from the stash to sell.")
	form.item = _sword()
	form.price = 1200
	assert_str(form.refusal()).is_equal("")
	assert_dict(form.to_payload()).is_equal(
		{"item": ITEM_ID, "format": "fixed", "hours": 48, "price": 1200}
	)
	assert_str(form.proceeds_words()).contains("pays you 1,140")
	assert_str(form.proceeds_words()).contains("half burnt, half to the treasury")


func test_asks_for_an_auction_with_or_without_buy_now() -> void:
	var form: MarketSellForm = MarketSellForm.new()
	form.item = _sword()
	form.auction = true
	form.start_bid = 250
	form.hours = 72
	assert_dict(form.to_payload()).is_equal(
		{"item": ITEM_ID, "format": "auction", "hours": 72, "start_bid": 250}
	)
	form.buy_now = 900
	assert_dict(form.to_payload()).is_equal(
		{"item": ITEM_ID, "format": "auction", "hours": 72, "start_bid": 250, "buy_now": 900}
	)
	assert_str(form.proceeds_words()).contains("opening bid, it pays you 237.5")


func test_says_what_is_wrong_with_the_terms() -> void:
	var form: MarketSellForm = MarketSellForm.new()
	form.item = _sword(true)
	assert_str(form.refusal()).is_equal(MarketListing.REFUSALS["bound"])
	form.item = _sword()
	form.price = 0
	assert_str(form.refusal()).is_equal("A price is from 1 to 10,000,000.")
	form.price = 100
	form.auction = true
	form.start_bid = 300
	form.buy_now = 300
	assert_str(form.refusal()).contains("Buy now must be more")
	form.buy_now = 0
	assert_str(form.refusal()).is_equal("")
	form.hours = 12
	assert_str(form.refusal()).is_equal(MarketListing.REFUSALS["bad_duration"])


func test_buy_now_steps_up_from_none_past_the_opening_bid_and_back() -> void:
	var form: MarketSellForm = MarketSellForm.new()
	form.auction = true
	form.start_bid = 250
	form.step(MarketSellForm.Field.BUY_NOW, true)
	assert_int(form.buy_now).is_equal(260)
	form.step(MarketSellForm.Field.BUY_NOW, true)
	assert_int(form.buy_now).is_equal(270)
	form.step(MarketSellForm.Field.BUY_NOW, false)
	form.step(MarketSellForm.Field.BUY_NOW, false)
	assert_int(form.buy_now).is_equal(0)


func test_a_price_never_steps_below_one_nor_types_past_the_most() -> void:
	var form: MarketSellForm = MarketSellForm.new()
	form.price = 1
	form.step(MarketSellForm.Field.PRICE, false)
	assert_int(form.price).is_equal(1)
	form.type_digit(MarketSellForm.Field.PRICE, 7, true)
	form.type_digit(MarketSellForm.Field.PRICE, 5, false)
	assert_int(form.price).is_equal(75)
	form.erase_digit(MarketSellForm.Field.PRICE)
	assert_int(form.price).is_equal(7)
	form.price = 9_999_999
	form.type_digit(MarketSellForm.Field.PRICE, 9, false)
	assert_int(form.price).is_equal(9_999_999)
	form.price = 1_000_000
	form.type_digit(MarketSellForm.Field.PRICE, 0, false)
	assert_int(form.price).is_equal(MarketSellForm.MOST_PRICE)
