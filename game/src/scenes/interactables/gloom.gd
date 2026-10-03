class_name Gloom
extends Area2D
## A patch of the Void where light is swallowed: a torch carried into it shrinks to a glow,
## and comes back when it is carried out.
##
## Darkness as a place rather than an absence. Whatever stands in the gloom is seen only by
## what little light gets through, so it is somewhere to hide and somewhere to be ambushed;
## it lies on the floor as a slick of black that drinks the torchlight round its edge.

## How much of its reach a carried light keeps in the gloom.
const KEEPS: float = 0.35

## How big the patch is, in pixels, centred on the node.
@export var size: Vector2 = Vector2(192.0, 128.0)

var _dimmed: Array[Torch] = []
var _inside: Array[Player] = []
var _visual: Node2D = null


func _ready() -> void:
	name = "Gloom"
	z_index = FloorTiles.LYING_Z
	collision_layer = 0
	collision_mask = 2
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	add_child(shape)
	_visual = Node2D.new()
	_visual.name = "Visual"
	_visual.draw.connect(_on_visual_draw)
	add_child(_visual)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _physics_process(_delta: float) -> void:
	# Whatever light a delver in the gloom carries now, picked up or swapped since stepping in.
	for player: Variant in _inside.duplicate():
		if not is_instance_valid(player):
			_inside.erase(player)
			continue
		var torch: Torch = (player as Player).get_torch()
		if torch != null and not _dimmed.has(torch):
			torch.gloom = KEEPS
			_dimmed.append(torch)


## Whether [param point], on the plane, is in the gloom.
func covers(point: Vector2) -> bool:
	return Rect2(global_position - size * 0.5, size).has_point(point)


func _on_body_entered(body: Node2D) -> void:
	var player: Player = body as Player
	if player != null and not _inside.has(player):
		_inside.append(player)


func _on_body_exited(body: Node2D) -> void:
	var player: Player = body as Player
	if player == null:
		return
	_inside.erase(player)
	for torch: Variant in _dimmed.duplicate():
		if is_instance_valid(torch):
			(torch as Torch).gloom = 1.0
	_dimmed.clear()


func _exit_tree() -> void:
	for torch: Variant in _dimmed:
		if is_instance_valid(torch):
			(torch as Torch).gloom = 1.0
	_dimmed.clear()


func _on_visual_draw() -> void:
	FixtureArt.draw_in(_visual, &"gloom", Rect2(-size * 0.5, size))
