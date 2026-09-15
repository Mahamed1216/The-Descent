class_name DefenceOutcome
extends RefCounted
## What a guard did with an incoming blow.
##
## Returned as data rather than applied, so [DefenceResolver] stays pure and the
## caller decides when to spend stamina and deal damage.

## The four things that can happen to an incoming blow.
enum Kind { HIT, PARRIED, BLOCKED, GUARD_BROKEN }

## Names matching [enum Kind], for logs and test failures.
const NAMES: Array[String] = ["hit", "parried", "blocked", "guard broken"]

## Which [enum Kind] happened.
var kind: int = Kind.HIT

## Fraction of the damage that still gets through.
var damage_multiplier: float = 1.0

## Stamina the defender must spend.
var stamina_cost: float = 0.0

## Stagger dealt back to the attacker. Only a parry returns much.
var attacker_stagger: float = 0.0

## Stagger the defender takes.
var defender_stagger: float = 0.0


## Whether the blow was stopped without the defender being hurt.
func is_defended() -> bool:
	return kind == Kind.PARRIED or kind == Kind.BLOCKED


func describe() -> String:
	return NAMES[kind]
