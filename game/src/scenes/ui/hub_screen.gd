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
## Wearing found armour is still the pack screen's job, one keypress into the run. At
## 320x180 there is not room for a worn column beside two grids, and splitting
## them costs nothing: nothing can hurt you in the hub.

## Emitted when the player commits to a run.
signal descended(entry: CarriedLoadout)

const BAG_WIDTH: int = 10
const BAG_HEIGHT: int = 6

const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)
const COLOUR_WARNING: Color = Color(0.88, 0.52, 0.30, 1.0)

## How long after the first press a second one throws the thing away.
const DISCARD_SECONDS: float = 3.0

## Binding cannot be undone, so it too takes a second press within this long.
const BIND_SECONDS: float = 3.0

## What the quartermaster sells, for gold.
const STOCK: String = "res://src/resources/store/quartermaster.tres"

## What the next run is taking in. Built here and handed to [RunState] on
## descending, so the run owns it from the moment it begins.
var _entry: CarriedLoadout = null

var _cursor: InventoryCursor = InventoryCursor.new()
var _economy: EconomyProvider = null

## Whether a paid act is waiting on an answer.
##
## From Phase 9d a spend can take a round trip, and a player holding a key down
## would otherwise send four repairs before the first one came back. The
## idempotency key means the server charges once regardless, but four requests
## and four messages on screen is not what anybody asked for.
var _busy: bool = false

## One of each offer, made once, so the description box can describe what the
## quartermaster sells before anybody buys it.
var _offer_samples: Dictionary = {}

# What a first press offered to throw away, and until when a second press does it.
var _discarding: ItemInstance = null
var _discard_until: float = 0.0
var _binding: ItemInstance = null
var _bind_until: float = 0.0

## Making a character, opened over the camp when there is no living one; decision 0069.
var _character_panel: CharacterPanel = null

@onready var _stash_view: GridView = %StashView
@onready var _bag_view: GridView = %BagView
@onready var _safe_view: GridView = %SafeView
@onready var _balance: PixelLabel = %Balance
@onready var _weight: PixelLabel = %Weight
@onready var _held: PixelLabel = %Held
@onready var _message: PixelLabel = %Message
@onready var _store: StorePanel = %Store
@onready var _contracts: ContractBoard = %Contracts
@onready var _tooltip: ItemTooltip = %Tooltip
@onready var _dyes: DyePanel = %Dyes
@onready var _rerolls: RerollPanel = %Rerolls


func _ready() -> void:
	_entry = CarriedLoadout.new(BAG_WIDTH, BAG_HEIGHT)
	AudioService.play_ambience(&"")
	AudioService.play_music(&"music_hub")
	if _economy == null:
		# The session's provider rather than one of this screen's own. Two
		# providers over one balance is two opinions about what a player owns.
		_economy = Economy.provider()
	_economy.balance_changed.connect(func(_balance_now: int) -> void: refresh())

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

	_store.stock = load(STOCK) as StoreStock
	_store.buy_requested.connect(buy)
	_store.sell_requested.connect(sell_held)

	_dyes.dye_chosen.connect(_on_dye_chosen)
	_dyes.wash_chosen.connect(_on_wash_chosen)
	_rerolls.reroll_chosen.connect(_on_reroll_chosen)

	_contracts.collect_requested.connect(collect_contract)
	_contracts.hovered_changed.connect(_on_contract_hovered)
	if not GameApi.enabled:
		_contracts.show_note("The contract board is kept at the vault. Play online to take one.")

	_character_panel = CharacterPanel.attach(self, _say)

	refresh()
	await _sync_with_server()
	if not _character_panel.ask() and PartyPanel.sent_to_camp:
		_say(PartyPanel.CAMP_NOTE)
	PartyPanel.sent_to_camp = false


## Online, the stash and gold are the server's: fetched on arriving, and shown once here.
func _sync_with_server() -> void:
	if not GameApi.enabled:
		return
	if not await Online.ensure_signed_in():
		_say("Could not reach the vault; playing offline.")
		return
	if await Online.pull_stash(Profile.data):
		refresh()
	var finished: PackedStringArray = Online.take_finished_contracts()
	if not finished.is_empty():
		_say("Contract done: %s. Collect it at the board." % ", ".join(finished))
	await _refresh_contracts(true)


## Collects a finished contract at the board: gold for a routine one, coin for a hard one.
func collect_contract(entry: ContractEntry) -> void:
	if _busy or entry == null or not entry.is_collectable():
		return
	_busy = true
	var answer: GameApi.Response = await CampApi.collect_contract(entry.id, entry.period)
	_busy = false
	if answer.is_ok():
		_say("%s: paid %s." % [entry.title, entry.reward_text()])
	else:
		_say(_contract_refusal(answer))
	await _after_payment()
	await _refresh_contracts(false)


## Reads the board again. Arriving, it also collects anything an earlier board still owes,
## which would otherwise have nowhere on this one to be clicked.
func _refresh_contracts(collect_owed: bool) -> void:
	var body: Dictionary = await CampApi.fetch_contracts()
	if body.is_empty():
		_contracts.show_note("The contract board could not be read; try again later.")
		return
	var owed: Array = body.get("owed", []) as Array
	if collect_owed and not owed.is_empty():
		for row: Variant in owed:
			var entry: ContractEntry = ContractEntry.from_dictionary(row as Dictionary)
			await CampApi.collect_contract(entry.id, entry.period)
		_say("Paid what earlier contracts were owed.")
		await _after_payment()
		body = await CampApi.fetch_contracts()
	_contracts.show_board(body, Time.get_unix_time_from_system())


## Gold and coin as the server now has them, after a contract paid.
func _after_payment() -> void:
	await Online.pull_stash(Profile.data)
	var remote: RemoteEconomyProvider = _economy as RemoteEconomyProvider
	if remote != null:
		await remote.refresh()
	refresh()


func _on_contract_hovered(entry: ContractEntry) -> void:
	if entry != null:
		_say(entry.text)


## What to tell the player when the board would not pay.
static func _contract_refusal(answer: GameApi.Response) -> String:
	var words: Dictionary = {
		"unfunded": "The treasury pays no coin for contracts yet.",
		"account_cap": "You have drawn all the coin contracts pay today. It waits for you.",
		"treasury_cap": "The treasury has paid all it pays today. It waits for you.",
		"treasury_empty": "The treasury is empty.",
		"expired": "That contract's payment has lapsed.",
		"not_complete": "That contract is not finished.",
	}
	return str(words.get(answer.error_code(), "Could not reach the vault; try again."))


func _process(_delta: float) -> void:
	_update_tooltip()


## Buys one of [param offer] into the stash, for gold.
func buy(offer: StoreOffer) -> Store.Outcome:
	if Online.is_online():
		_buy_on_server(offer)
		return Store.Outcome.PENDING
	var outcome: Store.Outcome = Store.buy(Profile.data, offer)
	match outcome:
		Store.Outcome.BOUGHT:
			_say("Bought a %s." % offer.definition.display_name.to_lower())
		Store.Outcome.TOO_POOR:
			_say("Not enough gold: it costs %d." % offer.price)
		Store.Outcome.NO_ROOM:
			_say("The stash is full.")
		_:
			_say("That is not for sale.")
	refresh()
	return outcome


## Sells whatever is in hand to the quartermaster. Returns the gold paid, or zero.
##
## The item is only let go of once he has agreed to a price, so a refusal leaves it
## in hand rather than losing it.
func sell_held() -> int:
	var held: ItemInstance = _cursor.get_item()
	if held == null:
		_say("Pick something up, then drop it here to sell it.")
		return 0
	var price: int = Store.sell_price(held, _store.stock)
	if price <= 0:
		_say("The quartermaster will not buy that.")
		return 0
	_cursor.take_out_of_hand()
	if Online.is_online():
		_sell_on_server(held)
		return price
	Store.sell(Profile.data, held, _store.stock)
	_say("Sold for %d gold." % price)
	refresh()
	return price


## Buys from the quartermaster through the server, which takes the gold and places the item.
func _buy_on_server(offer: StoreOffer) -> void:
	var answer: GameApi.Response = await CampApi.buy(offer.definition.id)
	if answer.is_ok():
		_say("Bought a %s." % offer.definition.display_name.to_lower())
		await Online.pull_stash(Profile.data)
	elif answer.status == 402:
		_say("Not enough gold: it costs %d." % offer.price)
	elif answer.error_code() == "no_room":
		_say("The stash is full.")
	else:
		_say("The quartermaster could not sell that.")
	refresh()


## Sells through the server, which pays the gold. A refusal puts the item back where it was.
func _sell_on_server(item: ItemInstance) -> void:
	var answer: GameApi.Response = await CampApi.sell(item)
	if answer.is_ok():
		_say("Sold for %d gold." % int(answer.body.get("price", 0)))
	else:
		_say("The quartermaster will not buy that.")
	await Online.pull_stash(Profile.data)
	refresh()


## Describes the item in hand, or whatever the pointer is over: in a grid, or on
## the quartermaster's shelf.
func _update_tooltip() -> void:
	if _tooltip == null:
		return
	# The dyer's tray and the re-roll bench cover the screen's middle; a description over either
	# would hide it.
	if (_dyes != null and _dyes.is_open()) or (_rerolls != null and _rerolls.is_open()):
		_tooltip.clear()
		return
	var pointer: Vector2 = get_local_mouse_position()
	var held: ItemInstance = _cursor.get_item()
	var views: Array[GridView] = [_stash_view, _bag_view, _safe_view]
	var grids: Array[InventoryGrid] = [Profile.data.stash, _entry.bag, _entry.safe_box]
	for index in views.size():
		var cell: Vector2i = views[index].get_hovered_cell()
		var placement: InventoryGrid.Placement = grids[index].placement_at(cell)
		if placement == null:
			continue
		# Something held over an item for the same part of the body: that item, and beside it
		# what changes if the held one takes its place.
		if held != null and not ItemComparison.comparable(placement.item, held):
			break
		var cells: Rect2 = Rect2(
			Vector2(placement.origin * GridView.CELL_SIZE),
			Vector2(placement.footprint() * GridView.CELL_SIZE)
		)
		_tooltip.show_item(
			placement.item, Rect2(views[index].position + cells.position, cells.size)
		)
		if held != null:
			_tooltip.show_comparison(placement.item, held, "Taking the held instead:", held)
		else:
			_tooltip.clear_comparison()
		return
	if held != null:
		_tooltip.show_item(held, Rect2(pointer, Vector2.ONE * 8.0))
		_tooltip.clear_comparison()
		return
	var offer: StoreOffer = _store.hovered_offer()
	if offer != null and offer.definition != null:
		if not _offer_samples.has(offer):
			var sample: ItemInstance = ItemInstance.new(offer.definition)
			sample.set_condition(1.0)
			_offer_samples[offer] = sample
		var row: Rect2 = _store.offer_rect(_store.stock.offers.find(offer))
		# To the left of the shelf, which runs to the edge of the screen.
		_tooltip.show_item(
			_offer_samples[offer], Rect2(_store.position + row.position, Vector2(1.0, row.size.y))
		)
		return
	_tooltip.clear()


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


## Keys to acts.
##
## The paid acts are coroutines now and are started rather than awaited: there
## is nothing for this to do with the answer, and each one puts its own line on
## screen. A second press while one is in flight is refused by [member _busy]
## rather than queued.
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
	elif event.is_action_pressed("bind_item"):
		bind_held()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dye_item"):
		open_dyes()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reroll_item"):
		open_rerolls()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("drop_item"):
		throw_away()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		# Taken first: descending leaves the hub, and the tree with it.
		get_viewport().set_input_as_handled()
		descend()
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		leave_to_menu()
	elif _is_right_click(event):
		_return_held()
		get_viewport().set_input_as_handled()


## Throws away the item in hand, or the one the pointer is over in the stash, the bag or the
## safe box. Nothing in the camp catches it, so it is gone for good: the first press only says
## so, and a second press on the same thing within [constant DISCARD_SECONDS] does it.
## Whether it was thrown away.
func throw_away() -> bool:
	var grid: InventoryGrid = null
	var index: int = -1
	var item: ItemInstance = _cursor.get_item()
	if item == null:
		var views: Array[GridView] = [_stash_view, _bag_view, _safe_view]
		var grids: Array[InventoryGrid] = [Profile.data.stash, _entry.bag, _entry.safe_box]
		for which in views.size():
			var placement: InventoryGrid.Placement = grids[which].placement_at(
				views[which].get_hovered_cell()
			)
			if placement != null and placement.item != null:
				grid = grids[which]
				index = grid.index_at(placement.origin)
				item = placement.item
				break
	if item == null:
		_say("Pick something up, or point at it, to throw it away.")
		return false
	var now: float = Time.get_ticks_msec() / 1000.0
	if item != _discarding or now > _discard_until:
		_discarding = item
		_discard_until = now + DISCARD_SECONDS
		_say(
			(
				"Press %s again to throw the %s away for good."
				% [RunHud.key_label(&"drop_item"), item.get_display_name().to_lower()]
			)
		)
		return false
	_discarding = null
	if grid == null:
		_cursor.take_out_of_hand()
	else:
		grid.take(index)
	if Online.is_online() and not item.issued:
		CampApi.discard(item)
	AudioService.play(&"ui_back")
	_say("Thrown away: the %s." % item.get_display_name().to_lower())
	Profile.save_profile()
	refresh()
	return true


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
	if item == null or Profile.data.policy_for(item) != null or not _begin(item):
		return false

	var premium: int = ItemValue.insurance_premium(item)
	var payment: EconomyResult = await (
		_economy.spend(premium, &"insurance", GameApi.new_key()).settled()
	)
	_busy = false
	if not payment.is_ok():
		_say(_refusal(payment, "%d to insure that" % premium))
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
	if not LightUpgrade.can_upgrade(item) or not _begin(item):
		return false

	var result: LightUpgrade.Result = await LightUpgrade.upgrade(
		item, Profile.get_catalogue(), _economy, GameApi.new_key()
	)
	_busy = false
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
## three floors is still that sword afterwards.
##
## The idempotency key is minted fresh for each press. It used to be built from
## the item and the condition it was at, which made "the same request" mean
## "the same item in the same state" - so holding the key down repaired once,
## but a retry after a dropped connection also read as the same request and was
## silently refused rather than resolved. [member _busy] handles the held key,
## which is what it was actually for, and a fresh key lets a genuine retry be
## recognised as one.
func repair_held() -> bool:
	var item: ItemInstance = _cursor.get_item()
	if not Repair.can_repair(item):
		_say("nothing in hand worth mending")
		return false
	# Rare and below is the basic repair, for gold; Epic and above the high-tier one, for coin.
	if not Repair.is_high_tier(item):
		return await _repair_for_gold(item)
	if not _begin(item):
		return false

	var price: int = Repair.cost_of(item)
	var result: Repair.Result = await Repair.repair(item, _economy, GameApi.new_key())
	_busy = false
	if not result.is_ok():
		_say("cannot afford %d to mend that" % price)
		return false

	_say(result.describe())
	refresh()
	return true


## The basic repair: mends the item in hand for gold, as the quartermaster does.
func _repair_for_gold(item: ItemInstance) -> bool:
	var price: int = Repair.cost_of(item)
	if Online.is_online():
		var answer: GameApi.Response = await CampApi.repair_for_gold(item)
		if not answer.is_ok():
			_say(
				(
					"cannot afford %d gold to mend that" % price
					if answer.status == 402
					else "the quartermaster could not mend that"
				)
			)
			return false
		item.set_condition(1.0)
		Profile.data.gold = maxi(0, int(answer.body.get("gold", Profile.data.gold)))
	else:
		var result: Repair.Result = Repair.repair_for_gold(item, Profile.data)
		if not result.is_ok():
			_say("cannot afford %d gold to mend that" % price)
			return false
	_say("mended %s for %d gold" % [item.get_display_name(), price])
	refresh()
	return true


## Binds the item in hand to its owner, for coin: a death then sends it home broken instead of
## taking it, and it can never be dropped or traded. It cannot be undone, so the first press only
## says so, and a second press on the same item within [constant BIND_SECONDS] does it.
func bind_held() -> bool:
	var item: ItemInstance = _cursor.get_item()
	if item != null and item.bound:
		_say("%s is already bound to you" % item.get_display_name())
		return false
	if not Binding.can_bind(item):
		_say("hold a piece of gear to bind it")
		return false
	var now: float = Time.get_ticks_msec() / 1000.0
	if _binding != item or now > _bind_until:
		_binding = item
		_bind_until = now + BIND_SECONDS
		_say(
			(
				"B again to bind %s for %d coin. It cannot be undone."
				% [item.get_display_name(), Binding.cost_of(item)]
			)
		)
		return false
	_binding = null
	if not _begin(item):
		return false
	var price: int = Binding.cost_of(item)
	var result: Binding.Result = await Binding.bind(item, _economy, GameApi.new_key())
	_busy = false
	if not result.is_ok():
		_say(_refusal(EconomyResult.new(result.reason, 0), "%d to bind that" % price))
		return false
	_say(
		"bound %s for %d coin: a death will send it home broken" % [item.get_display_name(), price]
	)
	refresh()
	return true


## Opens the dyer's tray for the item in hand.
func open_dyes() -> bool:
	var item: ItemInstance = _cursor.get_item()
	if not DyeBook.can_dye(item):
		_say("hold a piece of gear to dye it")
		return false
	_dyes.open(item, DyeBook.load_default())
	return true


func _on_dye_chosen(dye: DyeDefinition) -> void:
	var item: ItemInstance = _cursor.get_item()
	if item == null or not _begin(item):
		return
	var remote: RemoteEconomyProvider = _economy as RemoteEconomyProvider
	if remote != null:
		remote.target_detail = {"dye": String(dye.id)}
	var payment: EconomyResult = await DyeBook.apply(item, dye, _economy, GameApi.new_key())
	if remote != null:
		remote.target_detail = {}
	_busy = false
	if not payment.is_ok():
		_say(_refusal(payment, "%d to dye that" % dye.price))
		return
	_say("dyed %s %s for %d coin" % [item.get_display_name(), dye.display_name, dye.price])
	refresh()


## Opens the re-roll bench for the gear in hand. Decision 0045.
func open_rerolls() -> bool:
	var item: ItemInstance = _cursor.get_item()
	if not Reroll.is_rerollable(item):
		_say("hold a piece of gear to re-roll it")
		return false
	_rerolls.open(item)
	return true


## Re-rolls the item in hand, once the bench has had its second click. The server draws the new
## affixes online and says what it drew; offline they are drawn here.
func _on_reroll_chosen() -> void:
	var item: ItemInstance = _cursor.get_item()
	if not Reroll.can_reroll(item) or not _begin(item):
		return
	var quality: float = item.quality
	var affixes: Array[AffixDefinition] = item.affixes.duplicate()
	var value: int = ItemValue.market_value(item)
	var price: int = Reroll.price(item)
	var payment: EconomyResult = await (
		_economy.spend(price, &"reroll", GameApi.new_key()).settled()
	)
	_busy = false
	if not payment.is_ok():
		_say(_refusal(payment, "%d to re-roll that" % price))
		return
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var remote: RemoteEconomyProvider = _economy as RemoteEconomyProvider
	if remote != null:
		var answered: Variant = remote.last_answer.get("item", null)
		if answered is Dictionary:
			Reroll.take(item, Online.item_from_server(answered as Dictionary, catalogue))
	else:
		Reroll.apply_local(
			item,
			catalogue.library.rules.rarity_table,
			catalogue.affixes,
			DeterministicRng.new(randi())
		)
	Profile.save_profile()
	_rerolls.show_result(quality, affixes, value)
	_say("re-rolled %s for %d coin" % [item.get_display_name(), price])
	refresh()


func _on_wash_chosen() -> void:
	var item: ItemInstance = _cursor.get_item()
	if item == null or item.dye == &"":
		_say("nothing to wash out")
		return
	if Online.is_online() and not await CampApi.wash(item):
		_say("could not reach the vault; try again")
		return
	DyeBook.wash(item)
	_say("washed %s back to its own colours" % item.get_display_name())
	refresh()


## Installs the organ in hand, or takes out the one already fitted.
##
## One key for both, because they are the same table and you can only be doing
## one of them: holding an organ means you are here to have it put in, and
## holding nothing means you are here to have it taken out.
func operate() -> bool:
	var held: ItemInstance = _cursor.get_item()
	if OrganSurgery.is_organ(held):
		return await _install(held)
	return await _remove()


## The organ currently fitted, or [code]null[/code].
func get_installed_organ() -> ItemInstance:
	return Profile.data.installed_organ


func _install(held: ItemInstance) -> bool:
	if not _begin(held):
		return false

	var result: OrganSurgery.Result = await OrganSurgery.install(
		held, Profile.data.installed_organ, _economy, GameApi.new_key()
	)
	_busy = false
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
	# Room first, before anything is paid, as the server checks it: an organ taken out with
	# nowhere to go would be paid for with nowhere to be.
	if not Profile.data.stash.find_fit(current).found:
		_say("no room in the stash for it")
		return false
	if not _begin(current):
		return false

	var result: OrganSurgery.Result = await OrganSurgery.remove(
		current, _economy, GameApi.new_key()
	)
	_busy = false
	if not result.is_ok():
		_say(result.refusal)
		return false

	if not Profile.data.deposit(result.returned):
		# Refusing rather than dropping it. An organ taken out with nowhere to
		# put it would be destroyed by the operation that was meant to save it.
		#
		# The refund is only possible offline: decision 0013 gave the server no
		# way to pay a player, so against a server this charge is not refunded
		# and the room is checked first instead. Checking first is the better
		# shape and is what the server-side removal does.
		var refund: EconomyResult = await (
			_economy.credit(result.spent, &"organ_removal_refund", GameApi.new_key()).settled()
		)
		if not refund.is_ok():
			Log.error("Hub", "an organ removal could not be refunded: %s" % refund.describe())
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
	if _character_panel.ask():  # Nobody goes down without a character; decision 0069.
		return
	Profile.save_profile()
	if Online.is_online():
		_descend_with_others()
		return

	RunState.start_run(DeterministicRng.seed_from_text(""), _entry)
	descended.emit(_entry)
	SceneRouter.goto(SceneRouter.DUNGEON)


## Online, every descent is among others (decision 0055): the bag and the safe box go with the
## player into an instance, carried out of the stash by the service, and the camp's stash is sent
## its new arrangement once the packed gear has left it. What the run comes to is the service's,
## and the camp reads the stash back when the player returns.
func _descend_with_others() -> void:
	var carry: Array[ItemInstance] = _items_of(_entry.bag)
	carry.append_array(_items_of(_entry.safe_box))
	_say("Finding the way down...")
	var seat: Dictionary = await Online.play(carry, _items_of(_entry.safe_box))
	if seat.has("error"):
		_say(_why_not(str(seat["error"])))
		return
	# The run carries them now: what comes home is read back from the server afterwards.
	_entry.bag.clear()
	_entry.safe_box.clear()
	await Online.push_stash(Profile.data.stash)
	descended.emit(_entry)
	OnlineFloor.pending = seat
	SceneRouter.goto(OnlineFloor.SCENE)


## What a refusal to go down means, to the player.
static func _why_not(refusal: String) -> String:
	match refusal:
		"needs_name":
			return "Choose a name before going down among others."
		"needs_character":
			return "Make a character before going down."
		"not_entitled":
			return "The way down is for holders of the token."
		"cannot_carry", "safe_box_too_full":
			return "The vault refused what was packed."
		"unreachable", "offline":
			return "The vault does not answer."
		"client_outdated":
			return "This build is too old to go down. Get build %s." % GameApi.outdated_minimum
		"terms_needed":
			return "Accept the beta's terms first: the main menu asks."
		"not_invited":
			return "This account needs an invite code: the main menu asks for it."
		"account_suspended":
			return "This account is suspended."
	return "The way down is closed for now."


static func _items_of(grid: InventoryGrid) -> Array[ItemInstance]:
	var items: Array[ItemInstance] = []
	for placement in grid.get_placements():
		if placement.item != null:
			items.append(placement.item)
	return items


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


## Unpacks and goes back to the main menu. False, staying here, if the stash has no room
## for everything that was packed.
##
## The bag and the safe box exist only on this screen until a run takes them, so leaving
## with them packed would lose whatever was in them. Everything goes back into the stash
## first, and nothing moves at all unless all of it fits.
func leave_to_menu() -> bool:
	_return_held()
	if not unpack():
		_message.text = "The stash is too full to unpack into"
		_message.ink = COLOUR_WARNING
		return false
	Profile.save_profile()
	if Online.is_online():
		Online.push_stash(Profile.data.stash)
	SceneRouter.goto_main_menu()
	return true


## Moves everything packed back into the stash. False, moving nothing, if it would not all
## fit.
func unpack() -> bool:
	var packed: Array[ItemInstance] = []
	for grid in [_entry.bag, _entry.safe_box]:
		for placement in (grid as InventoryGrid).get_placements():
			packed.append(placement.item)
	if packed.is_empty():
		return true
	# Tried on a copy first, so a stash that fills halfway through changes nothing. The
	# copy only records where things would go, so it can hold the same items.
	var stash: InventoryGrid = Profile.data.stash
	var trial: InventoryGrid = InventoryGrid.new(stash.get_size().x, stash.get_size().y)
	for placement in stash.get_placements():
		trial.place(placement.item, placement.origin, placement.rotated)
	for item in packed:
		if trial.place_auto(item) == InventoryGrid.NONE:
			return false
	for grid in [_entry.bag, _entry.safe_box]:
		var bag: InventoryGrid = grid
		for placement in bag.get_placements():
			# Taken by the id of whatever sits at its corner: ids count up with every
			# placing and are never reused, so the first is not necessarily nought.
			stash.place_auto(bag.take(bag.index_at(placement.origin)))
	refresh()
	return true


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
	# The satchel at home: what the crucible draws on beside the stash. Decision 0039.
	var reagents: int = Profile.data.satchel.total()
	if reagents > 0:
		_balance.text += "   %d reagents" % reagents
	# The chronicle: how much of the Ancient City's history has been read and brought out.
	var learned: int = Profile.data.discoveries.size()
	if learned > 0:
		var book: LoreBook = LoreBook.load_default()
		var whole: int = 0 if book == null else book.entries.size()
		_balance.text += "   chronicle %d of %d" % [learned, whole]

	var carried: float = _entry.carried_weight()
	_weight.text = "%.1f kg packed" % carried
	_weight.ink = COLOUR_WARNING if carried > _entry.worn.base_carry_capacity else COLOUR_TEXT

	var item: ItemInstance = _cursor.get_item()
	_held.text = "" if item == null else "holding %s" % item.get_display_name()
	_store.show_state(Profile.data.gold, item)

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


## Claims the screen for one paid act, or refuses because one is already going.
##
## Returns false rather than queueing. A player who presses repair twice wants
## one repair, not two in a row, and the second press happening a second later
## would be a charge they did not watch themselves make.
func _begin(item: ItemInstance) -> bool:
	if _busy:
		return false
	if item == null:
		return false

	# The server prices and applies against the item's own row, so it has to
	# know which item this is about. Set immediately before the spend, because
	# the provider interface has no room for a subject; see the note on
	# `RemoteEconomyProvider.target_item_id`.
	var remote: RemoteEconomyProvider = _economy as RemoteEconomyProvider
	if remote != null:
		remote.target_item_id = item.item_id

	_busy = true
	return true


## What to tell the player about a refusal.
##
## A failed connection and a refused purchase are different problems and need
## different words: one is "try again in a moment" and the other is "you cannot
## afford it". Telling somebody the wrong one sends them to do the wrong thing.
func _refusal(payment: EconomyResult, what: String) -> String:
	if payment.can_retry():
		return "could not reach the vault; try again"
	return "cannot afford %s" % what
