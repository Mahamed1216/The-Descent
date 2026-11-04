class_name Reroll
extends RefCounted
## How many times an item may be re-rolled, whether this one still can, what the next costs, and
## what a re-roll does to it.
##
## Re-rolling is the main currency sink in the economy decided on 2026-09-20:
## the token is hard capped, players earn none of it by playing, and re-rolls
## burn what they hold. That makes the cap here the load-bearing anti pay-to-win
## rule in the whole design.
##
## The owner set it at **two per item**. Without a cap, the route from "buying
## tokens" to "owning the best sword in the game" is to re-roll one item until
## it is perfect, which is precisely what `BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md`
## forbids: "buying tokens must not guarantee combat victory". With it, currency
## buys a bounded number of attempts on an item that still has to be found, and
## a third attempt is not for sale at any price.
##
## [b]What a re-roll does.[/b] The item keeps its base, its rarity, its wear and everything it
## has been through; its affixes and its quality are drawn again from its rarity's band. Online
## the server draws them, from a seed of the item and the attempt so asking again cannot change
## the answer, and [method take] copies what it drew. Offline [method apply_local] draws them here,
## as every other offline spend is settled here.

## Re-rolls allowed on any one item, ever.
const MAX_REROLLS: int = 2

## What each re-roll costs, as a share of the item's value: the first, then the second. The
## server's own prices, used to say what it will charge; the server is what charges.
const FRACTIONS: Array[float] = [0.6, 1.4]


## Whether [param item] is a thing a re-roll applies to: gear, worn on the body, and not a named
## unique, which is whole and at its best by definition.
static func is_rerollable(item: ItemInstance) -> bool:
	# A character's first kit crumbles with it: tokens spent on it would crumble too.
	return (
		item != null
		and item.definition != null
		and item.definition.is_wearable()
		and not item.definition.unique
		and not item.is_kit()
	)


## Whether [param item] has a re-roll left.
static func can_reroll(item: ItemInstance) -> bool:
	return is_rerollable(item) and remaining(item) > 0


## How many re-rolls [param item] has left, never below zero.
static func remaining(item: ItemInstance) -> int:
	if item == null:
		return 0
	return maxi(0, MAX_REROLLS - item.reroll_count)


## What the next re-roll of [param item] costs, in whole tokens, or nought when it has none left.
static func price(item: ItemInstance) -> int:
	if not can_reroll(item):
		return 0
	return maxi(1, roundi(float(ItemValue.market_value(item)) * FRACTIONS[item.reroll_count]))


## Re-rolls [param item] here, offline: its quality and affixes drawn again from its rarity's band
## in [param table], from the affixes in [param pool], with [param rng]. Whether it did.
static func apply_local(
	item: ItemInstance, table: RarityTable, pool: Array[AffixDefinition], rng: DeterministicRng
) -> bool:
	if not can_reroll(item) or table == null:
		return false
	var band: RarityBand = table.band_for(item.rarity)
	if band == null:
		return false
	item.quality = band.roll_quality(rng.derive("quality"))
	item.affixes = AffixRoller.roll(item.definition, item.rarity, pool, band, rng.derive("affixes"))
	item.reroll_count += 1
	return true


## Copies what the server drew onto [param item], the one in the player's hand: [param answered]
## is the same item as the server now describes it.
static func take(item: ItemInstance, answered: ItemInstance) -> void:
	if item == null or answered == null:
		return
	item.quality = answered.quality
	item.affixes = answered.affixes.duplicate()
	item.reroll_count = answered.reroll_count
