class_name Resistances
extends Resource
## How a creature or a suit of armour answers each kind of damage.
##
## A multiplier per [enum DamageType.Kind]. Values below one resist, values
## above one are a weakness.
##
## This is where the design bible weapon identities become mechanical. A
## skeleton resists piercing because an arrow passes between ribs, and is weak
## to blunt because a hammer shatters bone. Neither is a special case in the
## damage code; both are numbers on a resource.

## Multiplier for slashing damage.
@export_range(0.0, 4.0, 0.05) var slash: float = 1.0

## Multiplier for piercing damage.
@export_range(0.0, 4.0, 0.05) var pierce: float = 1.0

## Multiplier for blunt damage.
@export_range(0.0, 4.0, 0.05) var blunt: float = 1.0

## Multiplier applied to incoming stagger. Heavy armour and large creatures
## shrug off blows that would rock a lighter target.
@export_range(0.0, 4.0, 0.05) var stagger: float = 1.0


## Multiplier for [param kind].
func multiplier_for(kind: int) -> float:
	match kind:
		DamageType.Kind.SLASH:
			return slash
		DamageType.Kind.PIERCE:
			return pierce
		_:
			return blunt


## Whether [param kind] is resisted by this profile.
func resists(kind: int) -> bool:
	return multiplier_for(kind) < 0.95


## Whether [param kind] is a weakness of this profile.
func is_weak_to(kind: int) -> bool:
	return multiplier_for(kind) > 1.05
