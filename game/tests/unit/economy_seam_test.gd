extends GdUnitTestSuite
## The seam between the game and whoever decides what it owns.
##
## Three things have to hold for the client to be safe to point at a server:
##
## 1. a request that is already answered does not make anybody wait for it,
##    which is what keeps the offline game instant;
## 2. the client never sends a price, and cannot be made to;
## 3. with no server configured, nothing here reaches the network at all -
##    `CLAUDE.md` requires the whole slice to be testable without one, and this
##    suite is the proof it still is.


func _api() -> Node:
	# The house pattern for a fake: the real object with its enabled flag off,
	# as `SceneRouter.enabled = false` does. No mocking library, here or
	# anywhere else in this repository.
	var api: Node = auto_free(load("res://src/autoload/game_api.gd").new())
	api.enabled = false
	return api


func test_an_answered_request_does_not_wait() -> void:
	# The case that breaks a naive implementation: the local provider answers
	# before the caller has awaited anything, so awaiting the signal would wait
	# for an emission that has already been and gone.
	var answer: EconomyResult = EconomyResult.new(EconomyResult.Reason.OK, 40)
	var request: EconomyRequest = EconomyRequest.answered(answer)

	assert_bool(request.is_settled()).is_true()
	assert_object(await request.settled()).is_same(answer)


func test_a_request_answered_later_delivers_the_answer() -> void:
	var request: EconomyRequest = EconomyRequest.new()
	assert_bool(request.is_settled()).is_false()

	request.complete.call_deferred(EconomyResult.new(EconomyResult.Reason.OK, 7))
	var result: EconomyResult = await request.settled()

	assert_int(result.balance).is_equal(7)


func test_a_request_keeps_its_first_answer() -> void:
	# A second answer to a spend is a second opinion on whether a player was
	# charged, which is not a thing that should exist.
	var request: EconomyRequest = EconomyRequest.new()
	request.complete(EconomyResult.new(EconomyResult.Reason.OK, 10))
	request.complete(EconomyResult.new(EconomyResult.Reason.INSUFFICIENT_FUNDS, 0))

	var result: EconomyResult = await request.settled()
	assert_int(result.balance).is_equal(10)
	assert_bool(result.is_ok()).is_true()


func test_the_local_provider_answers_in_the_same_frame() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.credit(100)
	var economy: LocalEconomyProvider = LocalEconomyProvider.new(profile)

	var request: EconomyRequest = economy.spend(40, &"repair", "mend:1")
	(
		assert_bool(request.is_settled())
		. override_failure_message("an offline purchase now takes a frame to happen")
		. is_true()
	)


func test_a_remote_provider_with_no_server_refuses_rather_than_pretending() -> void:
	# The failure that would matter most: a provider that cannot reach anything
	# and reports success would let a client believe it had bought something.
	var economy: RemoteEconomyProvider = RemoteEconomyProvider.new(_api())
	economy.target_item_id = "abc"

	var result: EconomyResult = await economy.spend(40, &"repair", "k").settled()
	assert_bool(result.is_ok()).is_false()
	assert_int(result.reason).is_equal(EconomyResult.Reason.NO_PROVIDER)


func test_a_remote_provider_refuses_a_spend_it_has_no_sink_for() -> void:
	# The client names an act and never a price. An act the server has no
	# endpoint for is refused rather than guessed at.
	var economy: RemoteEconomyProvider = RemoteEconomyProvider.new(_api())
	economy.target_item_id = "abc"

	var result: EconomyResult = await economy.spend(40, &"something_else", "k").settled()
	assert_bool(result.is_ok()).is_false()


func test_the_server_has_no_way_to_pay_a_player() -> void:
	# Decision 0013 removed the faucet: with a hard capped supply that nobody
	# mints, currency reaches a player through a contract, a bounty or another
	# player, never through the client asking for it.
	var economy: RemoteEconomyProvider = RemoteEconomyProvider.new(_api())
	var result: EconomyResult = await economy.credit(500, &"reward", "k").settled()

	assert_bool(result.is_ok()).is_false()
	assert_int(result.reason).is_equal(EconomyResult.Reason.REFUSED)


func test_every_sink_the_game_spends_on_has_a_server_endpoint() -> void:
	# The list that goes stale silently. A reason id the game uses and the
	# server has no sink for is a purchase that fails only once somebody is
	# signed in, which is the worst moment to find out.
	for reason: StringName in [
		&"repair", &"insurance", &"light_upgrade", &"surgery", &"organ_removal"
	]:
		(
			assert_bool(RemoteEconomyProvider.SINKS.has(reason))
			. override_failure_message("no server sink for %s" % reason)
			. is_true()
		)


func test_the_api_reaches_nothing_when_no_server_is_configured() -> void:
	# The rule the whole Godot suite rests on. Every test in this repository
	# runs in this state.
	var api: Node = _api()
	assert_bool(api.is_signed_in()).is_false()

	var response: GameApi.Response = await api.get_json("/v1/economy/balance")
	assert_int(response.status).is_equal(0)
	assert_bool(response.is_ok()).is_false()


func test_a_request_that_never_arrived_is_not_a_refusal() -> void:
	# A status of zero means nothing was decided. Reading it as "no" would tell
	# a player they cannot afford something when nobody ever looked.
	var response: GameApi.Response = GameApi.Response.new()
	assert_bool(response.was_unreachable()).is_true()
	assert_str(response.error_code()).is_empty()


func test_every_idempotency_key_is_different() -> void:
	# The bug this replaces: keys built from Object.get_instance_id(), which
	# Godot recycles, so a new item could inherit a freed one's id and have a
	# legitimate purchase refused as already applied.
	var seen: Dictionary = {}
	for _attempt in 200:
		var key: String = GameApi.new_key()
		assert_bool(seen.has(key)).override_failure_message("a key repeated").is_false()
		seen[key] = true


func test_the_session_provider_is_offline_until_something_signs_in() -> void:
	# Offline is the default, deliberately. Turning the server on is an act.
	assert_bool(Economy.is_authoritative()).is_false()
	assert_object(Economy.provider()).is_not_null()


func test_the_session_provider_follows_the_profile_that_is_loaded() -> void:
	# Loading a save replaces the PlayerProfile object, and a provider still
	# holding the old one reports the balance of a game nobody is playing.
	var before: EconomyProvider = Economy.provider()
	assert_int(before.get_balance()).is_equal(Profile.data.balance)

	var replacement: PlayerProfile = PlayerProfile.new()
	replacement.credit(4321)
	var original: PlayerProfile = Profile.data
	Profile.data = replacement

	assert_int(Economy.provider().get_balance()).is_equal(4321)
	Profile.data = original
