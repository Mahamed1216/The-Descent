extends GdUnitTestSuite
## Looks (decision 0072): four choices from fixed lists, nought for the body's own; looks kept by
## name, no more than five; a body for each class with a mask of its own; and a character made in
## the look chosen for it.

const LOOK_MASK: String = "res://assets/characters/models/%s/%s_look_mask.png"


func _look(cloth: int, leather: int, metal: int, skin: int) -> CharacterLook:
	var look: CharacterLook = CharacterLook.new()
	look.cloth = cloth
	look.leather = leather
	look.metal = metal
	look.skin = skin
	return look


# --- A look -----------------------------------------------------------------------------------


func test_a_new_look_is_its_body_s_own_and_tints_nothing() -> void:
	var look: CharacterLook = CharacterLook.new()
	assert_bool(look.is_own()).is_true()
	for colour in look.colours():
		assert_float(colour.a).is_equal(0.0)
	assert_str(CharacterLook.name_of(&"cloth", 0)).is_equal("Own")


func test_each_part_offers_its_list_and_its_own() -> void:
	# What the shared schema tells the server (classes.json "looks"), which refuses any other.
	assert_int(CharacterLook.choices(&"cloth")).is_equal(CharacterLook.CLOTH.size() + 1)
	assert_int(CharacterLook.choices(&"leather")).is_equal(CharacterLook.LEATHER.size() + 1)
	assert_int(CharacterLook.choices(&"metal")).is_equal(CharacterLook.METAL.size() + 1)
	assert_int(CharacterLook.choices(&"skin")).is_equal(CharacterLook.SKIN.size() + 1)
	assert_int(CharacterLook.CLOTH_NAMES.size()).is_equal(CharacterLook.CLOTH.size())
	assert_int(CharacterLook.LEATHER_NAMES.size()).is_equal(CharacterLook.LEATHER.size())
	assert_int(CharacterLook.METAL_NAMES.size()).is_equal(CharacterLook.METAL.size())
	assert_int(CharacterLook.SKIN_NAMES.size()).is_equal(CharacterLook.SKIN.size())


func test_a_choice_is_its_list_s_colour_and_wraps_round() -> void:
	var look: CharacterLook = _look(1, 0, 4, 2)
	var colours: Array[Color] = look.colours()
	assert_object(colours[0]).is_equal(CharacterLook.CLOTH[0])
	assert_float(colours[1].a).is_equal(0.0)
	assert_object(colours[2]).is_equal(CharacterLook.METAL[3])
	assert_object(colours[3]).is_equal(CharacterLook.SKIN[1])
	assert_str(CharacterLook.name_of(&"metal", 4)).is_equal("Gilt")
	look.set_choice(&"metal", look.get_choice(&"metal") + 1)
	assert_int(look.metal).is_equal(0)
	look.set_choice(&"cloth", -1)
	assert_int(look.cloth).is_equal(CharacterLook.CLOTH.size())


func test_a_look_read_back_holds_each_choice_to_its_list() -> void:
	var look: CharacterLook = _look(3, 2, 1, 6)
	var again: CharacterLook = CharacterLook.from_dictionary(look.to_dictionary())
	assert_dict(again.to_dictionary()).is_equal(look.to_dictionary())
	# Anything off a list is that part's own, never refused whole: a save is never lost to it.
	var mended: CharacterLook = CharacterLook.from_dictionary(
		{"cloth": 99, "leather": -2, "metal": "gilt", "skin": 2.0, "hair": 4}
	)
	assert_dict(mended.to_dictionary()).is_equal({"cloth": 0, "leather": 0, "metal": 0, "skin": 2})
	assert_bool(CharacterLook.from_dictionary("nonsense").is_own()).is_true()


func test_only_a_look_on_the_lists_is_one_the_server_keeps() -> void:
	assert_bool(CharacterLook.is_valid({"cloth": 8, "leather": 5, "metal": 4, "skin": 6})).is_true()
	assert_bool(CharacterLook.is_valid({})).is_true()
	assert_bool(CharacterLook.is_valid({"cloth": 9})).is_false()
	assert_bool(CharacterLook.is_valid({"skin": -1})).is_false()
	assert_bool(CharacterLook.is_valid({"metal": 1.5})).is_false()
	assert_bool(CharacterLook.is_valid({"hair": 1})).is_false()
	assert_bool(CharacterLook.is_valid([1, 2])).is_false()


# --- Looks kept by name -----------------------------------------------------------------------


func test_looks_are_kept_by_name_and_saved_over_in_their_place() -> void:
	var book: LookBook = LookBook.new()
	assert_bool(book.save("Grave Red", _look(1, 0, 4, 0))).is_true()
	assert_bool(book.save("Ash", _look(5, 0, 0, 0))).is_true()
	assert_bool(book.save("Grave Red", _look(0, 0, 0, 6))).is_true()
	assert_int(book.size()).is_equal(2)
	assert_str(book.name_at(0)).is_equal("Grave Red")
	assert_int(book.find("Grave Red").skin).is_equal(6)
	assert_object(book.find("Nobody")).is_null()


func test_a_sixth_name_is_refused_rather_than_pushing_one_out() -> void:
	var book: LookBook = LookBook.new()
	for index in CharacterLook.MOST_SAVED:
		assert_bool(book.save("Look %d" % index, CharacterLook.new())).is_true()
	assert_bool(book.save("One Too Many", CharacterLook.new())).is_false()
	assert_bool(book.save("Look 2", _look(2, 0, 0, 0))).is_true()
	assert_bool(book.forget("Look 1")).is_true()
	assert_bool(book.forget("Look 1")).is_false()
	assert_bool(book.save("One Too Many", CharacterLook.new())).is_true()
	assert_int(book.size()).is_equal(CharacterLook.MOST_SAVED)


func test_a_name_is_kept_as_the_server_keeps_one() -> void:
	# Letters, numbers, hyphens and apostrophes, a single space apart (migration 0028).
	assert_str(LookBook.clean("  Dead   Man's-Coat  ")).is_equal("Dead Man's-Coat")
	assert_str(LookBook.clean("<b>Bold</b>; red")).is_equal("bBoldb red")
	assert_int(LookBook.clean("x".repeat(40)).length()).is_equal(CharacterLook.LONGEST_NAME)
	assert_str(LookBook.clean("   ")).is_empty()
	assert_bool(LookBook.new().save(" ", CharacterLook.new())).is_false()


func test_a_book_read_back_leaves_out_what_the_server_would_not_keep() -> void:
	var book: LookBook = (
		LookBook
		. from_array(
			[
				{"name": "Moss", "look": {"cloth": 2}, "savedAt": 100},
				{"name": "", "look": {}},
				{"name": "Off List", "look": {"cloth": 40}},
				"not an entry",
			]
		)
	)
	assert_int(book.size()).is_equal(1)
	assert_int(book.find("Moss").cloth).is_equal(2)
	assert_int(LookBook.from_array(book.to_array()).size()).is_equal(1)
	assert_int(LookBook.from_array(null).size()).is_equal(0)


# --- Bodies -----------------------------------------------------------------------------------


func test_each_class_is_drawn_as_its_own_body_with_a_mask_of_its_own() -> void:
	assert_str(String(CharacterModels.body_of(&"knight"))).is_equal("knight_delver")
	assert_str(String(CharacterModels.body_of(&"ranger"))).is_equal("player")
	assert_str(String(CharacterModels.body_of(&"mystic"))).is_equal("mystic_delver")
	assert_str(String(CharacterModels.body_of(&"assassin"))).is_equal("assassin_delver")
	assert_str(String(CharacterModels.body_of(&"nobody"))).is_equal("player")
	for definition in ClassRoster.shipped().classes:
		var body: StringName = CharacterModels.body_of(definition.id)
		(
			assert_bool(CharacterModels.has_model(body))
			. override_failure_message(String(body))
			. is_true()
		)
		(
			assert_bool(ResourceLoader.exists(LOOK_MASK % [body, body]))
			. override_failure_message("%s has no look mask" % body)
			. is_true()
		)
		for pose in [&"draw", &"cast"]:
			var view: CharacterView = auto_free(CharacterView.new())
			add_child(view)
			assert_bool(view.show_as(body)).is_true()
			var player: AnimationPlayer = view.find_child("AnimationPlayer", true, false)
			(
				assert_bool(player.has_animation("moves/%s" % pose))
				. override_failure_message("%s has no %s clip" % [body, pose])
				. is_true()
			)


# --- A character made in a look ---------------------------------------------------------------


func test_a_character_is_made_in_the_look_chosen_and_keeps_it() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	var knight: ClassDefinition = ClassRoster.shipped().find(&"knight")
	assert_int(profile.make_character(knight, 10, _look(1, 2, 3, 4))).is_equal(
		PlayerProfile.MakeRefusal.NONE
	)
	assert_dict(profile.character.get_look().to_dictionary()).is_equal(
		{"cloth": 1, "leather": 2, "metal": 3, "skin": 4}
	)
	profile.looks.save("Mine", _look(1, 2, 3, 4))
	var restored: PlayerProfile = PlayerProfile.new()
	restored.from_dictionary(profile.to_dictionary(), Profile.get_catalogue())
	assert_int(restored.character.get_look().metal).is_equal(3)
	assert_int(restored.looks.find("Mine").skin).is_equal(4)


func test_a_character_made_without_a_look_is_its_body_s_own() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.make_character(ClassRoster.shipped().find(&"mystic"), 10)
	assert_bool(profile.character.get_look().is_own()).is_true()
