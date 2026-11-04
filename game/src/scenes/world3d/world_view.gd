class_name WorldView
extends Node3D
## The floor drawn in 3D.
##
## Everything the game decides is still decided on its 2D plane: movement and collision,
## light and sight, what creatures notice, what is hidden. This draws that plane and
## nothing else. It builds the stone from the floor's rectangles, hangs a door for every
## door, burns a light for every light, stands everything else up as painted cards, and
## looks at it all from above and to the south; see decision 0020.
##
## Darkness is kept three ways, each enough on its own for the rule it serves. There is no
## ambient light at all, so stone no light reaches is black. Every light is kept to the
## reach the game gives it and casts shadows, so light stops at walls and shut doors. And
## every surface is multiplied by a mask drawn from the game's own sight polygon, so a lit
## room the player cannot see is as black as an unlit one; see [VisionMask].
##
## The 2D world goes on existing and running underneath. It is only no longer drawn: its
## canvas is moved onto a layer the screen leaves out.

## Group the view joins, so labels and glints can find the camera without a path.
const GROUP: String = "world_view"

## The project setting that chooses between the 3D view and the 2D one.
const SETTING: String = "descent/view/world_3d"

## The canvas layer the 2D world is moved to while the 3D view draws it, which the screen
## is set to leave out.
const HIDDEN_CANVAS_LAYER: int = 1 << 19

## Floor beyond the outermost wall that the mask still covers, in pixels.
const MASK_MARGIN: float = 128.0

## How far past the edge of the picture things are still kept up to date, in pixels:
## enough for the tallest thing standing just below the screen to reach into it.
const CULL_MARGIN: float = 160.0

## The viewer's own faint glow, and the cold light dark vision sees by: engine brightness,
## and how high above the floor each burns, in metres.
const GLOW_ENERGY: float = 0.6
const GLOW_HEIGHT: float = 1.1
const DARK_SIGHT_ENERGY: float = 0.7
const DARK_SIGHT_HEIGHT: float = 2.4

## Things that lie flat on the floor rather than standing up from it.
const LYING: Array[String] = [
	"GroundItem",
	"GoldPile",
	"Trap",
	"DungeonKey",
	"GasVent",
	"PoisonCloud",
	"WebSnare",
	"Bolt",
	"Wisp",
	"Caltrops",
	"FlameJet",
	"FirePatch",
	"ClimbEnd",
	"Rift",
	"Gloom",
	"CurseSigil",
	"Inscription",
	"AlarmGlyph"
]

## The global shader values the cutaway reads. Declared in `project.godot`.
const CAMERA_PARAMETER: StringName = &"view_camera_position"
const CUTAWAY_PARAMETER: StringName = &"cutaway_on"

## Set by a test to draw floors in 3D (1) or in 2D (0) whatever the project says, and
## back to -1 to leave it to the project again.
static var forced: int = -1

## How much the picture costs to draw, one of [enum GameSettings.Quality], set from the
## player's settings. Lower drops ambient occlusion, then glow, and halves the shadow
## atlas; it never drops a shadow, because a light without one shines through walls.
static var quality: int = GameSettings.Quality.HIGH

var _world: Node2D = null
var _containers: Array[Node2D] = []
var _controller: VisibilityController = null
var _viewer: Node2D = null
var _camera: ViewCamera = null
var _mask: VisionMask = null
var _cards: Dictionary = {}
var _lights: Dictionary = {}
var _glow: OmniLight3D = null
var _dark_sight: OmniLight3D = null
var _stale: Array[CardView] = []
var _stairs: Array[StairsView] = []

## The floor's walls, which what hangs on a wall finds its face among.
var _walls: Array[Rect2] = []
var _overlay: CanvasItem = null

## Online, the walls of each piece the player has been shown, by piece; see [method show_piece].
var _piece_walls: Dictionary = {}


## Whether floors are drawn in 3D: the project's choice, and never where nothing is
## drawn at all.
##
## The test runner draws in 2D unless a test asks otherwise through [member forced]. The
## rules under test run on the plane either way, and a floor built in 3D for every test
## that loads one would only make the suite slower.
static func is_enabled() -> bool:
	if forced >= 0:
		return forced == 1
	if DisplayServer.get_name() == "headless":
		return false
	for argument in OS.get_cmdline_args():
		if argument.to_lower().contains("gdunit"):
			return false
	return bool(ProjectSettings.get_setting(SETTING, true))


## The view drawing [param node]'s floor, or null when it is drawn in 2D.
static func find(node: Node) -> WorldView:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group(GROUP) as WorldView


## How tall a character [param id], [param silhouette] pixels tall on the plane, is drawn
## now, in the plane's pixels as [method to_screen] lifts them: in 3D, a character drawn as
## its model stands upright, and the camera looking down sees it as tall as a leaning card a
## little over half its height. Anything else is drawn as tall as its silhouette.
static func drawn_height(context: Node, id: StringName, silhouette: float) -> float:
	var height: float = CharacterModels.height_of(id)
	if height <= 0.0:
		height = CreatureModels.height_of(id)
	if height <= 0.0 or find(context) == null:
		return silhouette
	return height * cos(ViewCamera.pitch()) * WorldSpace.PIXELS_PER_METRE


## Where [param point] on the game's plane shows on screen, in the interface's pixels,
## with [param offset] added the way the 2D world draws it: across, and up for a negative
## y. Through the 3D camera when there is one, and through the 2D canvas when there is not.
static func to_screen(context: Node, point: Vector2, offset: Vector2 = Vector2.ZERO) -> Vector2:
	var view: WorldView = find(context)
	if view == null or view._camera == null:
		return context.get_viewport().get_canvas_transform() * (point + offset)
	return view.project(point, offset)


## Where on the game's plane the point [param screen] falls, in the interface's pixels:
## [method to_screen] the other way, for a bow aimed at the floor under the pointer. Through the
## 3D camera onto the floor's level when there is one, and through the 2D canvas when there is
## not.
static func to_plane_from_screen(context: Node, screen: Vector2) -> Vector2:
	var view: WorldView = find(context)
	if view == null or view._camera == null:
		return context.get_viewport().get_canvas_transform().affine_inverse() * screen
	var origin: Vector3 = view._camera.project_ray_origin(screen)
	var direction: Vector3 = view._camera.project_ray_normal(screen)
	if direction.y > -0.01:
		return WorldSpace.to_plane(origin)
	return WorldSpace.to_plane(origin + direction * (-origin.y / direction.y))


func _ready() -> void:
	add_to_group(GROUP)


func _exit_tree() -> void:
	CardRecord.recording = false
	CardRecord.clear()
	RenderingServer.global_shader_parameter_set(CUTAWAY_PARAMETER, 0.0)
	if _world != null and is_instance_valid(_world):
		_world.visibility_layer = 1
		var viewport: Viewport = _world.get_viewport()
		if viewport != null:
			viewport.canvas_cull_mask |= HIDDEN_CANVAS_LAYER
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.process_mode = Node.PROCESS_MODE_INHERIT
		_overlay.visible = true


## Draws the floor under [param world] in 3D from now on.
##
## [param containers] are the nodes whose children are the things standing on the floor:
## each child becomes cards, and so does anything added later. [param shape] is the
## floor's stone, [param controller] its darkness, and [param viewer] whose eyes it is
## seen through.
func show_floor(
	world: Node2D,
	containers: Array[Node2D],
	shape: FloorShape,
	controller: VisibilityController,
	viewer: Node2D,
	dressing: FloorDressing = null
) -> void:
	_world = world
	_walls = shape.walls
	_containers = containers
	_controller = controller
	_viewer = viewer
	CardRecord.recording = true

	add_child(make_environment())
	world.get_viewport().positional_shadow_atlas_size = (
		2048 if quality == GameSettings.Quality.LOW else 4096
	)
	_camera = ViewCamera.new()
	_camera.name = "Camera"
	add_child(_camera)
	_camera.current = true

	_mask = VisionMask.new()
	_mask.name = "VisionMask"
	add_child(_mask)
	_mask.cover(shape.get_bounds().grow(MASK_MARGIN))
	if controller != null:
		controller.field_updated.connect(_mask.show_field)
		_mask.show_field(controller.get_field())

	var stone: Node3D = Node3D.new()
	stone.name = "Architecture"
	add_child(stone)
	var grid: GroundGrid = Architecture.build(shape, stone)
	for footprint in shape.stairs:
		var well: StairsView = StairsView.new()
		stone.add_child(well)
		well.build(footprint, grid)
		_stairs.append(well)
	if dressing != null:
		var stained: DressingView = DressingView.new()
		stone.add_child(stained)
		stained.build(dressing)

	_build_viewer_lights()
	for container in containers:
		container.child_entered_tree.connect(_on_child_entered)
		container.child_exiting_tree.connect(_on_child_exiting)
		for child in container.get_children():
			_consider(child)

	# The 2D world stays, and runs, and is simply no longer drawn.
	world.visibility_layer = HIDDEN_CANVAS_LAYER
	world.get_viewport().canvas_cull_mask &= ~HIDDEN_CANVAS_LAYER
	# Except the 2D darkness, which rebuilds a thousand wedges every frame for a picture
	# nobody sees. The mask stands in for it; concealment never read it.
	_overlay = world.get_node_or_null("ShadowOverlay") as CanvasItem
	if _overlay != null:
		_overlay.process_mode = Node.PROCESS_MODE_DISABLED
		_overlay.visible = false
	_process(0.0)


## Where [param point] on the plane shows on screen through the 3D camera, with
## [param offset] across and, for a negative y, up a card as the 2D world draws it.
func project(point: Vector2, offset: Vector2 = Vector2.ZERO) -> Vector2:
	var feet: Vector3 = WorldSpace.to_view(point + Vector2(offset.x, 0.0))
	var lifted: Vector3 = feet + ViewCamera.card_up() * WorldSpace.metres(-offset.y)
	return _camera.unproject_position(lifted)


## How high the ground is under [param point] on the plane, in metres: down a flight of
## stairs, and level everywhere else.
func ground_at(point: Vector2) -> float:
	var height: float = 0.0
	for well in _stairs:
		height = minf(height, well.ground_at(point))
	return height


## Builds again the stone of [param piece] of an online floor, from [param shape], the part of
## it the player has been shown; and lays the mask wider when [param known], the floor known so
## far, has grown past it (decision 0053). An online floor is shown with no stone at first, and
## grows a piece at a time as its player sees it.
func show_piece(piece: Vector2i, shape: FloorShape, known: Rect2) -> void:
	var stone: Node3D = get_node_or_null("Architecture") as Node3D
	if stone == null:
		return
	var label: String = "Piece%d_%d" % [piece.x, piece.y]
	var old: Node = stone.get_node_or_null(label)
	if old != null:
		stone.remove_child(old)
		old.queue_free()
	var holder: Node3D = Node3D.new()
	holder.name = label
	stone.add_child(holder)
	Architecture.build(shape, holder)
	# The same list every card was handed, refilled, so what hangs on a wall finds the new ones.
	_piece_walls[piece] = shape.walls
	_walls.clear()
	for walls: Array in _piece_walls.values():
		_walls.append_array(walls)
	if known.has_area() and not _mask.get_covered().encloses(known):
		_mask.cover(known.grow(Architecture.PIECE.x))


## The camera the floor is seen through.
func get_camera() -> ViewCamera:
	return _camera


## The mask of what the player sees.
func get_mask() -> VisionMask:
	return _mask


## The cards standing for [param actor], or null.
func card_of(actor: Node) -> CardView:
	return _cards.get(actor, null)


## The light burning for [param torch], or null.
func light_of(torch: Torch) -> LightView:
	return _lights.get(torch, null)


func _process(_delta: float) -> void:
	if _viewer != null and is_instance_valid(_viewer) and _camera != null:
		var feet: Vector3 = WorldSpace.to_view(_viewer.global_position)
		_camera.follow(feet)
		# Stone hiding what the player sees is cut away for this camera and no other.
		RenderingServer.global_shader_parameter_set(CAMERA_PARAMETER, _camera.global_position)
		RenderingServer.global_shader_parameter_set(CUTAWAY_PARAMETER, 1.0)
	_follow_viewer_lights()
	for card in _stale:
		if is_instance_valid(card):
			card.collect()
	_stale.clear()
	# Only what the camera could show is kept up to date. A floor holds hundreds of
	# things, and nearly all of them are rooms away.
	var shown: Rect2 = visible_floor()
	for card: CardView in _cards.values():
		if shown.has_point(card.get_anchor()):
			card.sync()
		else:
			card.park()


## The floor the camera can see, in pixels on the plane, with room round it for anything
## standing just off the edge whose top reaches into the picture.
func visible_floor() -> Rect2:
	if _camera == null or not _camera.is_inside_tree():
		return Rect2()
	var size: Vector2 = get_viewport().get_visible_rect().size
	var seen: Rect2 = Rect2(WorldSpace.to_plane(_camera.global_position), Vector2.ZERO)
	for corner: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]:
		var origin: Vector3 = _camera.project_ray_origin(corner)
		var direction: Vector3 = _camera.project_ray_normal(corner)
		if direction.y > -0.01:
			continue
		seen = seen.expand(WorldSpace.to_plane(origin + direction * (-origin.y / direction.y)))
	return seen.grow(CULL_MARGIN)


## Makes cards, a light or a door for [param node] if it is one of the things on the floor.
func _consider(node: Node) -> void:
	var torch: Torch = node as Torch
	if torch != null:
		_watch_light(torch)
	var door: Door = node as Door
	if door != null:
		var hung: DoorView = DoorView.new()
		add_child(hung)
		hung.watch(door)
		return
	var actor: Node2D = node as Node2D
	if actor == null or _containers.has(actor) or _cards.has(actor) or not _draws_on_floor(actor):
		return
	var card: CardView = CardView.new()
	card.ground = ground_at
	card.walls = _walls
	add_child(card)
	card.watch(actor, ViewCamera.pitch(), _lies_flat(actor))
	_cards[actor] = card
	# Kept on the card so it can be let go of again: a torch put down and picked up leaves
	# the floor and comes back, and would be connected twice.
	var changed: Callable = _on_actor_changed.bind(card)
	card.set_meta(&"changed", changed)
	actor.child_entered_tree.connect(changed)
	actor.child_exiting_tree.connect(changed)
	# And when its pictures only change places: a torch or a shield moving behind the body
	# as the player turns away is drawn in a new order, not by new children.
	var reordered: Callable = _on_actor_reordered.bind(card)
	card.set_meta(&"reordered", reordered)
	actor.child_order_changed.connect(reordered)
	# A torch held by somebody, or burning inside something, is drawn as part of what holds
	# it and only needs its light.
	for child in actor.get_children():
		if child is Torch:
			_watch_light(child as Torch)


## Burns a light for [param torch] from now on, once.
func _watch_light(torch: Torch) -> void:
	if _lights.has(torch):
		return
	var light: LightView = LightView.new()
	light.ground = ground_at
	add_child(light)
	light.watch(torch)
	_lights[torch] = light


## Whether [param actor] is something standing or lying on the floor, rather than the
## darkness, the camera, the stone the 3D view builds for itself, or a bare body.
func _draws_on_floor(actor: Node2D) -> bool:
	if actor is VisibilityController or actor is CanvasModulate or actor is Camera2D:
		return false
	if actor is TileMapLayer or actor is StaticBody2D or actor is LightOccluder2D:
		return false
	# The 2D darkness and its debug view: the mask stands in for the one, and the other
	# draws only for whoever is building the floor.
	if actor.name == "ShadowOverlay" or actor.name == "VisionDebug":
		return false
	# Stairs are built as a well of steps rather than stood up as a picture of one.
	return not actor is DescentPoint


## Whether [param actor] lies flat on the floor.
static func _lies_flat(actor: Node2D) -> bool:
	var script: Script = actor.get_script() as Script
	if script != null and LYING.has(script.get_global_name()):
		return true
	return actor.z_index == FloorTiles.LYING_Z


func _on_child_entered(node: Node) -> void:
	# Once it is ready, so the pictures it draws for itself exist to be read.
	_consider.call_deferred(node)


func _on_child_exiting(node: Node) -> void:
	var card: CardView = _cards.get(node, null)
	if card == null:
		return
	_cards.erase(node)
	var changed: Callable = card.get_meta(&"changed", Callable())
	if changed.is_valid():
		if node.child_entered_tree.is_connected(changed):
			node.child_entered_tree.disconnect(changed)
		if node.child_exiting_tree.is_connected(changed):
			node.child_exiting_tree.disconnect(changed)
	var reordered: Callable = card.get_meta(&"reordered", Callable())
	if reordered.is_valid() and node.child_order_changed.is_connected(reordered):
		node.child_order_changed.disconnect(reordered)
	card.queue_free()


func _on_actor_changed(_child: Node, card: CardView) -> void:
	_on_actor_reordered(card)


func _on_actor_reordered(card: CardView) -> void:
	if not _stale.has(card):
		_stale.append(card)


func _build_viewer_lights() -> void:
	_glow = OmniLight3D.new()
	_glow.name = "Glow"
	_glow.light_color = Color(1.0, 0.86, 0.72)
	_glow.light_energy = GLOW_ENERGY
	_glow.omni_attenuation = 1.0
	add_child(_glow)
	_dark_sight = OmniLight3D.new()
	_dark_sight.name = "DarkSight"
	_dark_sight.light_color = VisibilityController.DARK_VISION_COLOUR
	_dark_sight.light_energy = DARK_SIGHT_ENERGY
	_dark_sight.omni_attenuation = 0.6
	add_child(_dark_sight)


## Keeps the viewer's glow and dark sight on them, sized as the game sizes them. Neither
## casts shadows: whatever they would light beyond a wall, the mask already blacks out.
func _follow_viewer_lights() -> void:
	if _viewer == null or not is_instance_valid(_viewer) or _controller == null:
		return
	var profile: VisionProfile = _controller.vision_profile
	var at: Vector2 = _viewer.global_position
	_glow.visible = profile != null and profile.personal_glow_radius > 0.0
	if _glow.visible:
		_glow.omni_range = WorldSpace.metres(profile.personal_glow_radius)
		_glow.global_position = WorldSpace.to_view(at, GLOW_HEIGHT)
	var dark: float = _controller.get_field().effective_dark_vision_radius()
	_dark_sight.visible = dark > 0.0
	if _dark_sight.visible:
		_dark_sight.omni_range = WorldSpace.metres(dark)
		_dark_sight.global_position = WorldSpace.to_view(at, DARK_SIGHT_HEIGHT)


## No ambient light and no sky, so anything no light reaches is black; tone mapped and
## glowing, so a flame blooms and a lit room holds its colour. Shared with the crypt
## behind the main menu, so the two are lit alike.
static func make_environment() -> WorldEnvironment:
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.BLACK
	environment.ambient_light_energy = 0.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# AgX rolls a bright light off into its own colour rather than into white, so stone
	# beside a torch keeps its grey under the orange.
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.1
	environment.glow_enabled = quality >= GameSettings.Quality.MEDIUM
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 0.9
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.ssao_enabled = quality >= GameSettings.Quality.HIGH
	environment.ssao_radius = 0.8
	environment.ssao_intensity = 1.6
	var node: WorldEnvironment = WorldEnvironment.new()
	node.name = "Environment"
	node.environment = environment
	return node
