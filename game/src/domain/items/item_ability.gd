class_name ItemAbility
extends Resource
## Something an item does, not a number it raises: burn what you cut, heal on a kill, strike
## harder with no light in your hand. The design bible's rule that gear changes how you play,
## made data: a trigger, and an effect when it fires.
##
## Two kinds. A held ability is true for as long as its condition is: always, below a third
## of your health, with no light carried, or with one. An event ability fires when something
## happens (a blow lands, a kill, a block, a parry, a wound, a dodge), at most once per
## [member cooldown], and a boost it gives lasts [member duration]. See decision 0034.

## When it applies.
enum Trigger {
	ALWAYS,
	ON_HIT,
	ON_KILL,
	ON_BLOCK,
	ON_PARRY,
	ON_HURT,
	ON_DODGE,
	LOW_HEALTH,
	NO_LIGHT,
	CARRYING_LIGHT,
}

## What it does. The first five act once, on the wearer or on what was struck; the rest are
## boosts that last while their condition holds, or for [member duration] after their event.
enum Effect {
	HEAL,
	STAMINA,
	BURN,
	POISON,
	CURSE,
	STAGGER,
	DAMAGE,
	SPEED,
	WARD,
	QUIET,
	FLASH,
}

## Below this share of its health a body counts as gravely hurt, for [enum Trigger] LOW_HEALTH.
const LOW_HEALTH: float = 0.35

## How each trigger and each effect reads in a description.
const WHEN: Dictionary = {
	Trigger.ALWAYS: "Always",
	Trigger.ON_HIT: "On a hit",
	Trigger.ON_KILL: "On a kill",
	Trigger.ON_BLOCK: "On a block",
	Trigger.ON_PARRY: "On a parry",
	Trigger.ON_HURT: "When wounded",
	Trigger.ON_DODGE: "On a dodge",
	Trigger.LOW_HEALTH: "Below a third of your health",
	Trigger.NO_LIGHT: "Carrying no light",
	Trigger.CARRYING_LIGHT: "Carrying a light",
}
const WHAT: Dictionary = {
	Effect.HEAL: "heal %d",
	Effect.STAMINA: "recover %d stamina",
	Effect.BURN: "set it burning",
	Effect.POISON: "poison it",
	Effect.CURSE: "curse it for %ds",
	Effect.STAGGER: "stagger it",
	Effect.DAMAGE: "blows land %s harder%s",
	Effect.SPEED: "move %s faster%s",
	Effect.WARD: "take %s less harm%s",
	Effect.QUIET: "make %s less noise%s",
	Effect.FLASH: "a flash of light",
}

@export var id: StringName = &""
@export var display_name: String = ""

@export var trigger: Trigger = Trigger.ON_HIT
@export var effect: Effect = Effect.HEAL

## How much: health or stamina restored; burning, poison or stagger laid; a curse's seconds;
## for a boost, the multiplier (1.25 is a quarter harder or faster, 0.8 a fifth less harm or
## noise); for a flash, how far it lights in pixels.
@export var amount: float = 0.0

## How long a boost from an event lasts, in seconds.
@export_range(0.0, 60.0, 0.1) var duration: float = 0.0

## How likely an event is to fire it, from nought to one.
@export_range(0.0, 1.0, 0.01) var chance: float = 1.0

## The least time between two firings, in seconds.
@export_range(0.0, 60.0, 0.1) var cooldown: float = 0.0


## Whether it holds for as long as a condition does, rather than firing on an event.
func is_held() -> bool:
	return [Trigger.ALWAYS, Trigger.LOW_HEALTH, Trigger.NO_LIGHT, Trigger.CARRYING_LIGHT].has(
		trigger
	)


## Whether its effect is a boost that lasts, rather than something done once.
func is_boost() -> bool:
	return [Effect.DAMAGE, Effect.SPEED, Effect.WARD, Effect.QUIET].has(effect)


## Whether its effect lands on what was struck rather than on the wearer.
func strikes_target() -> bool:
	return [Effect.BURN, Effect.POISON, Effect.CURSE, Effect.STAGGER].has(effect)


## What it does, as a player reads it: "On a kill: heal 12".
func describe() -> String:
	return "%s: %s" % [_when(), _what()]


func _when() -> String:
	if trigger == Trigger.ON_HIT and chance < 1.0:
		return "%d%% on a hit" % roundi(chance * 100.0)
	return WHEN.get(trigger, "")


func _what() -> String:
	var lasting: String = "" if duration <= 0.0 or is_held() else " for %ds" % roundi(duration)
	var spoken: String = WHAT.get(effect, "")
	match effect:
		Effect.HEAL, Effect.STAMINA:
			spoken = spoken % roundi(amount)
		Effect.CURSE:
			spoken = spoken % roundi(amount)
		Effect.DAMAGE, Effect.SPEED:
			spoken = spoken % [_percent(amount), lasting]
		Effect.WARD, Effect.QUIET:
			spoken = spoken % [_percent(amount), lasting]
	return spoken


static func _percent(multiplier: float) -> String:
	return "%d%%" % roundi(absf(multiplier - 1.0) * 100.0)


## Problems that would make it do nothing, or the wrong thing.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("an ability has no id")
	if display_name.is_empty():
		problems.append("ability %s has no name" % id)
	if amount <= 0.0:
		problems.append("ability %s does nothing" % id)
	if is_boost() and is_equal_approx(amount, 1.0):
		problems.append("ability %s boosts by nothing" % id)
	if is_boost() and not is_held() and duration <= 0.0:
		problems.append("ability %s boosts for no time" % id)
	if is_held() and not is_boost():
		problems.append("ability %s holds an effect that only happens once" % id)
	if strikes_target() and not [Trigger.ON_HIT, Trigger.ON_PARRY].has(trigger):
		problems.append("ability %s strikes a target it has none of" % id)
	return problems
