extends GdUnitTestSuite
## One withdrawal from the game's side (decision 0051), driven by answers given here rather than
## a server's: two clicks before anything is asked, an amount checked against the vault's limits,
## and every way a withdrawal ends telling the player something.

const ONE: String = "000000000000000000"
const ASKED: Dictionary = {
	"id": "dc7b27a4-c09a-4029-8504-a8dd4a32958d",
	"status": "awaiting_signature",
	"user_code": "BCDF-GHJK",
	"verification_uri_complete": "http://127.0.0.1:8080/withdraw?code=BCDF-GHJK",
}


## A flow over a book that holds 48,500 and has withdrawn 60,000 of today's 100,000.
func _flow() -> VaultFlow:
	var book: VaultBook = VaultBook.new()
	book.take_balance(200, {"balance": "48500" + ONE, "entry": {}})
	(
		book
		. take_withdrawals(
			200,
			{
				"withdrawals": [],
				"rules": {"per_withdrawal": "100000", "per_day": "100000"},
				"withdrawn_today": "60000" + ONE,
				"available": true,
			}
		)
	)
	return VaultFlow.new(book)


func _type(flow: VaultFlow, digits: String) -> void:
	for digit in digits:
		flow.type_digit(digit)


func test_an_amount_is_typed_a_digit_at_a_time() -> void:
	var flow: VaultFlow = _flow()
	flow.type_digit("5")
	assert_str(flow.amount).is_empty()
	flow.begin()
	assert_int(flow.stage).is_equal(VaultFlow.Stage.CHOOSING)
	_type(flow, "0100x0")
	assert_str(flow.amount).is_equal("1000")
	flow.erase()
	assert_str(flow.amount).is_equal("100")
	_type(flow, "99999999999")
	assert_int(flow.amount.length()).is_equal(VaultFlow.MOST_DIGITS)


func test_the_most_it_may_is_one_click() -> void:
	var flow: VaultFlow = _flow()
	flow.begin()
	flow.choose_most()
	assert_str(flow.amount).is_equal("40000")


func test_an_amount_past_a_limit_is_refused_before_anything_is_asked() -> void:
	var flow: VaultFlow = _flow()
	flow.begin()
	flow.review()
	assert_int(flow.stage).is_equal(VaultFlow.Stage.CHOOSING)
	assert_str(flow.words).contains("Type how many")
	_type(flow, "48501")
	assert_str(flow.amount_problem()).contains("48,500 in the game")
	flow.amount = "45000"
	assert_str(flow.amount_problem()).contains("40,000 is left of today's 100,000")
	flow.amount = "40000"
	assert_str(flow.amount_problem()).is_empty()


func test_two_clicks_come_before_the_server_is_asked() -> void:
	var flow: VaultFlow = _flow()
	flow.begin()
	_type(flow, "1000")
	flow.review()
	assert_int(flow.stage).is_equal(VaultFlow.Stage.CONFIRMING)
	# One key for this withdrawal, shaped as the server's routes take it.
	var key: String = str(flow.get("_key"))
	assert_bool(RegEx.create_from_string("^[0-9a-f-]{36}$").search(key) != null).is_true()
	flow.back_out()
	assert_int(flow.stage).is_equal(VaultFlow.Stage.NONE)


func test_an_asked_withdrawal_waits_for_the_wallet_to_sign() -> void:
	var flow: VaultFlow = _flow()
	assert_bool(flow.take_asked(201, ASKED)).is_true()
	assert_int(flow.stage).is_equal(VaultFlow.Stage.SIGNING)
	assert_str(flow.user_code).is_equal("BCDF-GHJK")
	assert_str(flow.page_url).is_equal("http://127.0.0.1:8080/withdraw?code=BCDF-GHJK")
	flow.take_followed(200, {"status": "awaiting_signature"})
	assert_int(flow.stage).is_equal(VaultFlow.Stage.SIGNING)
	# An answer that never arrived is a reason to ask again, not to give up.
	flow.take_followed(0, {})
	assert_int(flow.stage).is_equal(VaultFlow.Stage.SIGNING)


func test_a_refused_withdrawal_says_why() -> void:
	var flow: VaultFlow = _flow()
	assert_bool(flow.take_asked(409, {"error": "over_daily_limit"})).is_false()
	assert_int(flow.stage).is_equal(VaultFlow.Stage.FAILED)
	assert_str(flow.words).contains("limit for today")
	assert_bool(flow.take_asked(503, {"error": "withdrawals_paused"})).is_false()
	assert_str(flow.words).contains("paused")
	assert_bool(flow.take_asked(0, {})).is_false()
	assert_str(flow.words).contains("did not answer")


func test_it_follows_a_withdrawal_until_it_arrives() -> void:
	var flow: VaultFlow = _flow()
	flow.take_asked(201, ASKED)
	flow.take_followed(200, {"status": "review", "explorer_url": null})
	assert_int(flow.stage).is_equal(VaultFlow.Stage.FOLLOWING)
	assert_str(flow.words).contains("A person looks")
	flow.take_followed(200, {"status": "approved"})
	assert_str(flow.words).contains("on its way")
	var link: String = "https://explorer.example/tx/0x58ef"
	flow.take_followed(200, {"status": "sent", "explorer_url": link})
	assert_str(flow.words).contains("final")
	assert_str(flow.transaction_url).is_equal(link)
	flow.take_followed(200, {"status": "finished", "explorer_url": link})
	assert_int(flow.stage).is_equal(VaultFlow.Stage.DONE)
	assert_str(flow.words).contains("Arrived")


func test_a_withdrawal_turned_down_or_never_signed_says_so() -> void:
	var flow: VaultFlow = _flow()
	flow.take_asked(201, ASKED)
	flow.take_followed(200, {"status": "cancelled"})
	assert_int(flow.stage).is_equal(VaultFlow.Stage.FAILED)
	assert_str(flow.words).contains("coin is back")

	flow = _flow()
	flow.take_asked(201, ASKED)
	flow.take_followed(200, {"status": "expired"})
	assert_str(flow.words).contains("ten minutes")
	flow.stop_following()
	assert_int(flow.stage).is_equal(VaultFlow.Stage.NONE)
