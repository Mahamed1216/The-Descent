extends GdUnitTestSuite
## The beta's door as the player meets it (decision 0064): the terms, then an invite code, then
## telemetry, each asked once; "not now" answers nothing; and the camp says why it cannot go down.

const PANEL_SCRIPT: String = "res://src/scenes/ui/first_run_panel.gd"

## What a closed beta's server says of an account that has done nothing yet.
const NEW_ACCOUNT: Dictionary = {
	"invite_only": true,
	"invited": false,
	"terms_needed": true,
	"terms_version": "2026-10-08-draft",
	"minimum_age": 18,
	"terms_url": "https://beta.example.com/terms",
	"privacy_url": "https://beta.example.com/privacy",
}


func after_test() -> void:
	Telemetry.available = false
	Settings.change(GameSettings.new())


func _panel() -> FirstRunPanel:
	var panel: FirstRunPanel = auto_free(load(PANEL_SCRIPT).new())
	add_child(panel)
	return panel


func test_what_the_server_says_is_needed_is_read_as_the_door() -> void:
	assert_array(Array(Online.door_needs(NEW_ACCOUNT))).contains_exactly(["terms", "invite"])
	var accepted: Dictionary = NEW_ACCOUNT.duplicate()
	accepted["terms_needed"] = false
	assert_array(Array(Online.door_needs(accepted))).contains_exactly(["invite"])
	accepted["invited"] = true
	assert_array(Array(Online.door_needs(accepted))).is_empty()
	# An open door, or a server that could not be asked, needs nothing.
	var open: Dictionary = {"invite_only": false, "invited": false, "terms_needed": false}
	assert_array(Array(Online.door_needs(open))).is_empty()
	assert_array(Array(Online.door_needs({}))).is_empty()


func test_the_terms_come_first_then_the_code_then_telemetry() -> void:
	Telemetry.available = true
	var panel: FirstRunPanel = _panel()
	assert_bool(FirstRunPanel.needed(NEW_ACCOUNT)).is_true()
	panel.open(NEW_ACCOUNT)
	assert_bool(panel.visible).is_true()
	assert_int(panel.get_step()).is_equal(FirstRunPanel.Step.TERMS)
	assert_str(str(panel.choices()[0])).is_equal("I'M 18+, ACCEPT")


func test_the_age_is_the_servers() -> void:
	var older: Dictionary = NEW_ACCOUNT.duplicate()
	older["minimum_age"] = 21
	var panel: FirstRunPanel = _panel()
	panel.open(older)
	assert_str(str(panel.choices()[0])).is_equal("I'M 21+, ACCEPT")


func test_not_now_answers_nothing_and_closes() -> void:
	var panel: FirstRunPanel = _panel()
	panel.open(NEW_ACCOUNT)
	panel.choose(panel.choices().size() - 1)
	assert_bool(panel.visible).is_false()
	assert_bool(FirstRunPanel.needed(NEW_ACCOUNT)).is_true()


func test_the_code_box_shows_only_when_a_code_is_asked() -> void:
	var accepted: Dictionary = NEW_ACCOUNT.duplicate()
	accepted["terms_needed"] = false
	var panel: FirstRunPanel = _panel()
	var box: LineEdit = panel.get_node("Code")
	panel.open(NEW_ACCOUNT)
	assert_bool(box.visible).is_false()
	panel.close()
	panel.open(accepted)
	assert_int(panel.get_step()).is_equal(FirstRunPanel.Step.INVITE)
	assert_bool(box.visible).is_true()
	panel.type_code("7kq2 m9px 4trb hw8c")
	assert_str(panel.get_code()).is_equal("7kq2 m9px 4trb hw8c")
	panel.close()
	assert_bool(box.visible).is_false()


func test_offline_the_door_never_opens() -> void:
	# With no server there is no door: nothing is asked, and the game plays offline.
	assert_bool(GameApi.enabled).is_false()
	assert_bool(FirstRunPanel.needed({})).is_false()
	var panel: FirstRunPanel = _panel()
	panel.open({})
	assert_bool(panel.visible).is_false()


func test_a_refusal_is_said_in_words() -> void:
	assert_str(FirstRunPanel._say_refusal("invalid_code")).contains("not accepted")
	assert_str(FirstRunPanel._say_refusal("unreachable")).contains("did not answer")


func test_the_camp_says_why_the_door_stands_in_the_way() -> void:
	assert_str(HubScreen._why_not("terms_needed")).contains("terms")
	assert_str(HubScreen._why_not("not_invited")).contains("invite code")
	assert_str(HubScreen._why_not("account_suspended")).contains("suspended")
