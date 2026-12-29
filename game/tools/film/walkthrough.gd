extends Node
## Films the game online from the first choice to the first fight (Phase 13 playtest pass): a
## class chosen, dressed and made, two friends called into a party, the kit packed, and down the
## three of them go into the dark together.
##
## The real game plays it, signed in to a real service: this only stands in for the player's hands,
## choosing on the real screens what a player would, at a pace a viewer can follow, and lays the
## trailer's captions over it. The recorder (`record_walkthrough.mjs`) starts the service, makes the
## friends, accepts their invitations, sends them down when the player is seated, and films the
## screen; it reads the marks printed here ("FILM <mark>") to know when each part began.
##
## Run windowed, as the recorder does:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/film/walkthrough.tscn -- --name=Ash --friends=Wren,Rook --class=knight

const OVERLAY: Script = preload("res://tools/trailer/launch_overlay.gd")
## Where a caption's words stand, on a dark band across the foot of the picture, clear of the
## panels' own words.
const CAPTION_TOP: float = 489.0
const BAND: Rect2 = Rect2(0.0, 478.0, 960.0, 62.0)

var _name: String = "Ash"
var _friends: PackedStringArray = PackedStringArray(["Wren", "Rook"])
var _class: StringName = &"knight"
var _look: Array = [1, 0, 4, 2]
var _look_name: String = "Crimson Oath"
var _overlay: Control = null
var _band: ColorRect = null
## Whether the scripted player [method _keep_on] keeps has finished, or its floor has gone.
var _kept_done: bool = false
var _began: int = 0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--name="):
			_name = argument.trim_prefix("--name=")
		elif argument.begins_with("--friends="):
			_friends = argument.trim_prefix("--friends=").split(",", false)
		elif argument.begins_with("--class="):
			_class = StringName(argument.trim_prefix("--class="))
	_began = Time.get_ticks_msec()
	_begin.call_deferred()


## Moves itself under the root, so a change of scene does not free it, lays the captions over
## everything, and opens the main menu as the game does.
func _begin() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_band = ColorRect.new()
	_band.color = Color(0.0, 0.0, 0.0, 0.62)
	_band.position = BAND.position
	_band.size = BAND.size
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.visible = false
	layer.add_child(_band)
	_overlay = OVERLAY.new()
	_overlay.vignette = 0.35
	layer.add_child(_overlay)
	SceneRouter.goto_main_menu()
	await _run()
	_mark("end")
	get_tree().quit(0)


func _run() -> void:
	var menu: MainMenu = await _scene_of("MainMenu") as MainMenu
	await _answer_first_run(menu)
	if not Online.is_online():
		# Signed out, the camp would make a character offline and no party could be called.
		_mark("offline")
		return
	await _name_self(menu)
	await _pause(1.0)
	_mark("rolling")
	await _fade(0.0, 1.5)
	await _caption("THE DESCENT", 2.6)
	await _choose_class(menu)
	menu = await _scene_of("MainMenu") as MainMenu
	await _call_party(menu)
	await _go_down(menu)
	await _fight()
	await _fade(1.0, 1.5)
	var card: Array[String] = [
		"THE DESCENT", "A DARK FANTASY EXTRACTION RPG", "FOUR CLASSES", "BUILT FOR ROBINHOOD CHAIN"
	]
	_overlay.show_title(card)
	await _pause(5.0)


## The questions a fresh install is asked first, answered as a player going on would.
func _answer_first_run(menu: MainMenu) -> void:
	var first: FirstRunPanel = menu.get_node("%FirstRun") as FirstRunPanel
	await _pause(2.5)
	var tries: int = 0
	while first != null and first.visible and tries < 6:
		tries += 1
		first.choose(0)
		await _pause(1.5)


## A name for the account, off camera: others see it over the delver.
func _name_self(menu: MainMenu) -> void:
	var wallet: WalletPanel = menu.get_node("%Wallet") as WalletPanel
	wallet.open_for_name()
	await _pause(0.5)
	for letter in _name:
		wallet.naming.type_letter(letter)
	await wallet.act(WalletPanel.Action.SAVE_NAME)
	await _pause(1.0)
	_mark("named %s" % wallet.naming.stage)
	wallet.close()
	await _pause(0.5)


## The camp: each class looked at, one chosen, dressed in a look kept by name, and made.
func _choose_class(menu: MainMenu) -> void:
	_mark("class")
	menu.choose(MainMenu.Entry.PLAY)
	var hub: HubScreen = await _scene_of("HubScreen") as HubScreen
	var panel: CharacterPanel = hub.get_node("CharacterPanel") as CharacterPanel
	await _until(panel.is_open, 20.0)
	await _pause(0.8)
	await _caption("CHOOSE YOUR CLASS", 0.0)
	for _look_at in panel.classes().size():
		await _pause(1.5)
		panel.step(1)
	while panel.chosen().id != _class:
		panel.step(1)
	await _pause(1.2)
	_unsay()
	panel.dress()
	_mark("dress")
	await _pause(0.8)
	await _caption("MAKE THEM YOUR OWN", 0.0)
	var stage: LookStage = panel.get_look_stage()
	await _pause(1.6)
	for part in CharacterLook.PARTS.size():
		var wanted: int = int(_look[part])
		var steps: int = 0
		while stage.get_look().get_choice(CharacterLook.PARTS[part]) != wanted and steps < 12:
			stage.change(1)
			steps += 1
			await _pause(0.45)
		await _pause(0.6)
		stage.step_row(1)
	stage.step_row(LookStage.Row.SAVE - stage.get_row())
	await _pause(0.6)
	stage.pick()
	var entry: LineEdit = stage.get_node("LookName") as LineEdit
	await _pause(0.4)
	entry.text = ""
	for letter in _look_name:
		entry.text += letter
		await _pause(0.07)
	await _pause(0.5)
	entry.text_submitted.emit(entry.text)
	await _pause(1.4)
	_unsay()
	stage.step_row(LookStage.Row.MAKE - stage.get_row())
	await _pause(0.8)
	stage.pick()
	await _until(func() -> bool: return Profile.data.has_character(), 20.0)
	_mark("made")
	await _pause(1.0)
	await _caption("THE KIT IS GIVEN ONCE", 2.4)
	hub.leave_to_menu()


## The menu's party: each friend's name typed and asked, and the party waited for.
func _call_party(menu: MainMenu) -> void:
	_mark("party")
	menu.choose(MainMenu.Entry.PARTY)
	var party: PartyPanel = menu.get_node("%Party") as PartyPanel
	await _pause(1.0)
	await _caption("CALL YOUR PARTY", 0.0)
	for friend in _friends:
		await _pause(0.6)
		for letter in friend:
			party.handle(_key(letter))
			await _pause(0.12)
		await _pause(0.4)
		var enter: InputEventKey = InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.pressed = true
		party.handle(enter)
		_mark("invited %s" % friend)
		await _pause(1.6)
	await _until(func() -> bool: return party.members().size() > _friends.size(), 40.0)
	_mark("party ready")
	await _pause(2.2)
	_unsay()
	party.close()
	await _pause(0.5)


## The camp again: the kit packed into the bag a piece at a time, and down.
func _go_down(menu: MainMenu) -> void:
	menu.choose(MainMenu.Entry.PLAY)
	var hub: HubScreen = await _scene_of("HubScreen") as HubScreen
	await _pause(1.5)
	_mark("pack")
	await _caption("PACK THE KIT", 0.0)
	var stash_view: Node = hub.get_node("%StashView")
	var bag_view: Node = hub.get_node("%BagView")
	var bag: InventoryGrid = hub.get_entry_loadout().bag
	for placement in Profile.data.stash.get_placements():
		if placement.item == null or not placement.item.is_kit():
			continue
		var item: ItemInstance = placement.item
		var spot: Vector2i = _spot_for(bag, item)
		if spot.x < 0:
			continue
		stash_view.cell_pressed.emit(placement.origin)
		await _pause(0.3)
		bag_view.cell_pressed.emit(spot)
		await _pause(0.35)
	await _pause(0.8)
	_unsay()
	await _pause(0.4)
	await _caption("AND GO DOWN TOGETHER", 1.6)
	hub.descend()
	_mark("descend")
	await _scene_of("Instance")
	_mark("seated")


## Down there: the pack opened and the kit put on, the torch lit, a walk with the others, and the
## first fight, all three together.
func _fight() -> void:
	var floor: Node = get_tree().current_scene
	await _until(func() -> bool: return floor.get(&"_delver") != null, 60.0)
	if not NetworkTime.is_initial_sync_done():
		await NetworkTime.after_sync
	_mark("floor")
	await _fade(1.0, 0.01)
	await _pause(2.0)
	# Black until the friends are seen at the entrance beside the player: they went down first,
	# and their machines take a moment longer to come in than the film should show.
	var things: SeenThings = floor.get_node("World/Things") as SeenThings
	var together: bool = await _until(
		func() -> bool: return things.delvers().size() >= _friends.size(), 60.0
	)
	_mark("together %s" % together)
	await _pause(1.0)
	await _fade(0.0, 1.2)
	await _caption("INTO THE DARK", 2.0)
	# A word to the party, who were waiting at the entrance for it.
	floor.call(&"_on_development_step", "say:/p_Together")
	await _wear(floor)
	var player: ScriptedPlayer = ScriptedPlayer.new()
	player.name = "FilmPlayer"
	floor.add_child(player)
	player.door_wanted.connect(Callable(floor, &"_use_target"))
	player.use_wanted.connect(Callable(floor, &"_use_target"))
	player.stepped.connect(Callable(floor, &"_on_development_step"))
	player.aim_at = _aim_at.bind(floor)
	var delver: NetDelver = floor.get(&"_delver") as NetDelver
	player.play(delver, PackedStringArray(["torch:on", "wait:0.5", "seek:delver:3", "wait:2"]))
	await player.finished
	_mark("walked")
	# A cut, black, while the three are stood beside the nearest creature.
	await _fade(1.0, 0.6)
	_mark("cut")
	player = ScriptedPlayer.new()
	floor.add_child(player)
	player.stepped.connect(Callable(floor, &"_on_development_step"))
	player.aim_at = _aim_at.bind(floor)
	player.drink_wanted.connect(
		func(kind: String) -> void:
			floor.get_node("Feed").drink.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, kind)
	)
	player.play(
		delver,
		PackedStringArray(
			["say:/p_Stay_close", "wait:0.8", "warp:creature", "wait:3.5", "fight:24"]
		)
	)
	_keep_on(player, floor)
	await _pause(3.0)
	_mark("fight")
	await _fade(0.0, 0.8)
	await _caption("FIGHT AS ONE", 2.0)
	await _until(func() -> bool: return _kept_done, 120.0)
	_mark("fought")


## Keeps [param player] playing the delver [param floor] stands now, until it has finished: a warp
## stands the delver anew, and a scripted player left with the old one would stand forever.
func _keep_on(player: ScriptedPlayer, floor: Node) -> void:
	_kept_done = false
	player.finished.connect(func() -> void: _kept_done = true)
	var playing: NetDelver = floor.get(&"_delver") as NetDelver
	while not _kept_done and is_instance_valid(floor) and is_instance_valid(player):
		var now: NetDelver = floor.get(&"_delver") as NetDelver
		if now != null and now != playing:
			playing = now
			player.retarget(now)
		await get_tree().process_frame
	_kept_done = true


## Opens the pack and puts on everything in it that can be worn, a piece at a time, as a player
## does once they are down; then shuts it, which asks the server to take the arrangement.
func _wear(floor: Node) -> void:
	var screen: Node = floor.get_node("InventoryScreen")
	var equipment: Equipment = floor.get_node("Equipment") as Equipment
	screen.call(&"set_open", true)
	await _pause(1.0)
	var worn: int = 0
	while worn < 6:
		var index: int = _wearable_index(equipment)
		if index < 0:
			break
		if not equipment.equip_from_inventory(index):
			break
		worn += 1
		await _pause(0.6)
	await _pause(0.8)
	screen.call(&"set_open", false)
	_mark("wore %d" % worn)
	await _pause(0.6)


## The placement in the bag of something that can be worn in a free slot, or below nought: a torch
## before a shield, so the one the camera follows carries its own light into the fight. Placements
## are kept by id, which is what taking one asks for, not by where they come in the list.
func _wearable_index(equipment: Equipment) -> int:
	var grid: InventoryGrid = equipment.get_inventory().get_grid()
	var loadout: Loadout = equipment.get_loadout()
	var best: int = -1
	var best_is_light: bool = false
	for placement in grid.get_placements():
		var item: ItemInstance = placement.item
		if item == null or not item.definition.is_wearable():
			continue
		if loadout.get_item(item.get_slot()) != null:
			continue
		var light: bool = item.definition is LightItem
		if best < 0 or (light and not best_is_light):
			best = grid.index_at(placement.origin)
			best_is_light = light
	return best


## Where the nearest of [param kind] stands on [param floor]: a living creature, or what the floor
## itself finds for anything else.
func _aim_at(kind: String, floor: Node) -> Vector2:
	if kind != "creature":
		return floor.call(&"_aim_at", kind)
	var things: SeenThings = floor.get_node("World/Things") as SeenThings
	var delver: Node2D = floor.get(&"_delver") as Node2D
	var best: Vector2 = Vector2.INF
	if things == null or delver == null:
		return best
	var shown: Dictionary = things.shown()
	for id: int in shown:
		if String(things.kind_of(id)) != "creature":
			continue
		var thing: Node2D = shown[id] as Node2D
		if thing == null or thing.get(&"dead") == true:
			continue
		var at: Vector2 = thing.global_position
		if (
			best == Vector2.INF
			or at.distance_to(delver.global_position) < best.distance_to(delver.global_position)
		):
			best = at
	return best


## A free place in [param bag] for [param item] as it lies, top left first, or (-1, -1).
static func _spot_for(bag: InventoryGrid, item: ItemInstance) -> Vector2i:
	for y in bag.get_size().y:
		for x in bag.get_size().x:
			if bag.can_place(item, Vector2i(x, y), false):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _key(letter: String) -> InputEventKey:
	var key: InputEventKey = InputEventKey.new()
	key.unicode = letter.unicode_at(0)
	key.pressed = true
	return key


## Words over the picture, and after [param hold] seconds burnt out again (or left up for nought).
func _caption(words: String, hold: float) -> void:
	_band.visible = true
	_overlay.say(words, 3.0, CAPTION_TOP)
	if hold > 0.0:
		await _pause(hold)
		_unsay()
		await _pause(0.6)


## Burns out the caption up, and takes its band away once it has gone.
func _unsay() -> void:
	_overlay.burn()
	get_tree().create_timer(0.7).timeout.connect(func() -> void: _band.visible = false)


func _fade(to: float, seconds: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(_overlay, "fade", to, seconds)
	await tween.finished


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(test: Callable, seconds: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if test.call():
			return true
		await get_tree().process_frame
	return false


## The scene whose root is called [param root_name], once the game has gone to it.
func _scene_of(root_name: String) -> Node:
	while true:
		var current: Node = get_tree().current_scene
		if current != null and current.name == root_name and current.is_node_ready():
			return current
		await get_tree().process_frame
	return null


## A mark for the recorder: what began, and when, in seconds since the game started.
func _mark(what: String) -> void:
	print("FILM %.2f %s" % [float(Time.get_ticks_msec() - _began) / 1000.0, what])
