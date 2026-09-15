class_name DamageType
extends RefCounted
## The kinds of physical damage a weapon deals.
##
## The design bible gives weapon families physical identities rather than
## damage numbers: axes break armour and shields, hammers punish plate and
## skeletons with stagger, daggers are lethal from advantage. Damage kind is how
## that becomes mechanical, paired with [Resistances] on the target.
##
## Elemental and status kinds arrive with the deeper biomes. Fire belongs to the
## Dragon Crypt and poison to the Plague Warrens, so they are deliberately
## absent here rather than defined and unused.

enum Kind { SLASH, PIERCE, BLUNT }

## Names matching [enum Kind], for logs and test failure messages.
const NAMES: Array[String] = ["slash", "pierce", "blunt"]


## Readable name for [param kind].
static func to_name(kind: int) -> String:
	if kind < 0 or kind >= NAMES.size():
		return "unknown"
	return NAMES[kind]


## Every kind, in declaration order. Fixed so iteration is reproducible.
static func all() -> Array[int]:
	return [Kind.SLASH, Kind.PIERCE, Kind.BLUNT]
