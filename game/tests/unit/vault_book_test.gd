extends GdUnitTestSuite
## What the vault page shows (decision 0051), from answers given here rather than a server's:
## the server's word taken as it is, and what may be withdrawn worked out from it.

const ONE: String = "000000000000000000"
const WALLET: String = "0x70997970c51812dc3a010c7d01b50e0d17dc79c8"
const VAULT: String = "0xefc1ab2475acb7e60499efb171d173be19928a05"


func after_test() -> void:
	GameApi.set_session("", "")
	GameApi.enabled = false


func _online() -> void:
	GameApi.enabled = true
	GameApi.set_session("test", "3f2a9c1e-0000-4000-8000-000000000000")


## A book filled as the server would fill it for a linked player with 48,500 in the game.
func _book() -> VaultBook:
	var book: VaultBook = VaultBook.new()
	book.take_chain(200, {"vault": VAULT, "explorer": "https://explorer.example", "decimals": 18})
	book.take_account(200, {"wallet_address": WALLET, "username": "Wanderer"})
	(
		book
		. take_balance(
			200,
			{
				"balance": "48500" + ONE,
				"entry": {"allowed": false, "held": "60000" + ONE, "required": "50000" + ONE},
			}
		)
	)
	book.take_deposits(200, {"deposits": [{"amount": "50000" + ONE}]})
	(
		book
		. take_withdrawals(
			200,
			{
				"withdrawals": [{"amount": "1000" + ONE, "status": "finished"}],
				"rules": {"per_withdrawal": "100000", "per_day": "100000"},
				"withdrawn_today": "60000" + ONE,
				"hold_until": null,
				"available": true,
			}
		)
	)
	return book


func test_it_takes_the_servers_word_as_it_is() -> void:
	var book: VaultBook = _book()
	assert_str(book.vault).is_equal(VAULT)
	assert_str(book.explorer).is_equal("https://explorer.example")
	assert_str(book.wallet).is_equal(WALLET)
	assert_str(book.username).is_equal("Wanderer")
	assert_str(book.balance).is_equal("48500" + ONE)
	assert_str(book.held).is_equal("60000" + ONE)
	assert_str(book.required).is_equal("50000" + ONE)
	assert_int(book.deposits.size()).is_equal(1)
	assert_int(book.withdrawals.size()).is_equal(1)
	assert_int(book.per_withdrawal).is_equal(100_000)
	assert_bool(book.available).is_true()
	# An account with no name yet shows none.
	book.take_account(200, {"wallet_address": WALLET, "username": null})
	assert_str(book.username).is_empty()


func test_an_answer_that_is_not_an_answer_changes_nothing() -> void:
	var book: VaultBook = _book()
	book.take_balance(0, {})
	book.take_chain(500, {"vault": null})
	book.take_withdrawals(401, {"available": false})
	assert_str(book.balance).is_equal("48500" + ONE)
	assert_str(book.vault).is_equal(VAULT)
	assert_bool(book.available).is_true()


func test_the_most_it_may_withdraw_is_held_to_whats_left_of_today() -> void:
	var book: VaultBook = _book()
	assert_int(book.left_today()).is_equal(40_000)
	assert_int(book.most_allowed()).is_equal(40_000)
	book.take_balance(200, {"balance": "12000" + ONE, "entry": {}})
	assert_int(book.most_allowed()).is_equal(12_000)


func test_it_says_how_much_may_be_deposited_and_still_keep_the_entry() -> void:
	var book: VaultBook = _book()
	assert_int(book.spare_to_deposit()).is_equal(10_000)
	book.take_balance(
		200, {"balance": "0", "entry": {"held": "11500" + ONE, "required": "50000" + ONE}}
	)
	assert_int(book.spare_to_deposit()).is_equal(0)


func test_it_says_why_a_withdrawal_cannot_begin() -> void:
	var book: VaultBook = _book()
	assert_str(book.withdraw_problem()).contains("online")
	_online()
	assert_str(book.withdraw_problem()).is_empty()

	book.available = false
	assert_str(book.withdraw_problem()).contains("not open just now")
	book.available = true
	book.hold_until = "2026-10-10T14:00:00.000Z"
	assert_str(book.withdraw_problem()).contains("2026-10-10 14:00")
	book.hold_until = ""
	book.wallet = ""
	assert_str(book.withdraw_problem()).contains("Link a wallet")
	book.wallet = WALLET
	book.withdrawn_today = "100000" + ONE
	assert_str(book.withdraw_problem()).contains("nothing this account may withdraw")


func test_every_answer_it_takes_is_drawn() -> void:
	var book: VaultBook = VaultBook.new()
	var heard: Array[int] = [0]
	book.changed.connect(func() -> void: heard[0] += 1)
	book.take_chain(200, {"vault": VAULT})
	book.take_account(200, {"wallet_address": WALLET})
	book.take_balance(200, {"balance": "1" + ONE, "entry": {}})
	book.take_deposits(200, {"deposits": []})
	book.take_withdrawals(200, {"withdrawals": [], "rules": {}})
	assert_int(heard[0]).is_equal(5)
