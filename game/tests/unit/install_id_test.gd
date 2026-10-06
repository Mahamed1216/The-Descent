extends GdUnitTestSuite
## The id one install of the game keeps and sends (decision 0044): random rather than read from the
## machine, kept across runs of the game, the same for every account signed in from it, and on
## every request. The server hashes it and refuses a trade between two accounts that share it.

var _kept: String = ""


func before_test() -> void:
	_kept = GameApi.install_id()


func after_test() -> void:
	GameApi.use_install_id(_kept)


func test_is_32_lowercase_hex_digits_and_stays_the_same() -> void:
	var first: String = GameApi.install_id()
	assert_int(first.length()).is_equal(32)
	assert_object(RegEx.create_from_string("^[0-9a-f]{32}$").search(first)).is_not_null()
	assert_str(GameApi.install_id()).is_equal(first)


func test_is_kept_where_the_next_run_of_the_game_finds_it() -> void:
	var kept: ConfigFile = ConfigFile.new()
	assert_int(kept.load(GameApi.INSTALL_PATH)).is_equal(OK)
	assert_str(str(kept.get_value("install", "id", ""))).is_equal(GameApi.install_id())


func test_goes_with_every_request() -> void:
	var headers: PackedStringArray = GameApi.headers_for()
	assert_bool(headers.has("X-Install-Id: %s" % GameApi.install_id())).is_true()
	var keyed: PackedStringArray = GameApi.headers_for("00000000-0000-4000-8000-000000000000")
	assert_bool(keyed.has("Idempotency-Key: 00000000-0000-4000-8000-000000000000")).is_true()
	assert_bool(keyed.has("X-Install-Id: %s" % GameApi.install_id())).is_true()


func test_a_tool_may_act_as_another_install_but_only_a_real_one() -> void:
	GameApi.use_install_id("ab".repeat(16))
	assert_str(GameApi.install_id()).is_equal("ab".repeat(16))
	GameApi.use_install_id("not an install id")
	assert_str(GameApi.install_id()).is_equal("ab".repeat(16))
	GameApi.use_install_id("AB".repeat(16))
	assert_str(GameApi.install_id()).is_equal("ab".repeat(16))
