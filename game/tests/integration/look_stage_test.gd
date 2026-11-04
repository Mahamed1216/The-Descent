extends GdUnitTestSuite
## Dressing a character before it is made (decision 0072): the rows change the look the body is
## drawn in, and looks are kept by name in the profile offline, five at most, worn and forgotten.

var _stage: LookStage = null


func before_test() -> void:
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	_stage = auto_free(LookStage.new())
	add_child(_stage)
	_stage.open(ClassRoster.shipped().find(&"mystic"))


func after_test() -> void:
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _body_colour(part: StringName) -> Color:
	var view: CharacterView = _stage.get_view()
	for node in view.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.skin != null:
			return mesh.get_instance_shader_parameter(StringName("look_%s" % part))
	return Color.MAGENTA


func test_it_opens_on_the_class_s_body_in_its_own_colours() -> void:
	assert_str(String(_stage.get_view().get_id())).is_equal("mystic_delver")
	assert_bool(_stage.get_look().is_own()).is_true()
	assert_int(_stage.get_row()).is_equal(LookStage.Row.CLOTH)


func test_a_row_changes_its_part_and_the_body_wears_it() -> void:
	_stage.change(1)
	_stage.step_row(3)
	_stage.change(2)
	assert_int(_stage.get_look().cloth).is_equal(1)
	assert_int(_stage.get_look().skin).is_equal(2)
	# The preview wears it on the next frame drawn.
	await get_tree().process_frame
	assert_object(_body_colour(&"cloth")).is_equal(CharacterLook.CLOTH[0])
	assert_object(_body_colour(&"skin")).is_equal(CharacterLook.SKIN[1])
	assert_float(_body_colour(&"metal").a).is_equal(0.0)


func test_a_look_is_kept_by_name_and_worn_again() -> void:
	_stage.change(3)
	await _stage.save_as("  Woad   Robe ")
	assert_int(Profile.data.looks.size()).is_equal(1)
	assert_int(Profile.data.looks.find("Woad Robe").cloth).is_equal(3)
	assert_str(_stage.get_said()).contains("Woad Robe")
	# A fresh opening starts from the body's own, and the saved look is worn from its row.
	_stage.open(ClassRoster.shipped().find(&"knight"))
	assert_bool(_stage.get_look().is_own()).is_true()
	_stage.step_row(LookStage.Row.SAVED)
	_stage.change(1)
	assert_int(_stage.get_look().cloth).is_equal(3)


func test_no_more_than_five_are_kept_and_one_forgotten_frees_its_place() -> void:
	for index in CharacterLook.MOST_SAVED:
		await _stage.save_as("Look %d" % index)
	await _stage.save_as("One Too Many")
	assert_int(Profile.data.looks.size()).is_equal(CharacterLook.MOST_SAVED)
	assert_str(_stage.get_said()).contains("forget one")
	_stage.step_row(LookStage.Row.SAVED)
	_stage.change(1)
	await _stage.forget()
	assert_int(Profile.data.looks.size()).is_equal(CharacterLook.MOST_SAVED - 1)
	assert_object(Profile.data.looks.find("Look 0")).is_null()
	await _stage.save_as("One Too Many")
	assert_object(Profile.data.looks.find("One Too Many")).is_not_null()


func test_a_name_nobody_could_keep_is_refused() -> void:
	await _stage.save_as("  ;;  ")
	assert_int(Profile.data.looks.size()).is_equal(0)
	assert_str(_stage.get_said()).contains("needs a name")


func test_making_from_any_row_but_the_keeping_ones_says_the_look() -> void:
	var made: Array[CharacterLook] = []
	_stage.chosen.connect(func(look: CharacterLook) -> void: made.append(look))
	_stage.change(4)
	_stage.pick()
	assert_int(made.size()).is_equal(1)
	assert_int(made[0].cloth).is_equal(4)
	# Keeping a look asks for its name, and makes nothing.
	_stage.step_row(LookStage.Row.SAVE)
	_stage.pick()
	assert_int(made.size()).is_equal(1)
	var entry: LineEdit = _stage.get_node("LookName")
	assert_bool(entry.visible).is_true()
	entry.text_submitted.emit("Plum Robe")
	await get_tree().process_frame
	assert_bool(entry.visible).is_false()
	assert_object(Profile.data.looks.find("Plum Robe")).is_not_null()


# --- From the classes to a character ----------------------------------------------------------


## A character panel over a camp of nothing, as the camp attaches one.
func _panel() -> CharacterPanel:
	var camp: Control = auto_free(Control.new())
	add_child(camp)
	var panel: CharacterPanel = CharacterPanel.attach(camp)
	panel.open()
	return panel


func test_a_character_is_dressed_on_its_class_s_body_and_made_in_that_look() -> void:
	# Enter on a class goes on to its look, drawn on the class's own body, and the character is
	# made in the colours chosen there.
	var panel: CharacterPanel = _panel()
	panel.step(1)
	var ranger: ClassDefinition = panel.chosen()
	panel.dress()
	var stage: LookStage = panel.get_look_stage()
	assert_bool(stage.is_open()).is_true()
	assert_str(String(stage.get_view().get_id())).is_equal(
		String(CharacterModels.body_of(ranger.id))
	)
	stage.change(2)
	stage.step_row(LookStage.Row.METAL - LookStage.Row.CLOTH)
	stage.change(-1)
	stage.step_row(LookStage.Row.MAKE - LookStage.Row.METAL)
	stage.pick()
	await get_tree().process_frame
	assert_bool(Profile.data.has_character()).is_true()
	assert_str(String(Profile.data.character.class_id)).is_equal(String(ranger.id))
	assert_dict(Profile.data.character.get_look().to_dictionary()).is_equal(
		{"cloth": 2, "leather": 0, "metal": CharacterLook.METAL.size(), "skin": 0}
	)
	assert_bool(panel.is_open()).is_false()
	assert_bool(stage.is_open()).is_false()


func test_going_back_from_the_look_leaves_the_classes_to_choose_again() -> void:
	var panel: CharacterPanel = _panel()
	panel.dress()
	var escape: InputEventAction = InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	panel.handle(escape)
	assert_bool(panel.get_look_stage().is_open()).is_false()
	assert_bool(panel.is_open()).is_true()
	assert_bool(Profile.data.has_character()).is_false()
