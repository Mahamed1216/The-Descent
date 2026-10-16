extends Camera3D
## The launch trailer's film camera (13 October 2026): put anywhere and pointed anywhere by the
## director, where the game's own camera only ever looks down at the delver from one angle.
##
## It changes where the floor is seen from and nothing about what is seen: the floor is drawn
## through the same mask of the delver's sight whatever looks at it, so a room the delver cannot
## see is as black from here as from above. Stone standing between it and what the delver sees is
## cut away for it, as it is for the game's camera, unless a shot wants the walls whole.
##
## Nothing in the game uses it.

## Where it stands and what it looks at, in metres: from the floor's corner, or from the feet of
## [member subject] while it rides with one.
var eye: Vector3 = Vector3(0.0, 2.0, 4.0)
var target: Vector3 = Vector3.ZERO
## A lean about the line of sight, in radians.
var roll: float = 0.0
## Whether stone hiding what the delver sees is cut away for this camera.
var cutaway: bool = true
## What it rides with, if anything, and how closely it keeps up: higher is tighter.
var subject: Node2D = null
var keep_up: float = 5.0

var _origin: Vector3 = Vector3.ZERO
var _settled: bool = false


func _init() -> void:
	fov = 40.0
	near = 0.05
	far = 150.0
	# After the floor's own view has moved its camera and said where that camera is, so what this
	# one says wins.
	process_priority = 1000


func _process(delta: float) -> void:
	if current:
		place(delta)


## Starts riding with [param node], from where it stands now rather than catching up to it.
func ride(node: Node2D) -> void:
	subject = node
	_settled = false


## Stands the camera where it is meant to be this frame, and tells the floor's shaders where it is.
func place(delta: float = 0.0) -> void:
	if subject != null and is_instance_valid(subject):
		var wanted: Vector3 = WorldSpace.to_view(subject.global_position)
		if not _settled or delta <= 0.0:
			_origin = wanted
			_settled = true
		else:
			_origin = _origin.lerp(wanted, 1.0 - exp(-delta * keep_up))
	else:
		_origin = Vector3.ZERO
	var from: Vector3 = _origin + eye
	var to: Vector3 = _origin + target
	global_position = from
	if from.distance_to(to) > 0.001:
		var up: Vector3 = Vector3.UP
		if absf((to - from).normalized().dot(Vector3.UP)) > 0.999:
			up = Vector3.FORWARD
		look_at(to, up)
		if roll != 0.0:
			rotate_object_local(Vector3.BACK, roll)
	RenderingServer.global_shader_parameter_set(WorldView.CAMERA_PARAMETER, global_position)
	RenderingServer.global_shader_parameter_set(
		WorldView.CUTAWAY_PARAMETER, 1.0 if cutaway else 0.0
	)
