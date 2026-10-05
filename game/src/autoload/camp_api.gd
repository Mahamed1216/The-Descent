class_name CampApi
extends RefCounted
## What the camp asks of the authoritative server: the quartermaster, the dyer, the crucible and
## the contract board. Split out of [Online], which keeps signing in, the stash and the run.
## Every call is a static one over [GameApi]; nothing here keeps state. Decisions 0036 to 0040.

## What the server says an attempt at the crucible came to.
const CRAFT_RESULTS: Dictionary = {
	"crafted": Crafting.Result.CRAFTED,
	"method_failed": Crafting.Result.METHOD_FAILED,
	"wrong_measure": Crafting.Result.WRONG_MEASURE,
	"nothing_stirs": Crafting.Result.NOTHING_STIRS,
}


## Buys one of the quartermaster's offers into the stash. The new item, or null when refused.
static func buy(definition: StringName) -> GameApi.Response:
	return await GameApi.post(
		"/v1/store/buy", {"definition": String(definition)}, GameApi.new_key()
	)


## Sells an item from the stash. The answer carries the price.
static func sell(item: ItemInstance) -> GameApi.Response:
	return await GameApi.post("/v1/store/sell", {"itemId": item.item_id}, GameApi.new_key())


## The basic repair, for gold: anything below Epic, mended by the quartermaster. Decision 0040.
static func repair_for_gold(item: ItemInstance) -> GameApi.Response:
	return await GameApi.post("/v1/store/repair", {"itemId": item.item_id}, GameApi.new_key())


## Washes an item's dye out. Free.
static func wash(item: ItemInstance) -> bool:
	var answer: GameApi.Response = await GameApi.post("/v1/items/%s/wash" % item.item_id)
	return answer.is_ok()


## Throws an item in the stash away for good.
static func discard(item: ItemInstance) -> bool:
	var answer: GameApi.Response = await GameApi.post("/v1/stash/discard", {"itemId": item.item_id})
	return answer.is_ok()


## Makes one attempt at the crucible on the server, which rolls it, burns its fee and puts what
## it made in the stash. {"ok", "result" as [enum Crafting.Result], "items", "words"}. Decision
## 0039.
static func craft(mixture: Dictionary) -> Dictionary:
	var lines: Array = []
	for id: Variant in mixture.keys():
		lines.append({"ingredient": String(id), "quantity": int(mixture[id])})
	var answer: GameApi.Response = await GameApi.post(
		"/v1/crafting/attempt", {"mixture": lines}, GameApi.new_key()
	)
	if not answer.is_ok():
		return {"ok": false, "words": _craft_refusal(answer)}
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var items: Array[ItemInstance] = []
	for row: Variant in answer.body.get("items", []):
		var item: ItemInstance = Online.item_from_server(row as Dictionary, catalogue)
		if item != null:
			items.append(item)
	return {
		"ok": true,
		"result":
		CRAFT_RESULTS.get(str(answer.body.get("result", "")), Crafting.Result.NOTHING_STIRS),
		"items": items,
	}


static func _craft_refusal(answer: GameApi.Response) -> String:
	if answer.was_unreachable():
		return "Could not reach the vault; try again."
	var words: Dictionary = {
		"too_poor": "Not enough coin for the fee.",
		"not_enough": "You do not have that much of it.",
		"no_room": "Make room in the stash first: two cells wide and three tall.",
		"made_out": "That has been made as many times as it ever will be.",
		"invalid_mixture": "The crucible will not take that.",
	}
	return str(words.get(answer.error_code(), "The crucible would not take it."))


## The board: today's contracts, this week's, what earlier boards still owe, and what the
## treasury's caps allow. Empty when the vault did not answer.
static func fetch_contracts() -> Dictionary:
	var answer: GameApi.Response = await GameApi.get_json("/v1/contracts")
	return answer.body if answer.is_ok() else {}


## Collects a finished contract. The server pays it once, however often it is asked.
static func collect_contract(contract_id: String, period: String) -> GameApi.Response:
	return await GameApi.post("/v1/contracts/collect", {"contract": contract_id, "period": period})
