class_name BlockProfile
extends Resource
## How an actor defends: the parry timing, the guard arc, and what a block costs.
##
## Every number here is tunable because parry timing is the most feel sensitive
## thing in the game. The shipped values make a parry a deliberate gamble rather
## than a safer block:
##
## [codeblock]
## press guard
## 0.00 .. 0.30s   PARRY      deflect, attacker staggered, no stamina spent
## 0.30 .. 0.50s   RECOVERY   guard is DOWN, a blow lands in full
## 0.50s onward    BLOCKING   ordinary block, costs stamina
##
## re-raising within 1.20s grants no parry window, only a plain block
## [/codeblock]
##
## The recovery gap is what makes the 0.30s window skill based: reaching for a
## parry and missing is worse than simply holding guard. The cooldown is what
## stops the window being refreshed by mashing.

## How long after raising guard a parry will deflect.
@export_range(0.0, 1.0, 0.01) var parry_window: float = 0.30

## Gap after a missed parry during which the guard is not yet up.
@export_range(0.0, 1.0, 0.01) var parry_recovery: float = 0.20

## Time before another parry window can be earned. Re-raising inside this gives
## an ordinary block with no parry.
@export_range(0.0, 6.0, 0.05) var parry_cooldown: float = 1.20

## Width of the guard, in degrees, centred on the actor facing. A blow from
## outside this arc is not blocked at all.
@export_range(10.0, 360.0, 1.0) var arc_degrees: float = 120.0

## Fraction of damage a successful block absorbs. Below one so that blocking
## still lets chip damage through and is not a way to stand still forever.
@export_range(0.0, 1.0, 0.01) var damage_reduction: float = 0.70

## Stamina spent per point of damage absorbed. Heavy blows drain a guard fast.
@export_range(0.0, 10.0, 0.05) var stamina_per_damage: float = 0.85

## Stagger dealt back to the attacker by a successful parry. Large on purpose:
## the reward for a parry is the opening it creates.
@export_range(0.0, 500.0, 1.0) var parry_stagger: float = 70.0

## Stagger the defender takes when its guard is broken.
@export_range(0.0, 500.0, 1.0) var guard_break_stagger: float = 45.0
