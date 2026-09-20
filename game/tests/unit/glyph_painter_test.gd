extends GdUnitTestSuite
## The painted font: complete, laid out where the writer looks for it, and the same
## letters the interface actually asks for.

const ATLAS: String = "res://assets/ui/glyphs.png"

var _atlas: Image


func before() -> void:
	_atlas = GlyphPainter.paint()


func test_the_font_paints_the_same_letters_every_time() -> void:
	assert_bool(GlyphPainter.paint().get_data() == _atlas.get_data()).is_true()


func test_the_order_and_the_letters_agree() -> void:
	# Two lists of the same thing, so a letter drawn but never placed, or placed but
	# never drawn, is a failing test rather than a hole in the middle of a word.
	var missing: Array[String] = []
	for index in GlyphPainter.ORDER.length():
		if not GlyphPainter.has_glyph(GlyphPainter.ORDER[index]):
			missing.append(GlyphPainter.ORDER[index])
	(
		assert_array(missing)
		. override_failure_message("placed but never drawn: %s" % "".join(missing))
		. is_empty()
	)

	var unplaced: Array[String] = []
	for letter: String in GlyphPainter.drawn():
		if GlyphPainter.ORDER.find(letter) < 0:
			unplaced.append(letter)
	(
		assert_array(unplaced)
		. override_failure_message("drawn but never placed: %s" % "".join(unplaced))
		. is_empty()
	)


func test_no_letter_is_drawn_in_two_blocks() -> void:
	# The letters are split across three files for the line limit, not for meaning,
	# so the same letter in two of them is a silent contradiction: one copy gets
	# painted and the other is never looked at again.
	var seen: Dictionary = {}
	var twice: Array[String] = []
	for block: Dictionary in GlyphPainter.BLOCKS:
		for letter: String in block.keys():
			if seen.has(letter):
				twice.append(letter)
			seen[letter] = true
	(
		assert_array(twice)
		. override_failure_message("drawn in two blocks: %s" % "".join(twice))
		. is_empty()
	)


func test_every_letter_is_the_size_it_says_it_is() -> void:
	for letter: String in GlyphPainter.drawn():
		var rows: Array = GlyphPainter.rows_of(letter)
		(
			assert_int(rows.size())
			. override_failure_message("'%s' is %d rows tall" % [letter, rows.size()])
			. is_equal(GlyphPainter.CELL.y)
		)
		for row: String in rows:
			(
				assert_int(row.length())
				. override_failure_message("a row of '%s' is %d wide" % [letter, row.length()])
				. is_equal(GlyphPainter.CELL.x)
			)


func test_nothing_but_ink_and_space_is_written_in_a_letter() -> void:
	for letter: String in GlyphPainter.drawn():
		for row: String in GlyphPainter.rows_of(letter):
			for index in row.length():
				(
					assert_bool(row[index] == "#" or row[index] == ".")
					. override_failure_message("'%s' holds '%s'" % [letter, row[index]])
					. is_true()
				)


func test_a_letter_is_found_where_the_writer_looks_for_it() -> void:
	var a: Rect2i = GlyphPainter.region_of("A")
	assert_that(a.size).is_equal(GlyphPainter.CELL)
	assert_bool(Rect2i(Vector2i.ZERO, GlyphPainter.atlas_size()).encloses(a)).is_true()

	# And the letter found there is the one that was painted for it.
	var rows: Array = GlyphPainter.rows_of("A")
	for y in rows.size():
		for x in GlyphPainter.CELL.x:
			var painted: bool = _atlas.get_pixel(a.position.x + x, a.position.y + y).a > 0.0
			assert_bool(painted).is_equal(rows[y][x] == "#")


func test_letters_do_not_touch_each_other_in_the_atlas() -> void:
	# A clear pixel between cells, so nothing of one letter can be sampled while
	# another is being drawn.
	assert_int(GlyphPainter.PAD).is_greater(0)
	var first: Rect2i = GlyphPainter.region_of(GlyphPainter.ORDER[0])
	var second: Rect2i = GlyphPainter.region_of(GlyphPainter.ORDER[1])
	assert_int(second.position.x - first.end.x).is_equal(GlyphPainter.PAD)


func test_a_letter_nobody_painted_shows_as_a_box() -> void:
	# Rather than as nothing at all, which would be a hole in a word that no one
	# notices until it is in a screenshot.
	assert_bool(GlyphPainter.has_glyph("é")).is_false()
	assert_that(GlyphPainter.region_of("é")).is_equal(GlyphPainter.region_of(GlyphPainter.MISSING))


func test_a_line_is_measured_as_the_ink_rather_than_the_ink_and_a_space() -> void:
	assert_int(GlyphPainter.width_of("")).is_equal(0)
	assert_int(GlyphPainter.width_of("A")).is_equal(GlyphPainter.CELL.x)
	assert_int(GlyphPainter.width_of("AB")).is_equal(GlyphPainter.CELL.x + GlyphPainter.ADVANCE)


func test_the_interface_only_asks_for_letters_that_exist() -> void:
	# Everything the screens are written with, gathered here so a new line of
	# interface copy using a character nobody drew fails a test rather than
	# rendering a box in front of a player.
	var written: String = (
		"PACK WORN STASH TAKING IN SAFE BOX"
		+ "LMB take and place   R turn   RMB put back   Tab close"
		+ "Q insure  C mend  U upgrade  O surgery  E descend"
		+ "weapon offhand head chest hands legs feet back accessory light"
		+ "0123456789 kg coin floor holding / . , ' % -"
		+ "Iron Sword Bone Dagger Rusted Axe Iron Hammer Pitch Torch Bone Lantern"
		+ "Eye of Cthulhu Pallid Seal Pallbearer's Cord"
		+ "Archer's Assassin's Knight's Hood Jerkin Bracers Leggings Boots Cloak"
		+ "Wraps Helm Cuirass Gauntlets Greaves Sabatons Mantle"
	)
	var missing: Dictionary = {}
	for index in written.length():
		if not GlyphPainter.has_glyph(written[index]):
			missing[written[index]] = true
	(
		assert_int(missing.size())
		. override_failure_message("the interface writes %s" % ", ".join(missing.keys()))
		. is_equal(0)
	)


func test_the_checked_in_font_matches_the_painter() -> void:
	var shipped: Image = Image.load_from_file(ProjectSettings.globalize_path(ATLAS))
	shipped.convert(Image.FORMAT_RGBA8)
	(
		assert_bool(shipped.get_data() == _atlas.get_data())
		. override_failure_message("run tools/art/paint_glyphs.gd to repaint the font")
		. is_true()
	)
