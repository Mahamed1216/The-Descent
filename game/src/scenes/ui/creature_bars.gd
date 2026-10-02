class_name CreatureBars
extends Control
## Health bars over the creatures a fight is with.
##
## A creature shows one once it has been hurt, or while it is fighting the player, so a
## room of creatures that have not noticed anybody is not a row of bars, and a fight
## shows how near each one is to falling. A pale trail drains after each blow, so a hit
## reads as a hit and not only as a shorter bar.
##
## Only over creatures the player can see. [Concealable] hides a creature nobody can
## see, and a hidden creature gets no bar, for the same reason a hidden item gets no
## name: a bar floating over an unlit room would say what stands in it. The dead get
## none.
##
## Drawn on the interface layer, through whichever camera the floor is drawn with.

## What a creature is doing when it shows its bar though it has not been hurt.
const FIGHTING: Array[int] = [Enemy.State.CHASE, Enemy.State.ATTACK, Enemy.State.STAGGERED]

## The bar over a creature of ordinary size, in interface pixels. Bigger creatures get a
## longer one, up to [constant WIDEST] times as long.
const BAR: Vector2 = Vector2(34.0, 4.0)
const WIDEST: float = 1.6

## How tall an ordinary creature is drawn, in pixels, against which bars are sized.
const ORDINARY_HEIGHT: float = 56.0

## How far above the top of a creature its bar sits, in pixels.
const LIFT: float = 8.0

## How fast the trail of fresh damage drains, as a share of the bar each second.
const TRAIL_SPEED: float = 0.55

const FRAME: Color = Color(0.03, 0.02, 0.02, 0.92)
const EMPTY: Color = Color(0.2, 0.04, 0.04, 0.92)
const FULL: Color = Color(0.78, 0.13, 0.1, 1.0)
const TRAIL: Color = Color(0.95, 0.76, 0.52, 1.0)

## The share of each creature's bar the trail still covers.
var _trail: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	# Untyped until it is known to be alive: a freed creature cannot be put in a variable
	# typed as one.
	for key: Variant in _trail.keys():
		if not is_instance_valid(key):
			_trail.erase(key)
			continue
		var creature: Enemy = key as Enemy
		var health: float = creature.get_combatant().get_health().get_ratio()
		_trail[creature] = maxf(health, float(_trail[creature]) - TRAIL_SPEED * delta)
	queue_redraw()


## Every creature showing a bar now.
func shown_creatures() -> Array[Enemy]:
	var shown: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var creature: Enemy = node as Enemy
		if creature != null and shows_bar(creature):
			shown.append(creature)
	return shown


## Whether [param creature] shows its bar: seen, alive, and hurt or fighting.
static func shows_bar(creature: Enemy) -> bool:
	if creature.is_queued_for_deletion() or not creature.is_visible_in_tree():
		return false
	var combatant: Combatant = creature.get_combatant()
	if combatant == null or combatant.is_dead():
		return false
	return combatant.get_health().get_ratio() < 1.0 or FIGHTING.has(creature.state)


## How long the bar over [param creature] is, in interface pixels.
static func bar_width(creature: Enemy) -> float:
	var height: float = ORDINARY_HEIGHT
	if creature.definition != null:
		height = creature.definition.silhouette_height
	return roundf(BAR.x * clampf(height / ORDINARY_HEIGHT, 1.0, WIDEST))


func _draw() -> void:
	for creature in shown_creatures():
		var health: float = creature.get_combatant().get_health().get_ratio()
		if not _trail.has(creature):
			_trail[creature] = health
		var width: float = bar_width(creature)
		var height: float = ORDINARY_HEIGHT
		if creature.definition != null:
			# Over its head as it is drawn: a model stands lower on screen than its card did.
			height = WorldView.drawn_height(
				self, creature.definition.id, creature.definition.silhouette_height
			)
		var over: Vector2 = WorldView.to_screen(
			self, creature.global_position, Vector2(0.0, -(height + LIFT))
		)
		var bar: Rect2 = Rect2((over - Vector2(width * 0.5, BAR.y)).round(), Vector2(width, BAR.y))
		draw_rect(bar.grow(1.0), FRAME, true)
		draw_rect(bar, EMPTY, true)
		var trail: float = clampf(float(_trail[creature]), health, 1.0)
		draw_rect(Rect2(bar.position, Vector2(roundf(width * trail), BAR.y)), TRAIL, true)
		draw_rect(Rect2(bar.position, Vector2(roundf(width * health), BAR.y)), FULL, true)
