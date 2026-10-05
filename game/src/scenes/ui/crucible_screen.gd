class_name CrucibleScreen
extends Control
## The crucible: recipes from the books and pages in the stash, the reagents and trophies to put
## in, and what an attempt would cost and could make. Decision 0039.
##
## Its own section of the main menu, apart from the quartermaster, as the owner asked. Draws and
## forwards; [CrucibleBench] holds the mixture and [Crafting] decides. Online the server makes
## every attempt, rolls it, burns its fee and puts what it made in the stash; offline this
## machine does, with the mock economy, exactly as it does every other spend.

const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)
const COLOUR_WARNING: Color = Color(0.88, 0.52, 0.30, 1.0)
const COLOUR_GOOD: Color = Color(0.55, 0.85, 0.50, 1.0)
const COLOUR_ROW: Color = Color(0.13, 0.12, 0.15, 1.0)
const COLOUR_ROW_HOVER: Color = Color(0.2, 0.19, 0.23, 1.0)
const COLOUR_ROW_CHOSEN: Color = Color(0.24, 0.2, 0.14, 1.0)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.30, 1.0)
const COLOUR_COIN: Color = Color(0.80, 0.86, 0.95, 1.0)

const RECIPES: Rect2 = Rect2(30.0, 60.0, 300.0, 400.0)
const INGREDIENTS: Rect2 = Rect2(345.0, 60.0, 270.0, 400.0)
const MIXTURE: Rect2 = Rect2(630.0, 60.0, 300.0, 400.0)
const ROW: float = 20.0
const ICON_ROW: float = 24.0
const CRAFT_BUTTON: Rect2 = Rect2(630.0, 424.0, 300.0, 30.0)

var _bench: CrucibleBench = null
var _economy: EconomyProvider = null
var _busy: bool = false
var _message: String = "Choose a recipe, or put things in and see."
var _message_colour: Color = COLOUR_TEXT
var _recipe_scroll: int = 0
var _ingredient_scroll: int = 0
var _hover: Vector2 = Vector2(-1.0, -1.0)
var _made: Array[ItemInstance] = []

@onready var _tooltip: ItemTooltip = %Tooltip


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	AudioService.play_ambience(&"")
	AudioService.play_music(&"music_hub")
	if _economy == null:
		_economy = Economy.provider()
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	_bench = CrucibleBench.new(
		catalogue.library, catalogue, Profile.data.satchel, Profile.data.stash
	)
	queue_redraw()
	_sync_with_server()


## Online, the stash and the satchel are the server's: read on arriving.
func _sync_with_server() -> void:
	if not GameApi.enabled:
		return
	if not await Online.ensure_signed_in():
		_say("Could not reach the vault; the crucible works offline.", COLOUR_WARNING)
		return
	await Online.pull_stash(Profile.data)
	_rebind()


func set_economy(economy: EconomyProvider) -> void:
	_economy = economy


func get_bench() -> CrucibleBench:
	return _bench


func get_message() -> String:
	return _message


## Chooses [param recipe] and fills the crucible with what is known of it; null is an
## experiment.
func choose_recipe(recipe: RecipeDefinition) -> void:
	_bench.choose(recipe)
	_made.clear()
	if recipe == null:
		_say("An experiment: put things in. Only an exact recipe will take.")
	else:
		var known: Crafting.Knowledge = _bench.knowledge(recipe)
		_say(
			(
				"The book is in the stash: this will take."
				if known.has_book
				else (
					"You have %d of its %d pages. Fill in the rest, and hope."
					% [known.pages.size(), RecipeDefinition.PAGES]
				)
			)
		)
	queue_redraw()


func add_ingredient(id: StringName) -> void:
	if not _bench.add(id):
		_say("No more of that to put in, or no room for it.", COLOUR_WARNING)
	queue_redraw()


func remove_ingredient(id: StringName) -> void:
	_bench.remove(id)
	queue_redraw()


## Makes one attempt with the mixture as it stands, paying its fee whatever comes of it.
func craft() -> void:
	if _busy:
		return
	var preview: CrucibleBench.Preview = _bench.preview()
	if preview.refusal != Crafting.Refusal.NONE:
		_say(
			Crafting.REFUSES.get(preview.refusal, "The crucible will not take that."),
			COLOUR_WARNING
		)
		return
	_busy = true
	if Online.is_online():
		await _craft_on_server()
	else:
		await _craft_here(preview.fee)
	_busy = false
	queue_redraw()


func _craft_here(fee: int) -> void:
	var request: EconomyRequest = _economy.spend(fee, &"craft", GameApi.new_key())
	var paid: EconomyResult = await request.settled()
	if not paid.is_ok():
		_say(
			(
				"Could not reach the vault; try again."
				if paid.can_retry()
				else "Not enough coin: it costs %d." % fee
			),
			COLOUR_WARNING
		)
		return
	var mixture: Dictionary = _bench.mixture.duplicate()
	var recipe: RecipeDefinition = Crafting.identify(_bench.library, mixture)
	var known: Crafting.Knowledge = Crafting.knowledge_of(recipe, _bench.stash)
	var rng: DeterministicRng = DeterministicRng.new(randi())
	var made: Crafting.Attempt = Crafting.attempt(
		_bench.library, _bench.catalogue, mixture, known, rng
	)
	Crafting.consume(mixture, _bench.satchel, _bench.stash)
	for item in made.items:
		_bench.stash.place_auto(item)
	Profile.save_profile()
	_show_result(made.result, made.items)


func _craft_on_server() -> void:
	var answer: Dictionary = await CampApi.craft(_bench.mixture)
	if not bool(answer.get("ok", false)):
		_say(str(answer.get("words", "Could not reach the vault; try again.")), COLOUR_WARNING)
		return
	await Online.pull_stash(Profile.data)
	_rebind()
	var remote: RemoteEconomyProvider = _economy as RemoteEconomyProvider
	if remote != null:
		await remote.refresh()
	var items: Array[ItemInstance] = []
	items.assign(answer.get("items", []))
	_show_result(int(answer.get("result", Crafting.Result.NOTHING_STIRS)), items)


func _show_result(result: int, items: Array[ItemInstance]) -> void:
	_made = items
	var words: String = Crafting.SAYS.get(result, "")
	if result == Crafting.Result.CRAFTED and not items.is_empty():
		var first: ItemInstance = items[0]
		var named: String = first.get_display_name()
		if first.definition.is_wearable():
			named = "%s %s" % [ItemRarity.to_name(first.rarity), named]
		words = (
			"%s Made %s%s, in the stash."
			% [words, named, "" if items.size() == 1 else " x%d" % items.size()]
		)
		_say(words, ItemRarity.COLOURS[clampi(first.rarity, 0, ItemRarity.COLOURS.size() - 1)])
	else:
		_say(words + " The fee is burnt and what went in is gone.", COLOUR_WARNING)
	# What went in is gone; what is left to put in is what the crucible now holds.
	var left: Dictionary = {}
	for id: Variant in _bench.mixture.keys():
		var amount: int = mini(int(_bench.mixture[id]), _bench.held(id as StringName))
		if amount > 0:
			left[id] = amount
	_bench.mixture = left


## Points the bench at the profile's stash and satchel again, after the server replaced them.
func _rebind() -> void:
	_bench.satchel = Profile.data.satchel
	_bench.stash = Profile.data.stash
	queue_redraw()


func _say(text: String, colour: Color = COLOUR_TEXT) -> void:
	_message = text
	_message_colour = colour
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		SceneRouter.goto_main_menu()
	elif event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		craft()
	elif event.is_action_pressed("drop_item"):
		get_viewport().set_input_as_handled()
		_bench.clear()
		queue_redraw()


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
	if click.button_index == MOUSE_BUTTON_WHEEL_UP or click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_scroll(click.position, -1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		return
	accept_event()
	if click.button_index == MOUSE_BUTTON_RIGHT:
		var ingredient: ItemDefinition = _ingredient_at(click.position)
		if ingredient != null:
			remove_ingredient(ingredient.id)
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	_click(click.position)


func _click(at: Vector2) -> void:
	if CRAFT_BUTTON.has_point(at):
		craft()
		return
	var row: int = _row_in(RECIPES, at, ROW)
	if row >= 0:
		var index: int = row + _recipe_scroll
		if index == 0:
			choose_recipe(null)
		elif index - 1 < _bench.known_recipes().size():
			choose_recipe(_bench.known_recipes()[index - 1])
		return
	var ingredient: ItemDefinition = _ingredient_at(at)
	if ingredient != null:
		add_ingredient(ingredient.id)
		return
	var line: int = _row_in(
		Rect2(MIXTURE.position, Vector2(MIXTURE.size.x, 5 * ICON_ROW)), at, ICON_ROW
	)
	var ids: Array = _bench.mixture.keys()
	if line >= 0 and line < ids.size():
		remove_ingredient(ids[line] as StringName)


func _scroll(at: Vector2, by: int) -> void:
	if RECIPES.has_point(at):
		var most: int = maxi(0, _bench.known_recipes().size() + 1 - _visible_rows(RECIPES, ROW))
		_recipe_scroll = clampi(_recipe_scroll + by, 0, most)
	elif INGREDIENTS.has_point(at):
		var most: int = maxi(0, _bench.ingredients().size() - _visible_rows(INGREDIENTS, ICON_ROW))
		_ingredient_scroll = clampi(_ingredient_scroll + by, 0, most)
	queue_redraw()


func _ingredient_at(at: Vector2) -> ItemDefinition:
	var row: int = _row_in(INGREDIENTS, at, ICON_ROW)
	var held: Array[ItemDefinition] = _bench.ingredients()
	if row < 0 or row + _ingredient_scroll >= held.size():
		return null
	return held[row + _ingredient_scroll]


## Which row of [param panel] [param at] is on, below its heading, or -1.
static func _row_in(panel: Rect2, at: Vector2, height: float) -> int:
	if not panel.has_point(at) or at.y < panel.position.y + ROW:
		return -1
	return int((at.y - panel.position.y - ROW) / height)


static func _visible_rows(panel: Rect2, height: float) -> int:
	return int((panel.size.y - ROW) / height)


func _update_tooltip() -> void:
	if _tooltip == null:
		return
	var ingredient: ItemDefinition = _ingredient_at(_hover)
	if ingredient == null:
		_tooltip.clear()
		return
	var row: int = _row_in(INGREDIENTS, _hover, ICON_ROW)
	var anchor: Rect2 = Rect2(
		INGREDIENTS.position + Vector2(0.0, ROW + float(row) * ICON_ROW),
		Vector2(INGREDIENTS.size.x, ICON_ROW)
	)
	_tooltip.show_item(
		ItemFactory.roll(ingredient, 0, 1, [], null, DeterministicRng.new(0)), anchor
	)


func _draw() -> void:
	PixelText.draw(self, "THE CRUCIBLE", Vector2(30.0, 24.0), COLOUR_TEXT)
	PixelText.draw_right(
		self, "%d coin" % _economy.get_balance(), Vector2(930.0, 24.0), COLOUR_COIN
	)
	_draw_recipes()
	_draw_ingredients()
	_draw_mixture()
	PixelText.draw(self, _message, Vector2(30.0, 470.0), _message_colour)
	PixelText.draw(
		self,
		"LMB add or choose   RMB take back   Del empty   Enter craft   Esc back",
		Vector2(30.0, 500.0),
		COLOUR_FAINT
	)


func _draw_recipes() -> void:
	PixelText.draw(self, "RECIPES", RECIPES.position, COLOUR_TEXT)
	var rows: Array = [null]
	rows.append_array(_bench.known_recipes())
	var shown: int = mini(rows.size() - _recipe_scroll, _visible_rows(RECIPES, ROW))
	for slot in shown:
		var recipe: RecipeDefinition = rows[slot + _recipe_scroll] as RecipeDefinition
		var rect: Rect2 = Rect2(
			RECIPES.position + Vector2(0.0, ROW + float(slot) * ROW),
			Vector2(RECIPES.size.x, ROW - 2.0)
		)
		var chosen: bool = recipe == _bench.recipe
		draw_rect(
			rect,
			(
				COLOUR_ROW_CHOSEN
				if chosen
				else (COLOUR_ROW_HOVER if rect.has_point(_hover) else COLOUR_ROW)
			)
		)
		if recipe == null:
			PixelText.draw(self, "Experiment", rect.position + Vector2(6.0, 1.0), COLOUR_TEXT)
			continue
		var ink: Color = ItemRarity.COLOURS[clampi(recipe.tier, 0, ItemRarity.COLOURS.size() - 1)]
		PixelText.draw(self, _fit(recipe.title, 17), rect.position + Vector2(6.0, 1.0), ink)
		var known: Crafting.Knowledge = _bench.knowledge(recipe)
		var note: String = "book" if known.has_book else "%d/3 pages" % known.pages.size()
		PixelText.draw_right(
			self, note, Vector2(rect.end.x - 6.0, rect.position.y + 1.0), COLOUR_FAINT
		)
	if rows.size() == 1:
		PixelText.draw(
			self, "No books or pages yet.", RECIPES.position + Vector2(6.0, ROW * 2.2), COLOUR_FAINT
		)
		PixelText.draw(
			self, "They are found below.", RECIPES.position + Vector2(6.0, ROW * 3.2), COLOUR_FAINT
		)


func _draw_ingredients() -> void:
	PixelText.draw(self, "TO PUT IN", INGREDIENTS.position, COLOUR_TEXT)
	var held: Array[ItemDefinition] = _bench.ingredients()
	if held.is_empty():
		PixelText.draw(
			self,
			"Nothing yet: reagents",
			INGREDIENTS.position + Vector2(6.0, ROW * 1.4),
			COLOUR_FAINT
		)
		PixelText.draw(
			self,
			"and trophies from below.",
			INGREDIENTS.position + Vector2(6.0, ROW * 2.4),
			COLOUR_FAINT
		)
	var shown: int = mini(held.size() - _ingredient_scroll, _visible_rows(INGREDIENTS, ICON_ROW))
	for slot in shown:
		var definition: ItemDefinition = held[slot + _ingredient_scroll]
		var rect: Rect2 = Rect2(
			INGREDIENTS.position + Vector2(0.0, ROW + float(slot) * ICON_ROW),
			Vector2(INGREDIENTS.size.x, ICON_ROW - 2.0)
		)
		draw_rect(rect, COLOUR_ROW_HOVER if rect.has_point(_hover) else COLOUR_ROW)
		_draw_icon(definition.id, Rect2(rect.position + Vector2(1.0, 0.0), Vector2(22.0, 22.0)))
		var ink: Color = ItemRarity.COLOURS[clampi(
			definition.fixed_rarity, 0, ItemRarity.COLOURS.size() - 1
		)]
		PixelText.draw(
			self, _fit(definition.display_name, 14), rect.position + Vector2(28.0, 3.0), ink
		)
		var used: int = int(_bench.mixture.get(definition.id, 0))
		var count: String = "%d" % _bench.held(definition.id)
		if used > 0:
			count = "%d/%s" % [used, count]
		PixelText.draw_right(
			self, count, Vector2(rect.end.x - 6.0, rect.position.y + 3.0), COLOUR_TEXT
		)


func _draw_mixture() -> void:
	PixelText.draw(self, "THE MIXTURE", MIXTURE.position, COLOUR_TEXT)
	var y: float = MIXTURE.position.y + ROW
	if _bench.recipe != null:
		y = _draw_recipe_lines(y)
	else:
		y = _draw_mixture_lines(y)
	var preview: CrucibleBench.Preview = _bench.preview()
	y = maxf(y, MIXTURE.position.y + ROW + 5.0 * ICON_ROW) + 8.0
	if preview.recipe != null:
		y = _draw_outcome(preview, y)
	PixelText.draw(
		self,
		"Fee %d coin, burnt" % preview.fee,
		Vector2(MIXTURE.position.x, CRAFT_BUTTON.position.y - 22.0),
		COLOUR_COIN
	)
	var ready_to_craft: bool = preview.refusal == Crafting.Refusal.NONE and not _busy
	draw_rect(CRAFT_BUTTON, COLOUR_ROW_HOVER if CRAFT_BUTTON.has_point(_hover) else COLOUR_ROW)
	draw_rect(CRAFT_BUTTON, COLOUR_FRAME if ready_to_craft else COLOUR_FAINT, false, 2.0)
	PixelText.draw(
		self,
		"CRAFT" if ready_to_craft else "CRAFT (%s)" % _short_refusal(preview.refusal),
		CRAFT_BUTTON.position + Vector2(10.0, 7.0),
		COLOUR_TEXT if ready_to_craft else COLOUR_FAINT
	)


func _draw_recipe_lines(y: float) -> float:
	for line in _bench.lines():
		var rect: Rect2 = Rect2(
			Vector2(MIXTURE.position.x, y), Vector2(MIXTURE.size.x, ICON_ROW - 2.0)
		)
		draw_rect(rect, COLOUR_ROW)
		if not line.known:
			PixelText.draw(
				self, "? a line you do not know", rect.position + Vector2(6.0, 3.0), COLOUR_FAINT
			)
		else:
			_draw_icon(
				line.ingredient.id, Rect2(rect.position + Vector2(1.0, 0.0), Vector2(22.0, 22.0))
			)
			PixelText.draw(
				self,
				_fit(line.ingredient.display_name, 13),
				rect.position + Vector2(28.0, 3.0),
				COLOUR_TEXT
			)
			var short: bool = line.held < line.quantity
			PixelText.draw_right(
				self,
				"x%d have %d" % [line.quantity, line.held],
				Vector2(rect.end.x - 6.0, rect.position.y + 3.0),
				COLOUR_WARNING if short else COLOUR_GOOD
			)
		y += ICON_ROW
	# What has been put in beyond the known lines: the guesses.
	for id: Variant in _bench.mixture.keys():
		if _is_known_line(id as StringName):
			continue
		y = _draw_guess(id as StringName, y)
	return y


func _draw_mixture_lines(y: float) -> float:
	if _bench.mixture.is_empty():
		PixelText.draw(
			self,
			"Empty. Click what to put in.",
			Vector2(MIXTURE.position.x + 6.0, y + 3.0),
			COLOUR_FAINT
		)
		return y + ICON_ROW
	for id: Variant in _bench.mixture.keys():
		y = _draw_guess(id as StringName, y)
	return y


func _draw_guess(id: StringName, y: float) -> float:
	var definition: ItemDefinition = _bench.catalogue.find_definition(id)
	var rect: Rect2 = Rect2(Vector2(MIXTURE.position.x, y), Vector2(MIXTURE.size.x, ICON_ROW - 2.0))
	draw_rect(rect, COLOUR_ROW_HOVER if rect.has_point(_hover) else COLOUR_ROW)
	_draw_icon(id, Rect2(rect.position + Vector2(1.0, 0.0), Vector2(22.0, 22.0)))
	var name: String = String(id) if definition == null else definition.display_name
	PixelText.draw(self, _fit(name, 15), rect.position + Vector2(28.0, 3.0), COLOUR_TEXT)
	PixelText.draw_right(
		self,
		"x%d" % int(_bench.mixture[id]),
		Vector2(rect.end.x - 6.0, rect.position.y + 3.0),
		COLOUR_TEXT
	)
	return y + ICON_ROW


func _draw_outcome(preview: CrucibleBench.Preview, y: float) -> float:
	var recipe: RecipeDefinition = preview.recipe
	var made: String = recipe.outcome.display_name
	if recipe.outcome_count > 1:
		made = "%d %s" % [recipe.outcome_count, made]
	PixelText.draw(self, "Makes %s" % _fit(made, 18), Vector2(MIXTURE.position.x, y), COLOUR_TEXT)
	y += ROW
	if preview.matches_recipe:
		var certain: bool = preview.chance >= 1.0
		PixelText.draw(
			self,
			(
				"It will take"
				if certain
				else "If the rest is right: %d%%" % roundi(preview.chance * 100.0)
			),
			Vector2(MIXTURE.position.x, y),
			COLOUR_GOOD if certain else COLOUR_WARNING
		)
		y += ROW
	for chance in preview.rarities:
		var rarity: int = int(chance.x)
		var ink: Color = ItemRarity.COLOURS[clampi(rarity, 0, ItemRarity.COLOURS.size() - 1)]
		var bar: float = 100.0 * chance.y
		draw_rect(Rect2(Vector2(MIXTURE.position.x + 185.0, y + 4.0), Vector2(bar, 8.0)), ink)
		PixelText.draw(self, ItemRarity.to_name(rarity), Vector2(MIXTURE.position.x, y), ink)
		PixelText.draw_right(
			self, "%d%%" % roundi(chance.y * 100.0), Vector2(MIXTURE.position.x + 175.0, y), ink
		)
		y += ROW - 2.0
	return y


func _is_known_line(id: StringName) -> bool:
	for line in _bench.lines():
		if line.known and line.ingredient.id == id:
			return true
	return false


func _draw_icon(id: StringName, box: Rect2) -> void:
	var icon: Vector2 = Vector2(ItemPainter.region_of(ItemLooks.resolve(id)).size)
	if icon.x <= 0.0 or icon.y <= 0.0:
		return
	var fit: float = minf(box.size.x / icon.x, box.size.y / icon.y)
	var drawn: Vector2 = (icon * fit).floor()
	ItemArt.draw(self, id, Rect2(box.position + (box.size - drawn) * 0.5, drawn))


static func _fit(text: String, most: int) -> String:
	return text if text.length() <= most else text.substr(0, most - 1) + "."


static func _short_refusal(refusal: int) -> String:
	match refusal:
		Crafting.Refusal.EMPTY:
			return "empty"
		Crafting.Refusal.NOT_ENOUGH:
			return "not enough"
		Crafting.Refusal.NO_ROOM:
			return "stash full"
		Crafting.Refusal.TOO_MANY_LINES:
			return "too many"
	return "cannot"
