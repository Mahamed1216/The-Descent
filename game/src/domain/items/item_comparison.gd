class_name ItemComparison
extends RefCounted
## Two items for the same part of the body, side by side: what changes if [code]candidate[/code]
## takes [code]current[/code]'s place. Every number either has, as it is now and as it would be
## with the difference, coloured by whether the change helps; then the abilities and natures
## gained and lost. The tooltip shows it beside an item while another is held over it. See
## decision 0034.


## One line of a comparison: a number as it is and as it would be, or an ability or a nature
## gained or lost.
class Row:
	extends RefCounted

	var label: String = ""
	var before: float = 0.0
	var after: float = 0.0
	var more_is_better: bool = true
	## A row that is an ability or a nature rather than a number: one for gained, minus one for
	## lost.
	var change: int = 0

	## How much the number moves.
	func delta() -> float:
		return after - before

	## Whether the change helps, hurts, or is neither.
	func tone() -> ItemDescription.Tone:
		if change != 0:
			return ItemDescription.Tone.GOOD if change > 0 else ItemDescription.Tone.BAD
		if is_zero_approx(snappedf(delta(), 0.01)):
			return ItemDescription.Tone.STAT
		var helps: bool = (delta() > 0.0) == more_is_better
		return ItemDescription.Tone.GOOD if helps else ItemDescription.Tone.BAD

	## As the tooltip prints it: "Slash 32>40 +8", or "+ On a kill: heal 12".
	func text() -> String:
		if change != 0:
			return "%s %s" % ["+" if change > 0 else "-", label]
		var moved: String = _signed(delta())
		if is_zero_approx(snappedf(delta(), 0.01)):
			moved = "="
		return "%s %s>%s %s" % [label, _number(before), _number(after), moved]

	static func _number(value: float) -> String:
		if is_equal_approx(value, roundf(value)):
			return "%d" % roundi(value)
		return "%.1f" % value

	static func _signed(value: float) -> String:
		return ("+" if value > 0.0 else "-") + _number(absf(value))


## Whether [param current] and [param candidate] go on the same part of the body, so one can
## take the other's place.
static func comparable(current: ItemInstance, candidate: ItemInstance) -> bool:
	if current == null or candidate == null or current == candidate:
		return false
	if current.definition == null or candidate.definition == null:
		return false
	if not current.definition.is_wearable() or not candidate.definition.is_wearable():
		return false
	return current.definition.slot == candidate.definition.slot


## What changes if [param candidate] takes [param current]'s place: every number either has,
## then abilities and natures gained and lost. Nothing for two that cannot swap.
static func compare(current: ItemInstance, candidate: ItemInstance) -> Array[Row]:
	var rows: Array[Row] = []
	if not comparable(current, candidate):
		return rows
	var was: Array[Array] = _numbers(current)
	var will: Array[Array] = _numbers(candidate)
	var labels: Array[String] = []
	for entry in was + will:
		if not labels.has(entry[0]):
			labels.append(entry[0])
	for label in labels:
		var row: Row = Row.new()
		row.label = label
		var old: Array = _find(was, label)
		var new: Array = _find(will, label)
		row.before = 0.0 if old.is_empty() else float(old[1])
		row.after = 0.0 if new.is_empty() else float(new[1])
		row.more_is_better = bool((new if not new.is_empty() else old)[2])
		# Only what changes: the point is to see the difference at a glance.
		if is_equal_approx(row.before, row.after):
			continue
		rows.append(row)
	rows.append_array(_changes(_abilities_of(current), _abilities_of(candidate)))
	rows.append_array(_changes(_tags_of(current), _tags_of(candidate)))
	return rows


## Every number [param item] has worth comparing, in reading order, as [label, value,
## whether more is better]. Short labels: the tooltip is narrow.
static func _numbers(item: ItemInstance) -> Array[Array]:
	var stats: ItemStats = item.get_stats()
	var base: ItemDefinition = item.definition
	var found: Array[Array] = []
	var weapon: WeaponItem = base as WeaponItem
	if weapon != null:
		if weapon.light != null:
			found.append(["Quick", weapon.light.damage * stats.damage_scale, true])
		if weapon.heavy != null:
			found.append(["Heavy", weapon.heavy.damage * stats.damage_scale, true])
		found.append(["Guard brk", stats.guard_break_scale * 100.0, true])
		found.append(["Light", weapon.gives_light / ItemDescription.TILE, true])
	if base is ArmourItem:
		found.append(["Slash", stats.reduction_slash * 100.0, true])
		found.append(["Pierce", stats.reduction_pierce * 100.0, true])
		found.append(["Blunt", stats.reduction_blunt * 100.0, true])
		found.append(["Stagger", stats.reduction_stagger * 100.0, true])
		found.append(["Poison", stats.reduction_poison * 100.0, true])
		found.append(["Fire", stats.reduction_fire * 100.0, true])
		found.append(["Noise%", stats.noise_multiplier * 100.0, false])
		found.append(["Speed%", stats.move_multiplier * 100.0, true])
		found.append(["Stam%", stats.stamina_multiplier * 100.0, false])
		found.append(["Carry", stats.carry_capacity_bonus, true])
	var shield: ShieldItem = base as ShieldItem
	if shield != null and shield.guard != null:
		found.append(["Block%", shield.guard.damage_reduction * 100.0, true])
		found.append(["Arc", shield.guard.arc_degrees, true])
		found.append(["Parry ms", shield.guard.parry_window * 1000.0, true])
	var light: LightItem = base as LightItem
	if light != null:
		found.append(["Light", light.light_radius / ItemDescription.TILE, true])
	found.append(["Weight", snappedf(stats.weight, 0.1), false])
	found.append(["Cond%", item.condition * 100.0, true])
	# Whole numbers, as the item's own description prints them; weight keeps its tenth.
	for entry in found:
		if entry[0] != "Weight":
			entry[1] = roundf(float(entry[1]))
	return found


static func _find(entries: Array[Array], label: String) -> Array:
	for entry in entries:
		if entry[0] == label:
			return entry
	return []


## Rows for what [param after] has that [param before] lacks (gained), and the other way round
## (lost), by text.
static func _changes(before: PackedStringArray, after: PackedStringArray) -> Array[Row]:
	var rows: Array[Row] = []
	for text in after:
		if not before.has(text):
			var gained: Row = Row.new()
			gained.label = text
			gained.change = 1
			rows.append(gained)
	for text in before:
		if not after.has(text):
			var lost: Row = Row.new()
			lost.label = text
			lost.change = -1
			rows.append(lost)
	return rows


static func _abilities_of(item: ItemInstance) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for ability in item.definition.abilities:
		if ability != null:
			found.append(ability.describe())
	return found


static func _tags_of(item: ItemInstance) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for tag in item.definition.tags:
		found.append(String(tag).capitalize())
	return found
