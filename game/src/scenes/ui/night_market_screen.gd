class_name NightMarketScreen
extends Control
## The Night Market, where players sell each other what they found, made or won, for the token:
## at a fixed price or at auction. Decision 0043.
##
## Its own section of the main menu, beside the crucible, in three pages: what is for sale, what
## to sell from the stash ([MarketSellPage]), and the player's own listings, bids and what waits
## to be collected. It draws and forwards. [MarketApi] asks the server, which decides every
## listing, sale and bid, holds bids in escrow and takes the fee; nothing here moves a token or an
## item. There is no market offline: a trade is between two players, and only the server can
## stand between them.

enum Tab { BROWSE, SELL, MINE }

## A trade waiting for its second click, so a slip of the mouse never spends coin.
enum Armed { NONE, BUY, BID }

const TAB_NAMES: Array[String] = ["FOR SALE", "SELL", "MINE"]
const HINTS: String = "Tab pages   LMB choose   Wheel scroll or set   F5 refresh   Esc back"

const TABS_AT: Vector2 = Vector2(30.0, 46.0)
const TAB_SIZE: Vector2 = Vector2(110.0, 20.0)
## What is for sale: the filter chips, in the order of [enum MarketFilters.Filter], the search,
## the page, and where the rows start under them.
const CHIPS: Array[Rect2] = [
	Rect2(30.0, 76.0, 116.0, 18.0),
	Rect2(152.0, 76.0, 104.0, 18.0),
	Rect2(262.0, 76.0, 128.0, 18.0),
	Rect2(396.0, 76.0, 104.0, 18.0),
]
const SEARCH: Rect2 = Rect2(30.0, 98.0, 360.0, 18.0)
const PAGE_BACK: Rect2 = Rect2(396.0, 98.0, 22.0, 18.0)
const PAGE_ON: Rect2 = Rect2(478.0, 98.0, 22.0, 18.0)
const BROWSE_ROWS_AT: float = 122.0
## The bid at the foot of the pane, beside its button.
const BID_FIELD: Rect2 = Rect2(575.0, 398.0, 230.0, 22.0)
const BID_BUTTON: Rect2 = Rect2(811.0, 398.0, 119.0, 22.0)

var _economy: EconomyProvider = null
var _trading: bool = false
var _busy: bool = false
var _tab: Tab = Tab.BROWSE
var _filters: MarketFilters = MarketFilters.new()
var _sell: MarketSellPage = MarketSellPage.new()
var _listings: Array[MarketListing] = []
var _chosen: MarketListing = null
var _bid: int = 0
var _armed: Armed = Armed.NONE
## The words that armed it, taken back when it is disarmed without a trade.
var _prompt: String = ""
## What the keys type into, other than the sell page's prices: the search, or the bid.
var _typing_search: bool = false
var _typing_bid: bool = false
## Whether the next digit typed replaces the bid rather than going on its end.
var _fresh: bool = false
## The player's own page, row by row: headings, notes, listings and items to collect.
var _mine_rows: Array[Dictionary] = []
var _scroll: int = 0
## Counts the reads asked for, so an answer to an old one is not shown over a newer one.
var _asked: int = 0
var _message: String = "Choose something to see it. A trade that spends coin takes two clicks."
var _message_colour: Color = MarketPainter.COLOUR_TEXT
var _hover: Vector2 = Vector2(-1.0, -1.0)

@onready var _tooltip: ItemTooltip = %Tooltip


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	AudioService.play_ambience(&"")
	AudioService.play_music(&"music_hub")
	if _economy == null:
		_economy = Economy.provider()
	_sell.said.connect(_say)
	_sell.changed.connect(queue_redraw)
	_sell.listed.connect(_after_trade)
	_sell.rebuild(Profile.data.stash)
	# The time left on every listing counts down while the market is open.
	var clock: Timer = Timer.new()
	clock.wait_time = 1.0
	clock.timeout.connect(queue_redraw)
	add_child(clock)
	clock.start()
	queue_redraw()
	_open()


## Signs in and reads the market, or says why it is closed.
func _open() -> void:
	if not GameApi.enabled:
		_say(MarketApi.CLOSED, MarketPainter.COLOUR_WARNING)
		return
	if not await Online.ensure_signed_in():
		_say("Could not reach the vault; the market is closed.", MarketPainter.COLOUR_WARNING)
		return
	_trading = true
	_sell.trading = true
	_economy = Economy.provider()
	await Online.pull_stash(Profile.data)
	_sell.rebuild(Profile.data.stash)
	await _refresh_balance()
	refresh()


func set_economy(economy: EconomyProvider) -> void:
	_economy = economy


func get_tab() -> Tab:
	return _tab


## Turns to [param tab], and reads it afresh.
func set_tab(tab: Tab) -> void:
	if tab != _tab:
		AudioService.play(&"ui_move")
	_tab = tab
	_scroll = 0
	_stop_typing()
	_sell.stop_typing()
	_disarm()
	if tab == Tab.SELL:
		_sell.rebuild(Profile.data.stash)
	queue_redraw()
	refresh()


func get_filters() -> MarketFilters:
	return _filters


func get_sell_page() -> MarketSellPage:
	return _sell


func get_message() -> String:
	return _message


func get_chosen() -> MarketListing:
	return _chosen


func get_bid() -> int:
	return _bid


## Whether the market is open: signed in to the vault, which stands between every trade.
func is_trading() -> bool:
	return _trading


## Shows [param found] as what is for sale.
func show_listings(found: Array[MarketListing]) -> void:
	_listings = found
	_scroll = 0
	queue_redraw()


## Chooses [param listing] to see in the pane, and asks the server for its item's history.
func choose(listing: MarketListing) -> void:
	_disarm()
	_chosen = listing
	_bid = maxi(listing.least_bid, MarketSellForm.LEAST_PRICE)
	queue_redraw()
	if not _trading:
		return
	var told: MarketListing = await MarketApi.detail(listing.id)
	if told == null or _chosen == null or _chosen.id != told.id:
		return
	# Only the player's own page knows their bid; the listing alone does not say it.
	told.my_bid = listing.my_bid
	_chosen = told
	_bid = maxi(_bid, told.least_bid)
	queue_redraw()


## Reads the page in front of the player afresh from the server.
func refresh() -> void:
	if not _trading:
		return
	_asked += 1
	var asked: int = _asked
	match _tab:
		Tab.BROWSE:
			var found: Array[MarketListing] = await MarketApi.browse(_filters.to_query())
			if asked == _asked:
				show_listings(found)
		Tab.MINE:
			var mine: Dictionary = await MarketApi.mine()
			if asked == _asked:
				_mine_rows_from(mine)
		Tab.SELL:
			await Online.pull_stash(Profile.data)
			_sell.rebuild(Profile.data.stash)


## Buys the chosen listing outright, at its price or its buy-now price.
func buy() -> void:
	_armed = Armed.NONE
	if _chosen == null or not _chosen.can_buy_now() or not _can_trade():
		return
	var listing: MarketListing = _chosen
	_busy = true
	_say("Asking the vault...")
	var answer: Dictionary = await MarketApi.buy(listing)
	_busy = false
	if not answer["ok"]:
		_say(answer["words"], MarketPainter.COLOUR_WARNING)
		return
	AudioService.play(&"coins")
	var paid: String = MarketListing.amount_text(listing.price)
	_say(
		"Bought %s for %s; it is in the stash." % [listing.item.get_display_name(), paid],
		MarketPainter.COLOUR_GOOD
	)
	_chosen = answer["listing"] as MarketListing
	await _after_trade()


## Bids the amount set on the chosen auction. The coin is held until the bid is beaten, when it
## comes back, or wins.
func bid() -> void:
	_armed = Armed.NONE
	if _chosen == null or not _chosen.can_bid() or not _can_trade():
		return
	var amount: int = _bid
	_busy = true
	_say("Asking the vault...")
	var answer: Dictionary = await MarketApi.bid(_chosen, amount)
	_busy = false
	if not answer["ok"]:
		_say(answer["words"], MarketPainter.COLOUR_WARNING)
		return
	AudioService.play(&"ui_accept")
	_say(
		(
			"Your bid of %s leads. It is held until it is beaten, or wins."
			% MarketListing.amount_text(amount)
		),
		MarketPainter.COLOUR_GOOD
	)
	var told: MarketListing = answer["listing"] as MarketListing
	if told != null:
		told.my_bid = amount
		_chosen = told
		_bid = maxi(told.least_bid, MarketSellForm.LEAST_PRICE)
	await _after_trade()


## Takes the chosen listing, the player's own, off the market while nobody has bid on it.
func withdraw() -> void:
	if _chosen == null or not _chosen.can_withdraw() or not _can_trade():
		return
	_busy = true
	var answer: Dictionary = await MarketApi.withdraw(_chosen)
	_busy = false
	if not answer["ok"]:
		_say(answer["words"], MarketPainter.COLOUR_WARNING)
		return
	_say(
		(
			"Taken down; it is back in the stash."
			if answer["placed"]
			else "Taken down. There was no room in the stash: collect it from MINE."
		),
		MarketPainter.COLOUR_GOOD
	)
	_chosen = answer["listing"] as MarketListing
	await _after_trade()


## Takes [param item], waiting at the market, into the stash.
func collect(item: ItemInstance) -> void:
	if not _can_trade():
		return
	_busy = true
	var answer: Dictionary = await MarketApi.collect(item)
	_busy = false
	if not answer["ok"]:
		_say(answer["words"], MarketPainter.COLOUR_WARNING)
		return
	AudioService.play(&"ui_accept")
	_say("%s is in the stash." % item.get_display_name(), MarketPainter.COLOUR_GOOD)
	await _after_trade()


## Whether a trade may be asked for now, saying why not when the market is closed.
func _can_trade() -> bool:
	if not _trading:
		_say(MarketApi.CLOSED, MarketPainter.COLOUR_WARNING)
		return false
	return not _busy


## After a trade the stash, the balance and the page are the server's again.
func _after_trade() -> void:
	await Online.pull_stash(Profile.data)
	_sell.rebuild(Profile.data.stash)
	await _refresh_balance()
	if _tab != Tab.SELL:
		refresh()


func _refresh_balance() -> void:
	var remote: RemoteEconomyProvider = _economy as RemoteEconomyProvider
	if remote != null:
		await remote.refresh()
	queue_redraw()


func _mine_rows_from(mine: Dictionary) -> void:
	_mine_rows.clear()
	_scroll = 0
	queue_redraw()
	if mine.is_empty():
		_say("Could not reach the vault; try again.", MarketPainter.COLOUR_WARNING)
		return
	var waiting: Array = mine.get("collect", [])
	if not waiting.is_empty():
		_mine_rows.append({"heading": "TO COLLECT"})
		_mine_rows.append_array(waiting)
	var selling: Array = mine.get("selling", [])
	var open: int = 0
	for listing: Variant in selling:
		open += 1 if (listing as MarketListing).is_open() else 0
	_mine_rows.append(
		{"heading": "SELLING, %d OF %d OPEN" % [open, MarketListing.MOST_OPEN_LISTINGS]}
	)
	_add_listing_rows(selling, "Nothing listed.")
	_mine_rows.append({"heading": "BIDDING"})
	_add_listing_rows(mine.get("bidding", []), "No bids.")


func _add_listing_rows(listings: Array, none: String) -> void:
	if listings.is_empty():
		_mine_rows.append({"note": none})
	for listing: Variant in listings:
		_mine_rows.append({"listing": listing})


func _say(text: String, colour: Color = MarketPainter.COLOUR_TEXT) -> void:
	_message = text
	_message_colour = colour
	queue_redraw()


# --- Input --------------------------------------------------------------------------------------


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and _is_typing():
		get_viewport().set_input_as_handled()
		if _tab == Tab.SELL:
			_sell.type_key(key)
		else:
			_type(key)
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		SceneRouter.goto_main_menu()
		return
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		set_tab(wrapi(_tab + (-1 if key.shift_pressed else 1), 0, TAB_NAMES.size()) as Tab)
	elif key.keycode == KEY_F5:
		get_viewport().set_input_as_handled()
		refresh()


func _is_typing() -> bool:
	return _sell.is_typing() if _tab == Tab.SELL else (_typing_search or _typing_bid)


## A key while the search or the bid is being typed: Enter or Escape stops, Backspace takes off
## the last character, and one the field can hold goes on the end.
func _type(key: InputEventKey) -> void:
	if key.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
		_stop_typing()
		return
	var letter: String = "" if key.echo or key.unicode == 0 else String.chr(key.unicode)
	if _typing_search:
		if key.keycode == KEY_BACKSPACE:
			_filters.erase_letter()
		elif letter != "":
			_filters.type_letter(letter)
	elif key.keycode == KEY_BACKSPACE:
		_bid /= 10
		_fresh = false
	elif letter.is_valid_int():
		var typed: int = letter.to_int() if _fresh else _bid * 10 + letter.to_int()
		_bid = typed if typed <= MarketSellForm.MOST_PRICE else _bid
		_fresh = false
	queue_redraw()


## Stops typing. A search typed is looked for, and a bid typed too low is raised to the least.
func _stop_typing() -> void:
	var searched: bool = _typing_search
	if _typing_bid and _chosen != null:
		_bid = maxi(_bid, maxi(_chosen.least_bid, MarketSellForm.LEAST_PRICE))
	_typing_search = false
	_typing_bid = false
	queue_redraw()
	if searched:
		refresh()


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_hover = motion.position
		_update_tooltip()
		queue_redraw()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	accept_event()
	var up: bool = click.button_index == MOUSE_BUTTON_WHEEL_UP
	if up or click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if _tab == Tab.SELL:
			_sell.wheel(click.position, up)
		else:
			_wheel(click.position, up)
		_update_tooltip()
	elif click.button_index == MOUSE_BUTTON_LEFT or click.button_index == MOUSE_BUTTON_RIGHT:
		_click(click.position, 1 if click.button_index == MOUSE_BUTTON_LEFT else -1)


## A click: [param by] is one for the left button and minus one for the right, which turns a
## filter back a step.
func _click(at: Vector2, by: int) -> void:
	for index in TAB_NAMES.size():
		if _tab_rect(index).has_point(at):
			set_tab(index as Tab)
			return
	if _tab == Tab.SELL:
		_sell.click(at)
		return
	_stop_typing()
	# Any click disarms a trade waiting for its second; the one that makes it, or arms another,
	# says so itself.
	var armed: Armed = _armed
	_armed = Armed.NONE
	if _tab == Tab.BROWSE and not _click_filters(at, by):
		var row: int = MarketPainter.row_at(BROWSE_ROWS_AT, at)
		if row >= 0 and row + _scroll < _listings.size():
			choose(_listings[row + _scroll])
	elif _tab == Tab.MINE:
		_click_mine(at)
	_click_detail(at, armed)
	if armed != Armed.NONE and _armed == Armed.NONE and _message == _prompt:
		_say("")
	queue_redraw()


func _click_filters(at: Vector2, by: int) -> bool:
	for index in CHIPS.size():
		if CHIPS[index].has_point(at):
			_filters.cycle(index as MarketFilters.Filter, by)
			refresh()
			return true
	if SEARCH.has_point(at):
		_typing_search = true
		return true
	if PAGE_BACK.has_point(at) or PAGE_ON.has_point(at):
		if _filters.turn_page(-1 if PAGE_BACK.has_point(at) else 1):
			refresh()
		return true
	return false


func _click_mine(at: Vector2) -> void:
	var row: int = MarketPainter.row_at(MarketPainter.LIST.position.y, at)
	if row < 0 or row + _scroll >= _mine_rows.size():
		return
	var entry: Dictionary = _mine_rows[row + _scroll]
	if entry.has("listing"):
		choose(entry["listing"] as MarketListing)
	elif entry.has("item"):
		collect(entry["item"] as ItemInstance)


func _click_detail(at: Vector2, armed: Armed) -> void:
	if _chosen == null:
		return
	if _chosen.can_bid() and BID_FIELD.has_point(at):
		var end: int = MarketPainter.field_end(BID_FIELD, at)
		if end == 0:
			_typing_bid = true
			_fresh = true
		else:
			_step_bid(end > 0)
	elif _chosen.can_bid() and BID_BUTTON.has_point(at):
		_arm_or_trade(Armed.BID, armed)
	elif MarketPainter.ACTION.has_point(at):
		if _chosen.can_buy_now():
			_arm_or_trade(Armed.BUY, armed)
		elif _chosen.can_withdraw():
			withdraw()


## The first click on a trade that spends coin arms it and says what it will cost; a second
## click on it, with nothing between, makes it.
func _arm_or_trade(trade: Armed, armed: Armed) -> void:
	if _busy:
		return
	if armed == trade:
		if trade == Armed.BUY:
			buy()
		else:
			bid()
		return
	_armed = trade
	var named: String = _chosen.item.get_display_name()
	if trade == Armed.BUY:
		var price: String = MarketListing.amount_text(_chosen.price)
		_say("Click again to pay %s coin for %s." % [price, named])
	else:
		_say("Click again to bid %s on %s." % [MarketListing.amount_text(_bid), named])
	_prompt = _message


## Disarms a trade waiting for its second click, and takes back the words that armed it.
func _disarm() -> void:
	if _armed != Armed.NONE and _message == _prompt:
		_say("")
	_armed = Armed.NONE


func _step_bid(up: bool) -> void:
	var least: int = maxi(_chosen.least_bid, MarketSellForm.LEAST_PRICE)
	var moved: int = MarketListing.step_up(_bid) if up else MarketListing.step_down(_bid)
	_bid = clampi(moved, least, MarketSellForm.MOST_PRICE)
	queue_redraw()


func _wheel(at: Vector2, up: bool) -> void:
	if _chosen != null and _chosen.can_bid() and BID_FIELD.has_point(at):
		_step_bid(up)
	elif MarketPainter.LIST.has_point(at):
		var most: int = maxi(0, _row_count() - MarketPainter.visible_rows(_rows_top()))
		_scroll = clampi(_scroll + (-1 if up else 1), 0, most)
		queue_redraw()


## Where the rows of the page in front of the player start, for what is for sale or their own.
func _rows_top() -> float:
	return BROWSE_ROWS_AT if _tab == Tab.BROWSE else MarketPainter.LIST.position.y


func _row_count() -> int:
	return _listings.size() if _tab == Tab.BROWSE else _mine_rows.size()


## The item in row [param index] of the page in front of the player, or null.
func _item_in_row(index: int) -> ItemInstance:
	if _tab == Tab.BROWSE:
		return _listings[index].item
	var entry: Dictionary = _mine_rows[index]
	if entry.has("listing"):
		return (entry["listing"] as MarketListing).item
	return entry.get("item", null) as ItemInstance


func _update_tooltip() -> void:
	if _tooltip == null:
		return
	var hovered: Dictionary = {}
	if _tab == Tab.SELL:
		hovered = _sell.hovered(_hover)
	else:
		var row: int = MarketPainter.row_at(_rows_top(), _hover)
		if row >= 0 and row + _scroll < _row_count():
			hovered = {
				"item": _item_in_row(row + _scroll),
				"anchor": MarketPainter.row_rect(_rows_top(), row),
			}
		elif MarketPainter.HEAD_ICON.has_point(_hover) and _chosen != null:
			hovered = {"item": _chosen.item, "anchor": MarketPainter.HEAD_ICON}
	if hovered.get("item", null) == null:
		_tooltip.clear()
	else:
		_tooltip.show_item(hovered["item"] as ItemInstance, hovered["anchor"] as Rect2)


func _tab_rect(index: int) -> Rect2:
	return Rect2(TABS_AT + Vector2(float(index) * (TAB_SIZE.x + 6.0), 0.0), TAB_SIZE)


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


# --- Drawing ------------------------------------------------------------------------------------


func _draw() -> void:
	PixelText.draw(self, "THE NIGHT MARKET", Vector2(30.0, 22.0), MarketPainter.COLOUR_TEXT)
	if _economy != null:
		var coin: String = "%s coin" % MarketListing.amount_text(_economy.get_balance())
		PixelText.draw_right(self, coin, Vector2(930.0, 22.0), MarketPainter.COLOUR_COIN)
	for index in TAB_NAMES.size():
		var rect: Rect2 = _tab_rect(index)
		MarketPainter.draw_chip(self, rect, TAB_NAMES[index], index == _tab, _hover)
		if index == _tab:
			draw_rect(rect, MarketPainter.COLOUR_FRAME, false, 1.0)
	match _tab:
		Tab.BROWSE:
			_draw_filters()
			_draw_listings()
			_draw_detail()
		Tab.SELL:
			_sell.draw(self, _hover)
		Tab.MINE:
			_draw_mine()
			_draw_detail()
	PixelText.draw(self, _message, Vector2(30.0, 470.0), _message_colour)
	PixelText.draw(self, HINTS, Vector2(30.0, 500.0), MarketPainter.COLOUR_FAINT)


func _draw_filters() -> void:
	for index in CHIPS.size():
		var which: MarketFilters.Filter = index as MarketFilters.Filter
		var label: String = _filters.label_of(which)
		MarketPainter.draw_chip(self, CHIPS[index], label, _is_narrowed(which), _hover)
	MarketPainter.draw_row(self, SEARCH, false, _hover)
	if _typing_search:
		draw_rect(SEARCH, MarketPainter.COLOUR_FRAME, false, 1.0)
	var words: String = _filters.search + ("_" if _typing_search else "")
	PixelText.draw(
		self,
		"Find: " + (words if words != "" else "words in a name"),
		SEARCH.position + Vector2(6.0, 1.0),
		MarketPainter.COLOUR_TEXT if words != "" else MarketPainter.COLOUR_FAINT
	)
	MarketPainter.draw_chip(self, PAGE_BACK, "<", false, _hover)
	MarketPainter.draw_chip(self, PAGE_ON, ">", false, _hover)
	var page: String = "p%d" % (_filters.page + 1)
	var middle: float = (PAGE_BACK.end.x + PAGE_ON.position.x - PixelText.width_of(page)) * 0.5
	PixelText.draw(
		self, page, Vector2(middle, PAGE_BACK.position.y + 1.0), MarketPainter.COLOUR_FAINT
	)


## Whether [param which] narrows what is shown, rather than only ordering it.
func _is_narrowed(which: MarketFilters.Filter) -> bool:
	match which:
		MarketFilters.Filter.KIND:
			return _filters.kind > 0
		MarketFilters.Filter.FORMAT:
			return _filters.format > 0
		MarketFilters.Filter.RARITY:
			return _filters.rarity > 0
	return false


func _draw_listings() -> void:
	if _listings.is_empty():
		PixelText.draw(
			self,
			"Nothing for sale like that." if _trading else "Closed.",
			Vector2(MarketPainter.LIST.position.x + 6.0, BROWSE_ROWS_AT + 4.0),
			MarketPainter.COLOUR_FAINT
		)
		return
	var now: int = _now()
	for slot in mini(_listings.size() - _scroll, MarketPainter.visible_rows(BROWSE_ROWS_AT)):
		var listing: MarketListing = _listings[slot + _scroll]
		var rect: Rect2 = MarketPainter.row_rect(BROWSE_ROWS_AT, slot)
		MarketPainter.draw_row(self, rect, _is_chosen(listing), _hover)
		MarketPainter.draw_item_line(self, rect, listing.item, 18)
		var y: float = rect.position.y + 3.0
		var asking: String = _asking_words(listing)
		PixelText.draw_right(
			self, asking, Vector2(rect.position.x + 420.0, y), MarketPainter.COLOUR_COIN
		)
		var left: String = MarketListing.span_text(listing.seconds_left(now))
		PixelText.draw_right(self, left, Vector2(rect.end.x - 6.0, y), MarketPainter.COLOUR_FAINT)


func _draw_mine() -> void:
	var list: Rect2 = MarketPainter.LIST
	if _mine_rows.is_empty():
		var none: String = "Nothing yet." if _trading else "Closed."
		PixelText.draw(self, none, list.position + Vector2(6.0, 4.0), MarketPainter.COLOUR_FAINT)
		return
	var now: int = _now()
	for slot in mini(_mine_rows.size() - _scroll, MarketPainter.visible_rows(list.position.y)):
		var entry: Dictionary = _mine_rows[slot + _scroll]
		var rect: Rect2 = MarketPainter.row_rect(list.position.y, slot)
		var right: Vector2 = Vector2(rect.end.x - 6.0, rect.position.y + 3.0)
		if entry.has("heading"):
			var heading: String = str(entry["heading"])
			PixelText.draw(
				self, heading, rect.position + Vector2(0.0, 5.0), MarketPainter.COLOUR_TEXT
			)
		elif entry.has("note"):
			var note: String = str(entry["note"])
			PixelText.draw(
				self, note, rect.position + Vector2(6.0, 3.0), MarketPainter.COLOUR_FAINT
			)
		elif entry.has("item"):
			MarketPainter.draw_row(self, rect, false, _hover)
			MarketPainter.draw_item_line(self, rect, entry["item"] as ItemInstance, 18)
			var won: bool = str(entry.get("reason", "")) == "won"
			var why: String = "won, click to collect" if won else "back, click to collect"
			PixelText.draw_right(self, why, right, MarketPainter.COLOUR_GOOD)
		else:
			var listing: MarketListing = entry["listing"] as MarketListing
			MarketPainter.draw_row(self, rect, _is_chosen(listing), _hover)
			MarketPainter.draw_item_line(self, rect, listing.item, 18)
			PixelText.draw_right(self, listing.standing(now), right, _standing_colour(listing))


func _draw_detail() -> void:
	var pane: Rect2 = MarketPainter.PANE
	if _chosen == null:
		MarketPainter.draw_wrapped(
			self,
			"Choose a listing to see what it asks and what has happened to it.",
			pane.position + Vector2(0.0, 4.0),
			MarketPainter.COLOUR_FAINT
		)
		return
	MarketPainter.draw_head(self, _chosen.item)
	var y: float = pane.position.y + 56.0
	for term: Array in _terms_of(_chosen):
		PixelText.draw(self, str(term[0]), Vector2(pane.position.x, y), MarketPainter.COLOUR_FAINT)
		PixelText.draw_right(self, str(term[1]), Vector2(pane.end.x - 6.0, y), term[2] as Color)
		y += MarketPainter.ROW
	y = _draw_sold_lately(_chosen, y + 6.0) + 6.0
	PixelText.draw(self, "HISTORY", Vector2(pane.position.x, y), MarketPainter.COLOUR_TEXT)
	y += MarketPainter.ROW
	var lines: PackedStringArray = PackedStringArray()
	if not _chosen.origin.is_empty():
		lines = _chosen.history_lines(Profile.get_catalogue().library, _now())
	elif _trading:
		lines.append("Asking after it...")
	for line in lines:
		for part in PixelText.wrap(line, int(pane.size.x) - 12):
			if y <= BID_FIELD.position.y - MarketPainter.ROW:
				PixelText.draw(
					self, part, Vector2(pane.position.x + 6.0, y), MarketPainter.COLOUR_FAINT
				)
			y += MarketPainter.ROW - 2.0
	_draw_actions(_chosen)


## What the listing's kind of item has sold for lately: how many, a chart of the latest sales with
## this listing's price drawn across it, the median, and how the price compares. Where it ended.
func _draw_sold_lately(listing: MarketListing, y: float) -> float:
	var pane: Rect2 = MarketPainter.PANE
	var prices: MarketPrices = listing.prices
	var days: int = 30 if prices == null else prices.days
	var heading: String = "SOLD IN %d DAYS" % days
	PixelText.draw(self, heading, Vector2(pane.position.x, y), MarketPainter.COLOUR_TEXT)
	var count: String = ("..." if _trading else "") if prices == null else "%d" % prices.sold
	PixelText.draw_right(self, count, Vector2(pane.end.x - 6.0, y), MarketPainter.COLOUR_FAINT)
	y += MarketPainter.ROW
	if prices == null or prices.is_empty():
		return y
	var chart: Rect2 = Rect2(Vector2(pane.position.x, y), Vector2(pane.size.x - 6.0, 24.0))
	MarketPainter.draw_sales(self, chart, prices.oldest_first(), listing.asking())
	y += 28.0
	var median: String = "median %s" % MarketListing.amount_text(prices.median)
	PixelText.draw(self, median, Vector2(pane.position.x, y), MarketPainter.COLOUR_COIN)
	var compared: String = prices.compare(listing.asking())
	var ink: Color = (
		MarketPainter.COLOUR_GOOD
		if compared.ends_with("below")
		else (
			MarketPainter.COLOUR_FAINT
			if compared.begins_with("about")
			else MarketPainter.COLOUR_WARNING
		)
	)
	PixelText.draw_right(self, compared, Vector2(pane.end.x - 6.0, y), ink)
	return y + MarketPainter.ROW - 2.0


## What the listing asks, and how it stands for the viewer, as rows of a name, a value and its
## colour.
func _terms_of(listing: MarketListing) -> Array[Array]:
	var coin: Color = MarketPainter.COLOUR_COIN
	var terms: Array[Array] = []
	if not listing.is_auction():
		terms.append(["Price", MarketListing.amount_text(listing.price), coin])
	elif listing.bids > 0:
		terms.append(["Highest bid", MarketListing.amount_text(listing.high_bid), coin])
		terms.append(["Bids", "%d" % listing.bids, MarketPainter.COLOUR_TEXT])
	else:
		terms.append(["Opening bid", MarketListing.amount_text(listing.start_bid), coin])
	if listing.is_auction() and listing.price > 0:
		terms.append(["Buy now", MarketListing.amount_text(listing.price), coin])
	var now: int = _now()
	if not listing.is_open():
		terms.append(["Closed", listing.standing(now), MarketPainter.COLOUR_FAINT])
	else:
		var left: String = MarketListing.span_text(listing.seconds_left(now))
		terms.append(["Ends in", left, MarketPainter.COLOUR_TEXT])
	if listing.is_open() and listing.mine:
		terms.append(["Seller", "you", MarketPainter.COLOUR_FAINT])
	elif listing.is_open() and listing.winning:
		terms.append(["Your bid", "leads", MarketPainter.COLOUR_GOOD])
	elif listing.is_open() and listing.my_bid > 0:
		var beaten: String = "%s, beaten" % MarketListing.amount_text(listing.my_bid)
		terms.append(["Your bid", beaten, MarketPainter.COLOUR_WARNING])
	return terms


func _draw_actions(listing: MarketListing) -> void:
	var ready_to_press: bool = not _busy
	if listing.can_bid():
		var amount: String = MarketListing.amount_text(_bid)
		MarketPainter.draw_field(self, BID_FIELD, amount, _typing_bid, _hover)
		var label: String = "CONFIRM" if _armed == Armed.BID else "BID"
		MarketPainter.draw_button(self, BID_BUTTON, label, ready_to_press, _hover)
	var action: Rect2 = MarketPainter.ACTION
	if listing.can_buy_now():
		var price: String = MarketListing.amount_text(listing.price)
		var words: String = ("BUY NOW FOR %s" if listing.is_auction() else "BUY FOR %s") % price
		if _armed == Armed.BUY:
			words = "CLICK AGAIN TO PAY %s" % price
		MarketPainter.draw_button(self, action, words, ready_to_press, _hover)
	elif listing.can_withdraw():
		MarketPainter.draw_button(self, action, "TAKE IT DOWN", ready_to_press, _hover)
	elif listing.mine and listing.is_open():
		var running: String = "Bids are in: it runs its course."
		PixelText.draw(
			self, running, action.position + Vector2(0.0, 7.0), MarketPainter.COLOUR_FAINT
		)


func _is_chosen(listing: MarketListing) -> bool:
	return _chosen != null and listing.id == _chosen.id


static func _asking_words(listing: MarketListing) -> String:
	var asking: String = MarketListing.amount_text(listing.asking())
	if not listing.is_auction():
		return asking
	return ("bid %s" if listing.bids > 0 else "from %s") % asking


static func _standing_colour(listing: MarketListing) -> Color:
	if listing.status == "sold":
		return MarketPainter.COLOUR_COIN
	if not listing.is_open():
		return MarketPainter.COLOUR_FAINT
	if listing.winning:
		return MarketPainter.COLOUR_GOOD
	return MarketPainter.COLOUR_WARNING if listing.my_bid > 0 else MarketPainter.COLOUR_FAINT
