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

## Multiplier for poison: what of a dose is taken. The undead take none.
@export_range(0.0, 4.0, 0.05) var poison: float = 1.0

## Multiplier for fire: of a burning blow, and of the burning it leaves.
@export_range(0.0, 4.0, 0.05) var fire: float = 1.0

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
		DamageType.Kind.POISON:
			return poison
		DamageType.Kind.FIRE:
			return fire
		_:
			return blunt


## Whether [param kind] is resisted by this profile.
func resists(kind: int) -> bool:
	return multiplier_for(kind) < 0.95


## Whether [param kind] is a weakness of this profile.
func is_weak_to(kind: int) -> bool:
	return multiplier_for(kind) > 1.05


## Turns additive damage reductions into multipliers.
##
## Armour pieces contribute reductions that add across the six worn slots, and
## are converted once here. Multiplying six multipliers together instead would
## trend towards zero and hand out accidental immunity; this curve gives natural
## diminishing returns and can never reach zero:
##
## [codeblock]
## multiplier = 1 / (1 + reduction)
##
## reduction 0 -> 1.00x     reduction 1 -> 0.50x
## reduction 3 -> 0.25x     reduction 7 -> 0.125x
## [/codeblock]
static func from_reductions(
	slash_reduction: float,
	pierce_reduction: float,
	blunt_reduction: float,
	stagger_reduction: float,
	poison_reduction: float = 0.0,
	fire_reduction: float = 0.0
) -> Resistances:
	var result: Resistances = Resistances.new()
	result.slash = _from_reduction(slash_reduction)
	result.pierce = _from_reduction(pierce_reduction)
	result.blunt = _from_reduction(blunt_reduction)
	result.stagger = _from_reduction(stagger_reduction)
	result.poison = _from_reduction(poison_reduction)
	result.fire = _from_reduction(fire_reduction)
	return result


## Multiplies two profiles together, channel by channel.
##
## A creature's own profile and the armour it wears are independent facts about
## the same body: a skeleton resists piercing because of what it is, and its
## breastplate resists slashing because of what it is wearing. Both apply.
static func combine(a: Resistances, b: Resistances) -> Resistances:
	if a == null:
		return b
	if b == null:
		return a

	var result: Resistances = Resistances.new()
	result.slash = a.slash * b.slash
	result.pierce = a.pierce * b.pierce
	result.blunt = a.blunt * b.blunt
	result.stagger = a.stagger * b.stagger
	result.poison = a.poison * b.poison
	result.fire = a.fire * b.fire
	return result


static func _from_reduction(reduction: float) -> float:
	return 1.0 / (1.0 + maxf(0.0, reduction))
