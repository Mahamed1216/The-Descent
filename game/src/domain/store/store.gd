class_name Store
extends RefCounted
## Buying supplies for gold, and selling what a run brought home.
##
## Gold only, and never the token: nothing here reads or writes the currency
## balance, and nothing converts one into the other. Gold is the game's own soft
## currency, earned by playing and spent on supplies; see decision 0019.
##
## Pure rules over a [PlayerProfile], so what a sale does can be tested without a
## screen, and so the hub cannot quietly disagree with them.

## What buying something can come to.
enum Outcome { BOUGHT, TOO_POOR, NO_ROOM, NOT_FOR_SALE, PENDING }

## What the quartermaster pays for a supply bought back, against its shelf price.
const RESALE_SHARE: float = 1.0 / 3.0

## What worn gear fetches for each rung of rarity, against a common piece.
const RARITY_WORTH: Array[float] = [0.5, 1.0, 1.6, 2.6, 4.0, 6.5, 9.0, 12.0, 15.0, 20.0]

## Gold a common piece of gear fetches for each tier, in perfect condition.
const GEAR_PER_TIER: float = 6.0


## Buys one of [param offer] into [param profile]'s stash.
##
## Gold is only taken once the item is in the stash, so a full stash refuses the
## sale rather than charging for something that has nowhere to go.
static func buy(profile: PlayerProfile, offer: StoreOffer) -> Outcome:
	if profile == null or offer == null or offer.definition == null or offer.price <= 0:
		return Outcome.NOT_FOR_SALE
	if profile.gold < offer.price:
		return Outcome.TOO_POOR

	var item: ItemInstance = ItemInstance.new(offer.definition)
	item.rarity = ItemRarity.Tier.COMMON
	item.set_condition(1.0)
	if not profile.deposit(item):
		return Outcome.NO_ROOM
	profile.try_spend_gold(offer.price)
	return Outcome.BOUGHT


## What the quartermaster pays for [param item], or zero for something he will not
## take. [param stock] prices a supply he sells himself.
##
## A trophy fetches its value. A supply fetches a third of its shelf price, so
## buying and selling back is never a way to make gold, and a part bundle of arrows a third of
## its share of it. Worn gear fetches more
## the better it is and the better kept. An organ or a relic is refused: they are
## not the quartermaster's trade, and something that rare is not for sale for
## coins. An issued item was never the player's to sell, and a character's first kit is given,
## not owned: sold, every new character would be a free sword's worth of gold.
static func sell_price(item: ItemInstance, stock: StoreStock = null) -> int:
	if item == null or item.definition == null or item.issued or item.is_kit():
		return 0
	var base: ItemDefinition = item.definition
	if base is OrganItem or base is RelicItem:
		return 0
	var trophy: TrophyItem = base as TrophyItem
	if trophy != null:
		return maxi(0, trophy.value)
	if not base.is_wearable():
		var shelf: int = 0 if stock == null else stock.price_of(base)
		var share: float = float(shelf) * RESALE_SHARE * ItemValue.share_of_whole(item)
		return maxi(1, floori(share)) if shelf > 0 else 1
	var worth: float = GEAR_PER_TIER * float(maxi(1, base.tier))
	worth *= RARITY_WORTH[clampi(item.rarity, 0, RARITY_WORTH.size() - 1)]
	worth *= 0.5 + 0.5 * clampf(item.condition, 0.0, 1.0)
	return maxi(1, roundi(worth))


## Sells [param item] to the quartermaster for its price. Returns the gold paid, or
## zero when he will not take it. The caller gives the item up: it is gone.
static func sell(profile: PlayerProfile, item: ItemInstance, stock: StoreStock = null) -> int:
	var price: int = sell_price(item, stock)
	if profile == null or price <= 0:
		return 0
	profile.credit_gold(price)
	return price
