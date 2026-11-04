class_name FocusItem
extends WeaponItem
## A focus: a weapon that carries spells. Decision 0071.
##
## Gear still decides what a delver can do: a focus in hand is what casts, and the spells it
## carries are the ones a delver has. Any class can cast from one as far as its mana goes; a
## Mystic simply holds five times a Knight's. A tap of the attack casts the spell chosen; a hold
## swings the focus itself, its [member WeaponItem.light] blow, which costs no mana.

## The spells it carries, in the order they are chosen through.
@export var spells: Array[SpellDefinition] = []


## The spell at [param index] of those carried, wrapping round, or null when it carries none.
func spell_at(index: int) -> SpellDefinition:
	if spells.is_empty():
		return null
	return spells[posmod(index, spells.size())]


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if spells.is_empty():
		problems.append("%s: a focus that carries no spell" % id)
	for spell in spells:
		if spell == null:
			problems.append("%s: a spell is missing" % id)
		else:
			problems.append_array(spell.describe_problems())
	return problems
