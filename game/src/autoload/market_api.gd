class_name MarketApi
extends RefCounted
## What the Night Market asks of the authoritative server. Every call is a static one over
## [GameApi]; the server decides every listing, sale and bid, holds bids in escrow and charges
## the fee, and the game only shows its answers. Nothing here keeps state. Decision 0043.

## Why there is no market: a trade is between two players, and only the vault stands between
## them.
const CLOSED: String = "The Night Market trades only online, through the vault."

## The filters [method browse] sends, by the names the server knows them by.
const QUERY_NAMES: Array[String] = [
	"format", "kind", "slot", "rarity_min", "rarity_max", "q", "sort", "limit", "offset"
]


## What is for sale now. Empty when the vault did not answer.
static func browse(filters: Dictionary) -> Array[MarketListing]:
	var answer: GameApi.Response = await GameApi.get_json("/v1/market/listings" + query_of(filters))
	var found: Array[MarketListing] = []
	if answer.is_ok():
		found = listings_from(answer.body.get("listings", []))
	return found


## One listing, with its item's history, or null.
static func detail(listing_id: String) -> MarketListing:
	var answer: GameApi.Response = await GameApi.get_json("/v1/market/listings/%s" % listing_id)
	if not answer.is_ok():
		return null
	return _first(answer.body.get("listing", null))


## What [param definition] at [param rarity] has sold for lately, or null when the vault did
## not answer.
static func prices(definition: StringName, rarity: int) -> MarketPrices:
	var answer: GameApi.Response = await GameApi.get_json(
		"/v1/market/prices?definition=%s&rarity=%d" % [String(definition).uri_encode(), rarity]
	)
	if not answer.is_ok() or not answer.body.get("prices", null) is Dictionary:
		return null
	return MarketPrices.from_server(answer.body["prices"] as Dictionary)


## The player's own side of the market: {"selling", "bidding", "collect"}, where collect holds
## {"item", "reason"} for each item waiting to be collected. Empty when the vault did not answer.
static func mine() -> Dictionary:
	var answer: GameApi.Response = await GameApi.get_json("/v1/market/mine")
	if not answer.is_ok():
		return {}
	var collect: Array[Dictionary] = []
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	for row: Variant in answer.body.get("collect", []):
		if not row is Dictionary:
			continue
		var entry: Dictionary = row as Dictionary
		var item: ItemInstance = Online.item_from_server(entry.get("item", {}), catalogue)
		if item != null:
			collect.append({"item": item, "reason": str(entry.get("reason", "returned"))})
	return {
		"selling": listings_from(answer.body.get("selling", [])),
		"bidding": listings_from(answer.body.get("bidding", [])),
		"collect": collect,
	}


## Lists the form's item on its terms. {"ok", "listing", "words"}.
static func list_item(form: MarketSellForm) -> Dictionary:
	return _outcome(await GameApi.post("/v1/market/listings", form.to_payload(), GameApi.new_key()))


## Buys a listing outright, into the stash. {"ok", "listing", "words"}.
static func buy(listing: MarketListing) -> Dictionary:
	return _outcome(
		await GameApi.post("/v1/market/listings/%s/buy" % listing.id, {}, GameApi.new_key())
	)


## Bids on an auction; the coin is held until the bid is beaten or wins. {"ok", "listing",
## "words"}.
static func bid(listing: MarketListing, amount: int) -> Dictionary:
	return _outcome(
		await GameApi.post(
			"/v1/market/listings/%s/bids" % listing.id, {"amount": amount}, GameApi.new_key()
		)
	)


## Takes a listing down while nobody has bid. {"ok", "listing", "placed", "words"}, where placed
## says whether the item went back into the stash or waits to be collected for want of room.
static func withdraw(listing: MarketListing) -> Dictionary:
	var answer: GameApi.Response = await GameApi.post(
		"/v1/market/listings/%s/withdraw" % listing.id
	)
	var outcome: Dictionary = _outcome(answer)
	if outcome["ok"]:
		outcome["placed"] = bool(answer.body.get("placed", false))
	return outcome


## Takes an item waiting at the market into the stash. {"ok", "words"}.
static func collect(item: ItemInstance) -> Dictionary:
	return _outcome(await GameApi.post("/v1/market/collect", {"item": item.item_id}))


## The query string for [param filters], or nothing for none. Only the names in
## [constant QUERY_NAMES] are sent, and every value is escaped.
static func query_of(filters: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for name in QUERY_NAMES:
		var value: String = str(filters.get(name, ""))
		if value != "":
			parts.append("%s=%s" % [name, value.uri_encode()])
	return "" if parts.is_empty() else "?" + "&".join(parts)


## Listings from the server's rows, each with its item; a row whose item is unknown is left out.
static func listings_from(rows: Variant) -> Array[MarketListing]:
	var found: Array[MarketListing] = []
	if not rows is Array:
		return found
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var entry: Dictionary = row as Dictionary
		var item: ItemInstance = Online.item_from_server(entry.get("item", {}), catalogue)
		if item != null:
			found.append(MarketListing.from_server(entry, item))
	return found


## The words a refusal is told in.
static func words_for(answer: GameApi.Response) -> String:
	if answer.was_unreachable():
		return "Could not reach the vault; try again."
	return str(MarketListing.REFUSALS.get(answer.error_code(), "The market would not take that."))


static func _outcome(answer: GameApi.Response) -> Dictionary:
	if not answer.is_ok():
		return {"ok": false, "words": words_for(answer)}
	return {"ok": true, "listing": _first(answer.body.get("listing", null)), "words": ""}


static func _first(row: Variant) -> MarketListing:
	var found: Array[MarketListing] = listings_from([row])
	return null if found.is_empty() else found[0]
