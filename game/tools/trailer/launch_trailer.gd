extends "res://tools/trailer/trailer.gd"
## The launch trailer, cut on 13 October 2026 for the public launch on Friday 16 October. A new
## film, not a new cut of the first: a film camera instead of the game's own (low, close,
## circling, overhead), slow motion on the blows that land, words that catch light like embers, a
## gauge for the descent, and a score laid afterwards that the first trailers never used.
##
## Every shot is still the real game playing itself on real floors: the delver steered by
## simulated input, the creatures hunting by their own senses, and the floor drawn through the
## delver's own sight, so whatever the delver cannot see stays black from every angle. The camera
## is the only thing that is not the game's.
##
## Recorded in two parts, either side of the online scene `record_online.mjs` films:
##
##     Godot --path game --resolution 1920x1080 --write-movie open.avi --fixed-fps 30 \
##         res://tools/trailer/launch_trailer.tscn -- --part=open
##     (and the same with close.avi and --part=close)
##
## It draws fullscreen, so the picture is the full 1920 by 1080 rather than the game's 960 by 540
## scaled up. Each cut prints a MARK line with when it falls, in seconds of film, which
## `compose_launch.mjs` lays the score's hits on.

const CineCamera := preload("res://tools/trailer/cine_camera.gd")
const LaunchOverlay := preload("res://tools/trailer/launch_overlay.gd")

## What the end card says. The date is the owner's, set on 8 October 2026 for a public launch.
## The token has no date: none is authorised (CLAUDE.md), so the card says only what is true.
const TITLE: String = "THE DESCENT"
const KIND: String = "A DARK FANTASY EXTRACTION RPG"
const DATE: String = "FRIDAY 16 OCTOBER"
const CHAIN: String = "BUILT FOR ROBINHOOD CHAIN"

## The descent: a floor, what lives there, how many, its name, what it does that no other floor
## does, and how the camera sees it.
const DIVE: Array[Array] = [
	[4, &"plague_rat", 5, "THE PLAGUE WARRENS", &"carrier", &"ground"],
	[7, &"royal_footman", 2, "THE BLACK FORTRESS", &"bolts", &"track"],
	[10, &"web_weaver", 2, "THE SPIDER ABYSS", &"lurker", &"overhead"],
	[13, &"crypt_drake", 1, "THE DRAGON CRYPT", &"fire", &"below"],
	[16, &"hollow_witch", 2, "THE VOID", &"horror", &"orbit"],
	[19, &"revenant_guard", 2, "THE ANCIENT CITY", &"sentinel", &"crane"],
]

## How slow a slowed blow is, and for how long, in seconds of film.
const SLOW: float = 0.18
const SLOW_FOR: float = 1.3
## The game's own physics rate, put back after slow motion.
const PHYSICS_RATE: int = 60

var _film: LaunchOverlay = null
var _cine: CineCamera = null
var _first_frame: int = 0
var _slowed: bool = false
var _moves: Array[Tween] = []


func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_film = LaunchOverlay.new()
	layer.add_child(_film)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	add_child(_music)
	_cine = CineCamera.new()
	add_child(_cine)
	_direct()


func _direct() -> void:
	# The full picture: fullscreen fits the game's 960 by 540 twice over, where a window cannot.
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	for frame in 5:
		await get_tree().process_frame
	# The score is laid afterwards; only the game's own sounds are recorded.
	for bus: StringName in [&"Music", &"Ambience"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), true)
	var part: String = "open"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			part = argument.trim_prefix("--part=")
	_first_frame = Engine.get_process_frames()
	if part == "close":
		await _close()
	else:
		await _open()
	_mark("end")
	get_tree().quit(0)


func _open() -> void:
	await _cold_open()
	await _blackout()
	await _slow_fight()
	await _descent()
	await _hoard()
	await _way_out()
	await _card("KEEP YOUR FRIENDS CLOSE")


func _close() -> void:
	await _card("KEEP YOUR TORCH CLOSER")
	await _end_card()


# --- The film ---------------------------------------------------------------------------


## Black, the words, and one torch catching in the dark: close on the flame, then back and up
## until the delver is a little light in a great deal of nothing.
func _cold_open() -> void:
	_film.fade = 1.0
	await _load_dark(1)
	_aim(Vector3(-0.6, 1.5, -1.25), Vector3(0.05, 1.45, 0.0))
	await _hold(0.4)
	_mark("words_light")
	_film.say("LIGHT IS ALL YOU HAVE")
	await _hold(2.7)
	_film.burn()
	await _hold(1.0)
	# Nothing burns yet, so the picture is black with or without the fade.
	_film.fade = 0.0
	await _hold(0.6)
	_mark("ignite")
	_ignite(0.9)
	_move(Vector3(0.0, 6.8, 6.2), Vector3(0.0, 0.5, 0.0), 5.4)
	await _hold(5.4)


## The delver walks out, tracked from the side; the torch dies; in the black something moves; the
## torch catches again, and they are all round.
func _blackout() -> void:
	_mark("walk")
	_aim(Vector3(2.7, 1.25, 1.3), Vector3(-0.4, 1.0, -1.3))
	_move(Vector3(2.2, 1.15, 0.6), Vector3(-0.3, 1.0, -1.6), 2.8)
	_steer = Vector2.UP * 0.45
	await _hold(2.4)
	_steer = Vector2.ZERO
	await _hold(0.4)
	_mark("douse")
	_player.get_torch().lit = false
	await _hold(0.3)
	var at: Vector2 = _player.global_position
	var warrior: EnemyDefinition = load(ENEMIES + "skeleton_warrior.tres")
	var rattler: EnemyDefinition = load(ENEMIES + "skeleton_rattler.tres")
	_spawn(warrior, at + Vector2(0.0, -82.0), false)
	_spawn(rattler, at + Vector2(-78.0, -34.0), false)
	_spawn(rattler, at + Vector2(78.0, -28.0), false)
	_aim(Vector3(0.45, 0.9, 3.0), Vector3(0.0, 1.0, -1.5))
	await _hold(1.0)
	_mark("relight")
	_player.get_torch().lit = true
	_move(Vector3(0.35, 0.95, 2.6), Vector3(0.0, 1.05, -1.5), 1.0)
	await _hold(1.0)


## They come at the delver. The first blow that lands slows to a crawl while the camera keeps
## circling; then cuts, each on a blow: from among them, and from straight above.
func _slow_fight() -> void:
	_slowed = false
	for enemy in _staged:
		var health: HealthPool = enemy.get_combatant().get_health()
		health.damaged.connect(_on_first_blood.unbind(1), CONNECT_ONE_SHOT)
		_alert(enemy)
	_fighting = true
	_mark("fight")
	_orbit(3.0, 1.25, deg_to_rad(-40.0), deg_to_rad(30.0), 3.4, Vector3(0.0, 1.0, -0.6))
	await _hold(3.4)
	_mark("fight_front")
	_aim(Vector3(1.5, 0.6, -2.6), Vector3(0.0, 1.1, 0.0))
	_move(Vector3(1.1, 0.65, -2.2), Vector3(0.0, 1.1, 0.0), 1.9)
	await _hold(1.9)
	_mark("fight_above")
	_aim(Vector3(0.0, 8.6, 0.5), Vector3(0.0, 0.0, -0.3))
	_move(Vector3(0.0, 6.6, 0.35), Vector3(0.0, 0.0, -0.3), 1.9)
	await _hold(1.9)
	_fighting = false


## The words, and then six floors, each a breath long and each seen its own way, the gauge's mark
## falling down the right edge as they go.
func _descent() -> void:
	await _card("THE DEEPER YOU GO")
	_film.gauge_floor = 1.0
	_ease(_film, "gauge_alpha", 1.0, 0.4)
	for shot: Array in DIVE:
		await _dive(shot)
	_film.fade = 1.0
	_film.gauge_alpha = 0.0
	_film.gauge_label = ""


func _dive(shot: Array) -> void:
	_film.fade = 1.0
	await _load(shot[0])
	var at: Vector2 = _player.global_position
	var definition: EnemyDefinition = load(ENEMIES + String(shot[1]) + ".tres")
	for index in int(shot[2]):
		var offset: Vector2 = FloorBuilder._pack_offset(index, shot[2]) * 1.8
		_spawn(definition, at + Vector2(0.0, -135.0) + offset, true)
	_light(at + Vector2(0.0, -90.0), 300.0)
	_stage(shot[4], at)
	# The Void swallows light; it needs more of it to be seen in.
	if shot[0] >= 16 and shot[0] < 19:
		_light(at + Vector2(-120.0, -140.0), 260.0)
		_light(at + Vector2(120.0, -140.0), 260.0)
	_frame(shot[5])
	_ease(_film, "gauge_floor", float(shot[0]), 0.45)
	_film.label(shot[3])
	_mark("floor_%d" % shot[0])
	_film.fade = 0.0
	_fighting = true
	await _hold(0.35)
	# Not awaited, so every shot is as long as every other; none outlasts its shot.
	_signature(shot[4], at)
	await _hold(2.05)
	_fighting = false


## Whatever a floor's own moment needs standing there from the first frame: the warrens' carrier,
## swollen with the foul air it is made of, lumbering up behind the delver as the rats pour past.
## Only that: a cloud of its air, seen from down among the rats, would hide them.
func _stage(kind: StringName, at: Vector2) -> void:
	if kind != &"carrier":
		return
	# Off the delver's shoulder, where the camera down among the rats sees past them; in the light
	# the delver carries, as it would come at them in the game.
	_spawn(load(ENEMIES + "plague_carrier.tres"), at + Vector2(84.0, 72.0), true)


## How the camera sees one floor of the descent.
func _frame(kind: StringName) -> void:
	match kind:
		&"ground":
			# Down among the rats as they pour past towards the delver.
			_aim(Vector3(0.9, 0.35, -5.2), Vector3(0.0, 0.7, 0.0))
			_move(Vector3(0.7, 0.4, -3.9), Vector3(0.0, 0.75, 0.0), 2.4)
		&"track":
			_aim(Vector3(-4.0, 1.6, 3.2), Vector3(0.0, 1.0, -2.0))
			_move(Vector3(-1.6, 1.5, 3.6), Vector3(0.4, 1.0, -2.0), 2.4)
		&"overhead":
			_aim(Vector3(0.0, 10.0, 1.0), Vector3(0.0, 0.0, -1.2))
			_move(Vector3(0.0, 7.8, 0.7), Vector3(0.0, 0.0, -1.2), 2.4)
		&"below":
			# Low at the delver's side, looking up at what is coming: a drake taller than a door.
			_aim(Vector3(2.8, 0.45, 3.4), Vector3(0.0, 2.0, -4.2))
			_move(Vector3(2.2, 0.5, 2.4), Vector3(0.0, 2.4, -4.2), 2.4)
		&"orbit":
			_orbit(3.6, 1.5, deg_to_rad(-50.0), deg_to_rad(40.0), 2.4, Vector3(0.0, 1.0, -1.0))
		&"crane":
			_aim(Vector3(0.0, 1.1, 3.2), Vector3(0.0, 1.1, -1.5))
			_move(Vector3(0.0, 7.5, 5.8), Vector3(0.0, 0.0, -1.5), 2.4)


## What the deep gives up, laid out in torchlight, the camera gliding low across it.
func _hoard() -> void:
	_film.fade = 1.0
	await _load(19)
	var at: Vector2 = _player.global_position
	var shown: Array[String] = [
		"weapons/sunblade.tres",
		"armour/crown_of_the_last_king.tres",
		"lights/lamp_of_the_ancients.tres",
		"organs/oracle_brain.tres",
		"weapons/drakefang_blade.tres",
		"trophies/gilded_idol.tres",
		"trophies/void_shard.tres",
	]
	for index in shown.size():
		var item: GroundItem = (load(GROUND_SCENE) as PackedScene).instantiate()
		item.setup(
			ItemFactory.roll(
				load(ITEMS + shown[index]),
				ItemRarity.Tier.LEGENDARY,
				19,
				[],
				null,
				DeterministicRng.new(index)
			)
		)
		_player.get_parent().add_child(item)
		var turn: float = TAU * float(index) / float(shown.size()) - PI * 0.5
		item.global_position = at + Vector2(cos(turn) * 72.0, sin(turn) * 52.0 - 34.0)
	for index in 4:
		var gold: GoldPile = (load(GOLD_SCENE) as PackedScene).instantiate()
		gold.setup(60 + index * 25)
		_player.get_parent().add_child(gold)
		gold.global_position = at + Vector2(-48.0 + 32.0 * index, 40.0)
	_light(at, 260.0)
	_aim(Vector3(1.9, 2.6, 2.2), Vector3(0.0, 0.0, -0.6))
	_move(Vector3(0.9, 2.0, 1.3), Vector3(0.0, 0.1, -0.8), 3.8)
	_mark("hoard")
	_film.fade = 0.0
	_film.say("THE MORE YOU FIND", 3.0, 404.0)
	_steer = Vector2.UP * 0.2
	await _hold(3.0)
	_steer = Vector2.ZERO
	_film.burn()
	await _hold(0.8)


## Running for the way out with the dead behind, the camera backing away in front.
func _way_out() -> void:
	_film.fade = 1.0
	await _load(1)
	var gate: Vector2 = _plan.extraction_position
	_player.global_position = gate + Vector2(0.0, 250.0)
	_player.facing = Facing.Direction.NORTH
	var warrior: EnemyDefinition = load(ENEMIES + "skeleton_warrior.tres")
	var rattler: EnemyDefinition = load(ENEMIES + "skeleton_rattler.tres")
	_spawn(warrior, gate + Vector2(0.0, 360.0), true)
	_spawn(rattler, gate + Vector2(-55.0, 340.0), true)
	_spawn(rattler, gate + Vector2(55.0, 345.0), true)
	_light(gate + Vector2(0.0, 300.0), 260.0)
	# From behind, the way out glowing ahead and the dead coming through the foreground.
	_aim(Vector3(0.5, 1.7, 3.6), Vector3(0.0, 1.0, -3.5))
	_mark("way_out")
	_film.fade = 0.0
	_film.say("IF YOU GET OUT", 3.0, 404.0)
	_steer = Vector2.UP * 0.75
	await _hold(3.0)
	_film.burn()
	await _hold(0.6)
	_steer = Vector2.ZERO


## A line on black.
func _card(words: String) -> void:
	_film.fade = 1.0
	_unload()
	await _hold(0.25)
	_mark("card")
	_film.say(words)
	await _hold(2.2)
	_film.burn()
	await _hold(0.9)


## The crypt every player first sees, and over it the name, what it is, and the day it is out.
func _end_card() -> void:
	_film.fade = 1.0
	_unload()
	var crypt: MenuBackdrop = MenuBackdrop.new()
	add_child(crypt)
	await _hold(0.4)
	_mark("title")
	_ease(_film, "fade", 0.35, 1.6)
	var lines: Array[String] = [TITLE, KIND, DATE, CHAIN]
	_film.show_title(lines)
	await _hold(6.2)
	_film.burn_title()
	await _ease(_film, "fade", 1.0, 1.6)
	await _hold(0.5)


# --- Staging ------------------------------------------------------------------------------


func _load(depth: int) -> void:
	_stop_moves()
	await super(depth)
	_take_camera()


## Floor [param depth] with every lamp and candle on it put out and the delver's torch too: the
## dark as a player would find it with nothing burning.
func _load_dark(depth: int) -> void:
	await _load(depth)
	var built: FloorBuilder.Built = _level.get("_built")
	for lamp in built.torches:
		lamp.lit = false
	for prop in built.lightables:
		if prop.get_light() != null:
			prop.get_light().lit = false
	_player.get_torch().lit = false


## Looks through the film camera, riding with the delver, and hides what the game writes over the
## floor: it is placed for the game's camera, not this one.
func _take_camera() -> void:
	# Things are kept up to date only as far as the game's own camera would show; wider here,
	# since this camera sees further along the floor.
	ViewCamera.view_width = 36.0
	_cine.ride(_player)
	_cine.current = true
	var labels: Node = _level.get_node_or_null("Hud/FloorLabels") if _level != null else null
	if labels != null:
		labels.visible = false


## The torch catching: from an ember to its full reach over [param seconds].
func _ignite(seconds: float) -> void:
	var torch: Torch = _player.get_torch()
	var reach: float = torch.radius
	torch.radius = reach * 0.08
	torch.lit = true
	var tween: Tween = create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(torch, "radius", reach, seconds)


func _on_first_blood() -> void:
	if not _slowed:
		_slowed = true
		_mark("slow")
		_slow_motion()


## Slows the game to [constant SLOW] for [constant SLOW_FOR] seconds of film, then eases it back.
## The physics rate rises with it, one step a frame, so what moves in slow motion moves smoothly.
func _slow_motion() -> void:
	Engine.physics_ticks_per_second = roundi(30.0 / SLOW)
	Engine.time_scale = SLOW
	await _hold(SLOW_FOR)
	var tween: Tween = create_tween().set_ignore_time_scale(true)
	tween.tween_method(func(scale: float) -> void: Engine.time_scale = scale, SLOW, 1.0, 0.4)
	await tween.finished
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = PHYSICS_RATE


# --- The camera -----------------------------------------------------------------------------


## Puts the camera at [param eye] looking at [param target], in metres from the delver's feet.
func _aim(eye: Vector3, target: Vector3) -> void:
	_stop_moves()
	_cine.eye = eye
	_cine.target = target
	_cine.place()


## Moves the camera to [param eye], looking at [param target], over [param seconds] of film.
func _move(eye: Vector3, target: Vector3, seconds: float) -> void:
	var tween: Tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_cine, "eye", eye, seconds)
	tween.tween_property(_cine, "target", target, seconds)
	_moves.append(tween)


## Circles the camera round the delver at [param radius] metres and [param height] metres up, from
## [param from] to [param to] radians round (nought is behind the delver, looking the way the
## game's camera looks), looking at [param target].
func _orbit(
	radius: float, height: float, from: float, to: float, seconds: float, target: Vector3
) -> void:
	_stop_moves()
	_cine.target = target
	var place: Callable = func(angle: float) -> void:
		_cine.eye = Vector3(sin(angle) * radius, height, cos(angle) * radius)
	place.call(from)
	_cine.place()
	var tween: Tween = create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(place, from, to, seconds)
	_moves.append(tween)


func _stop_moves() -> void:
	for tween in _moves:
		if tween.is_valid():
			tween.kill()
	_moves.clear()


# --- Time ---------------------------------------------------------------------------------


## Waits [param seconds] of film, however fast the game is running.
func _hold(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


## Eases [param property] of [param target] to [param to] over [param seconds] of film.
func _ease(target: Object, property: String, to: Variant, seconds: float) -> void:
	var tween: Tween = create_tween().set_ignore_time_scale(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(target, property, to, seconds)
	await tween.finished


## Notes when [param name] falls, in seconds of film, for the score.
func _mark(name: String) -> void:
	var at: float = float(Engine.get_process_frames() - _first_frame) / 30.0
	print("MARK %s %.3f" % [name, at])
