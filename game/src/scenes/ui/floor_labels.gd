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

## Everything that has a name written over it: items lying on the floor, and gold.
const GROUP: StringName = &"floor_label"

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


## Everything being shown that gets a name: near the player, or anywhere in sight
## while the show-names key is held. Anything the darkness is hiding is never in it.
##
## Items and gold alike: whatever joins [constant GROUP] and answers
## [code]get_label()[/code], [code]get_label_colour()[/code] and
## [code]label_top()[/code], the height its art reaches above its origin.
func visible_items() -> Array[Node2D]:
	var every: bool = (
		InputMap.has_action(&"show_labels") and Input.is_action_pressed(&"show_labels")
	)
	var shown: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group(GROUP):
		var labelled: Node2D = node as Node2D
		if labelled == null or labelled.is_queued_for_deletion():
			continue
		if not labelled.is_visible_in_tree() or str(labelled.call("get_label")) == "":
			continue
		if not every and _player != null:
			if labelled.global_position.distance_to(_player.global_position) > NEAR:
				continue
		shown.append(labelled)
	return shown


func _draw() -> void:
	var shown: Array[Node2D] = visible_items()
	if shown.is_empty():
		return

	var wanted: Array[Rect2] = []
	var labels: PackedStringArray = PackedStringArray()
	for labelled in shown:
		var label: String = str(labelled.call("get_label"))
		labels.append(label)
		var text_size: Vector2 = Vector2(
			float(PixelText.width_of(label)), float(GlyphPainter.CELL.y)
		)
		var top: float = float(labelled.call("label_top"))
		# Through whichever camera the floor is drawn with, 2D or 3D.
		var anchor: Vector2 = WorldView.to_screen(
			self, labelled.global_position, Vector2(0.0, top - LIFT)
		)
		var box: Vector2 = text_size + PAD * 2.0
		wanted.append(Rect2((anchor - Vector2(box.x * 0.5, box.y)).round(), box))

	var obstacles: Array[Rect2] = []
	if _player != null:
		var feet: Vector2 = WorldView.to_screen(self, _player.global_position)
		obstacles.append(Rect2(feet + BODY.position, BODY.size))

	var placed: Array[Rect2] = LabelStack.arrange(wanted, obstacles)
	var target: Node = null if _player == null else _player.get_interaction_target()
	for index in shown.size():
		var box: Rect2 = placed[index]
		draw_rect(box, PLATE, true)
		if shown[index] == target:
			draw_rect(box.grow(1.0), FRAME, false, 2.0)
		PixelText.draw(
			self, labels[index], box.position + PAD, shown[index].call("get_label_colour")
		)
