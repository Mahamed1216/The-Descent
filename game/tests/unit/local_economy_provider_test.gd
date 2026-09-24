extends GdUnitTestSuite
## The local mock economy: what it refuses, what it records, and the one rule
## everything else rests on - that the balance always matches the history.
##
## Phase 8's acceptance is that the vertical slice is fully playable without a
## wallet or network. Nothing here touches either, and nothing here holds a key
## or a secret: it is a number in a save file with an audit trail attached.


func _provider(opening: int = 0) -> LocalEconomyProvider:
	var profile: PlayerProfile = PlayerProfile.new()
	if opening > 0:
		profile.credit(opening)
		profile.opening_balance = opening
	return LocalEconomyProvider.new(profile)


## Spends and waits, which is the shape every caller has from Phase 9d: the
## provider hands back a request and the caller awaits its answer. This one is
## answered before it returns, so nothing actually suspends.
func _spend(
	economy: EconomyProvider, amount: int, reason: StringName, key: String
) -> EconomyResult:
	return await economy.spend(amount, reason, key).settled()


func _pay(economy: EconomyProvider, amount: int, reason: StringName, key: String) -> EconomyResult:
	return await economy.credit(amount, reason, key).settled()


func _settlement() -> RunSettlement.Result:
	return RunSettlement.Result.new()


func test_a_fresh_economy_is_empty_and_consistent() -> void:
	var economy: LocalEconomyProvider = _provider()
	assert_int(economy.get_balance()).is_equal(0)
	assert_bool(economy.get_ledger().is_empty()).is_true()
	assert_bool(economy.is_consistent()).is_true()


func test_spending_more_than_you_have_is_refused_and_records_nothing() -> void:
	var economy: LocalEconomyProvider = _provider(10)
	var result: EconomyResult = await _spend(economy, 50, &"repair", "mend:1")

	assert_int(result.reason).is_equal(EconomyResult.Reason.INSUFFICIENT_FUNDS)
	assert_int(economy.get_balance()).is_equal(10)
	assert_bool(economy.get_ledger().is_empty()).is_true()
	assert_bool(economy.is_consistent()).is_true()


func test_a_successful_spend_returns_a_transaction_id() -> void:
	var economy: LocalEconomyProvider = _provider(100)
	var result: EconomyResult = await _spend(economy, 40, &"repair", "mend:1")

	assert_bool(result.is_ok()).is_true()
	assert_int(result.balance).is_equal(60)
	assert_str(result.transaction_id).is_not_empty()
	assert_str(result.transaction_id).is_equal(economy.get_ledger().last().transaction_id)


func test_asking_twice_settles_once_and_says_so_with_the_same_id() -> void:
	# The duplicate request rule. A retry gets the original answer rather than
	# only a refusal, which is what lets a caller tell "already done" from
	# "never happened".
	var economy: LocalEconomyProvider = _provider(100)
	var first: EconomyResult = await _spend(economy, 40, &"repair", "mend:1")
	var second: EconomyResult = await _spend(economy, 40, &"repair", "mend:1")

	assert_bool(second.was_duplicate()).is_true()
	assert_str(second.transaction_id).is_equal(first.transaction_id)
	assert_int(economy.get_balance()).is_equal(60)
	assert_int(economy.get_ledger().size()).is_equal(1)


func test_a_duplicate_credit_pays_once() -> void:
	# The dangerous direction: a repeated credit is currency created from
	# nothing, which is the failure the roadmap's duplicate request tests exist
	# to catch.
	var economy: LocalEconomyProvider = _provider()
	await _pay(economy, 500, &"extraction", "run:abc")
	await _pay(economy, 500, &"extraction", "run:abc")

	assert_int(economy.get_balance()).is_equal(500)
	assert_int(economy.get_ledger().size()).is_equal(1)
	assert_bool(economy.is_consistent()).is_true()


func test_has_applied_answers_from_the_ledger() -> void:
	var economy: LocalEconomyProvider = _provider(100)
	assert_bool(economy.has_applied("mend:1")).is_false()
	await _spend(economy, 40, &"repair", "mend:1")
	assert_bool(economy.has_applied("mend:1")).is_true()


func test_a_key_spent_before_a_save_is_still_spent_after_loading_it() -> void:
	# The gap this closed. Idempotency used to live in a dictionary in memory,
	# so quitting cleared every key and every purchase could be made again.
	var profile: PlayerProfile = PlayerProfile.new()
	profile.credit(100)
	profile.opening_balance = 100
	var economy: LocalEconomyProvider = LocalEconomyProvider.new(profile)
	await _spend(economy, 40, &"repair", "mend:1")

	var reloaded: PlayerProfile = PlayerProfile.new()
	reloaded.from_dictionary(profile.to_dictionary(), Profile.get_catalogue())
	var after: LocalEconomyProvider = LocalEconomyProvider.new(reloaded)

	assert_int(after.get_balance()).is_equal(60)
	assert_bool(after.has_applied("mend:1")).is_true()
	assert_bool((await _spend(after, 40, &"repair", "mend:1")).was_duplicate()).is_true()
	assert_int(after.get_balance()).is_equal(60)
	assert_bool(after.is_consistent()).is_true()


func test_settling_a_run_moves_no_currency_at_all() -> void:
	# Extraction used to be the largest source of currency in the game, and
	# decision 0013 removed it: a hard capped supply cannot fund a faucet. A
	# settlement now touches items and nothing else, so the ledger stays empty.
	var profile: PlayerProfile = PlayerProfile.new()
	var economy: LocalEconomyProvider = LocalEconomyProvider.new(profile)
	profile.settle("run-1", _settlement())

	assert_int(economy.get_balance()).is_equal(0)
	assert_bool(economy.get_ledger().is_empty()).is_true()
	assert_bool(economy.is_consistent()).is_true()


func test_the_books_balance_across_a_session_of_play() -> void:
	# The property the ledger exists for, exercised the way the game exercises
	# it: arrive with currency, spend, retry, settle a run, and check the
	# history still explains the number. A bounty is what a credit will be once
	# contracts exist; a settled run contributes nothing either way.
	var profile: PlayerProfile = PlayerProfile.new()
	var economy: LocalEconomyProvider = LocalEconomyProvider.new(profile)

	await _pay(economy, 700, &"bounty", "bounty:1")
	await _spend(economy, 120, &"repair", "mend:1")
	await _spend(economy, 120, &"repair", "mend:1")
	await _spend(economy, 60, &"insurance", "insure:9")
	profile.settle("run-2", _settlement())
	await _spend(economy, 9_999, &"surgery", "surgery:1")

	assert_int(economy.get_balance()).is_equal(520)
	assert_int(economy.get_ledger().size()).is_equal(3)
	assert_bool(economy.get_ledger().is_gapless()).is_true()
	(
		assert_bool(economy.is_consistent())
		. override_failure_message("currency moved without being written down")
		. is_true()
	)


func test_an_economy_with_no_profile_behind_it_refuses_everything() -> void:
	var economy: LocalEconomyProvider = LocalEconomyProvider.new(null)
	assert_int((await _spend(economy, 10, &"repair", "a")).reason).is_equal(
		EconomyResult.Reason.NO_PROVIDER
	)
	assert_int((await _pay(economy, 10, &"reward", "b")).reason).is_equal(
		EconomyResult.Reason.NO_PROVIDER
	)
	assert_int(economy.get_balance()).is_equal(0)
	assert_object(economy.get_ledger()).is_not_null()
	assert_bool(economy.is_consistent()).is_true()


func test_a_worthless_amount_is_refused_before_anything_moves() -> void:
	var economy: LocalEconomyProvider = _provider(100)
	assert_int((await _spend(economy, 0, &"repair", "a")).reason).is_equal(
		EconomyResult.Reason.INVALID_AMOUNT
	)
	assert_int((await _pay(economy, -5, &"reward", "b")).reason).is_equal(
		EconomyResult.Reason.INVALID_AMOUNT
	)
	assert_bool(economy.get_ledger().is_empty()).is_true()
	assert_int(economy.get_balance()).is_equal(100)


func test_the_bare_interface_is_safe_to_call_and_does_nothing() -> void:
	# Gameplay code holds an EconomyProvider, not a LocalEconomyProvider, so the
	# base class has to be harmless rather than abstract.
	var provider: EconomyProvider = EconomyProvider.new()
	assert_int(provider.get_balance()).is_equal(0)
	assert_bool(provider.has_applied("anything")).is_false()
	assert_bool(provider.get_ledger().is_empty()).is_true()
	assert_bool(provider.is_consistent()).is_true()
	assert_int((await _spend(provider, 10, &"x", "k")).reason).is_equal(
		EconomyResult.Reason.NO_PROVIDER
	)
