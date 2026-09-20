class_name Reroll
extends RefCounted
## How many times an item may be re-rolled, and whether this one still can.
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
## [b]This file holds the rule, not the act.[/b] Re-rolling changes what an item
## is, which makes it item generation, which the server owns from Phase 9d. The
## count lives on [ItemInstance] and is persisted now so that it is carried from
## here rather than backfilled later, and so a save that claims fewer re-rolls
## than were spent is refused on the way in.

## Re-rolls allowed on any one item, ever.
const MAX_REROLLS: int = 2


## Whether [param item] has a re-roll left.
static func can_reroll(item: ItemInstance) -> bool:
	return remaining(item) > 0


## How many re-rolls [param item] has left, never below zero.
static func remaining(item: ItemInstance) -> int:
	if item == null:
		return 0
	return maxi(0, MAX_REROLLS - item.reroll_count)
