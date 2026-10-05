class_name Equipment
extends Node
## What an actor is carrying and wearing, and everything that follows from it.
##
## The single place equipment turns into consequences. It owns the [Inventory]
## and the [Loadout], and whenever either changes it recomposes once and pushes
## the results outward: encumbrance to the player, resistances to its
## [Combatant], and the weapon its swings come from.
##
## Nothing here happens on a tick. Composition runs on an equipment change and
## the result is held until the next one.
##
## An actor begins with whatever is authored on the node, so combat is unchanged
## until something is actually equipped. Armour arrives from loot.

## Emitted whenever the composed totals change.
signal recomputed(summary: EquipmentSummary)

## Grid width in cells.
@export_range(1, 20, 1) var grid_width: int = 10

## Grid height in cells.
@export_range(1, 20, 1) var grid_height: int = 6

## Carrying capacity before equipment adds to it, in kilograms.
@export_range(1.0, 200.0, 0.5) var base_carry_capacity: float = 22.0

## The armour sets whose bonuses this actor can earn.
@export var armour_sets: Array[ArmourSet] = []

## What the actor starts holding. Rolled into an instance on ready.
@export var starting_weapon: WeaponItem

## The light the actor starts with, on the same terms as the weapon.
##
## A run that walked in with nothing gets a torch, because the alternative is
## descending into a dungeon with no light at all, which is not a hard start but
## a broken one.
@export var starting_light: LightItem

var _inventory: Inventory
var _loadout: Loadout
var _summary: EquipmentSummary = null

## Guards against re-entry. Recomposing sets the carrying capacity, which the
## inventory reports as a change, which would recompose again.
var _recomputing: bool = false
var _abilities: ItemAbilities = null

## The actor's own resistance profile, captured before armour is composed on.
var _base_resistances: Resistances = null


func _ready() -> void:
	_inventory = Inventory.new(grid_width, grid_height, base_carry_capacity)
	_loadout = Loadout.new(armour_sets, base_carry_capacity)

	# A run owns its items and this node borrows them, so walking downstairs does
	# not empty the bag. Adopted rather than copied: a copy needs writing back on
	# every way out of a floor, and the one that gets forgotten loses a run.
	var carried: CarriedLoadout = _adopt_run_items()

	_inventory.changed.connect(_recompute)
	_loadout.changed.connect(_recompute)

	if _should_arm(carried):
		if starting_weapon != null:
			_loadout.equip(ItemSlot.Slot.WEAPON, ItemInstance.new(starting_weapon))
		if starting_light != null:
			_loadout.equip(starting_light.slot, ItemInstance.new(starting_light))
	_recompute()


## Whether to hand this actor the weapon authored on the node.
##
## Only an actor that arrived with nothing at all. A run that is already carrying
## something chose its own loadout in the hub, and handing it a free sword on
## every floor would make descending a way to duplicate weapons.
##
## The empty-run case is not dead: the sandbox, the tests and launching straight
## into a dungeon during development all begin a run that never passed through a
## hub, and an unarmed player there is just broken rather than interesting.
func _should_arm(carried: CarriedLoadout) -> bool:
	if _loadout.get_weapon() != null:
		return false
	return carried == null or carried.chosen_items().is_empty()


## Points this node at the run's carried items, if a run is active.
##
## Returns the adopted loadout, or [code]null[/code] when there is no run, which
## is the case in the sandbox and in most tests.
func _adopt_run_items() -> CarriedLoadout:
	var carried: CarriedLoadout = RunState.carried
	if carried == null:
		return null

	_inventory.adopt_grid(carried.bag)
	_loadout = carried.worn
	_loadout.configure(armour_sets, base_carry_capacity)
	return carried


func get_inventory() -> Inventory:
	return _inventory


func get_loadout() -> Loadout:
	return _loadout


## The run's safe box, or [code]null[/code] outside a run.
##
## Not a third container on this node: it belongs to the run, because what it
## promises is about surviving a death rather than about being carried.
func get_safe_box() -> InventoryGrid:
	return null if RunState.carried == null else RunState.carried.safe_box


## The composed totals. Never null once ready.
func get_summary() -> EquipmentSummary:
	if _summary == null:
		_summary = _loadout.summarise()
	return _summary


## The weapon the actor's swings come from, or [code]null[/code] if unarmed.
func get_weapon() -> WeaponItem:
	return _loadout.get_weapon()


## Damage multiplier from the held weapon, after its rolls and condition.
func get_damage_scale() -> float:
	var held: ItemInstance = _loadout.get_item(ItemSlot.Slot.WEAPON)
	return 1.0 if held == null else held.get_stats().damage_scale


## How loud this actor is, from armour and traits. Zero is silent.
func get_noise_multiplier() -> float:
	return get_summary().get_noise_multiplier()


## Carried weight over capacity, which is what the movement curve consumes.
func get_load_ratio() -> float:
	return _inventory.get_load_ratio()


## Tries to pick something up.
func try_pick_up(item: ItemInstance) -> bool:
	# A reagent goes into the satchel, counted, never into the pack: it takes no cell, so it is
	# never refused for want of room. Decision 0039.
	if item != null and item.definition is ReagentItem:
		var carried: CarriedLoadout = RunState.carried
		if carried == null:
			return false
		carried.satchel.add(item.definition.id, 1)
		return true
	return _inventory.try_add(item)


## Takes a draught out of the bag to be drunk, or returns [code]null[/code] when
## there is none.
##
## The issued one first, when there is one: it goes back at the end of the run
## anyway, so drinking it before one the player carried in costs them nothing.
func take_draught() -> ItemInstance:
	var grid: InventoryGrid = _inventory.get_grid()
	var chosen: InventoryGrid.Placement = null
	for placement in grid.get_placements():
		if placement.item == null or not placement.item.definition is DraughtItem:
			continue
		if chosen == null or (placement.item.issued and not chosen.item.issued):
			chosen = placement
	if chosen == null:
		return null
	var drunk: ItemInstance = _inventory.take(grid.index_at(chosen.origin))
	_report_used(drunk)
	return drunk


## The first thing in the bag [param matches] says yes to, or [code]null[/code].
## [param matches] takes an [ItemDefinition].
func find_in_bag(matches: Callable) -> ItemInstance:
	for item in _inventory.get_items():
		if item != null and item.definition != null and matches.call(item.definition):
			return item
	return null


## Takes [param item] out of the bag. Returns whether it was there to take.
func take_from_bag(item: ItemInstance) -> bool:
	var grid: InventoryGrid = _inventory.get_grid()
	for placement in grid.get_placements():
		if placement.item == item:
			var taken: bool = _inventory.take(grid.index_at(placement.origin)) != null
			if taken:
				_report_used(item)
			return taken
	return false


## Tells the server [param item] was used up, so extraction cannot bring it home.
static func _report_used(item: ItemInstance) -> void:
	if item != null and Online.is_online():
		Online.use_item(item)


## How many draughts the bag holds.
func count_draughts() -> int:
	var count: int = 0
	for item in _inventory.get_items():
		if item != null and item.definition is DraughtItem:
			count += 1
	return count


## How many items of kind [param id] the bag holds, for a belt slot to show.
func count_kind(id: StringName) -> int:
	var count: int = 0
	for item in _inventory.get_items():
		if item != null and item.definition != null and item.definition.id == id:
			count += 1
	return count


## How the actor wearing this guards without a shield, or null for one that cannot.
func own_guard() -> BlockProfile:
	var player: Player = get_parent() as Player
	return null if player == null else player.get_combatant().get_own_block_profile()


## Recomposes now.
##
## For anything that edits the grid or the loadout directly, which the inventory
## screen does because packing is a placement rather than a transfer. The armour
## on the body and the weight in the bag both have consequences, and they are
## applied when the dust settles rather than on every mouse move.
func refresh() -> void:
	_recompute()


## Moves an item out of the bag and onto the body.
##
## Anything displaced goes back into the bag, and the whole move is refused if
## it will not fit, so equipping can never quietly destroy what it replaced.
func equip_from_inventory(index: int) -> bool:
	var item: ItemInstance = _inventory.take(index)
	if item == null:
		return false

	var displaced: ItemInstance = _loadout.equip(item.get_slot(), item)
	if displaced == item:
		# Refused, because it does not belong in that slot. Put it back.
		_inventory.try_add(item)
		return false

	if displaced != null and not _inventory.try_add(displaced):
		# No room for what came off. Undo the whole move rather than lose it.
		_loadout.equip(displaced.get_slot(), displaced)
		_inventory.try_add(item)
		return false

	_recompute()
	return true


## Takes something off and puts it in the bag. Refuses when there is no room.
func unequip_to_inventory(slot: int) -> bool:
	var item: ItemInstance = _loadout.get_item(slot)
	if item == null or _inventory.get_grid().is_full_for(item):
		return false

	_loadout.unequip(slot)
	_inventory.try_add(item)
	_recompute()
	return true


func _recompute() -> void:
	if _recomputing:
		return
	_recomputing = true

	_summary = _loadout.summarise()
	_inventory.set_capacity(_summary.carry_capacity)
	_apply_to_actor()

	_recomputing = false
	recomputed.emit(_summary)


## The light being carried, as the item it is: the body's before the hand's, as the loadout
## chooses it.
func _held_light() -> ItemInstance:
	for slot in [ItemSlot.Slot.LIGHT, ItemSlot.Slot.OFFHAND]:
		var held: ItemInstance = _loadout.get_item(slot)
		if held != null and held.definition is LightItem:
			return held
	return null


## Pushes the totals out to the actor that owns this.
func _apply_to_actor() -> void:
	var player: Player = get_parent() as Player
	if player == null:
		return

	player.carried_load_ratio = _inventory.get_load_ratio()
	player.weapon = _loadout.get_weapon()
	player.noise_multiplier = _summary.get_noise_multiplier()

	# Weight and armour slow an actor for two different reasons, so both are
	# pushed. Without this pair the Knight set would be heavy and nothing else,
	# and the difference between plate and leather would be invisible in play.
	player.equipment_move_multiplier = _summary.get_move_multiplier()
	player.stamina_cost_multiplier = _summary.get_stamina_multiplier()

	# Read from the held instance rather than the composed summary: the summary
	# multiplies every equipped item's damage scale together, and a breastplate
	# has no business changing how hard a sword hits.
	var held: ItemInstance = _loadout.get_item(ItemSlot.Slot.WEAPON)
	var stats: ItemStats = null if held == null else held.get_stats()
	player.weapon_damage_scale = 1.0 if stats == null else stats.damage_scale
	player.weapon_guard_break_scale = 1.0 if stats == null else stats.guard_break_scale

	# The shield before the light: with a shield in the hand the light has nothing to be
	# held in, and the player needs to know which to say when F is pressed.
	var held_off: ItemInstance = _loadout.get_item(ItemSlot.Slot.OFFHAND)
	var shield: ShieldItem = null if held_off == null else held_off.definition as ShieldItem
	player.shield = shield
	player.set_light_item(_loadout.get_light())
	player.held_dyes = {
		&"weapon": DyeBook.tint_of(held),
		&"shield": DyeBook.tint_of(held_off) if shield != null else Color.WHITE,
		&"light": DyeBook.tint_of(_held_light()),
	}

	_feed_abilities(player)

	var combat: Combatant = player.get_combatant()
	if combat == null:
		return

	# Composed with the actor's own profile rather than replacing it. A
	# creature's body and the armour on it are independent facts: a skeleton
	# resists piercing because of what it is, and its breastplate resists
	# slashing because of what it is wearing. Both apply.
	if _base_resistances == null:
		_base_resistances = combat.resistances
	combat.set_resistances(Resistances.combine(_base_resistances, _summary.to_resistances()))

	# A shield in the off hand is how the actor guards while it is held, and
	# putting it down gives the actor its own guard back.
	combat.use_guard(null if shield == null else shield.guard)


## Hands the abilities of everything worn, and of every resonance woken, to the delver's
## [ItemAbilities], made the first time it is needed. Bound a frame later: the delver's own
## body is not ready while its equipment is first counted.
func _feed_abilities(player: Player) -> void:
	if _abilities == null:
		_abilities = ItemAbilities.new()
		_abilities.name = "ItemAbilities"
		player.add_child.call_deferred(_abilities)
		_abilities.bind.call_deferred(player)
	_abilities.set_abilities(_summary.abilities)


## The delver's abilities in force, or null before any were counted.
func get_abilities() -> ItemAbilities:
	return _abilities
