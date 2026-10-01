class_name HeldShield
extends Node2D
## The shield in the player's off hand, drawn on them: carried at their side, and raised in
## front of them while they guard.
##
## The character sheet was drawn with a sword and no shield, and its guard pose raises the
## blade. Guarding behind a shield showed the sword coming up, and a player read it, fairly,
## as the sword doing the blocking. The shield is its own picture, drawn from the item's
## icon over the figure, so any shield anybody paints is carried without new frames on the
## sheet.
##
## In the hand the torch is carried in, since that is the hand it takes, and drawn behind
## the body when the player faces away and in front of it otherwise, as the torch is.
## Drawn through [ItemArt], so the 3D view carries it too.

## The most room a shield takes on the figure, in pixels: at the side, and raised.
const CARRIED_BOX: Vector2 = Vector2(18.0, 22.0)
const RAISED_BOX: Vector2 = Vector2(24.0, 30.0)

## Where the middle of a carried shield hangs below the hand that holds it, in pixels.
const CARRIED_DROP: float = 6.0

## Where the middle of a raised shield is, from the feet, and how far towards the way the
## player faces it is held out.
const RAISED_AT: Vector2 = Vector2(0.0, -30.0)
const RAISED_REACH: float = 10.0

## How much of its face a raised shield shows side on: none of the figure is square to the
## camera then, and a shield seen edge on is narrow.
const SIDE_ON_WIDTH: float = 0.55
const DIAGONAL_WIDTH: float = 0.8

var _player: Player = null

## What was last drawn, so the shield is only redrawn when something about it changes.
var _drawn_id: StringName = &""
var _drawn_rect: Rect2 = Rect2()


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		Log.warn("HeldShield", "expected a Player parent")


func _process(_delta: float) -> void:
	if _player == null:
		return
	var id: StringName = shield_id()
	var rect: Rect2 = shield_rect()
	if id != _drawn_id or rect != _drawn_rect:
		_drawn_id = id
		_drawn_rect = rect
		queue_redraw()
	_order_against_body()


## The shield being carried, as the id of its icon, or nothing.
func shield_id() -> StringName:
	if _player == null or _player.shield == null:
		return &""
	return _player.shield.id


## Whether the shield is up: the guard raised, and a shield to raise.
func is_raised() -> bool:
	return shield_id() != &"" and _player.is_guarding()


## Where the shield is drawn, relative to the player's feet: raised before them while they
## guard, and otherwise hanging from the off hand.
func shield_rect() -> Rect2:
	var id: StringName = shield_id()
	var icon: Vector2 = Vector2(ItemPainter.region_of(id).size)
	if icon.x <= 0.0 or icon.y <= 0.0:
		return Rect2()
	var facing: Facing.Direction = _player.facing
	var raised: bool = is_raised()
	var box: Vector2 = RAISED_BOX if raised else CARRIED_BOX
	var size: Vector2 = (icon * minf(box.x / icon.x, box.y / icon.y)).round()
	var middle: Vector2
	if raised:
		middle = RAISED_AT + Facing.to_vector(facing) * RAISED_REACH
		if facing != Facing.Direction.SOUTH and facing != Facing.Direction.NORTH:
			var share: float = DIAGONAL_WIDTH if not Facing.is_cardinal(facing) else SIDE_ON_WIDTH
			size.x = maxf(2.0, roundf(size.x * share))
	else:
		middle = Player.TORCH_OFFSET + Player.TORCH_HANDS[int(facing)]
		middle.y += CARRIED_DROP
	return Rect2((middle - size * 0.5).round(), size)


## Whether the shield is drawn behind the body: when the player faces away, as the torch is.
func is_behind() -> bool:
	if _player == null:
		return false
	var facing: Facing.Direction = _player.facing
	return (
		facing == Facing.Direction.NORTH
		or facing == Facing.Direction.NORTH_EAST
		or facing == Facing.Direction.NORTH_WEST
	)


## Puts this before the body's picture to be behind it and after it to be in front. The
## player's children are drawn in order, so the order is the whole of it.
func _order_against_body() -> void:
	var visual: Node = _player.get_node_or_null("Visual")
	if visual == null:
		return
	var mine: int = get_index()
	var body: int = visual.get_index()
	if is_behind() and mine > body:
		_player.move_child(self, body)
	elif not is_behind() and mine < body:
		_player.move_child(self, body)


func _draw() -> void:
	if _drawn_id != &"" and _drawn_rect.has_area():
		ItemArt.draw(self, _drawn_id, _drawn_rect)
