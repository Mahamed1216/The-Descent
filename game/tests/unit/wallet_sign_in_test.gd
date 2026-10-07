extends GdUnitTestSuite
## A wallet sign-in from the game's side (decision 0047), driven by answers given here rather
## than a server's: what the game shows at each step, that nothing is signed in until the player
## confirms the wallet, and that every way a sign-in ends tells the player something.

const STARTED: Dictionary = {
	"device_code": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
	"user_code": "BCDF-GHJK",
	"verification_uri": "http://127.0.0.1:8080/connect",
	"verification_uri_complete": "http://127.0.0.1:8080/connect?code=BCDF-GHJK",
	"expires_in": 600,
	"interval": 3,
}
const WALLET: String = "0x1234567890abcdef1234567890abcdef12345678"


func _waiting(link: bool = false) -> WalletSignIn:
	var sign_in: WalletSignIn = WalletSignIn.new()
	assert_bool(sign_in.take_started(201, STARTED, link)).is_true()
	return sign_in


func test_a_started_sign_in_shows_its_code_and_waits() -> void:
	var sign_in: WalletSignIn = _waiting()
	assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.WAITING)
	assert_str(sign_in.user_code).is_equal("BCDF-GHJK")
	assert_str(sign_in.page_url).is_equal("http://127.0.0.1:8080/connect?code=BCDF-GHJK")
	assert_bool(sign_in.linking).is_false()


func test_it_waits_while_nobody_has_signed_and_slows_down_when_told() -> void:
	var sign_in: WalletSignIn = _waiting()
	sign_in.take_poll(200, {"status": "pending"})
	assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.WAITING)
	sign_in.take_poll(200, {"status": "slow_down"})
	assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.WAITING)
	assert_float(sign_in.get("_interval")).is_equal(3.0 + WalletSignIn.SLOWER_SECONDS)
	# An answer that never arrived is a reason to ask again, not to give up.
	sign_in.take_poll(0, {})
	assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.WAITING)


func test_a_signed_wallet_is_shown_for_the_player_to_confirm() -> void:
	var sign_in: WalletSignIn = _waiting(true)
	sign_in.take_poll(200, {"status": "approved", "address": WALLET, "linking": true})
	assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.CONFIRM)
	assert_str(sign_in.address).is_equal(WALLET)
	assert_bool(sign_in.linking).is_true()
	assert_dict(sign_in.session).is_empty()


func test_a_finished_sign_in_carries_its_session_and_a_link_does_not() -> void:
	var sign_in: WalletSignIn = _waiting()
	sign_in.take_poll(200, {"status": "approved", "address": WALLET, "linking": false})
	var session: Dictionary = {
		"account_id": "11111111-2222-3333-4444-555555555555",
		"wallet_address": WALLET,
		"linked": false,
		"refresh_token": "r",
		"access_token": "a",
		"expires_in": 900,
	}
	assert_bool(sign_in.take_finish(200, session)).is_true()
	assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.DONE)
	assert_dict(sign_in.session).is_equal(session)
	assert_str(sign_in.words).contains("0x1234...5678")

	var link: WalletSignIn = _waiting(true)
	link.take_poll(200, {"status": "approved", "address": WALLET, "linking": true})
	assert_bool(link.take_finish(200, {"wallet_address": WALLET, "linked": true})).is_true()
	assert_dict(link.session).is_empty()
	assert_str(link.words).starts_with("Linked")


func test_every_ending_tells_the_player_something() -> void:
	for ending: String in ["expired", "refused", "finished"]:
		var sign_in: WalletSignIn = _waiting()
		sign_in.take_poll(200, {"status": ending})
		assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.FAILED)
		assert_str(sign_in.words).is_equal(str(WalletSignIn.WORDS[ending]))
	for refusal: String in ["wallet_taken", "account_has_wallet", "account_suspended"]:
		var sign_in: WalletSignIn = _waiting(true)
		sign_in.take_poll(200, {"status": "approved", "address": WALLET, "linking": true})
		assert_bool(sign_in.take_finish(409, {"error": refusal})).is_false()
		assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.FAILED)
		assert_str(sign_in.words).is_equal(str(WalletSignIn.WORDS[refusal]))


func test_a_vault_that_never_answered_is_not_a_refusal() -> void:
	var sign_in: WalletSignIn = WalletSignIn.new()
	assert_bool(sign_in.take_started(0, {}, false)).is_false()
	assert_str(sign_in.words).is_equal(str(WalletSignIn.WORDS["unreachable"]))


func test_the_words_cover_every_refusal_the_server_ends_a_sign_in_with() -> void:
	# The server's codes for what ends a sign-in from the game's side, which the game must
	# never show as "something went wrong".
	for code: String in [
		"expired",
		"refused",
		"already_finished",
		"not_approved",
		"wallet_taken",
		"account_has_wallet",
		"account_suspended",
		"no_such_sign_in",
	]:
		assert_bool(WalletSignIn.WORDS.has(code)).override_failure_message(code).is_true()


func test_a_wallet_is_shortened_to_tell_one_from_another() -> void:
	assert_str(WalletSignIn.short_address(WALLET)).is_equal("0x1234...5678")
	assert_str(WalletSignIn.short_address("0x12")).is_equal("0x12")


func test_turning_a_wallet_away_ends_the_sign_in_and_forgets_its_code() -> void:
	var sign_in: WalletSignIn = _waiting()
	sign_in.take_poll(200, {"status": "approved", "address": WALLET, "linking": false})
	await sign_in.decline()
	assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.IDLE)
	assert_str(str(sign_in.get("_device_code"))).is_empty()
	assert_bool(await sign_in.confirm()).is_false()
