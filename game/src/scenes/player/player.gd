class_name Player
extends CharacterBody2D
## The player actor.
##
## This node only orchestrates. Every rule worth testing lives in
## [code]src/domain/player/[/code] as plain objects: [MovementSolver],
## [StaminaPool], [Facing] and [InteractionSelector]. Keeping the formulas out
## of the scene is what lets Phase 4 combat reuse them and lets the tests assert
## them without building a scene tree.
##
## Facing is tracked separately from velocity on purpose. An actor backing away
## through a doorway while watching a threat is a real situation in this game,
## and blocking and aiming in Phase 4 depend on that separation existing.

## Emitted when the animation state changes. Placeholder art listens to this
## today; a real AnimationTree will listen to it later.
signal state_changed(new_state: State)
## Emitted whenever stamina moves, for meters and audio.
signal stamina_changed(current: float, capacity: float)
## Emitted when the highlighted interaction target changes, for the prompt UI.
signal interaction_target_changed(target: Node)
## Emitted when the actor runs itself out of stamina.
signal exhausted
## Emitted when an exhausted actor can act again.
signal recovered
## Emitted when a swing begins, so art can play an anticipation frame.
signal attack_started(attack: AttackDefinition)
## Emitted when a swing connects with something.
signal attack_landed(target: Node, outcome: DefenceOutcome)
## Emitted when the player dies. The run ends on this.
signal died
## Emitted when something in the world has something to tell this player: a door
## that is locked, a bag that is full. For the message line on screen.
signal told(text: String)

enum State { IDLE, WALK, SPRINT, DODGE, ATTACK, BLOCK, STAGGERED, DEAD }

## How far the actor can reach to interact, in pixels. The sensor shape must be
## at least this large or candidates are never seen in the first place.
const INTERACTION_RANGE: float = 88.0

## How far a sprint carries, in pixels of noise radius. A wall takes 90 off it,
## so sprinting is heard through one and walking is not.
const SPRINT_LOUDNESS: float = 600.0

## How far a walk carries.
const WALK_LOUDNESS: float = 272.0

## Noise made by a swing, whether or not it lands.
const SWING_LOUDNESS: float = 380.0

## Where a carried torch sits, roughly at chest height.
## The pale gold of the light a blade of the Ancient City gives off.
const WEAPON_LIGHT: Color = Color(1.0, 0.9, 0.62)

const TORCH_OFFSET: Vector2 = Vector2(0.0, -24.0)

## Where the hand holding the light is, relative to the light itself, for each of
## the eight facings in [enum Facing.Direction] order: out at the side, just below
## chest height. Only the drawing moves with it; the light stays where it is.
const TORCH_HANDS: Array[Vector2] = [
	Vector2(13.0, 2.0),
	Vector2(16.0, 2.0),
	Vector2(17.0, 2.0),
	Vector2(12.0, 2.0),
	Vector2(-13.0, 2.0),
	Vector2(-16.0, 2.0),
	Vector2(-17.0, 2.0),
	Vector2(-12.0, 2.0),
]

@export var movement_profile: MovementProfile
@export var stamina_profile: StaminaProfile

## The weapon in hand. Driven by [Equipment] from whatever is in the weapon
## slot, so putting a different blade in that slot is the only way to change it.
## Authored on the node only for a test dummy that carries no equipment.
@export var weapon: WeaponItem

## Carried weight over carrying capacity. 0 is empty, 1 is full, above 1 is
## overloaded. Driven by [Equipment] from the real weight of what is in the bag.
@export_range(0.0, 3.0, 0.01) var carried_load_ratio: float = 0.0

## Set false to take control away during cutscenes, menus and death.
@export var input_enabled: bool = true

## How loud this actor is, driven by [Equipment]. Zero is silent, which only the
## named unique Nothing produces; six Assassin pieces come within a whisker of it
## but never all the way, so hearing is never made useless by armour alone.
var noise_multiplier: float = 1.0

## What equipment does to speed, driven by [Equipment]. Separate from weight on
## purpose: plate is slow to move in even when the bag is empty, which is what
## makes the Knight set a decision rather than a straight upgrade.
var equipment_move_multiplier: float = 1.0

## Whether the delver is held in a web, and how badly; see [Snare].
var snare: Snare = Snare.new()

## A climb under way along a web line or a siege ladder, if any; see [Crossing].
var crossing: Crossing = Crossing.new()

## The light a held weapon gives off, if it gives any; see [member WeaponItem.gives_light].
var weapon_light: Torch = null

## How far up the delver is drawn, in metres: on a ladder, over a wall.
var climb_height: float:
	get:
		return crossing.height()

## What equipment does to the price of acting, driven by [Equipment]. Above one
## is dearer, which is how the accessory pays for what it carries.
var stamina_cost_multiplier: float = 1.0

## The light being carried, driven by [Equipment]. Null means nothing is burning.
var light_item: LightItem = null

## The shield in the off hand, driven by [Equipment]. Null when that hand holds a light or
## nothing at all. A torch and a shield want the same hand, so while this is set there is
## no torch in hand to light or to put down.
var shield: ShieldItem = null

## The dye each held thing is coloured with, as a colour, by &"weapon", &"shield" and &"light",
## driven by [Equipment]: what the 3D view tints the held models by. Decision 0040.
var held_dyes: Dictionary = {}

## What the held weapon's own roll does to a blow, driven by [Equipment].
##
## Quality, affixes and condition all end up here. Without it the rarity ladder
## is decoration: a Legendary sword and a ruined one swing the same
## [AttackDefinition] and take exactly the same amount off.
var weapon_damage_scale: float = 1.0

## What the gear's abilities do to a blow, a step and a sound right now, driven by
## [ItemAbilities]: above one for harder, faster, louder. See [ItemAbility].
var ability_damage_scale: float = 1.0
var ability_move_scale: float = 1.0
var ability_noise_scale: float = 1.0

## How hard the held weapon is to guard against, driven by [Equipment].
var weapon_guard_break_scale: float = 1.0

var facing: Facing.Direction = Facing.Direction.SOUTH
var state: State = State.IDLE

## The bow's part of the body: aim, arrows and the arrows that fall; see [Archery]. Made with the
## player.
var archery: Archery = null

## Magic: mana, the spell chosen, casting and meditating; see [Spellcasting]. Made with the
## player.
var spellcasting: Spellcasting = null

## The body the delver is drawn as, by its class, and the colours it is worn in (decision 0072).
var body: StringName = &"player"
var look: CharacterLook = CharacterLook.new()

## How far through a spell being cast or a bow being drawn, from nought to one, or below nought
## for neither: for the 3D view to play its casting and its draw by (decision 0072).
var action_timing: float:
	get:
		if spellcasting != null and spellcasting.is_casting():
			return spellcasting.progress()
		if _is_drawing():
			return clampf(
				(_now() - _charge_started_at) / maxf(weapon.heavy_hold_time, 0.01), 0.0, 1.0
			)
		return -1.0

## Where the player is in a swing, for the 3D view to play the swing to match: in x how far
## through it, from nought to one, or less than nought when not swinging; in y and z where
## the window the blow can land in opens and closes, as shares of the whole swing.
var swing_timing: Vector3:
	get:
		return SwingTiming.of(_swing, _swing_elapsed)

var _stamina: StaminaPool
var _dodge_seconds_left: float = 0.0
var _dodge_cooldown_left: float = 0.0
var _interaction_target: Node = null

## The light being carried, or [code]null[/code]. Attached by whatever built the
## level, because a torch is a thing in the world rather than part of the body.
var _torch: Torch = null

## Where the torch was picked up from, so dropping it puts it back in the level
## rather than orphaning it under the player.
var _torch_host: Node = null

## The facing the torch was last put in the hand for.
var _torch_facing: Facing.Direction = Facing.Direction.SOUTH

var _footstep_timer: float = 0.0
var _swing: AttackDefinition = null
var _swing_elapsed: float = 0.0
var _swing_landed: bool = false

## Whether the swing in progress is struck from behind a raised shield, guard still up.
var _swing_guarded: bool = false
var _charge_started_at: float = -1.0

@onready var _sensor: Area2D = %InteractionSensor
@onready var _attack_sensor: Area2D = %AttackSensor
@onready var _combat: Combatant = %Combatant
@onready var _supplies: Supplies = %Supplies
@onready var _lock_on: LockOn = %LockOn


func _ready() -> void:
	if movement_profile == null:
		movement_profile = MovementProfile.new()
		Log.warn("Player", "no MovementProfile assigned, using defaults")
	if stamina_profile == null:
		stamina_profile = StaminaProfile.new()
		Log.warn("Player", "no StaminaProfile assigned, using defaults")

	archery = Archery.new()
	archery.name = "Archery"
	add_child(archery)
	spellcasting = Spellcasting.new()
	spellcasting.name = "Spellcasting"
	add_child(spellcasting)

	_stamina = StaminaPool.new(stamina_profile)
	_stamina.exhausted.connect(func() -> void: exhausted.emit())
	_stamina.recovered.connect(func() -> void: recovered.emit())
	_emit_stamina()

	_combat.died.connect(_on_died)
	_combat.curse.changed.connect(
		func(cursed: bool) -> void:
			tell("A curse settles on you." if cursed else "The curse lifts.")
	)
	_combat.get_burning().changed.connect(
		func(burning: bool) -> void:
			tell("You are on fire. Roll!" if burning else "The flames go out.")
	)
	_combat.get_poison().changed.connect(
		func(poisoned: bool) -> void:
			tell("Poison is in your blood." if poisoned else "The poison has run its course.")
	)
	_combat.staggered.connect(func() -> void: _cancel_actions())
	# A blow pulls a climber back down: a rope is a way out, not a way out of a fight.
	_combat.hit_taken.connect(
		func(_outcome: DefenceOutcome, _result: DamageResult) -> void:
			_supplies.stop_climbing("You are pulled back down.")
	)
	# Both hands go to the rope, so whatever they were doing stops, the lock with it; and
	# at the top, the player is out of the floor and nothing more is theirs to steer.
	_supplies.climb_started.connect(_cancel_actions)
	_supplies.climb_started.connect(_lock_on.release)
	_supplies.climbed_out.connect(func() -> void: input_enabled = false)


func _physics_process(delta: float) -> void:
	_dodge_cooldown_left = maxf(0.0, _dodge_cooldown_left - delta)
	_keep_weapon_light()
	snare.tick(delta)

	if _combat.is_dead():
		velocity = MovementSolver.solve(
			velocity, Vector2.ZERO, movement_profile, false, carried_load_ratio, delta
		)
		move_and_slide()
		return

	# Climbing: carried along the line at a climber's pace, doing nothing else, until the end.
	if crossing.is_active():
		_cancel_actions()
		# Nothing is reached for on the way: both ends are out of reach until it is over.
		_interaction_target = null
		velocity = Vector2.ZERO
		global_position = crossing.advance(delta)
		_stamina.tick(delta)
		return

	if _combat.get_stagger().is_staggered():
		_process_staggered(delta)
		return

	var steering: Vector2 = _read_steering()
	var before: float = _stamina.get_current()
	# Kneeling to meditate: the key held and no steering. Moving is getting up.
	var kneeling: bool = input_enabled and Input.is_action_pressed("meditate")
	spellcasting.tick(delta, kneeling and steering == Vector2.ZERO)
	steering *= spellcasting.pace()

	if _supplies.is_climbing():
		velocity = Vector2.ZERO
		_supplies.process_climb(steering, delta)
		return

	if _swing != null:
		_process_swing(steering, delta)
	elif _dodge_seconds_left > 0.0:
		_process_dodge(delta)
	else:
		_process_guard()
		_hold_draw(delta)
		_process_walking(steering, delta)
		spellcasting.advance(delta)
		_try_start_dodge(steering)

	_stamina.tick(delta)
	if not is_equal_approx(before, _stamina.get_current()):
		_emit_stamina()

	_emit_footsteps(delta)
	move_and_slide()
	_update_facing(steering)
	if facing != _torch_facing:
		_hold_torch()
	_update_interaction_target()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not _combat.can_act():
		return
	# Both hands are on the rope. Letting go is the only thing a climber can do.
	if _supplies.is_climbing() and not event.is_action_pressed("climb"):
		return

	var belt: int = _belt_slot_of(event)
	if event.is_action_pressed("interact"):
		interact()
	elif belt != -1:
		_supplies.use_kind(Settings.data.belt[belt])
	elif event.is_action_pressed("torch_toggle"):
		toggle_torch()
	elif event.is_action_pressed("torch_drop"):
		drop_or_take_torch()
	elif event.is_action_pressed("drink"):
		_supplies.drink()
	elif event.is_action_pressed("lock_on"):
		_lock_on.toggle()
	elif event.is_action_pressed("spell_next"):
		spellcasting.choose(1)
	elif event.is_action_pressed("spell_previous"):
		spellcasting.choose(-1)
	elif event.is_action_pressed("climb"):
		if _supplies.is_climbing():
			_supplies.stop_climbing("You let go of the rope.")
		else:
			_supplies.start_climbing()
	elif event.is_action_pressed("attack"):
		# Charging begins on press. Which swing it becomes is decided on release,
		# so a tap is a light slash and a hold commits to a heavy one.
		_charge_started_at = _now()
	elif event.is_action_released("attack"):
		_release_swing()


## What the player carries to get through a run and out of it: draughts, keys and
## a rope. See [Supplies].
func get_supplies() -> Supplies:
	if _supplies == null:
		_supplies = %Supplies
	return _supplies


## Current stamina pool, shared by sprinting, dodging and combat.
func get_stamina() -> StaminaPool:
	return _stamina


## Health, stagger and guard.
##
## Resolved on demand rather than only on ready, because children are made ready
## before their parent: [Equipment] composes its armour into this during its own
## [code]_ready[/code], which is earlier than the onready assignment below.
func get_combatant() -> Combatant:
	if _combat == null:
		_combat = %Combatant
	return _combat


## Whether a swing is in progress.
func is_attacking() -> bool:
	return _swing != null


## Whether the guard is raised, protecting or mid recovery.
func is_guarding() -> bool:
	var guard: GuardState = _combat.get_guard()
	return guard != null and guard.is_raised()


## Takes a blow. Routed through [Combatant] so the player is hurt by exactly the
## same rules as everything else.
func receive_attack(packet: DamagePacket) -> DefenceOutcome:
	var outcome: DefenceOutcome = _combat.receive(packet, get_facing_vector(), _stamina)
	# A web spat with a bite holds only if the bite got through.
	var landed: bool = outcome == null or not outcome.is_defended()
	if (
		packet.snare_seconds > 0.0
		and landed
		and snare.catch(packet.snare_seconds, packet.snare_keeps)
	):
		tell("Webbing binds your legs.")
	return outcome


## Whether the actor is mid dodge.
##
## Nothing grants invulnerability frames on it. A dodge is currently a committed
## burst of movement bought with stamina, not a window where blows miss, and
## [method receive_attack] does not consult this. Whether a dodge should also be
## invulnerable is a combat balance decision rather than an oversight to be
## quietly fixed, so it is left open rather than assumed.
func is_dodging() -> bool:
	return _dodge_seconds_left > 0.0


## The interactable currently highlighted, or [code]null[/code].
func get_interaction_target() -> Node:
	# Never something freed since it was chosen: an item taken from the floor between one
	# physics step and the next would otherwise be handed on as a dead reference.
	if not is_instance_valid(_interaction_target):
		return null
	return _interaction_target


## Unit vector for the direction currently faced: straight at the creature locked on to
## while there is one, rather than the nearest of the eight facings, so a swing and a
## guard go where the player is looking.
func get_facing_vector() -> Vector2:
	if _lock_on != null and _lock_on.is_locked():
		var aim: Vector2 = _lock_on.aim()
		if aim != Vector2.ZERO:
			return aim
	return Facing.to_vector(facing)


## Hands this actor a torch to carry.
##
## The level attaches it rather than the player owning one, because a torch is an
## object in the world that can be put down and left burning. [param host] is
## where a dropped torch is reparented to, and defaults to wherever it came from.
func attach_torch(torch: Torch, host: Node = null) -> void:
	_torch = torch
	_torch_host = host if host != null else torch.get_parent()
	if torch.get_parent() != self:
		torch.reparent(self)
	torch.position = TORCH_OFFSET
	_hold_torch()


## The carried torch, or [code]null[/code]. Null while it is put down.
func get_torch() -> Torch:
	return _torch


## Points the carried light at whatever is equipped, driven by [Equipment].
##
## The light is one node that changes character rather than a node per item. A
## lantern is a different reach, a different colour and a hand you get back, not
## a different scene, and swapping scenes would drop a placed torch on the floor
## every time the bag was reorganised.
##
## [param item] may be null, which puts the light out: a player with nothing
## burning is in the dark, which is a legitimate and dangerous state rather than
## an error.
func set_light_item(item: LightItem) -> void:
	light_item = item
	if _torch == null:
		return

	if item == null:
		_torch.lit = false
		# Stowed: the torch went into the bag when its hand was wanted for something
		# else, so there is nothing in the hand to draw and nothing to burn.
		_torch.carried_icon = &""
		_torch.carried_flame = &""
		return

	_torch.radius = item.light_radius
	_torch.colour = item.light_colour
	_torch.energy = item.light_energy
	# Drawn as the item it is. A torch in a hand burns in the open and shows its
	# flame; a lantern keeps its fire behind glass, and its icon already shows it.
	_torch.carried_icon = item.id
	_torch.carried_flame = &"sconce_flame" if item.occupies_a_hand() else &""


## Whether the offhand is free: no shield in it, and no light that needs holding.
func has_free_hand() -> bool:
	return shield == null and (light_item == null or not light_item.occupies_a_hand())


## Whether the torch is in hand rather than left somewhere.
func is_carrying_torch() -> bool:
	return _torch != null and _torch.get_parent() == self


## Lights the torch or puts it out.
##
## The design bible makes this a tradeoff rather than an upgrade: a lit torch
## shows you the room and shows the room where you are, so killing it instantly
## has to be available at all times.
##
## Only a light that is equipped burns. A torch put in the bag to free its hand for a
## shield lit itself again at a keypress, which made the shield and the torch no choice
## at all; now the key says why nothing happens.
func toggle_torch() -> void:
	if _torch == null:
		return
	if light_item == null:
		tell(_why_no_light())
		return
	_torch.toggle()


## Puts the torch down, or picks it back up.
##
## A placed torch stays where it was left, still burning, lighting a room the
## player has walked away from. That is what makes leaving one behind a real
## decision rather than a way to lose it.
func drop_or_take_torch() -> void:
	if _torch == null or _torch_host == null:
		return
	# Nothing equipped to put down or to take back up: a shield has the hand, or the
	# torch is in the bag.
	if light_item == null:
		tell(_why_no_light())
		return

	if is_carrying_torch():
		# A lantern is strapped on, which is what it costs never to have to hold it.
		if not light_item.can_be_placed:
			tell("The %s is strapped on." % light_item.display_name.to_lower())
			return
		var where: Vector2 = _torch.global_position
		_torch.reparent(_torch_host)
		_torch.global_position = where
		# Planted upright where the player stood, its foot on the floor below the
		# light, rather than hanging in the air where the hand was.
		_torch.stand_on(-TORCH_OFFSET.y)
		return

	_torch.reparent(self)
	_torch.position = TORCH_OFFSET
	_hold_torch()


## Puts the carried light in the hand on the side the player is facing, and behind
## the body when they face away, so the torch turns with the delver instead of
## floating at one fixed point beside them.
func _hold_torch() -> void:
	if not is_carrying_torch():
		return
	_torch_facing = facing
	_torch.hand = TORCH_HANDS[int(facing)]
	var behind: bool = (
		facing == Facing.Direction.NORTH
		or facing == Facing.Direction.NORTH_EAST
		or facing == Facing.Direction.NORTH_WEST
	)
	var visual: Node = get_node_or_null("Visual")
	if visual == null:
		return
	# Drawn before the body to be behind it, after it to be in front. Children of
	# the player are drawn in order, so the order is the whole of it.
	var torch_index: int = _torch.get_index()
	var visual_index: int = visual.get_index()
	if behind and torch_index > visual_index:
		move_child(_torch, visual_index)
	elif not behind and torch_index < visual_index:
		move_child(_torch, get_child_count() - 1)


## Why there is no light to hold: a shield has the hand, or there is simply none.
func _why_no_light() -> String:
	if shield != null:
		return "Your off hand holds the %s." % shield.display_name.to_lower()
	return "You have no light to carry."


## Whether the carried light is drawn behind the body, for tests.
func is_torch_behind() -> bool:
	var visual: Node = get_node_or_null("Visual")
	return is_carrying_torch() and visual != null and _torch.get_index() < visual.get_index()


## Passes on something the world wants this player to know.
##
## Told to the actor who tried rather than announced to the floor, so a door one
## player rattles does not print its refusal on everybody's screen once parties
## share a floor.
func tell(text: String) -> void:
	if text != "":
		told.emit(text)


## Triggers the highlighted interactable, if there is one.
func interact() -> bool:
	if _interaction_target == null:
		return false
	if not _interaction_target.has_method("interact"):
		return false
	_interaction_target.call("interact", self)
	return true


## Which belt slot's key [param event] presses, or -1.
static func _belt_slot_of(event: InputEvent) -> int:
	for index in GameSettings.BELT_SIZE:
		if event.is_action_pressed(GameSettings.BELT_KEYS[index]):
			return index
	return -1


func _read_steering() -> Vector2:
	if not input_enabled:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## Raises or lowers the guard to match the button.
##
## Raising is what opens the parry window, so this is deliberately edge driven:
## holding the button does not keep re-raising and re-earning a window.
func _process_guard() -> void:
	var guard: GuardState = _combat.get_guard()
	if guard == null:
		return

	# A meditating delver is open: kneeling, they raise no guard (decision 0071).
	var wants_guard: bool = (
		input_enabled and Input.is_action_pressed("block") and not spellcasting.meditating
	)
	if wants_guard and not guard.is_raised():
		guard.raise_guard(_now())
	elif not wants_guard and guard.is_raised():
		guard.lower_guard()


## Turns a held attack button into a swing.
func _release_swing() -> void:
	if _charge_started_at < 0.0 or weapon == null or _swing != null:
		return

	var held: float = _now() - _charge_started_at
	_charge_started_at = -1.0
	# A bow with nothing to loose looses nothing, and costs nothing for trying.
	if not archery.has_ammo(weapon):
		tell("You have no arrows.")
		return
	# A focus casts on a tap; held, it is swung as the staff it is (decision 0071).
	if weapon is FocusItem and held < weapon.heavy_hold_time:
		spellcasting.begin()
		return

	# Behind a raised shield the blade strikes with the guard still up: always the light
	# swing, for the shield's share of it.
	var guarded: bool = shield != null and is_guarding()
	var attack: AttackDefinition = weapon.swing_for(0.0 if guarded else held)
	if attack == null or not _stamina.try_spend(_cost(attack.stamina_cost)):
		return

	# Otherwise swinging drops the guard. A weapon cannot be in two places at once.
	var guard: GuardState = _combat.get_guard()
	if guard != null and not guarded:
		guard.lower_guard()

	_swing = attack
	_swing_guarded = guarded
	_swing_elapsed = 0.0
	_swing_landed = false
	_set_state(State.ATTACK)
	_announce(SWING_LOUDNESS, &"swing")
	attack_started.emit(attack)


## Runs the current swing, landing it once when the active window opens.
func _process_swing(steering: Vector2, delta: float) -> void:
	_swing_elapsed += delta

	if not _swing_landed and _swing.is_active_at(_swing_elapsed):
		_swing_landed = true
		_land_swing()

	# Attacks commit the actor rather than rooting it, so positioning still
	# matters but a swing is not a decision to stand still.
	var throttled: Vector2 = steering * weapon.attack_move_multiplier
	velocity = MovementSolver.solve(
		velocity,
		throttled,
		movement_profile,
		false,
		carried_load_ratio,
		delta,
		equipment_move_multiplier * snare.speed_multiplier() * ability_move_scale
	)

	if _swing.phase_at(_swing_elapsed) == AttackDefinition.Phase.DONE:
		_swing = null
		_swing_guarded = false
		_set_state(State.IDLE)


## Applies the swing to whatever it connects with; or, for a bow, looses its arrow, which lands
## where it flies to. Nothing about where an arrow lands comes back to the archer.
func _land_swing() -> void:
	if _swing.is_loosed():
		var arrow: DamagePacket = _swing.make_packet(global_position)
		arrow.amount *= maxf(0.0, weapon_damage_scale) * maxf(0.0, ability_damage_scale)
		arrow.guard_break = maxf(0.0, weapon_guard_break_scale)
		archery.loose(_swing, arrow)
		return

	var candidates: Array[Node] = []
	var positions: PackedVector2Array = PackedVector2Array()

	for body in _attack_sensor.get_overlapping_bodies():
		if body == self or not body.has_method("receive_attack"):
			continue
		candidates.append(body)
		positions.append(body.global_position)

	var index: int = HitResolver.nearest_connecting_index(
		global_position, get_facing_vector(), _swing, positions, HitResolver.BODY_RADIUS
	)
	if index == HitResolver.NONE:
		return

	var packet: DamagePacket = _swing.make_packet(global_position)
	# The attack decides what kind of blow this is; the item in hand decides how
	# good a one. Applied here rather than baked into the definition, because the
	# same sword_light is swung by every iron sword ever rolled.
	packet.amount *= maxf(0.0, weapon_damage_scale) * maxf(0.0, ability_damage_scale)
	packet.guard_break = maxf(0.0, weapon_guard_break_scale)
	if _swing_guarded and shield != null:
		# Struck from behind a raised shield: a share of the blow, and of its weight.
		packet.amount *= shield.guarded_strike_share
		packet.stagger *= shield.guarded_strike_share

	var outcome: DefenceOutcome = candidates[index].call("receive_attack", packet)

	# A parried swing turns straight back on the attacker, which is the whole
	# reward for the parry.
	if outcome != null and outcome.kind == DefenceOutcome.Kind.PARRIED:
		_combat.get_stagger().accumulate(outcome.attacker_stagger)

	attack_landed.emit(candidates[index], outcome)


func _process_staggered(delta: float) -> void:
	_cancel_actions()
	velocity = MovementSolver.solve(
		velocity, Vector2.ZERO, movement_profile, false, carried_load_ratio, delta
	)
	_stamina.tick(delta)
	move_and_slide()
	_set_state(State.STAGGERED)


## Drops everything in progress. Used on stagger and death.
func _cancel_actions() -> void:
	_swing = null
	_swing_guarded = false
	_charge_started_at = -1.0
	_dodge_seconds_left = 0.0
	var guard: GuardState = _combat.get_guard()
	if guard != null:
		guard.lower_guard()


func _on_died() -> void:
	_cancel_actions()
	_lock_on.release()
	input_enabled = false
	_set_state(State.DEAD)
	Log.info("Player", "died on floor %d" % RunState.floor_number)
	died.emit()


## What an action really costs this actor, after what it is wearing.
##
## Heavy armour and the accessory both make acting dearer rather than impossible,
## so the price of a dodge is a consequence of equipment instead of a constant.
func _cost(base: float) -> float:
	return base * maxf(0.0, stamina_cost_multiplier)


## Seconds since the scene started, as the clock for guard and charge timing.
func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _process_walking(steering: Vector2, delta: float) -> void:
	var guarding: bool = is_guarding()
	# A raised guard is a commitment: it rules out sprinting, and slows the
	# actor to whatever the weapon allows. Backing away behind a shield has to
	# be slower than simply running. A bow held drawn is the same: nobody runs at full draw.
	var drawing: bool = _is_drawing()
	var sprinting: bool = not guarding and not drawing and _wants_to_sprint(steering)
	if sprinting:
		# Draining is allowed to empty the pool, which is how sprinting drives
		# an actor into exhaustion rather than stopping politely at one point.
		_stamina.drain(_cost(stamina_profile.sprint_cost_per_second) * delta)

	var throttled: Vector2 = steering
	if guarding:
		throttled = steering * guard_move_multiplier()
	elif drawing:
		throttled = steering * weapon.attack_move_multiplier

	velocity = MovementSolver.solve(
		velocity,
		throttled,
		movement_profile,
		sprinting,
		carried_load_ratio,
		delta,
		equipment_move_multiplier * snare.speed_multiplier() * ability_move_scale
	)

	if guarding:
		_set_state(State.BLOCK)
	elif steering == Vector2.ZERO:
		_set_state(State.IDLE)
	else:
		_set_state(State.SPRINT if sprinting else State.WALK)


## How fast the actor moves with its guard up, as a share of its pace: behind a shield by
## the shield's measure, since the shield is what is held up; otherwise by the weapon's.
func guard_move_multiplier() -> float:
	if shield != null:
		return shield.block_move_multiplier
	return 1.0 if weapon == null else weapon.block_move_multiplier


## Whether a bow is held drawn, the attack held with a weapon that spends arrows, or a spell is
## being cast: either slows the delver to the weapon's attack pace and turns them to their aim.
func _is_drawing() -> bool:
	if spellcasting != null and spellcasting.is_casting():
		return true
	return _charge_started_at >= 0.0 and Archery.is_bow(weapon) and input_enabled


## Holding a bow drawn costs stamina, by the bow's price and what is worn. A pool run dry leaves
## nothing to loose with: the shot is refused at the release, as any swing is.
func _hold_draw(delta: float) -> void:
	if _is_drawing():
		_stamina.drain(_cost(weapon.draw_cost_per_second) * delta)


func _process_dodge(delta: float) -> void:
	_dodge_seconds_left = maxf(0.0, _dodge_seconds_left - delta)
	velocity = MovementSolver.solve_dodge(velocity, movement_profile, delta)
	_set_state(State.DODGE)


func _try_start_dodge(steering: Vector2) -> void:
	if not input_enabled or not Input.is_action_just_pressed("dodge"):
		return
	# Nobody dodges out of a web.
	if _dodge_cooldown_left > 0.0 or snare.is_held():
		return
	if not _stamina.try_spend(_cost(stamina_profile.dodge_cost)):
		return

	# The dodge commits to a direction. Without steering it goes where the
	# actor is already facing, so it is never a free reposition.
	var direction: Vector2 = (
		steering.normalized() if steering != Vector2.ZERO else get_facing_vector()
	)
	velocity = direction * movement_profile.dodge_speed
	_dodge_seconds_left = movement_profile.dodge_duration
	_dodge_cooldown_left = movement_profile.dodge_cooldown
	facing = Facing.from_vector(direction, facing)
	_set_state(State.DODGE)
	# Rolling on the stone is how a burning delver puts themselves out.
	_combat.get_burning().cure()


## Kindles, resizes or puts out the light of the weapon held, as the weapon changes.
func _keep_weapon_light() -> void:
	var reach: float = 0.0 if weapon == null else weapon.gives_light
	if reach <= 0.0:
		if weapon_light != null:
			weapon_light.queue_free()
			weapon_light = null
		return
	if weapon_light == null or not is_instance_valid(weapon_light):
		weapon_light = FireLight.kindle(self, reach, WEAPON_LIGHT)
	elif not is_equal_approx(weapon_light.radius, reach):
		weapon_light.radius = reach


func _wants_to_sprint(steering: Vector2) -> bool:
	if not input_enabled or steering == Vector2.ZERO:
		return false
	if not Input.is_action_pressed("sprint"):
		return false
	return not _stamina.is_exhausted()


func _update_facing(steering: Vector2) -> void:
	# Locked on, the player turns to the target whichever way they move, which is what
	# lets them circle it, back away from it or strafe past it with their guard on it.
	if _lock_on.is_locked():
		facing = Facing.from_vector_stable(_lock_on.aim(), facing)
		return
	# An archer at the draw turns to where the arrow will go, whichever way they step.
	if _is_drawing():
		facing = Facing.from_vector_stable(archery.aim(), facing)
		return
	# Facing follows steering rather than velocity, so momentum from a dodge or
	# a shove does not spin the character around.
	if _dodge_seconds_left > 0.0 or steering == Vector2.ZERO:
		return
	facing = Facing.from_vector_stable(steering, facing)


func _update_interaction_target() -> void:
	var candidates: Array[Node] = []
	var positions: PackedVector2Array = PackedVector2Array()

	for area in _sensor.get_overlapping_areas():
		if not area.has_method("can_interact"):
			continue
		if not area.call("can_interact", self):
			continue
		# Concealment hides the node but never stopped the sensor finding it, so
		# an urn in an unlit room could be searched blind and the prompt named
		# the item before it was taken. Information was coming out of a room the
		# player cannot see into, and reaching through a wall worked for the same
		# reason: the sensor is round and the interaction range outreaches a wall.
		if not area.is_visible_in_tree():
			continue
		candidates.append(area)
		if area.has_method("interaction_point"):
			positions.append(area.call("interaction_point", global_position))
		else:
			positions.append(area.global_position)

	var index: int = InteractionSelector.pick_best_index(
		global_position, get_facing_vector(), positions, INTERACTION_RANGE
	)
	var chosen: Node = null if index == InteractionSelector.NONE else candidates[index]

	if chosen != _interaction_target:
		_interaction_target = chosen
		interaction_target_changed.emit(chosen)


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	state = new_state
	state_changed.emit(new_state)


func _emit_stamina() -> void:
	stamina_changed.emit(_stamina.get_current(), _stamina.get_capacity())


## Announces the noise the player is making by moving.
##
## Phase 4 built the noise bus, the hearing rules and the creature that listens,
## and then never made the player emit anything, so every enemy was deaf to the
## one thing worth hearing. Sprinting carries far further than walking, which is
## what makes moving carefully a real choice, and armour scales all of it: the
## Assassin set is quiet and a silent trait takes it to nothing at all.
func _emit_footsteps(delta: float) -> void:
	var speed: float = velocity.length()
	if speed < 24.0:
		_footstep_timer = 0.0
		return

	_footstep_timer -= delta
	if _footstep_timer > 0.0:
		return

	var sprinting: bool = state == State.SPRINT
	_footstep_timer = 0.32 if sprinting else 0.52
	_announce(SPRINT_LOUDNESS if sprinting else WALK_LOUDNESS, &"footstep")


## Announces a noise scaled by whatever is worn.
func _announce(loudness: float, kind: StringName) -> void:
	var scaled: float = loudness * noise_multiplier * maxf(0.0, ability_noise_scale)
	if scaled <= 0.0:
		return
	NoiseBus.announce(self, global_position, scaled, kind)
