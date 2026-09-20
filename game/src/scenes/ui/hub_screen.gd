class_name HubScreen
extends Control
## Between runs: the stash, what you are taking in, and the door down.
##
## The roadmap's "entry loadout". This is where a run is decided, before anything
## is at risk: what comes out of the stash, what goes in the safe box, and
## whether it is worth carrying at all.
##
## Everything a run brought home has already been settled by the time this is
## drawn. [Profile] owns that; this screen only shows the result and lets the
## player pack for the next one.
##
## Reuses [GridView] and [InventoryCursor] unchanged from the pack screen, so
## moving an item between the stash and a bag obeys exactly the rules that move
## it inside one. The cursor's guarantee matters more here than anywhere else in
## the game: this is the only screen where a dropped item would be gone for good
## rather than lying on a dungeon floor.
##
## Wearing armour is still the pack screen's job, one keypress into the run. At
## 320x180 there is not room for a worn column beside two grids, and splitting
## them costs nothing: nothing can hurt you in the hub.

## Emitted when the player commits to a run.
signal descended(entry: CarriedLoadout)

const BAG_WIDTH: int = 10
const BAG_HEIGHT: int = 6

const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)
const COLOUR_WARNING: Color = Color(0.88, 0.52, 0.30, 1.0)

## What the next run is taking in. Built here and handed to [RunState] on
## descending, so the run owns it from the moment it begins.
var _entry: CarriedLoadout = null

var _cursor: InventoryCursor = InventoryCursor.new()
var _economy: EconomyProvider = null

@onready var _stash_view: GridView = %StashView
@onready var _bag_view: GridView = %BagView
@onready var _safe_view: GridView = %SafeView
@onready var _balance: PixelLabel = %Balance
@onready var _weight: PixelLabel = %Weight
@onready var _held: PixelLabel = %Held
@onready var _message: PixelLabel = %Message


func _ready() -> void:
	_entry = CarriedLoadout.new(BAG_WIDTH, BAG_HEIGHT)
	if _economy == null:
		_economy = LocalEconomyProvider.new(Profile.data)

	_cursor.changed.connect(refresh)
	Profile.changed.connect(refresh)

	_stash_view.setup(Profile.data.stash, _cursor)
	_bag_view.setup(_entry.bag, _cursor)
	_safe_view.setup(_entry.safe_box, _cursor)

	_stash_view.cell_pressed.connect(_on_cell_pressed.bind(Profile.data.stash))
	_bag_view.cell_pressed.connect(_on_cell_pressed.bind(_entry.bag))
	_safe_view.cell_pressed.connect(_on_cell_pressed.bind(_entry.safe_box))

	for view: GridView in [_stash_view, _bag_view, _safe_view]:
		view.hovered_cell_changed.connect(func(_cell: Vector2i) -> void: _redraw())

	refresh()


## Chooses what this screen spends through, before it enters the tree.
##
## The screen used to construct its own [LocalEconomyProvider], which made it
## the one place in the game where the provider seam could not actually be used:
## there was no way to hand it anything else. Phase 9 needs to hand it a
## provider that talks to the server, and a test needs to hand it one that talks
## to nothing. Left unset, it still builds the local one, so nothing that does
## not care has to know.
func set_economy(economy: EconomyProvider) -> void:
	_economy = economy


## The loadout the next run will carry. For tests and for the descend button.
func get_entry_loadout() -> CarriedLoadout:
	return _entry


## Whether an item is currently in hand rather than in a container.
##
## A real state, not a detail: a refused drop leaves the item held, and anything
## counting what the player owns has to look here too or it will conclude the
## item was destroyed.
func is_holding_item() -> bool:
	return _cursor.is_holding()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("rotate_item"):
		_cursor.rotate_held()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("insure_item"):
		insure_held()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("upgrade_item"):
		upgrade_held()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("repair_item"):
		repair_held()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("organ_surgery"):
		operate()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		descend()
		get_viewport().set_input_as_handled()
	elif _is_right_click(event):
		_return_held()
		get_viewport().set_input_as_handled()


## Buys cover on whatever is in hand.
##
## On the held item rather than on a whole bag, because the owner's rule is a
## premium per item and because a policy is attached to one instance: insuring
## "a sword" would quietly cover every sword you own.
##
## Cover lasts until it pays out. A run you survive does not consume it, which is
## what makes insuring a favourite weapon once a sensible thing to do rather than
## a toll on every descent.
func insure_held() -> bool:
	var item: ItemInstance = _cursor.get_item()
	if item == null or Profile.data.policy_for(item) != null:
		return false

	var premium: int = ItemValue.insurance_premium(item)
	var payment: EconomyResult = _economy.try_spend(
		premium, &"insurance", "insure:%s" % item.item_id
	)
	if not payment.is_ok():
		_say("cannot afford %d to insure that" % premium)
		return false

	# The premium is already taken, so the policy is recorded without charging
	# again. Profile.insure would spend a second time.
	Profile.data.policies.append(InsurancePolicy.new(item, premium))
	_say("insured %s for %d" % [item.get_display_name(), premium])
	refresh()
	return true


## Turns a held torch into the lantern it names, for currency.
##
## The torch is consumed and replaced in hand, so the upgrade is one gesture and
## the player is never briefly holding neither.
func upgrade_held() -> bool:
	var item: ItemInstance = _cursor.get_item()
	if not LightUpgrade.can_upgrade(item):
		return false

	var result: LightUpgrade.Result = LightUpgrade.upgrade(
		item, Profile.get_catalogue(), _economy, "upgrade:%s" % item.item_id
	)
	if not result.is_ok():
		_say("cannot afford %d to upgrade that" % LightUpgrade.cost_of(item))
		return false

	# Straight back into the hand the torch was in.
	_cursor.replace_held(result.upgraded)
	_say(result.describe())
	refresh()
	return true


## Mends the item in hand, for currency.
##
## In place rather than replaced, so the sword a player has been carrying for
## three floors is still that sword afterwards. The idempotency key names the
## instance and the condition it was at, so holding the key down repairs once
## and then refuses, while a genuinely second repair after more wear is a
## different request and goes through.
func repair_held() -> bool:
	var item: ItemInstance = _cursor.get_item()
	if not Repair.can_repair(item):
		_say("nothing in hand worth mending")
		return false

	var price: int = Repair.cost_of(item)
	var key: String = "repair:%s:%d" % [item.item_id, roundi(item.condition * 1000.0)]
	var result: Repair.Result = Repair.repair(item, _economy, key)
	if not result.is_ok():
		_say("cannot afford %d to mend that" % price)
		return false

	_say(result.describe())
	refresh()
	return true


## Installs the organ in hand, or takes out the one already fitted.
##
## One key for both, because they are the same table and you can only be doing
## one of them: holding an organ means you are here to have it put in, and
## holding nothing means you are here to have it taken out.
func operate() -> bool:
	var held: ItemInstance = _cursor.get_item()
	return _install(held) if OrganSurgery.is_organ(held) else _remove()


## The organ currently fitted, or [code]null[/code].
func get_installed_organ() -> ItemInstance:
	return Profile.data.installed_organ


func _install(held: ItemInstance) -> bool:
	var result: OrganSurgery.Result = OrganSurgery.install(
		held, Profile.data.installed_organ, _economy, "surgery:%s" % held.item_id
	)
	if not result.is_ok():
		_say(result.refusal)
		return false

	# Out of the hand and into the body. The hand is cleared rather than the
	# organ being left held, or it would still be there to put in a bag as well.
	_cursor.take_out_of_hand()
	Profile.data.installed_organ = result.installed
	Profile.save_profile()

	_say("installed %s for %d" % [result.installed.get_display_name(), result.spent])
	refresh()
	return true


func _remove() -> bool:
	var current: ItemInstance = Profile.data.installed_organ
	if current == null:
		return false

	var result: OrganSurgery.Result = OrganSurgery.remove(
		current, _economy, "removal:%s" % current.item_id
	)
	if not result.is_ok():
		_say(result.refusal)
		return false

	if not Profile.data.deposit(result.returned):
		# Refusing rather than dropping it. An organ taken out with nowhere to
		# put it would be destroyed by the operation that was meant to save it.
		_economy.credit(result.spent, &"organ_removal_refund", "refund:%s" % current.item_id)
		_say("no room in the stash for it")
		return false

	Profile.data.installed_organ = null
	Profile.save_profile()

	_say("removed %s for %d" % [result.returned.get_display_name(), result.spent])
	refresh()
	return true


func _is_right_click(event: InputEvent) -> bool:
	var click: InputEventMouseButton = event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT


## Begins a run with whatever is packed.
##
## Anything still in hand goes back first. Descending while holding an item would
## otherwise take it out of the world entirely: it is in no grid, so it reaches
## neither the stash nor the run.
func descend() -> void:
	_return_held()
	Profile.save_profile()

	RunState.start_run(DeterministicRng.seed_from_text(""), _entry)
	descended.emit(_entry)
	SceneRouter.goto(SceneRouter.DUNGEON)


## Moves an item between containers, or within one.
##
## The same two click model as the pack screen: pick up, then put down. Which
## grid each click belongs to is the only thing this screen adds, and it is what
## makes taking something out of the stash and dropping it in a bag one gesture
## rather than a special transfer command.
func _on_cell_pressed(cell: Vector2i, grid: InventoryGrid) -> void:
	if _cursor.is_holding():
		_cursor.drop_on_grid(grid, cell)
	else:
		_cursor.take_from_grid(grid, cell)
	refresh()


func _return_held() -> void:
	if _cursor.is_holding():
		# Back to the stash rather than where it came from. The stash is the one
		# container that is always there and always has room to be checked.
		_cursor.cancel(Profile.data.stash, null)
	refresh()


## Redraws everything from the current state of the containers.
##
## Public because the grids can be changed by something other than a click on
## this screen, and a screen that only repaints when clicked shows a stale bag.
func refresh() -> void:
	if not is_node_ready():
		return

	_balance.text = "%d coin" % _economy.get_balance()

	var carried: float = _entry.carried_weight()
	_weight.text = "%.1f kg packed" % carried
	_weight.ink = COLOUR_WARNING if carried > _entry.worn.base_carry_capacity else COLOUR_TEXT

	var item: ItemInstance = _cursor.get_item()
	_held.text = "" if item == null else "holding %s" % item.get_display_name()

	_redraw()


func _redraw() -> void:
	_stash_view.queue_redraw()
	_bag_view.queue_redraw()
	_safe_view.queue_redraw()


## Puts a line on screen about what just happened.
##
## Buying something is the one thing in this screen with no visible consequence
## in a grid, so a refusal for want of funds would otherwise look like a key that
## does nothing.
func _say(text: String) -> void:
	_message.text = text
