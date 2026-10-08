class_name HintWatch
extends Node
## Notices the moment each first lesson matters, on a floor offline or online, and shows it on the
## hud (decision 0060). What the lessons are and when each is told is [HintBook]'s.
##
## Every moment is something the player is shown or does, never something that merely exists:
## - **the torch:** arriving on a floor;
## - **doors**, and **searching:** the use key's prompt naming a door, or something to search or
##   pick up. The prompt only ever names what the player can see;
## - **wind:** half of it spent;
## - **a creature:** the first living one the player can see. Offline, that is one the darkness
##   does not conceal; online, one the instance server shows, and it shows a creature only while it
##   is seen. A creature in the dark is never a moment, however near;
## - **the pack:** the first search or pick-up;
## - **the draught:** health down to half;
## - **the stairs** and **the gate:** seen. Offline they are architecture and never concealed, so
##   they are looked for in the player's own sight, lit and in line of sight; online the server
##   shows them once they are seen;
## - **death:** dying.
##
## A moment is noticed whenever it comes, but its hint waits while anything covers the floor, the
## name of a floor just arrived on included, so none is told to a screen nobody can read. The one
## exception is death, which is told over everything, since nothing comes after it.

## The actions whose press does what a hint says, or brings the next one.
const WATCHED: Array[StringName] = [
	&"torch_toggle", &"torch_drop", &"interact", &"inventory", &"drink"
]

## How often the floor is looked at for a moment that has come, in seconds.
const LOOK_EVERY: float = 0.25

## How far down health and wind are when their hints matter, as shares of whole.
const HURT: float = 0.5
const WINDED: float = 0.5

## What the hints are, and which have been told. Made from the settings when nobody gives one.
var book: HintBook = null
var hud: RunHud = null

## The body the hints are about: how hurt it is, and how much wind it has.
var combatant: Combatant = null
var stamina: StaminaPool = null
## What the use key would use now, as the floor chooses it: [code]() -> Node[/code].
var target_of: Callable = Callable()
## Whether anything is open over the floor: [code]() -> bool[/code]. Hints wait while it is.
var covered: Callable = Callable()
## Whether the keys are writing words rather than playing, as into chat: [code]() -> bool[/code].
## No press means anything while they are.
var typing: Callable = Callable()

## Offline, the player's sight, in which the architecture worth a hint is looked for.
var visibility: VisibilityController = null

## Architecture to look for, offline: each with the hint seeing it brings, and the points looked
## at. Seen once any of them is lit and in line of sight.
var _landmarks: Array[Dictionary] = []
var _look_left: float = 0.0
## Whether a death is being told, over anything else.
var _urgent: bool = false
## The words of the hint showing, written with the keys as they are now.
var _words_id: StringName = &""
var _words: PackedStringArray = PackedStringArray()


func _ready() -> void:
	if book == null:
		book = HintBook.new(Settings.data.hints_seen, Settings.data.hints_enabled)
	book.told.connect(Settings.note_hint)
	Settings.changed.connect(_on_settings_changed)


## The floor has just been arrived on: the torch, and what the dark hides.
func begin() -> void:
	book.offer(HintBook.TORCH)


## Looks for [param landmark], offline, in the player's sight, and offers [param id] once it is
## seen. [param half_size] is how far its edges are from its middle.
func watch_landmark(landmark: Node2D, id: StringName, half_size: Vector2) -> void:
	if landmark == null:
		return
	_landmarks.append({"node": landmark, "id": id, "half": half_size})


## The player pressed [param action]: whatever hint it does is done, and a search or a pick-up
## brings the pack's.
func notice_pressed(action: StringName) -> void:
	match action:
		&"torch_toggle", &"torch_drop":
			book.done(HintBook.TORCH)
		&"inventory":
			book.done(HintBook.PACK)
		&"drink":
			book.done(HintBook.DRAUGHT)
		&"interact":
			match lesson_of_target(_target()):
				HintBook.DOORS:
					book.done(HintBook.DOORS)
				HintBook.SEARCH:
					book.done(HintBook.SEARCH)
					book.offer(HintBook.PACK)


## Things the instance server has just shown the player, online, as [code]{"id", "kind",
## "state"}[/code] each: a living creature among them, or the stairs or the gate, is a moment.
## The server shows nothing the player cannot see, so nothing here can be told of the dark.
func notice_shown(entries: Array) -> void:
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		var state: Variant = (entry as Dictionary).get("state", {})
		match StringName(str((entry as Dictionary).get("kind", ""))):
			SightLedger.CREATURE:
				if not (state is Dictionary and bool((state as Dictionary).get("dead", false))):
					book.offer(HintBook.CREATURE)
			SightLedger.EXIT:
				book.offer(HintBook.GATE)
			SightLedger.STAIRS:
				book.offer(HintBook.STAIRS)


## The player died: what a death costs, told at once, over anything else. Returns whether it will
## be told, so the floor can wait while it is read.
func notice_death() -> bool:
	_urgent = true
	return book.offer(HintBook.DEATH, true)


## Looks at the floor for every moment that has come.
func look() -> void:
	# Valid, not just set: online the delver, and its body with it, is made again on every floor.
	if is_instance_valid(combatant) and not combatant.is_dead():
		if combatant.get_health().get_ratio() <= HURT:
			book.offer(HintBook.DRAUGHT)
	if stamina != null and stamina.get_ratio() <= WINDED:
		book.offer(HintBook.STAMINA)
	var lesson: StringName = lesson_of_target(_target())
	if lesson != &"":
		book.offer(lesson)
	if visibility == null:
		return
	if not book.is_told(HintBook.CREATURE) and _sees_a_creature():
		book.offer(HintBook.CREATURE)
	var field: VisionField = visibility.get_field()
	for landmark: Dictionary in _landmarks:
		var node: Variant = landmark["node"]
		if is_instance_valid(node) and field.is_any_point_visible(_points_of(landmark)):
			book.offer(landmark["id"])


## The lesson the use key's prompt for [param target] brings: doors, searching, or none.
static func lesson_of_target(target: Variant) -> StringName:
	if target == null or not is_instance_valid(target):
		return &""
	if target is Door:
		return HintBook.DOORS
	for kind: Variant in [LootSource, GroundItem, GoldPile, DungeonKey, RemoteRemains]:
		if is_instance_of(target, kind):
			return HintBook.SEARCH
	if target is RemoteCreature:
		return HintBook.SEARCH
	return &""


## Whether [param node] is a living creature the player can see, offline: one the darkness does
## not conceal.
static func is_seen_creature(node: Variant) -> bool:
	if not is_instance_valid(node) or not node is Enemy:
		return false
	var creature: Enemy = node
	if creature.is_queued_for_deletion() or creature.get_combatant().is_dead():
		return false
	var concealable: Concealable = creature.get_node_or_null(^"Concealable") as Concealable
	return concealable != null and not concealable.is_concealed()


func _process(delta: float) -> void:
	if book == null or hud == null:
		return
	if not _says(typing):
		for action in WATCHED:
			if InputMap.has_action(action) and Input.is_action_just_pressed(action):
				notice_pressed(action)
	_look_left -= delta
	if _look_left <= 0.0:
		_look_left = LOOK_EVERY
		look()
	var readable: bool = hud.is_visible_in_tree()
	if not _urgent:
		readable = readable and not hud.is_announcing() and not _says(covered)
	if readable:
		book.tick(delta)
	_show()


## Puts the hint showing on the hud, or takes it off.
func _show() -> void:
	var id: StringName = book.showing()
	if id == &"":
		hud.show_hint(PackedStringArray(), 0.0)
		return
	if id != _words_id:
		_words_id = id
		_words = HintBook.words(id, RunHud.input_label)
	hud.show_hint(_words, book.opacity())


## A key rebound while a hint shows is written as the new key at once.
func _on_settings_changed() -> void:
	_words_id = &""


func _target() -> Variant:
	return target_of.call() if target_of.is_valid() else null


func _sees_a_creature() -> bool:
	for node: Variant in get_tree().get_nodes_in_group(Enemy.GROUP):
		if is_seen_creature(node):
			return true
	return false


static func _says(question: Callable) -> bool:
	return question.is_valid() and bool(question.call())


static func _points_of(landmark: Dictionary) -> PackedVector2Array:
	var middle: Vector2 = (landmark["node"] as Node2D).global_position
	var half: Vector2 = landmark["half"]
	return PackedVector2Array(
		[
			middle,
			middle + Vector2(-half.x, 0.0) * 0.6,
			middle + Vector2(half.x, 0.0) * 0.6,
			middle + Vector2(0.0, -half.y) * 0.6,
			middle + Vector2(0.0, half.y) * 0.6,
		]
	)
