class_name EnemyDefinition
extends Resource
## One kind of creature, as data.
##
## Named in [code]docs/TECHNICAL_ARCHITECTURE.md[/code] as a core domain
## resource. Variants differ by behaviour rather than only by numbers: a rattler
## has no guard and closes fast, a warrior blocks and must be broken, a hulk
## shrugs off stagger and punishes anyone who stands still.

@export var id: StringName = &""
@export var display_name: String = ""

## Hit points.
@export_range(1.0, 2000.0, 1.0) var health: float = 40.0

## How it answers each damage kind. The catacomb skeletons share one profile.
@export var resistances: Resistances

## Impact needed to stagger it.
@export_range(1.0, 2000.0, 1.0) var stagger_threshold: float = 45.0

## Impact shed per second.
@export_range(0.0, 500.0, 1.0) var stagger_decay: float = 18.0

## How long a stagger lasts.
@export_range(0.05, 5.0, 0.05) var stagger_duration: float = 0.6

## How it moves. Enemies use the same solver as the player.
@export var movement_profile: MovementProfile

## Stamina, spent on its own swings and on holding a guard.
@export var stamina_profile: StaminaProfile

## What it can notice.
@export var perception_profile: PerceptionProfile

## Its swing. One for now; Phase 12 gives elites a repertoire.
@export var attack: AttackDefinition

## How it guards, or null for a creature that cannot block.
@export var block_profile: BlockProfile

## Seconds between swings.
@export_range(0.1, 10.0, 0.05) var attack_cooldown: float = 1.4

## How close it comes before swinging, as a fraction of the attack reach.
@export_range(0.3, 1.0, 0.05) var engage_ratio: float = 0.8

## Physical radius, used for collision and for hit resolution.
@export_range(2.0, 80.0, 0.5) var body_radius: float = 20.0

## Height of the drawn silhouette, in pixels.
@export_range(4.0, 128.0, 1.0) var silhouette_height: float = 56.0

## Width of the drawn silhouette, in pixels.
@export_range(3.0, 96.0, 1.0) var silhouette_width: float = 36.0

## Body colour of the placeholder silhouette.
@export var body_colour: Color = Color(0.78, 0.76, 0.70)

## Eye colour, also used for the glint an alerted creature shows in the dark.
@export var eye_colour: Color = Color(0.95, 0.83, 0.42)

## How loud its footsteps are, so a heavy creature is heard coming.
@export_range(0.0, 800.0, 1.0) var footstep_loudness: float = 280.0

## What its corpse holds. Null means it never drops anything, which is a
## legitimate choice for a creature whose body is worth nothing.
@export var loot_table: LootTable
