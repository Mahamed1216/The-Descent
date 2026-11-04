extends GdUnitTestSuite
## The Phase 7 acceptance tests at the scene level.
##
## "The organ changes darkness behavior through a data driven effect and can be
## removed without corrupting saves."
##
## The composition is proved next door against organs that do not exist. This is
## about the one that ships: that a real surgery in the real hub changes what a
## real viewer can see in a real dark room, and that taking it out again leaves a
## save that still loads.

const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const EYE: StringName = &"eye_of_cthulhu"
const SWORD: StringName = &"iron_sword"

var _hub: HubScreen


func before_test() -> void:
	SceneRouter.enabled = false
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	# A character to go down with, and no kit: what is packed is the test's (decision 0069).
	Profile.data.character = Character.new(&"knight", 0)
	RunState.reset()


func after_test() -> void:
	SceneRouter.enabled = true
	RunState.reset()
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _item(id: StringName) -> ItemInstance:
	return ItemInstance.new(Profile.get_catalogue().find_definition(id))


func _open() -> HubScreen:
	_hub = auto_free(load(HUB_SCENE).instantiate())
	add_child(_hub)
	await get_tree().process_frame
	return _hub


## Puts [param item] in the stash and picks it up.
func _hold(item: ItemInstance) -> void:
	Profile.data.stash.place_auto(item)
	_hub.get_node("%StashView").cell_pressed.emit(Profile.data.stash.get_placements().back().origin)


## A vision field for a viewer standing in a room with the given light.
func _field(profile: VisionProfile, light: float) -> VisionField:
	var field: VisionField = VisionField.new()
	var lights: Array[LightSource] = []
	if light > 0.0:
		lights.append(LightSource.new(Vector2.ZERO, 240.0))
	field.update(Vector2.ZERO, profile, PackedVector2Array(), lights)
	return field


# --- The organ that ships ------------------------------------------------------


func test_the_eye_is_in_the_catalogue_and_is_a_tradeoff() -> void:
	var eye: OrganItem = Profile.get_catalogue().find_definition(EYE) as OrganItem
	(
		assert_object(eye)
		. override_failure_message(
			"the organ is not registered, so a save holding one cannot be rebuilt"
		)
		. is_not_null()
	)

	assert_float(eye.dark_vision_radius).is_greater(0.0)
	assert_float(eye.dazzled_view_multiplier).is_less(1.0)
	assert_array(eye.describe_problems()).is_empty()


func test_the_eye_really_sees_in_a_room_with_no_light_at_all() -> void:
	# The advantage, against the real darkness rule rather than against a number.
	var base: VisionProfile = VisionProfile.new()
	base.dark_vision_radius = 0.0
	var eye: OrganItem = Profile.get_catalogue().find_definition(EYE)

	var ordinary: VisionField = _field(base, 0.0)
	var operated: VisionField = _field(OrganEffects.compose(base, eye), 0.0)
	var nearby: Vector2 = Vector2(80.0, 0.0)

	(
		assert_bool(ordinary.is_point_visible(nearby))
		. override_failure_message("an unlit room was already visible, so this proves nothing")
		. is_false()
	)
	(
		assert_bool(operated.is_point_visible(nearby))
		. override_failure_message("the Eye of Cthulhu saw nothing in complete darkness")
		. is_true()
	)


func test_the_eye_is_nearly_blind_in_bright_light() -> void:
	# The drawback, and the reason it is a tradeoff: the rooms everyone else
	# treats as safe are the ones it cannot use.
	var base: VisionProfile = VisionProfile.new()
	var eye: OrganItem = Profile.get_catalogue().find_definition(EYE)
	var operated: VisionProfile = OrganEffects.compose(base, eye)

	var dark: VisionField = _field(operated, 0.0)
	var lit: VisionField = _field(operated, 1.0)

	(
		assert_bool(lit.is_viewer_dazzled())
		. override_failure_message(
			"standing in a brazier's light did not dazzle a light sensitive organ"
		)
		. is_true()
	)
	(
		assert_float(lit.effective_view_distance())
		. override_failure_message("being dazzled cost the viewer nothing")
		. is_less(dark.effective_view_distance())
	)


func test_ordinary_eyes_are_never_dazzled() -> void:
	assert_bool(_field(VisionProfile.new(), 1.0).is_viewer_dazzled()).is_false()


# --- Surgery -------------------------------------------------------------------


func test_installing_takes_the_organ_out_of_the_bag_and_charges_for_it() -> void:
	Profile.data.credit(1000)
	await _open()
	_hold(_item(EYE))
	var before: int = Profile.data.balance

	assert_bool(await _hub.operate()).is_true()

	assert_object(_hub.get_installed_organ()).is_not_null()
	(
		assert_bool(_hub.is_holding_item())
		. override_failure_message(
			"the organ was installed and is somehow still in the player's hand"
		)
		. is_false()
	)
	assert_int(Profile.data.balance).is_less(before)


func test_surgery_that_cannot_be_afforded_changes_nothing() -> void:
	Profile.data.credit(5)
	await _open()
	_hold(_item(EYE))

	assert_bool(await _hub.operate()).is_false()
	assert_object(_hub.get_installed_organ()).is_null()
	(
		assert_int(Profile.data.balance)
		. override_failure_message("a refused operation still took the money")
		. is_equal(5)
	)
	assert_bool(_hub.is_holding_item()).is_true()


func test_only_one_organ_fits_at_a_time() -> void:
	# Refused rather than replaced. A surgery that silently discarded the organ
	# already installed would destroy an ultra rare drop on a double press.
	Profile.data.credit(2000)
	await _open()
	_hold(_item(EYE))
	await _hub.operate()

	var first: ItemInstance = _hub.get_installed_organ()
	_hold(_item(EYE))
	assert_bool(await _hub.operate()).is_false()

	assert_object(_hub.get_installed_organ()).is_same(first)
	(
		assert_bool(_hub.is_holding_item())
		. override_failure_message("the second organ vanished instead of staying in hand")
		. is_true()
	)


func test_a_sword_is_not_an_organ() -> void:
	Profile.data.credit(1000)
	await _open()
	_hold(_item(SWORD))

	assert_bool(await _hub.operate()).is_false()
	assert_int(Profile.data.balance).is_equal(1000)


# --- Removal -------------------------------------------------------------------


func test_removing_returns_the_organ_and_charges_for_the_operation() -> void:
	Profile.data.credit(2000)
	await _open()
	_hold(_item(EYE))
	await _hub.operate()

	var after_install: int = Profile.data.balance
	var stashed: int = Profile.data.stash.get_count()

	(
		assert_bool(await _hub.operate())
		. override_failure_message(
			"pressing surgery with empty hands did not remove the installed organ"
		)
		. is_true()
	)

	assert_object(_hub.get_installed_organ()).is_null()
	(
		assert_int(Profile.data.stash.get_count())
		. override_failure_message("the organ came out and went nowhere")
		. is_equal(stashed + 1)
	)
	assert_int(Profile.data.balance).is_less(after_install)


func test_removal_that_cannot_be_afforded_leaves_the_organ_in() -> void:
	Profile.data.credit(400)
	await _open()
	_hold(_item(EYE))
	await _hub.operate()
	# Exactly enough for the surgery and nothing for taking it out again.

	assert_bool(await _hub.operate()).is_false()
	(
		assert_object(_hub.get_installed_organ())
		. override_failure_message("a removal nobody could pay for happened anyway")
		. is_not_null()
	)


func test_removal_into_a_full_stash_is_refused_before_anything_is_paid() -> void:
	# The server finds room before it charges, and so does the camp: an organ taken out with
	# nowhere to go would be paid for and have nowhere to be.
	Profile.data.credit(2000)
	await _open()
	_hold(_item(EYE))
	await _hub.operate()
	var filler: ItemDefinition = Profile.get_catalogue().find_definition(&"rattler_skull")
	while Profile.data.stash.place_auto(ItemInstance.new(filler)) >= 0:
		pass
	var balance: int = Profile.data.balance

	assert_bool(await _hub.operate()).is_false()
	assert_object(_hub.get_installed_organ()).is_not_null()
	assert_int(Profile.data.balance).is_equal(balance)


func test_removing_with_nothing_installed_is_harmless() -> void:
	Profile.data.credit(500)
	await _open()
	assert_bool(await _hub.operate()).is_false()
	assert_int(Profile.data.balance).is_equal(500)


# --- Saves ---------------------------------------------------------------------


func test_an_installed_organ_survives_a_reload() -> void:
	Profile.data.credit(2000)
	await _open()
	_hold(_item(EYE))
	await _hub.operate()

	Profile.reset()
	assert_object(Profile.data.installed_organ).is_null()

	assert_int(Profile.load_profile()).is_equal(SaveService.Status.OK)
	(
		assert_object(Profile.data.installed_organ)
		. override_failure_message("surgery did not survive a reload")
		. is_not_null()
	)
	assert_str(String(Profile.data.installed_organ.definition.id)).is_equal(String(EYE))


func test_removing_an_organ_leaves_a_save_that_still_loads() -> void:
	# The acceptance criterion in full: "can be removed without corrupting
	# saves". The organ comes out, the file is written, and what comes back is a
	# profile with everything else still in it.
	Profile.data.credit(2000)
	await _open()
	Profile.data.deposit(_item(SWORD))
	_hold(_item(EYE))
	await _hub.operate()
	await _hub.operate()

	var stashed: int = Profile.data.stash.get_count()
	var balance: int = Profile.data.balance

	Profile.reset()
	(
		assert_int(Profile.load_profile())
		. override_failure_message("the profile written after a removal could not be read back")
		. is_equal(SaveService.Status.OK)
	)

	assert_object(Profile.data.installed_organ).is_null()
	assert_int(Profile.data.stash.get_count()).is_equal(stashed)
	assert_int(Profile.data.balance).is_equal(balance)


func test_a_profile_saved_before_organs_existed_still_loads() -> void:
	# Older saves have no organ field at all. Absent has to mean "nothing
	# installed" rather than a failed load.
	var legacy: FileAccess = FileAccess.open(SaveService.slot_path(Profile.SLOT), FileAccess.WRITE)
	legacy.store_string('{"save_version": 2, "profile": {"balance": 77}}')
	legacy.close()

	assert_int(Profile.load_profile()).is_equal(SaveService.Status.OK)
	assert_object(Profile.data.installed_organ).is_null()
	assert_int(Profile.data.balance).is_equal(77)


# --- What the organ must not do -------------------------------------------------


func test_dark_vision_does_not_light_the_player_up_for_creatures() -> void:
	# An eye, not a lamp. The personal glow is deliberately a LightSource so a
	# creature can notice you standing in it; dark vision must never be, or the
	# organ would be a liability sold as an advantage and every vision test would
	# still pass.
	var controller: VisibilityController = auto_free(VisibilityController.new())
	var eye: OrganItem = Profile.get_catalogue().find_definition(EYE)
	controller.vision_profile = OrganEffects.compose(VisionProfile.new(), eye)
	controller.track_explored = false
	add_child(controller)

	var viewer: Node2D = auto_free(Node2D.new())
	add_child(viewer)
	controller.set_viewer(viewer)
	await get_tree().process_frame

	for light in controller.get_lights():
		(
			assert_float(light.radius)
			. override_failure_message(
				"dark vision registered a light of its own radius, so creatures can see the player by it"
			)
			. is_less(eye.dark_vision_radius)
		)


func test_the_personal_glow_still_gives_the_player_away() -> void:
	# The other half of the same rule, so the test above cannot pass by the
	# controller simply having no lights at all.
	var controller: VisibilityController = auto_free(VisibilityController.new())
	controller.vision_profile = VisionProfile.new()
	controller.track_explored = false
	add_child(controller)

	var viewer: Node2D = auto_free(Node2D.new())
	add_child(viewer)
	controller.set_viewer(viewer)
	await get_tree().process_frame

	(
		assert_array(controller.get_lights())
		. override_failure_message(
			"the player casts no light at all, so nothing can ever notice them"
		)
		. is_not_empty()
	)


func test_the_eye_is_not_dazzled_by_its_owners_own_glow() -> void:
	# Every real viewer carries a personal glow, brighter at its centre than the
	# eye's threshold. Counting it made the organ permanently blind in the dark.
	var controller: VisibilityController = auto_free(VisibilityController.new())
	controller.vision_profile = load("res://src/resources/vision/default_vision_profile.tres")
	add_child(controller)
	var base: VisionProfile = controller.vision_profile
	assert_float(base.personal_glow_radius).is_greater(0.0)

	var eye: OrganItem = Profile.get_catalogue().find_definition(EYE)
	controller.apply_vision_profile(OrganEffects.compose(base, eye))

	var viewer: Node2D = auto_free(Node2D.new())
	add_child(viewer)
	controller.set_viewer(viewer)
	await get_tree().process_frame
	await get_tree().process_frame

	var field: VisionField = controller.get_field()
	(
		assert_bool(field.is_viewer_dazzled())
		. override_failure_message("the eye was dazzled in pitch darkness by its own glow")
		. is_false()
	)
	assert_float(field.effective_view_distance()).is_equal(base.view_distance)
