extends GdUnitTestSuite
## The content the server mints from, held against the resources it came from.
##
## From Phase 9d the server decides what a container held, which means it needs
## the item bases, the rarity bands, the affixes and the loot tables. Those are
## authored as Godot resources and exported to `shared/schemas/` as JSON,
## because a TypeScript service cannot read a `.tres`.
##
## Two copies of the same thing is two copies that drift, so these tests do what
## the painter tests do for the atlases: compare the checked-in files against a
## fresh export and fail if they disagree. Editing a loot table and forgetting
## to re-export is then a failing test rather than a server quietly dropping the
## wrong item into somebody's bag.

const SCHEMA_DIR: String = "res://../shared/schemas"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const REEXPORT: String = "run tools/export_schemas.gd to re-export the content schemas"


func _read(name: String) -> Dictionary:
	var path: String = ProjectSettings.globalize_path("%s/%s" % [SCHEMA_DIR, name])
	var text: String = FileAccess.get_file_as_string(path)
	assert_str(text).override_failure_message("%s is missing; %s" % [name, REEXPORT]).is_not_empty()
	var parsed: Variant = JSON.parse_string(text)
	assert_bool(parsed is Dictionary).override_failure_message("%s is not JSON" % name).is_true()
	return parsed as Dictionary


func _catalogue() -> ItemCatalogue:
	return load(CATALOGUE)


func test_every_schema_is_present_and_versioned() -> void:
	# The version is what lets the server refuse a file it does not understand
	# rather than misreading one.
	for name in [
		"items.json", "rarity.json", "loot.json", "floors.json", "crafting.json", "premium.json"
	]:
		var document: Dictionary = _read(name)
		(
			assert_bool(document.has("schema_version"))
			. override_failure_message("%s has no schema_version" % name)
			. is_true()
		)
		assert_int(int(document["schema_version"])).is_greater(0)


func test_every_item_in_the_catalogue_was_exported() -> void:
	# The failure this catches: an item added to the game that the server has
	# never heard of, which would be a container the server could not fill.
	var exported: Dictionary = {}
	for row: Variant in _read("items.json")["definitions"]:
		exported[str((row as Dictionary)["id"])] = row

	var missing: Array[String] = []
	for definition in _catalogue().all_definitions():
		if definition != null and not exported.has(String(definition.id)):
			missing.append(String(definition.id))

	(
		assert_array(missing)
		. override_failure_message("not exported: %s; %s" % [", ".join(missing), REEXPORT])
		. is_empty()
	)


func test_nothing_was_exported_that_is_not_in_the_catalogue() -> void:
	# The other direction. An item removed from the game but left in the export
	# is one the server would happily still mint.
	var known: Dictionary = {}
	for definition in _catalogue().all_definitions():
		if definition != null:
			known[String(definition.id)] = true

	var stale: Array[String] = []
	for row: Variant in _read("items.json")["definitions"]:
		var id: String = str((row as Dictionary)["id"])
		if not known.has(id):
			stale.append(id)

	(
		assert_array(stale)
		. override_failure_message("exported but gone: %s; %s" % [", ".join(stale), REEXPORT])
		. is_empty()
	)


func test_an_exported_item_says_what_the_resource_says() -> void:
	var exported: Dictionary = {}
	for row: Variant in _read("items.json")["definitions"]:
		exported[str((row as Dictionary)["id"])] = row as Dictionary

	var wrong: Array[String] = []
	for definition in _catalogue().definitions:
		if definition == null:
			continue
		var row: Dictionary = exported.get(String(definition.id), {})
		if row.is_empty():
			continue
		if int(row["slot"]) != int(definition.slot):
			wrong.append("%s slot" % definition.id)
		if int(row["tier"]) != definition.tier:
			wrong.append("%s tier" % definition.id)
		if not is_equal_approx(float(row["weight"]), definition.weight):
			wrong.append("%s weight" % definition.id)
		var grid: Array = row["grid_size"]
		if int(grid[0]) != definition.grid_size.x or int(grid[1]) != definition.grid_size.y:
			wrong.append("%s grid_size" % definition.id)

	(
		assert_array(wrong)
		. override_failure_message("out of date: %s; %s" % [", ".join(wrong), REEXPORT])
		. is_empty()
	)


func test_a_relic_exports_the_rule_the_server_settles_on() -> void:
	# A relic's charges went over on the first pass and the thing they are spent
	# on did not, so the server had the budget for a protection it could not
	# know about. Settlement is the server's from 9d, and a relic that does not
	# say it protects gear is a relic that stops protecting it.
	var exported: Dictionary = {}
	for row: Variant in _read("items.json")["definitions"]:
		exported[str((row as Dictionary)["id"])] = row as Dictionary

	var relics: int = 0
	for definition in _catalogue().definitions:
		var relic: RelicItem = definition as RelicItem
		if relic == null:
			continue
		relics += 1
		var row: Dictionary = exported.get(String(relic.id), {})
		(
			assert_bool(row.get("protects_gear_on_death", null) == relic.protects_gear_on_death)
			. override_failure_message("%s lost its protection rule; %s" % [relic.id, REEXPORT])
			. is_true()
		)
		assert_int(int(row.get("charges", -1))).is_equal(relic.charges)

	assert_int(relics).override_failure_message("no relic to check").is_greater(0)


func test_every_affix_was_exported() -> void:
	var exported: Dictionary = {}
	for row: Variant in _read("items.json")["affixes"]:
		exported[str((row as Dictionary)["id"])] = true

	var missing: Array[String] = []
	for affix in _catalogue().affixes:
		if affix != null and not exported.has(String(affix.id)):
			missing.append(String(affix.id))

	assert_array(missing).override_failure_message("%s; %s" % [missing, REEXPORT]).is_empty()


func test_the_rarity_bands_match_the_table() -> void:
	var table: RarityTable = load("res://src/resources/items/crucible_rarity_table.tres")
	var bands: Array = _read("rarity.json")["bands"]

	assert_int(bands.size()).override_failure_message(REEXPORT).is_equal(table.bands.size())
	for index in table.bands.size():
		var band: RarityBand = table.bands[index]
		var row: Dictionary = bands[index]
		assert_int(int(row["rarity"])).is_equal(int(band.rarity))
		assert_float(float(row["quality_min"])).is_equal_approx(band.quality_min, 0.0001)
		assert_float(float(row["quality_max"])).is_equal_approx(band.quality_max, 0.0001)
		assert_float(float(row["loot_weight"])).is_equal_approx(band.loot_weight, 0.0001)


func test_every_loot_table_was_exported_with_its_entries() -> void:
	var tables: Dictionary = _read("loot.json")["tables"]
	var directory: String = "res://src/resources/items/loot"

	for file in DirAccess.get_files_at(directory):
		if not file.ends_with(".tres"):
			continue
		var name: String = file.get_basename()
		(
			assert_bool(tables.has(name))
			. override_failure_message("loot table %s was not exported; %s" % [name, REEXPORT])
			. is_true()
		)

		var table: LootTable = load("%s/%s" % [directory, file])
		var counted: int = 0
		for entry in table.entries:
			if entry != null and entry.definition != null:
				counted += 1
		(
			assert_int((tables[name] as Dictionary)["entries"].size())
			. override_failure_message("loot table %s lost entries; %s" % [name, REEXPORT])
			. is_equal(counted)
		)


func test_a_loot_table_only_drops_items_that_exist() -> void:
	# The server reads these ids and nothing else. One that names an item the
	# catalogue does not have is a container the server cannot fill.
	var known: Dictionary = {}
	for row: Variant in _read("items.json")["definitions"]:
		known[str((row as Dictionary)["id"])] = true

	var dangling: Array[String] = []
	var tables: Dictionary = _read("loot.json")["tables"]
	for name: String in tables.keys():
		for entry: Variant in (tables[name] as Dictionary)["entries"]:
			var id: String = str((entry as Dictionary)["definition"])
			if not known.has(id):
				dangling.append("%s drops %s" % [name, id])

	assert_array(dangling).override_failure_message("%s" % [dangling]).is_empty()


func test_every_biome_reports_what_bounds_a_floor() -> void:
	# The manifest the server rolls at run start is bounded by these. A biome
	# missing from the export is one whose runs it could not size.
	var biomes: Dictionary = _read("floors.json")["biomes"]
	var directory: String = "res://src/resources/dungeon"

	for file in DirAccess.get_files_at(directory):
		if not file.ends_with(".tres"):
			continue
		var config: FloorConfig = load("%s/%s" % [directory, file]) as FloorConfig
		if config == null:
			continue

		var name: String = file.get_basename()
		(
			assert_bool(biomes.has(name))
			. override_failure_message("biome %s was not exported; %s" % [name, REEXPORT])
			. is_true()
		)
		var row: Dictionary = biomes[name]
		assert_int(int(row["container_count"])).is_equal(config.container_count)
		assert_int(int(row["enemy_count"])).is_equal(config.enemy_count)
		assert_int(int(row["room_count"])).is_equal(config.room_count)
		# The averages the economy simulation reads: one for every container a floor can
		# hold, and never more than the most it holds. Decision 0041.
		var caps: Dictionary = row["container_caps"]
		var means: Dictionary = row.get("container_means", {})
		for table: String in caps:
			var missing: String = "biome %s has no average for %s; %s" % [name, table, REEXPORT]
			assert_bool(means.has(table)).override_failure_message(missing).is_true()
			var mean: float = float(means.get(table, 0.0))
			assert_float(mean).is_greater(0.0)
			assert_float(mean).is_less_equal(float(caps[table]))


func test_every_recipe_exports_what_it_takes_and_what_it_is_capped_at() -> void:
	# The server checks every craft against these lines and mints every book against these
	# caps, so a recipe changed and not re-exported would be a craft the two disagree about.
	var exported: Dictionary = {}
	for row: Variant in _read("crafting.json")["recipes"]:
		exported[str((row as Dictionary)["id"])] = row as Dictionary
	var library: RecipeLibrary = RecipeLibrary.load_default()
	assert_int(exported.size()).override_failure_message(REEXPORT).is_equal(library.recipes.size())
	for recipe in library.recipes:
		var row: Dictionary = exported.get(String(recipe.id), {})
		(
			assert_bool(row.is_empty())
			. override_failure_message("%s; %s" % [recipe.id, REEXPORT])
			. is_false()
		)
		var wanted: Dictionary = {}
		for line: Variant in row.get("lines", []):
			wanted[StringName(str((line as Dictionary)["ingredient"]))] = int(line["quantity"])
		assert_dict(wanted).override_failure_message(REEXPORT).is_equal(recipe.mixture())
		assert_int(int(row["book_cap"])).is_equal(recipe.book_cap)
		assert_int(int(row["page_cap"])).is_equal(recipe.page_cap)
		assert_int(int(row["outcome_cap"])).is_equal(recipe.outcome_cap)
		assert_str(str(row["outcome"])).is_equal(String(recipe.outcome.id))


func test_the_dyes_and_premium_numbers_are_exported_as_the_game_has_them() -> void:
	var premium: Dictionary = _read("premium.json")
	var book: DyeBook = DyeBook.load_default()
	assert_int((premium["dyes"] as Array).size()).override_failure_message(REEXPORT).is_equal(
		book.dyes.size()
	)
	for row: Variant in premium["dyes"]:
		var dye: DyeDefinition = book.find_dye(StringName(str((row as Dictionary)["id"])))
		assert_object(dye).override_failure_message(REEXPORT).is_not_null()
		assert_int(int(row["price"])).is_equal(dye.price)
	assert_int(int(premium["repair"]["high_tier_from"])).is_equal(Repair.HIGH_TIER_FROM)
	assert_int(int(premium["binding"]["minimum_cost"])).is_equal(Binding.MINIMUM_COST)
