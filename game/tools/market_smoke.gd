extends Node
## Trades at the Night Market against a real server, through the game's own code, to prove the
## wiring end to end (decision 0043). Two players, each with their own session: one lists an item
## at a price and another at auction, the other finds them, buys the first, re-rolls it at the
## camp's bench (decision 0045) and bids on the second; both read their own pages back, and
## refusals come back in words.
##
## Needs a local server and its database running (services/game-api) and DESCENT_API_URL set. The
## buyer needs coin and the seller something to sell, which only a local database can give, so it
## prints both accounts and waits up to two minutes for them:
##   DESCENT_API_URL=http://127.0.0.1:8080 Godot --headless --path game \
##       res://tools/market_smoke.tscn
##   npm run dev:grant -- <the buyer>
##   (put an iron_sword and a Rare or better bone_dagger, found on a floor, in the seller's stash)
## Each run registers two devices, and the server takes five an hour from one address; the service
## tests flush the local Redis, and its rate counters with it.

const WAIT_SECONDS: int = 120
const PRICE: int = 1200
const OPENING_BID: int = 100
const BUY_NOW: int = 900

var _seller: Dictionary = {}
var _buyer: Dictionary = {}
## A second account on the seller's install, which the market must refuse to trade with.
var _alt: Dictionary = {}


func _ready() -> void:
	_run()


func _run() -> void:
	_seller = await _register()
	_buyer = await _register()
	if not _seller.is_empty():
		_alt = await _register(_seller["install"])
	if _seller.is_empty() or _buyer.is_empty() or _alt.is_empty():
		_fail("could not register three devices")
		return
	print("SELLER=%s" % _seller["account"])
	print("BUYER=%s" % _buyer["account"])
	var failure: String = await _wait_for_setup()
	if failure.is_empty():
		failure = await _trade()
	if not failure.is_empty():
		_fail(failure)
		return
	print("MARKET SMOKE PASS")
	get_tree().quit(0)


## Registers a player on an install of their own: two players on one install are one player's
## accounts to the server, which refuses a trade between them (decision 0044).
func _register(install: String = "") -> Dictionary:
	if install.is_empty():
		install = Crypto.new().generate_random_bytes(16).hex_encode()
	GameApi.use_install_id(install)
	var answer: GameApi.Response = await GameApi.post(
		"/v1/auth/device", {"user_agent": "The Descent (market smoke)"}
	)
	if not answer.is_ok():
		return {}
	return {
		"token": str(answer.body.get("access_token", "")),
		"account": str(answer.body.get("account_id", "")),
		"install": install,
	}


## Acts as [param who] from now on, from their own install.
func _as(who: Dictionary) -> void:
	GameApi.use_install_id(who["install"])
	GameApi.set_session(who["token"], who["account"])


## What the account acted as holds, in whole tokens.
func _coin() -> int:
	return await RemoteEconomyProvider.new(GameApi).refresh()


func _find(definition: StringName) -> ItemInstance:
	for placement in Profile.data.stash.get_placements():
		if placement.item.definition.id == definition:
			return placement.item
	return null


## Waits until the seller has a sword and a dagger and the buyer has coin.
func _wait_for_setup() -> String:
	for second in WAIT_SECONDS:
		_as(_seller)
		await Online.pull_stash(Profile.data)
		var stocked: bool = _find(&"iron_sword") != null and _find(&"bone_dagger") != null
		_as(_buyer)
		var coin: int = await _coin()
		if stocked and coin > 0:
			print("ready: the seller has a sword and a dagger, the buyer %d coin" % coin)
			return ""
		await get_tree().create_timer(1.0).timeout
	return "the seller's items and the buyer's coin never arrived"


func _trade() -> String:
	_as(_seller)
	var seller_coin: int = await _coin()
	await Online.pull_stash(Profile.data)
	var listed: Array[MarketListing] = []
	var failure: String = await _list_sword(listed)
	if failure.is_empty():
		failure = await _list_dagger(listed)
	if failure.is_empty():
		_as(_buyer)
		failure = await _browse(listed)
	if failure.is_empty():
		failure = await _buy(listed)
	if failure.is_empty():
		failure = await _reroll()
	if failure.is_empty():
		failure = await _check_prices()
	if failure.is_empty():
		failure = await _bid(listed)
	if failure.is_empty():
		_as(_alt)
		failure = await _check_related(listed)
	if failure.is_empty():
		_as(_seller)
		failure = await _read_the_sellers_page(listed, seller_coin)
	return failure


## Lists the sword at a price, into [param listed].
func _list_sword(listed: Array[MarketListing]) -> String:
	var form: MarketSellForm = MarketSellForm.new()
	form.item = _find(&"iron_sword")
	form.price = PRICE
	var fixed: Dictionary = await MarketApi.list_item(form)
	if not fixed["ok"]:
		return "listing at a price was refused: %s" % fixed["words"]
	var sword: MarketListing = fixed["listing"]
	print("listed %s: %s" % [sword.item.get_display_name(), sword.standing(_now())])
	if not sword.mine or sword.price != PRICE or sword.is_auction() or not sword.is_open():
		return "the fixed listing came back wrong"
	if str(sword.origin.get("kind", "")) != "found":
		return "the listing's history did not say the sword was found"
	listed.append(sword)
	return ""


## Lists the dagger at auction, with a buy-now price, into [param listed].
func _list_dagger(listed: Array[MarketListing]) -> String:
	var form: MarketSellForm = MarketSellForm.new()
	form.item = _find(&"bone_dagger")
	form.auction = true
	form.start_bid = OPENING_BID
	form.buy_now = BUY_NOW
	form.hours = 24
	var auction: Dictionary = await MarketApi.list_item(form)
	if not auction["ok"]:
		return "listing at auction was refused: %s" % auction["words"]
	var dagger: MarketListing = auction["listing"]
	if not dagger.is_auction() or dagger.start_bid != OPENING_BID or dagger.price != BUY_NOW:
		return "the auction came back wrong"
	if dagger.least_bid != OPENING_BID or dagger.seconds_left(_now()) > 24 * 3600:
		return "the auction's least bid or its end came back wrong"
	listed.append(dagger)
	return ""


## Finds both listings as the buyer, by every filter. The local database may hold other players'
## listings, so it looks for these two rather than counting.
func _browse(listed: Array[MarketListing]) -> String:
	var sword: String = listed[0].id
	var dagger: String = listed[1].id
	var found: Array[MarketListing] = await MarketApi.browse({"sort": "newest"})
	print("the buyer sees %d listings" % found.size())
	if not _holds(found, [sword, dagger], []) or found.any(_is_mine):
		return "the buyer did not see both listings, or saw one marked as theirs"
	found = await MarketApi.browse(MarketFilters.new().to_query())
	if not _holds(found, [sword, dagger], []):
		return "the default filters did not find both listings"
	found = await MarketApi.browse({"format": "auction", "kind": "weapon", "rarity_min": 3})
	if not _holds(found, [dagger], [sword]):
		return "filtering by auction, kind and rarity found the wrong listings"
	found = await MarketApi.browse({"q": "iron sword"})
	if not _holds(found, [sword], [dagger]):
		return "searching for the sword by name found the wrong listings"
	var told: MarketListing = await MarketApi.detail(sword)
	if told == null or told.events.is_empty():
		return "the sword's history was not told"
	print("its history: %s" % ", ".join(told.history_lines(null, _now())))
	return ""


## Buys the sword, and asks again to be told it has closed.
func _buy(listed: Array[MarketListing]) -> String:
	var coin_before: int = await _coin()
	var bought: Dictionary = await MarketApi.buy(listed[0])
	if not bought["ok"]:
		return "buying was refused: %s" % bought["words"]
	var coin_after: int = await _coin()
	var paid: int = coin_before - coin_after
	await Online.pull_stash(Profile.data)
	var sword: ItemInstance = _find(&"iron_sword")
	print("bought the sword for %d; it is in the stash: %s" % [paid, sword != null])
	if paid != PRICE or sword == null or sword.item_id != listed[0].item.item_id:
		return "the buyer paid %d, or the sword did not arrive" % paid
	var again: Dictionary = await MarketApi.buy(listed[0])
	print("buying it again: %s" % again["words"])
	if again["ok"] or again["words"] != MarketListing.REFUSALS["not_open"]:
		return "buying a sold listing again was not refused in words"
	return ""


## Re-rolls the bought sword as the camp's bench does (decision 0045): charged the price the bench
## shows, the sword in hand takes what the server drew, the stash says the same, and the same
## request sent again is the same re-roll rather than a second one.
func _reroll() -> String:
	await Online.pull_stash(Profile.data)
	var sword: ItemInstance = _find(&"iron_sword")
	if sword == null:
		return "the bought sword was not there to re-roll"
	var economy: RemoteEconomyProvider = RemoteEconomyProvider.new(GameApi)
	var coin_before: int = await economy.refresh()
	var price: int = Reroll.price(sword)
	var key: String = GameApi.new_key()
	economy.target_item_id = sword.item_id
	var paid: EconomyResult = await economy.spend(price, &"reroll", key).settled()
	var answered: Variant = economy.last_answer.get("item", null)
	if not paid.is_ok() or not answered is Dictionary:
		return "the re-roll was refused (%s) or said nothing of what it drew" % paid.describe()
	Reroll.take(sword, Online.item_from_server(answered as Dictionary, Profile.get_catalogue()))
	var charged: int = coin_before - await economy.refresh()
	print(
		(
			"re-rolled the sword for %d, the bench said %d: quality %d%%, %d affixes"
			% [charged, price, roundi(sword.quality * 100.0), sword.affixes.size()]
		)
	)
	if charged != price or sword.reroll_count != 1:
		return "the re-roll charged %d where the bench said %d" % [charged, price]
	var again: EconomyResult = await economy.spend(price, &"reroll", key).settled()
	if not again.was_duplicate() or coin_before - await economy.refresh() != price:
		return "the same re-roll sent twice was charged twice"
	await Online.pull_stash(Profile.data)
	var stored: ItemInstance = _find(&"iron_sword")
	if (
		stored == null
		or not is_equal_approx(stored.quality, sword.quality)
		or stored.affixes != sword.affixes
		or stored.reroll_count != 1
	):
		return "the stash does not hold the sword the bench took"
	return ""


## Bids the opening bid on the dagger, then too little, and reads the buyer's own page.
func _bid(listed: Array[MarketListing]) -> String:
	var bid: Dictionary = await MarketApi.bid(listed[1], OPENING_BID)
	if not bid["ok"]:
		return "the bid was refused: %s" % bid["words"]
	var dagger: MarketListing = bid["listing"]
	if not dagger.winning or dagger.high_bid != OPENING_BID or dagger.least_bid != 105:
		return "the bid came back wrong"
	var low: Dictionary = await MarketApi.bid(dagger, 101)
	print("bidding 101 after 100: %s" % low["words"])
	if low["ok"] or low["words"] != MarketListing.REFUSALS["bid_too_low"]:
		return "a bid below the least was not refused in words"
	var mine: Dictionary = await MarketApi.mine()
	var bidding: Array = mine.get("bidding", [])
	if bidding.size() != 1:
		return "the buyer's own page showed %d bids" % bidding.size()
	var own: MarketListing = bidding[0] as MarketListing
	print("the buyer's page: %s, bid %d" % [own.standing(_now()), own.my_bid])
	if own.my_bid != OPENING_BID or not own.winning:
		return "the buyer's own page did not show their winning bid"
	return ""


## The sword's sale is in its kind's price history, with nobody named.
func _check_prices() -> String:
	var prices: MarketPrices = await MarketApi.prices(&"iron_sword", 3)
	if prices == null or prices.is_empty():
		return "the sword's sale is not in its price history"
	print("price history: %s, %s" % [prices.summary(), prices.range_text()])
	if int(prices.recent[0]["price"]) != PRICE:
		return "the latest sale in the price history is %d" % int(prices.recent[0]["price"])
	return ""


## The seller's other account, on the same install, may neither buy nor bid on the dagger.
func _check_related(listed: Array[MarketListing]) -> String:
	var bought: Dictionary = await MarketApi.buy(listed[1])
	print("the seller's other account buying the dagger: %s" % bought["words"])
	if bought["ok"] or bought["words"] != MarketListing.REFUSALS["related_account"]:
		return "a purchase between accounts on one install was not refused"
	var bid: Dictionary = await MarketApi.bid(listed[1], 200)
	if bid["ok"] or bid["words"] != MarketListing.REFUSALS["related_account"]:
		return "a bid between accounts on one install was not refused"
	return ""


func _read_the_sellers_page(listed: Array[MarketListing], coin_before: int) -> String:
	var mine: Dictionary = await MarketApi.mine()
	var selling: Array = mine.get("selling", [])
	var standings: PackedStringArray = PackedStringArray()
	for listing: Variant in selling:
		standings.append((listing as MarketListing).standing(_now()))
	print("the seller's page: %s" % ", ".join(standings))
	if selling.size() != 2:
		return "the seller's page showed %d listings" % selling.size()
	var bid_on: bool = false
	for standing in standings:
		bid_on = bid_on or standing.begins_with("bid 100, ")
	if not standings.has("sold for 1,200") or not bid_on:
		return "the seller's page did not say the sword sold and the dagger has a bid"
	var withdrawn: Dictionary = await MarketApi.withdraw(listed[1])
	print("taking down the dagger: %s" % withdrawn["words"])
	if withdrawn["ok"] or withdrawn["words"] != MarketListing.REFUSALS["has_bids"]:
		return "taking down an auction with a bid was not refused in words"
	var coin_after: int = await _coin()
	var earned: int = coin_after - coin_before
	print("the seller was paid %d" % earned)
	if earned != PRICE * 95 / 100:
		return "the seller was paid %d, not %d" % [earned, PRICE * 95 / 100]
	return ""


## Whether [param found] holds every listing in [param wanted] and none in [param unwanted].
static func _holds(found: Array[MarketListing], wanted: Array, unwanted: Array) -> bool:
	var ids: Array = found.map(func(listing: MarketListing) -> String: return listing.id)
	return (
		wanted.all(func(id: String) -> bool: return ids.has(id))
		and not unwanted.any(func(id: String) -> bool: return ids.has(id))
	)


static func _is_mine(listing: MarketListing) -> bool:
	return listing.mine


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


func _fail(why: String) -> void:
	print("MARKET SMOKE FAIL: %s" % why)
	get_tree().quit(1)
