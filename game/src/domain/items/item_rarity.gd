class_name ItemRarity
extends RefCounted
## The ten rung rarity ladder from the design bible.
##
## Rarity is not a power level. The bible is explicit that "a high roll Rare can
## outperform a poor Legendary in raw use", so rarity governs how many affixes
## an item may carry and how good its roll is *allowed* to be, while the roll
## itself still varies. The bands overlap deliberately.
##
## All ten rungs exist here because the ladder is plumbing. Only Worn through
## Legendary are authored as content in this phase: "Mythic and higher introduce
## unusual tactics", which is content work rather than a data structure.

enum Tier {
	WORN,
	COMMON,
	UNCOMMON,
	RARE,
	EPIC,
	LEGENDARY,
	MYTHIC,
	RELIC,
	ARTIFACT,
	NAMED_UNIQUE,
}

## Names matching [enum Tier].
const NAMES: Array[String] = [
	"Worn",
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
	"Relic",
	"Artifact",
	"Named Unique",
]

## Interface colours, one per rung.
const COLOURS: Array[Color] = [
	Color(0.55, 0.53, 0.50),
	Color(0.85, 0.84, 0.80),
	Color(0.45, 0.78, 0.45),
	Color(0.40, 0.62, 0.92),
	Color(0.70, 0.45, 0.90),
	Color(0.95, 0.68, 0.25),
	Color(0.95, 0.35, 0.35),
	Color(0.35, 0.90, 0.85),
	Color(0.98, 0.92, 0.55),
	Color(1.00, 1.00, 1.00),
]

## Rarity at and above which an item must carry an identity defining trait.
## The bible: "Legendary items guarantee an identity defining trait."
const TRAIT_REQUIRED_FROM: int = Tier.LEGENDARY


## Readable name for [param rarity].
static func to_name(rarity: int) -> String:
	if rarity < 0 or rarity >= NAMES.size():
		return "unknown"
	return NAMES[rarity]


## Interface colour for [param rarity].
static func colour_for(rarity: int) -> Color:
	if rarity < 0 or rarity >= COLOURS.size():
		return Color.MAGENTA
	return COLOURS[rarity]


## Whether [param rarity] is at least [param minimum].
static func is_at_least(rarity: int, minimum: int) -> bool:
	return rarity >= minimum


## Whether an item of [param rarity] must carry a trait.
static func requires_trait(rarity: int) -> bool:
	return rarity >= TRAIT_REQUIRED_FROM


## Every rung, in order.
static func all() -> Array[int]:
	var tiers: Array[int] = []
	for index in NAMES.size():
		tiers.append(index)
	return tiers
