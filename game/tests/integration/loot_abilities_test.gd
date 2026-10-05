extends GdUnitTestSuite
## Loot that changes how you play: abilities that fire on their triggers and hold while their
## conditions do, natures that resonate when enough worn pieces share them, and a comparison of
## any two items for the same part of the body.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const ITEMS: String = "res://src/resources/items/"
const WARRIOR: String = "res://src/resources/enemies/skeleton_warrior.tres"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(3434)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _player() -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.input_enabled = false
	return player


func _item(path: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(ITEMS + path))
	item.set_condition(1.0)
	return item


func _wear(player: Player, path: String) -> void:
	var item: ItemInstance = _item(path)
	_equipment(player).get_loadout().equip(item.get_slot(), item)


func _equipment(player: Player) -> Equipment:
	return player.get_node("Equipment")


func _abilities(player: Player) -> ItemAbilities:
	return _equipment(player).get_abilities()


func _settle() -> void:
	for frame in 3:
		await get_tree().process_frame


# --- The forge's items --------------------------------------------------------------------


func test_every_item_and_its_abilities_are_sound() -> void:
	var catalogue: ItemCatalogue = load(ITEMS + "catalogue.tres")
	assert_array(catalogue.describe_problems()).is_empty()
	var with_abilities: int = 0
	for definition in catalogue.definitions:
		assert_array(definition.describe_problems()).is_empty()
		if not definition.abilities.is_empty():
			with_abilities += 1
	assert_int(with_abilities).is_greater_equal(30)


func test_every_tier_has_new_gear_with_abilities() -> void:
	var catalogue: ItemCatalogue = load(ITEMS + "catalogue.tres")
	var by_tier: Dictionary = {}
	for definition in catalogue.definitions:
		if not definition.abilities.is_empty() and definition.is_wearable():
			by_tier[definition.tier] = int(by_tier.get(definition.tier, 0)) + 1
	for tier in range(1, 7):
		(
			assert_int(int(by_tier.get(tier, 0)))
			. override_failure_message("tier %d" % tier)
			. is_greater_equal(5)
		)


func test_every_new_item_is_drawn_and_modelled_through_its_look() -> void:
	var catalogue: ItemCatalogue = load(ITEMS + "catalogue.tres")
	for definition in catalogue.definitions:
		if definition.look == &"":
			continue
		(
			assert_bool(ItemArt.has_icon(definition.id))
			. override_failure_message(String(definition.id))
			. is_true()
		)
		(
			assert_bool(PropModels.has_model(definition.id))
			. override_failure_message(String(definition.id))
			. is_true()
		)
		assert_str(String(ItemLooks.resolve(definition.id))).is_equal(String(definition.look))


func test_every_nature_can_wake_its_resonances() -> void:
	var book: ResonanceBook = ResonanceBook.load_default()
	assert_array(book.describe_problems()).is_empty()
	var catalogue: ItemCatalogue = load(ITEMS + "catalogue.tres")
	for tag in book.tags():
		var carrying: Dictionary = {}
		for definition in catalogue.definitions:
			if definition.tags.has(tag):
				carrying[definition.slot] = true
		var deepest: int = 0
		for resonance in book.for_tag(tag):
			deepest = maxi(deepest, resonance.pieces_required)
		# Enough different places on the body carry the nature to wake its last rung.
		assert_int(carrying.size()).override_failure_message(String(tag)).is_greater_equal(deepest)


# --- Abilities ---------------------------------------------------------------------------


func test_an_on_hit_ability_burns_what_it_strikes() -> void:
	var player: Player = _player()
	_wear(player, "weapons/cinder_maul.tres")
	await _settle()
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(WARRIOR)
	_root.add_child(enemy)
	_abilities(player).fire(ItemAbility.Trigger.ON_HIT, enemy)
	assert_bool(enemy.get_combatant().get_burning().is_poisoned()).is_true()


func test_an_ability_waits_out_its_cooldown() -> void:
	var player: Player = _player()
	_wear(player, "weapons/cinder_maul.tres")
	await _settle()
	var fired: Array[ItemAbility] = []
	_abilities(player).fired.connect(func(ability: ItemAbility) -> void: fired.append(ability))
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(WARRIOR)
	_root.add_child(enemy)
	_abilities(player).fire(ItemAbility.Trigger.ON_HIT, enemy)
	_abilities(player).fire(ItemAbility.Trigger.ON_HIT, enemy)
	assert_int(fired.size()).is_equal(1)


func test_a_held_ability_holds_while_its_condition_does() -> void:
	var player: Player = _player()
	_wear(player, "armour/emberheart_pendant.tres")
	await _settle()
	assert_float(player.ability_damage_scale).is_equal_approx(1.08, 0.001)
	_equipment(player).get_loadout().equip(ItemSlot.Slot.ACCESSORY, null)
	await _settle()
	assert_float(player.ability_damage_scale).is_equal(1.0)


func test_shadow_gear_wards_only_without_a_light() -> void:
	var player: Player = _player()
	_wear(player, "armour/gloomweave_robe.tres")
	await _settle()
	var torch: Torch = player.get_torch()
	var lit: bool = player.is_carrying_torch() and torch != null and torch.lit
	var expected: float = 1.0 if lit else 0.9
	assert_float(player.get_combatant().ward).is_equal_approx(expected, 0.001)


func test_a_kill_boost_lasts_its_time_and_then_ends() -> void:
	var player: Player = _player()
	_wear(player, "armour/bannermans_mantle.tres")
	await _settle()
	_abilities(player).fire(ItemAbility.Trigger.ON_KILL)
	_abilities(player)._process(0.0)
	assert_float(player.ability_damage_scale).is_equal_approx(1.2, 0.001)
	_abilities(player)._process(6.0)
	assert_float(player.ability_damage_scale).is_equal(1.0)


func test_a_kill_heals_the_wearer() -> void:
	var player: Player = _player()
	_wear(player, "armour/signet_of_the_archive.tres")
	await _settle()
	var health: HealthPool = player.get_combatant().get_health()
	var packet: DamagePacket = DamagePacket.new(40.0, DamageType.Kind.BLUNT, 0.0)
	packet.origin = player.global_position + player.get_facing_vector() * 50.0
	player.receive_attack(packet)
	var hurt: float = health.get_current()
	_abilities(player).fire(ItemAbility.Trigger.ON_KILL)
	assert_float(health.get_current()).is_greater(hurt)


func test_a_ward_softens_every_blow() -> void:
	# One delver, struck before and after: two delvers in one run would share one set of gear.
	var player: Player = _player()
	await _settle()
	var health: HealthPool = player.get_combatant().get_health()
	var lost: Array[float] = []
	for wearing in [false, true]:
		if wearing:
			_wear(player, "armour/sentinel_plate.tres")
			await _settle()
		player.get_combatant().set_resistances(Resistances.new())
		health.heal(health.get_capacity())
		var before: float = health.get_current()
		var packet: DamagePacket = DamagePacket.new(40.0, DamageType.Kind.BLUNT, 0.0)
		packet.origin = player.global_position + player.get_facing_vector() * 50.0
		player.receive_attack(packet)
		lost.append(before - health.get_current())
	assert_float(player.get_combatant().ward).is_equal_approx(0.88, 0.001)
	assert_float(lost[1]).is_less(lost[0])


# --- Resonance -------------------------------------------------------------------------------


func test_two_pieces_of_one_nature_wake_its_resonance() -> void:
	var player: Player = _player()
	_wear(player, "weapons/drakefang_blade.tres")
	_wear(player, "armour/emberheart_pendant.tres")
	await _settle()
	var summary: EquipmentSummary = _equipment(player).get_summary()
	assert_int(int(summary.tag_counts.get(&"ember", 0))).is_equal(2)
	var woken: PackedStringArray = PackedStringArray()
	for resonance in summary.resonances:
		woken.append(resonance.display_name)
	assert_bool(woken.has("Kindled")).is_true()
	assert_bool(woken.has("Wildfire")).is_false()
	var ids: PackedStringArray = PackedStringArray()
	for ability in _abilities(player).get_abilities():
		ids.append(String(ability.id))
	assert_bool(ids.has("res_kindled")).is_true()


# --- Comparison ------------------------------------------------------------------------------


func test_two_helms_compare_number_by_number() -> void:
	var worn: ItemInstance = _item("armour/knight_helm.tres")
	var found: ItemInstance = _item("armour/candlewick_hood.tres")
	assert_bool(ItemComparison.comparable(worn, found)).is_true()
	var rows: Array[ItemComparison.Row] = ItemComparison.compare(worn, found)
	var texts: PackedStringArray = PackedStringArray()
	for row in rows:
		texts.append(row.text())
	var slash: ItemComparison.Row = null
	for row in rows:
		if row.label == "Slash":
			slash = row
	assert_object(slash).is_not_null()
	# A hood stops less than a helm: the change hurts, and says by how much.
	assert_float(slash.delta()).is_less(0.0)
	assert_int(slash.tone()).is_equal(ItemDescription.Tone.BAD)
	(
		assert_bool(
			" ".join(texts).contains("+ Wick.") or " ".join(texts).contains("+ Carrying a light")
		)
		. is_true()
	)


func test_only_items_for_the_same_place_compare() -> void:
	var helm: ItemInstance = _item("armour/knight_helm.tres")
	var sword: ItemInstance = _item("weapons/iron_sword.tres")
	assert_bool(ItemComparison.comparable(helm, sword)).is_false()
	assert_array(ItemComparison.compare(helm, sword)).is_empty()
	assert_bool(ItemComparison.comparable(helm, helm)).is_false()


func test_weapons_compare_their_blows_and_abilities() -> void:
	var old: ItemInstance = _item("weapons/iron_hammer.tres")
	var new: ItemInstance = _item("weapons/cinder_maul.tres")
	var rows: Array[ItemComparison.Row] = ItemComparison.compare(old, new)
	var labels: PackedStringArray = PackedStringArray()
	var gained: int = 0
	for row in rows:
		labels.append(row.label)
		if row.change > 0:
			gained += 1
	assert_bool(labels.has("Quick")).is_true()
	assert_bool(labels.has("Heavy")).is_true()
	# Its ability, and its nature.
	assert_int(gained).is_greater_equal(2)


func test_the_tooltip_shows_the_comparison_beside_the_item() -> void:
	var tooltip: ItemTooltip = auto_free(ItemTooltip.new())
	add_child(tooltip)
	tooltip.size = Vector2(960.0, 540.0)
	var worn: ItemInstance = _item("armour/knight_helm.tres")
	var held: ItemInstance = _item("armour/candlewick_hood.tres")
	tooltip.show_item(worn, Rect2(100.0, 100.0, 40.0, 40.0))
	tooltip.show_comparison(worn, held, "Taking the held instead:", held)
	assert_array(tooltip.get_comparison_lines()).is_not_empty()
	assert_bool(tooltip.get_comparison_box().intersects(tooltip.get_box())).is_false()
	tooltip.show_comparison(worn, _item("weapons/iron_sword.tres"), "x", held)
	assert_array(tooltip.get_comparison_lines()).is_empty()


func test_an_item_says_what_it_does_and_what_it_is() -> void:
	var said: PackedStringArray = PackedStringArray()
	for line in ItemDescription.describe(_item("weapons/cinder_maul.tres")):
		said.append(line.text)
	var all: String = " ".join(said)
	assert_bool(all.contains("Ignite")).is_true()
	assert_bool(all.contains("Nature: Ember")).is_true()
	assert_bool(all.contains("Kindled")).is_true()
