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

## How many come together wherever one is found: a plague rat is never alone.
@export_range(1, 8, 1) var pack_size: int = 1

@export_group("Habits")

## Gold it cuts from the purse of whoever it strikes, each blow that lands; nought for a
## creature that only wants you dead. What it takes it carries, and drops where it falls.
@export_range(0, 500, 1) var steals_gold: int = 0

## How long it runs from whoever it has just robbed, in seconds.
@export_range(0.0, 30.0, 0.5) var flee_seconds: float = 0.0

## The cloud its body bursts into when it dies: how far it reaches, nought for none; how
## long it hangs, and the poison it lays a second in whoever stands in it.
@export_range(0.0, 400.0, 1.0) var death_cloud_radius: float = 0.0
@export_range(0.5, 60.0, 0.5) var death_cloud_seconds: float = 6.0
@export_range(0.0, 100.0, 0.5) var death_cloud_dose: float = 6.0

## How close, in pixels, something it can see must come before it drops from the ceiling it
## hangs from, unseen and untouchable; nought for a creature that walks the floor like any
## other. An abyss lurker waits up there.
@export_range(0.0, 600.0, 1.0) var ambush_reach: float = 0.0

## How long its drop takes, in seconds: the moment there is to see it coming.
@export_range(0.1, 3.0, 0.05) var drop_seconds: float = 0.45

## How close, in pixels, it lets something it can see come before it backs away to keep its
## distance: a crossbowman shoots from range and will not be closed with willingly. Nought
## for a creature that wants to be close.
@export_range(0.0, 800.0, 1.0) var keep_distance: float = 0.0

## A second blow for whatever comes close, or nought: a crypt drake's tail, swept round at
## anything that gets in under its breath or behind it. Used in place of [member attack]
## whenever the target is within its reach.
@export var close_attack: AttackDefinition

## Whether a pack of it holds a line: the rest come up beside the first rather than behind
## it, shoulder to shoulder, so a pair of footmen meets a delver shield beside shield.
@export var holds_formation: bool = false

## How close a delver must come to make it out at all, in pixels, whatever the light: a void
## assassin is a shadow until it is nearly on you. Nought for a creature seen like any other.
@export_range(0.0, 600.0, 1.0) var seen_within: float = 0.0

## How far it blinks away through the dark after a blow of its lands, in pixels: strike and
## gone. Nought for a creature that stays to fight.
@export_range(0.0, 600.0, 1.0) var blinks_after_hit: float = 0.0

## How far away something it can see must be for it to blink across to it, in pixels: a rift
## horror does not walk to its prey. Nought for a creature that walks.
@export_range(0.0, 1200.0, 1.0) var blink_reach: float = 0.0

## How close something it can see must come before it wakes, in pixels: an ancient sentinel
## stands as still as the statues round it until then, and wakes at once if it is struck.
## Nought for a creature that is never asleep.
@export_range(0.0, 600.0, 1.0) var wakes_within: float = 0.0

## How far the light it carries reaches, in pixels: a lamplighter's lamp, which lights the way
## for it and shows it coming. Nought for a creature that carries none.
@export_range(0.0, 600.0, 1.0) var carries_light: float = 0.0

## Which voice it speaks in: the cues it makes when it spots something, strikes, is hurt and
## dies, and its steps; see [SoundBank]. A voice the bank does not have falls back on the
## generic creature's.
@export var voice: StringName = &"creature"
