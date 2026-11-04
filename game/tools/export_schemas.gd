extends SceneTree
## Writes the game's content out as JSON for the authoritative server.
##
## The server mints every item from Phase 9d, which means it has to know what
## items are: their bases, their rarity bands, their affixes and which loot
## table drops what. All of that is authored as Godot resources, and a server
## written in TypeScript cannot read a `.tres`.
##
## So the resources stay the single source of truth and this exports them.
## `shared/schemas/` is checked in, and `schema_export_test.gd` compares the
## checked-in files against a fresh export, exactly as the painter tests compare
## a checked-in atlas against its painter. Editing a loot table and forgetting
## to re-export is then a failing test rather than a server quietly dropping the
## wrong thing.
##
## [b]This is content, not secrets.[/b] Nothing here is a balance, a key or a
## player's anything. It is the same data that ships inside the game's own PCK.
##
## Run from the repository root:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/export_schemas.gd

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
## Every rarity band, Worn to Artifact. A superset of the catacombs' table: the three above
## Legendary have no loot weight, so the server never rolls them from a table, but it needs
## their bands for what the crucible makes. Decision 0039.
const RARITY_TABLE: String = "res://src/resources/items/crucible_rarity_table.tres"
const LOOT_DIR: String = "res://src/resources/items/loot"
const DUNGEON_DIR: String = "res://src/resources/dungeon"
const STORE: String = "res://src/resources/store/quartermaster.tres"
const URN_TABLE: String = "urn_loot"

## How many floors of each biome are generated to find the most of each source a floor of it
## can hold, and how much headroom is allowed over the most seen, for a floor nobody sampled.
const CAP_SAMPLES: int = 60
const CAP_HEADROOM: float = 0.15

const OUTPUT_DIR: String = "res://../shared/schemas"

## Raised when the shape of an exported file changes, so the server can refuse a
## file it does not understand rather than misreading one.
const SCHEMA_VERSION: int = 1


func _initialize() -> void:
	var out: String = ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(out)

	var written: Array[String] = []
	written.append(_write(out, "items.json", _items()))
	written.append(_write(out, "rarity.json", _rarity()))
	written.append(_write(out, "loot.json", _loot()))
	written.append(_write(out, "floors.json", _floors()))
	written.append(_write(out, "store.json", _store()))
	written.append(_write(out, "crafting.json", _crafting()))
	written.append(_write(out, "premium.json", _premium()))
	written.append(_write(out, "treasure.json", _treasure()))
	written.append(_write(out, "classes.json", _classes()))

	for path in written:
		print("wrote %s" % path)
	quit(0)


## Everything in the catalogue, every recipe book and torn page, and the affixes it admits.
func _items() -> Dictionary:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var definitions: Array = []
	for definition in catalogue.all_definitions():
		if definition != null:
			definitions.append(_definition(definition))

	var affixes: Array = []
	for affix in catalogue.affixes:
		if affix != null:
			affixes.append(_affix(affix))

	return {"definitions": definitions, "affixes": affixes}


func _definition(definition: ItemDefinition) -> Dictionary:
	var row: Dictionary = {
		"id": String(definition.id),
		"display_name": definition.display_name,
		"slot": int(definition.slot),
		"family": String(definition.family),
		"set_id": String(definition.set_id),
		"tier": definition.tier,
		"grid_size": [definition.grid_size.x, definition.grid_size.y],
		"weight": definition.weight,
		"condition_range": [definition.condition_range.x, definition.condition_range.y],
		# A trophy or a draught is never worn, and so never rolls a rarity or an
		# affix. The server has to mint it the same way or the two disagree about
		# what a skull is.
		"wearable": definition.is_wearable(),
		# One of a kind: always whole, at its best, and never with an affix; decision 0032.
		"unique": definition.unique,
		# How rare a thing never worn is: a reagent, a trophy, a recipe book. -1 is Common.
		"fixed_rarity": definition.fixed_rarity,
	}
	row.merge(_crucible_fields(definition))

	# What the server needs beyond the base, by kind. Only the fields it
	# actually uses: prices, and the light a torch upgrades into.
	var light: LightItem = definition as LightItem
	if light != null:
		row["kind"] = "light"
		row["upgrade_cost"] = light.upgrade_cost
		row["upgrades_to"] = String(light.upgrades_to)
	var organ: OrganItem = definition as OrganItem
	if organ != null:
		row["kind"] = "organ"
		row["surgery_cost"] = organ.surgery_cost
		row["removal_cost"] = organ.removal_cost
	var relic: RelicItem = definition as RelicItem
	if relic != null:
		row["kind"] = "relic"
		row["charges"] = relic.charges
		# The rule that decides whether a death costs a player their gear, so the
		# server cannot settle a run without it. Missed on the first pass: the
		# charge count went over and the thing the charges are spent on did not.
		row["protects_gear_on_death"] = relic.protects_gear_on_death
	if definition is ShieldItem:
		row["kind"] = "shield"
	var trophy: TrophyItem = definition as TrophyItem
	if trophy != null:
		row["kind"] = "trophy"
		# What it sells for, which is the whole of what a trophy is.
		row["value"] = trophy.value
	var draught: DraughtItem = definition as DraughtItem
	if draught != null:
		row["kind"] = "draught"
		row["heal_ratio"] = draught.heal_ratio
	if definition is SkeletonKeyItem:
		row["kind"] = "skeleton_key"
	var rope: RopeItem = definition as RopeItem
	if rope != null:
		row["kind"] = "rope"
		row["climb_seconds"] = rope.climb_seconds
	# A bundle of arrows, and what a bow spends: the server counts them, mints them whole and
	# prices a part bundle by its part (decision 0070).
	var ammo: AmmoItem = definition as AmmoItem
	if ammo != null:
		row["kind"] = "ammo"
		row["ammo"] = String(ammo.ammo)
		row["stack"] = ammo.stack
		row["recover_share"] = ammo.recover_share
	var weapon: WeaponItem = definition as WeaponItem
	if weapon != null and weapon.spends_ammo():
		row["ammo"] = String(weapon.ammo)
	# A mana draught, kept apart from a healing one so the drink key never takes it (decision 0071).
	var mana: ManaDraughtItem = definition as ManaDraughtItem
	if mana != null:
		row["kind"] = "mana_draught"
		row["mana_ratio"] = mana.mana_ratio
	# A focus, and the spells it carries, by id.
	var focus: FocusItem = definition as FocusItem
	if focus != null:
		var spells: Array = []
		for spell in focus.spells:
			if spell != null:
				spells.append(String(spell.id))
		row["spells"] = spells
	if not row.has("kind"):
		row["kind"] = (
			"weapon"
			if definition is WeaponItem
			else "armour" if definition is ArmourItem else "item"
		)

	return row


## What the server needs of the crucible's things: where a reagent turns up, and which
## recipe a book or a page holds. Decision 0039.
static func _crucible_fields(definition: ItemDefinition) -> Dictionary:
	var reagent: ReagentItem = definition as ReagentItem
	if reagent != null:
		var tables: Array = []
		for table: StringName in reagent.found_in:
			tables.append(String(table))
		return {
			"kind": "reagent",
			"found_in": tables,
			"find_weight": reagent.find_weight,
			"min_depth": reagent.min_depth,
			"max_depth": reagent.max_depth,
			"count_min": reagent.count_min,
			"count_max": reagent.count_max,
		}
	var book: RecipeBookItem = definition as RecipeBookItem
	if book != null:
		return {"kind": "recipe_book", "recipe": String(book.recipe.id)}
	var page: RecipePageItem = definition as RecipePageItem
	if page != null:
		return {"kind": "recipe_page", "recipe": String(page.recipe.id), "page": page.page}
	return {}


## The crucible: its rules and every recipe. Decision 0039.
func _crafting() -> Dictionary:
	var library: RecipeLibrary = RecipeLibrary.load_default()
	var rules: CraftingRules = library.rules
	var recipes: Array = []
	for recipe in library.recipes:
		if recipe != null:
			recipes.append(_recipe(recipe))
	var book_share: Array = []
	for share in rules.book_share:
		book_share.append(share)
	var fees: Array = []
	for fee in rules.fee_per_rarity:
		fees.append(fee)
	return {
		"rules":
		{
			"fee_base": rules.fee_base,
			"fee_per_rarity": fees,
			"chance_unknown": rules.chance_unknown,
			"chance_per_page": rules.chance_per_page,
			"burn_share": rules.burn_share,
			"book_share": book_share,
			"max_lines": rules.max_lines,
			"max_quantity": rules.max_quantity,
			"room": [rules.room.x, rules.room.y],
			"pages": RecipeDefinition.PAGES,
		},
		"recipes": recipes,
	}


## The premium acts' numbers: the dyes and their prices, what binding costs, and where the
## high-tier repair begins. Decision 0040.
func _premium() -> Dictionary:
	var dyes: Array = []
	for dye in DyeBook.load_default().dyes:
		if dye != null:
			(
				dyes
				. append(
					{
						"id": String(dye.id),
						"display_name": dye.display_name,
						"rarity": dye.rarity,
						"price": dye.price,
					}
				)
			)
	return {
		"dyes": dyes,
		"binding": {"value_fraction": Binding.VALUE_FRACTION, "minimum_cost": Binding.MINIMUM_COST},
		"repair": {"high_tier_from": Repair.HIGH_TIER_FROM},
	}


static func _recipe(recipe: RecipeDefinition) -> Dictionary:
	var lines: Array = []
	for line in recipe.lines:
		if line != null and line.ingredient != null:
			lines.append({"ingredient": String(line.ingredient.id), "quantity": line.quantity})
	var chances: Array = []
	for chance in recipe.rarity_chances():
		chances.append({"rarity": int(chance.x), "share": snappedf(chance.y, 0.0001)})
	var pages: Array = []
	for page in range(1, RecipeDefinition.PAGES + 1):
		pages.append(String(recipe.page_id(page)))
	return {
		"id": String(recipe.id),
		"title": recipe.title,
		"tier": recipe.tier,
		"lines": lines,
		"outcome": String(recipe.outcome.id),
		"outcome_count": recipe.outcome_count,
		"rolls_rarity": recipe.rolls_rarity(),
		"rarity_chances": chances,
		"min_depth": recipe.min_depth,
		"max_depth": recipe.max_depth,
		"find_weight": recipe.find_weight,
		"book_cap": recipe.book_cap,
		"page_cap": recipe.page_cap,
		"outcome_cap": recipe.outcome_cap,
		"book": String(recipe.book_id()),
		"pages": pages,
	}


func _affix(affix: AffixDefinition) -> Dictionary:
	var slots: Array = []
	for slot: int in affix.allowed_slots:
		slots.append(slot)
	var families: Array = []
	for family: StringName in affix.allowed_families:
		families.append(String(family))
	var tags: Array = []
	for tag: StringName in affix.tags:
		tags.append(String(tag))
	var excludes: Array = []
	for tag: StringName in affix.excludes_tags:
		excludes.append(String(tag))

	return {
		"id": String(affix.id),
		"display_name": affix.display_name,
		"kind": int(affix.kind),
		"group": String(affix.group),
		"tags": tags,
		"excludes_tags": excludes,
		"allowed_slots": slots,
		"allowed_families": families,
		"min_rarity": int(affix.min_rarity),
		"weight": affix.weight,
	}


func _rarity() -> Dictionary:
	var table: RarityTable = load(RARITY_TABLE)
	var bands: Array = []
	for band in table.bands:
		if band == null:
			continue
		(
			bands
			. append(
				{
					"rarity": int(band.rarity),
					"affix_min": band.affix_min,
					"affix_max": band.affix_max,
					"stat_affix_cap": band.stat_affix_cap,
					"requires_trait": band.requires_trait,
					"quality_min": band.quality_min,
					"quality_max": band.quality_max,
					"loot_weight": band.loot_weight,
					"loot_weight_per_depth": band.loot_weight_per_depth,
				}
			)
		)
	return {"bands": bands}


func _loot() -> Dictionary:
	var tables: Dictionary = {}
	for file in DirAccess.get_files_at(LOOT_DIR):
		if not file.ends_with(".tres"):
			continue
		var table: LootTable = load("%s/%s" % [LOOT_DIR, file])
		if table == null:
			continue

		var entries: Array = []
		for entry in table.entries:
			if entry == null or entry.definition == null:
				continue
			(
				entries
				. append(
					{
						"definition": String(entry.definition.id),
						"weight": entry.weight,
						"count_min": entry.count_min,
						"count_max": entry.count_max,
						"guaranteed": entry.guaranteed,
						"min_depth": entry.min_depth,
					}
				)
			)

		var pool: Array = []
		for affix in table.affix_pool:
			if affix != null:
				pool.append(String(affix.id))

		tables[file.get_basename()] = {
			"entries": entries,
			"nothing_weight": table.nothing_weight,
			"rolls_min": table.rolls_min,
			"rolls_max": table.rolls_max,
			"rolls_per_depth": table.rolls_per_depth,
			"affix_pool": pool,
			# Gold is the game's soft currency and never the token. Exported so the
			# server can one day mint it as it mints items; see decision 0019.
			"gold_chance": table.gold_chance,
			"gold_range": [table.gold_range.x, table.gold_range.y],
			"gold_per_depth": table.gold_per_depth,
			# How often it gives up a reagent, which the reagents say (decision 0039), and how
			# likely it is to hold a floor's books and other treasure (decision 0042).
			"reagent_chance": table.reagent_chance,
			"library_chance": table.library_chance,
			"treasure_weight": table.treasure_weight,
		}
	return {"tables": tables}


## What a floor hides, kind by kind: how many a floor holds on average, and from which floor.
## The server rolls each floor's treasure from these over the sources it declared. Decision 0042.
func _treasure() -> Dictionary:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var kinds: Array = []
	if catalogue.treasure != null:
		for kind in catalogue.treasure.kinds:
			if kind == null:
				continue
			(
				kinds
				. append(
					{
						"kind": kind.kind_name(),
						"rarity": int(kind.rarity),
						"tier": kind.tier,
						"rate": kind.rate,
						"rate_per_depth": kind.rate_per_depth,
						"min_depth": kind.min_depth,
						"max_depth": kind.max_depth,
					}
				)
			)
	return {"kinds": kinds}


## What the server needs to bound a floor: how much it may ever yield.
##
## Not the geometry. The server never reproduces a floor - see the loot manifest
## in decision 0012's successor - it only needs to know that a floor of this
## biome cannot produce more than this many claims.
func _floors() -> Dictionary:
	var biomes: Dictionary = {}
	for file in DirAccess.get_files_at(DUNGEON_DIR):
		if not file.ends_with(".tres"):
			continue
		var config: FloorConfig = load("%s/%s" % [DUNGEON_DIR, file]) as FloorConfig
		if config == null:
			continue
		var row: Dictionary = {
			"room_count": config.room_count,
			"container_count": config.container_count,
			"enemy_count": config.enemy_count,
			"locked_door_count": config.locked_door_count,
			"gold_pile_count": config.gold_pile_count,
			"gold_pile_range": [config.gold_pile_range.x, config.gold_pile_range.y],
			"gold_pile_per_depth": config.gold_pile_per_depth,
			"first_floor": config.first_floor,
			"creatures": _creatures(config),
		}
		row.merge(_caps(config))
		biomes[file.get_basename()] = row
	return {"biomes": biomes}


## The creatures a biome's floors are peopled with: each one's loot, how often it is chosen,
## and how many come together.
static func _creatures(config: FloorConfig) -> Array:
	var rows: Array = []
	for index in config.creatures.size():
		var creature: EnemyDefinition = config.creatures[index]
		if creature == null:
			continue
		(
			rows
			. append(
				{
					"id": String(creature.id),
					"loot_table": _table_name(creature.loot_table),
					"weight":
					(
						config.creature_weights[index]
						if index < config.creature_weights.size()
						else 1.0
					),
					"pack_size": maxi(1, creature.pack_size),
				}
			)
		)
	return rows


## The most of each kind of loot source a floor of [param config] holds, found by generating
## many and keeping the largest of each, with headroom. The server refuses a floor said to hold
## more than this, so a client cannot claim a floor of nothing but tombs; see decision 0036.
## How many of each container the same floors hold on average goes out beside the caps, for the
## economy simulation (decision 0041). Spawns and gold piles need no average: every floor of a
## biome is built with its configured count of each.
static func _caps(config: FloorConfig) -> Dictionary:
	var containers: Dictionary = {}
	var container_sums: Dictionary = {}
	var spawns_most: int = 0
	var gold_most: int = 0
	var total_most: int = 0
	var floors: int = 0
	var biggest_pack: int = 1
	for creature in config.creatures:
		if creature != null:
			biggest_pack = maxi(biggest_pack, creature.pack_size)
	for sample in CAP_SAMPLES:
		var result: FloorGenerator.Result = FloorGenerator.generate(
			config, DeterministicRng.new(sample + 1), maxi(1, config.first_floor), sample + 1
		)
		if not result.is_ok():
			continue
		var counts: Dictionary = {}
		var spawns: int = 0
		var gold: int = 0
		for room in result.plan.rooms:
			counts[URN_TABLE] = int(counts.get(URN_TABLE, 0)) + room.containers.size()
			for placement in room.definition.prop_points:
				if placement.definition != null and placement.definition.holds_loot():
					var table: String = _table_name(placement.definition.loot_table)
					counts[table] = int(counts.get(table, 0)) + 1
			spawns += room.enemy_spawns.size()
			gold += room.gold_piles.size()
		var total: int = 0
		for table: String in counts:
			containers[table] = maxi(int(containers.get(table, 0)), int(counts[table]))
			container_sums[table] = int(container_sums.get(table, 0)) + int(counts[table])
			total += int(counts[table])
		total_most = maxi(total_most, total)
		spawns_most = maxi(spawns_most, spawns)
		gold_most = maxi(gold_most, gold)
		floors += 1
	var capped: Dictionary = {}
	var means: Dictionary = {}
	for table: String in containers:
		capped[table] = _with_headroom(int(containers[table]))
		means[table] = _mean(int(container_sums[table]), floors)
	return {
		"container_caps": capped,
		"container_total_cap": _with_headroom(total_most),
		"body_cap": _with_headroom(spawns_most * biggest_pack),
		"gold_pile_cap": _with_headroom(gold_most),
		"container_means": means,
	}


## A per-floor average, to two places so the export reads the same every time.
static func _mean(total: int, floors: int) -> float:
	return snappedf(float(total) / float(maxi(1, floors)), 0.01)


static func _with_headroom(most: int) -> int:
	return most + ceili(float(most) * CAP_HEADROOM) + 1


static func _table_name(table: LootTable) -> String:
	return "" if table == null else table.resource_path.get_file().get_basename()


## Every class a character can be made of, its body's numbers and the kit it is given once, by
## item id: what the service mints a new character's kit from. Decision 0069.
func _classes() -> Dictionary:
	var classes: Array = []
	for definition in ClassRoster.shipped().classes:
		if definition == null:
			continue
		var kit: Array = []
		for item in definition.kit:
			if item != null:
				kit.append(String(item.id))
		(
			classes
			. append(
				{
					"id": String(definition.id),
					"display_name": definition.display_name,
					"playable": definition.playable,
					"health": definition.health,
					"stamina": definition.stamina,
					"mana": definition.mana,
					"move_multiplier": definition.move_multiplier,
					"carry_capacity": definition.carry_capacity,
					"kit": kit,
					"ammo": "" if definition.ammo == null else String(definition.ammo.id),
					"ammo_count": definition.ammo_count,
				}
			)
		)
	# How many choices each part of a look has, its body's own among them, and how many looks an
	# account keeps by name: what the service holds a look to (decision 0072).
	var parts: Dictionary = {}
	for part in CharacterLook.PARTS:
		parts[String(part)] = CharacterLook.choices(part)
	return {
		"classes": classes,
		"kit_condition": ClassKit.CONDITION,
		"kit_quality": ClassKit.QUALITY,
		"looks":
		{
			"parts": parts,
			"most_saved": CharacterLook.MOST_SAVED,
			"longest_name": CharacterLook.LONGEST_NAME,
		},
	}


## What the quartermaster sells, and for how much gold.
func _store() -> Dictionary:
	var stock: StoreStock = load(STORE)
	var offers: Array = []
	for offer in stock.offers:
		if offer != null and offer.definition != null:
			offers.append({"definition": String(offer.definition.id), "price": offer.price})
	return {"offers": offers}


## Writes one file, sorted and indented, so a diff is readable and an export
## that changed nothing produces no diff at all.
func _write(directory: String, name: String, payload: Dictionary) -> String:
	var document: Dictionary = {"schema_version": SCHEMA_VERSION}
	document.merge(payload)

	var path: String = "%s/%s" % [directory, name]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("could not write %s" % path)
		quit(1)
		return path
	file.store_string("%s\n" % JSON.stringify(document, "  ", true))
	file.close()
	return path
