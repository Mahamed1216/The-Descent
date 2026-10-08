extends GdUnitTestSuite
## A build for players (decision 0061): it finds its server in the address it was built with, names
## its build in every request, and says plainly when the server will not serve it.


func after_test() -> void:
	ProjectSettings.set_setting(GameApi.URL_SETTING, null)
	GameApi.outdated_minimum = ""
	GameApi.outdated_download = ""


func test_with_no_address_anywhere_the_game_plays_offline() -> void:
	assert_str(OS.get_environment("DESCENT_API_URL")).is_empty()
	assert_str(GameApi.configured_url()).is_empty()


func test_a_build_finds_its_server_in_the_address_it_was_built_with() -> void:
	# As override.cfg beside an exported game sets it.
	ProjectSettings.set_setting(GameApi.URL_SETTING, " https://beta.example.com/ ")
	assert_str(GameApi.configured_url()).is_equal("https://beta.example.com")


func test_an_instance_server_never_signs_in_as_a_player() -> void:
	# The launcher hands it the service's address for its reports, and its own credential.
	ProjectSettings.set_setting(GameApi.URL_SETTING, "https://beta.example.com")
	OS.set_environment(GameApi.INSTANCE_TOKEN_VARIABLE, "an-instance-credential")
	var url: String = GameApi.configured_url()
	OS.unset_environment(GameApi.INSTANCE_TOKEN_VARIABLE)
	assert_str(url).is_empty()
	assert_str(GameApi.configured_url()).is_equal("https://beta.example.com")


func test_every_request_names_this_build() -> void:
	var headers: PackedStringArray = GameApi.headers_for()
	assert_array(Array(headers)).contains(["X-Descent-Build: %s" % GameVersion.BUILD])


func test_the_build_is_the_projects_and_a_build_number() -> void:
	assert_str(str(ProjectSettings.get_setting("application/config/version"))).is_equal(
		GameVersion.BUILD
	)
	(
		assert_bool(
			RegEx.create_from_string("^[0-9]+\\.[0-9]+\\.[0-9]+$").search(GameVersion.BUILD) != null
		)
		. is_true()
	)


func test_a_refusal_as_outdated_is_remembered_and_said_once() -> void:
	var said: Array = []
	var hear: Callable = func(minimum: String, download: String) -> void:
		said.append([minimum, download])
	GameApi.outdated.connect(hear)
	GameApi.note_outdated("0.2.0", "https://descent.example/download")
	GameApi.note_outdated("0.2.0", "https://descent.example/download")
	GameApi.outdated.disconnect(hear)
	assert_str(GameApi.outdated_minimum).is_equal("0.2.0")
	assert_str(GameApi.outdated_download).is_equal("https://descent.example/download")
	assert_int(said.size()).is_equal(1)


func test_only_an_https_download_address_is_shown() -> void:
	GameApi.note_outdated("0.3.0", "javascript:alert(1)")
	assert_str(GameApi.outdated_download).is_empty()
	GameApi.outdated_minimum = ""
	GameApi.note_outdated("", "")
	assert_str(GameApi.outdated_minimum).is_equal("a newer build")


func test_the_camp_says_why_an_outdated_build_cannot_go_down() -> void:
	GameApi.note_outdated("0.2.0", "")
	assert_str(HubScreen._why_not("client_outdated")).contains("0.2.0")
