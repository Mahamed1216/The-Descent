class_name FloorLabels
extends Control
## The names of the items lying on the floor, written over them.
##
## A small item on the floor is a few pixels of colour: a ring, a cord or a hood
## could only be told apart by walking up to each and reading the prompt. So an item
## near the player has its name over it, in its rarity's colour, and the one the
## interact key would take is framed. Holding the show-names key writes the name
## over every item in sight, the way the old isometric games did on Alt.
##
## Drawn on the interface layer, so a name is as readable at the edge of the light
## as in the middle of it, but only ever for an item that is itself being shown.
## [Concealable] hides an item nobody can see, and a hidden item gets no label: a
## name over an unlit room would say what is in it as surely as a lamp.
##
## Placed through [LabelStack], so a pile of loot is a readable stack of names
## rather than one smudge, and so the stack climbs round the player's body rather
## than covering it.

## How near the player an item has to be for its name to show without the key, in
## world pixels. A few steps: far enough to decide whether to walk over, near enough
## that a room of loot is not a wall of words.
const NEAR: float = 224.0

## How far above the top of an item's icon its name sits, in pixels.
const LIFT: float = 4.0

## Room around the words, in pixels.
const PAD: Vector2 = Vector2(4.0, 2.0)

## The part of the screen the player's body covers, around their feet: kept clear
## of names.
const BODY: Rect2 = Rect2(-22.0, -70.0, 44.0, 74.0)

## The plate behind a name.
const PLATE: Color = Color(0.02, 0.02, 0.03, 0.72)

## The frame round the name the interact key would take.
const FRAME: Color = Color(0.88, 0.66, 0.34, 1.0)

var _player: Player = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The player whose target is framed, and around whom names show.
func watch(player: Player) -> void:
	_player = player


func _process(_delta: float) -> void:
	queue_redraw()


## Every item being shown that gets a name: near the player, or anywhere in sight
## while the show-names key is held. Items the darkness is hiding are never in it.
func visible_items() -> Array[GroundItem]:
	var every: bool = (
		InputMap.has_action(&"show_labels") and Input.is_action_pressed(&"show_labels")
	)
	var shown: Array[GroundItem] = []
	for node in get_tree().get_nodes_in_group(GroundItem.GROUP):
		var item: GroundItem = node as GroundItem
		if item == null or item.is_queued_for_deletion() or not item.is_visible_in_tree():
			continue
		if item.get_label() == "":
			continue
		if not every and _player != null:
			if item.global_position.distance_to(_player.global_position) > NEAR:
				continue
		shown.append(item)
	return shown


func _draw() -> void:
	var items: Array[GroundItem] = visible_items()
	if items.is_empty():
		return

	var to_screen: Transform2D = get_viewport().get_canvas_transform()
	var wanted: Array[Rect2] = []
	for item in items:
		var text_size: Vector2 = Vector2(
			float(PixelText.width_of(item.get_label())), float(GlyphPainter.CELL.y)
		)
		var top: float = GroundItem.floor_rect(item.drawn_art()).position.y
		var anchor: Vector2 = to_screen * (item.global_position + Vector2(0.0, top - LIFT))
		var box: Vector2 = text_size + PAD * 2.0
		wanted.append(Rect2((anchor - Vector2(box.x * 0.5, box.y)).round(), box))

	var obstacles: Array[Rect2] = []
	if _player != null:
		var feet: Vector2 = to_screen * _player.global_position
		obstacles.append(Rect2(feet + BODY.position, BODY.size))

	var placed: Array[Rect2] = LabelStack.arrange(wanted, obstacles)
	var target: Node = null if _player == null else _player.get_interaction_target()
	for index in items.size():
		var box: Rect2 = placed[index]
		draw_rect(box, PLATE, true)
		if items[index] == target:
			draw_rect(box.grow(1.0), FRAME, false, 2.0)
		PixelText.draw(
			self, items[index].get_label(), box.position + PAD, items[index].get_label_colour()
		)
