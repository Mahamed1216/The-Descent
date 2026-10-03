class_name DamageType
extends RefCounted
## The kinds of physical damage a weapon deals.
##
## The design bible gives weapon families physical identities rather than
## damage numbers: axes break armour and shields, hammers punish plate and
## skeletons with stagger, daggers are lethal from advantage. Damage kind is how
## that becomes mechanical, paired with [Resistances] on the target.
##
## Elemental and status kinds arrive with the deeper biomes that bring them. Poison is
## the Plague Warrens': it is not a blow but a dose, laid by a bite or breathed from a
## cloud and taken a little at a time, and the undead do not sicken. Fire is the Dragon
## Crypt's: a blow of it burns, and what it sets alight goes on burning until it burns out
## or is rolled out.

enum Kind { SLASH, PIERCE, BLUNT, POISON, FIRE }

## Names matching [enum Kind], for logs and test failure messages.
const NAMES: Array[String] = ["slash", "pierce", "blunt", "poison", "fire"]


## Readable name for [param kind].
static func to_name(kind: int) -> String:
	if kind < 0 or kind >= NAMES.size():
		return "unknown"
	return NAMES[kind]


## Every kind, in declaration order. Fixed so iteration is reproducible.
static func all() -> Array[int]:
	return [Kind.SLASH, Kind.PIERCE, Kind.BLUNT, Kind.POISON, Kind.FIRE]
