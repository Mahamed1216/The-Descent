class_name DamageResult
extends RefCounted
## What actually happened when a [DamagePacket] landed.
##
## Returned rather than inferred, because the difference between a blow that was
## absorbed, resisted, or fatal drives audio, art and AI reactions, and none of
## those should have to recompute the arithmetic.

## Damage before resistances.
var raw: float = 0.0

## Damage after resistances and any reduction.
var dealt: float = 0.0

## Which [enum DamageType.Kind] landed.
var kind: int = DamageType.Kind.SLASH

## Whether this blow reduced the target to zero.
var killed: bool = false

## Damage beyond what was left. Useful for gore thresholds later.
var overkill: float = 0.0

## Whether resistance made this noticeably weaker than raw.
var resisted: bool = false

## Whether resistance made this noticeably stronger than raw.
var amplified: bool = false


func describe() -> String:
	return (
		"%.1f %s damage (raw %.1f)%s"
		% [dealt, DamageType.to_name(kind), raw, " KILLING" if killed else ""]
	)
