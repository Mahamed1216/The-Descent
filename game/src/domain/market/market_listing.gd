class_name MarketListing
extends RefCounted
## One listing at the Night Market, as the server tells it: what is for sale, how and for how
## much, until when, and what has happened to the item. Decision 0043.
##
## The server decides every listing, sale and bid; this only reads its answers and says them in
## words. Nothing here names another player, because the server never says who they are.

enum Format { FIXED, AUCTION }

## What a sale pays the market, in hundredths of a percent of its price: the server's own rule,
## used only to show a seller what a sale would bring. The server is what charges it.
const FEE_BASIS_POINTS: int = 500

## How long a listing may last, in hours: the server's own choices.
const DURATIONS: Array[int] = [24, 48, 72]

## How many listings one player may have open at once: the server's own limit.
const MOST_OPEN_LISTINGS: int = 20

## What each of the market's refusals means, in the words a player is told.
const REFUSALS: Dictionary = {
	"not_found": "That is no longer there.",
	"not_in_stash": "Only what is in the stash can be listed.",
	"bound": "A bound item never leaves its owner.",
	"kit": "A character's first kit is theirs alone, and is never sold.",
	"installed": "Take the organ out before selling it.",
	"store_goods": "What the quartermaster sold is not sold on.",
	"related_account": "Accounts sharing a machine or a network cannot trade with each other.",
	"already_listed": "That is already on the market.",
	"bad_price": "A price is 1 to 10,000,000, and buy-now above the opening bid.",
	"bad_duration": "A listing lasts one, two or three days.",
	"too_many_listings": "You have as many listings as the market allows.",
	"own_listing": "That is your own listing.",
	"not_open": "That listing has closed.",
	"not_auction": "That is not an auction.",
	"no_buy_now": "That auction has no buy-now price.",
	"bid_too_low": "Bid higher: the next bid must beat the last.",
	"use_buy_now": "That much buys it outright: buy it now instead.",
	"too_poor": "Not enough coin.",
	"has_bids": "Someone has bid: the auction must run its course.",
	"not_yours": "That is not yours.",
	"no_room": "Make room in the stash first.",
	"still_listed": "That is still on the market.",
}

var id: String = ""
var format: Format = Format.FIXED
## "open", "sold", "expired" or "withdrawn".
var status: String = "open"
## A fixed listing's price, or an auction's buy-now price; nought for none.
var price: int = 0
var start_bid: int = 0
var high_bid: int = 0
var bids: int = 0
## The least the next bid may be, for an open auction.
var least_bid: int = 0
## When it ends, and when it closed, in Unix seconds; nought for not yet.
var ends_at: int = 0
var closed_at: int = 0
var sale_price: int = 0
## Whether the viewer is selling it, holds its highest bid, or bought it.
var mine: bool = false
var winning: bool = false
var bought: bool = false
## The viewer's highest bid on it, for the listings they bid on.
var my_bid: int = 0
var item: ItemInstance = null
## Where the item came from, and what has happened to it at the market. Only a listing asked for
## by itself carries them.
var origin: Dictionary = {}
var events: Array[Dictionary] = []
## What its kind of item has sold for lately; only a listing asked for by itself carries it.
var prices: MarketPrices = null


## A listing from the server's answer, with its item already made from the answer's item.
static func from_server(row: Dictionary, made: ItemInstance) -> MarketListing:
	var listing: MarketListing = MarketListing.new()
	listing.id = str(row.get("id", ""))
	listing.format = Format.AUCTION if str(row.get("format", "")) == "auction" else Format.FIXED
	listing.status = str(row.get("status", "open"))
	listing.price = int(row.get("price", 0))
	listing.start_bid = int(row.get("startBid", 0))
	listing.high_bid = int(row.get("highBid", 0))
	listing.bids = int(row.get("bids", 0))
	listing.least_bid = int(row.get("leastBid", 0))
	listing.ends_at = unix_of(str(row.get("endsAt", "")))
	listing.closed_at = unix_of(str(row.get("closedAt", "")))
	listing.sale_price = int(row.get("salePrice", 0))
	listing.mine = bool(row.get("mine", false))
	listing.winning = bool(row.get("winning", false))
	listing.bought = bool(row.get("bought", false))
	var bid: Variant = row.get("myBid", null)
	listing.my_bid = 0 if bid == null else int(bid)
	listing.item = made
	var sold: Variant = row.get("prices", null)
	if sold is Dictionary:
		listing.prices = MarketPrices.from_server(sold as Dictionary)
	var history: Variant = row.get("history", null)
	if history is Dictionary:
		listing.origin = (history as Dictionary).get("origin", {}) as Dictionary
		for event: Variant in (history as Dictionary).get("events", []):
			if event is Dictionary:
				listing.events.append(event as Dictionary)
	return listing


## Unix seconds from the server's ISO time, or nought for none.
static func unix_of(iso: String) -> int:
	if iso.length() < 19:
		return 0
	return int(Time.get_unix_time_from_datetime_string(iso.substr(0, 19)))


func is_auction() -> bool:
	return format == Format.AUCTION


func is_open() -> bool:
	return status == "open"


## What it costs now: a fixed listing's price, or an auction's highest bid or opening bid.
func asking() -> int:
	if not is_auction():
		return price
	return high_bid if bids > 0 else start_bid


## Whether the viewer can buy it outright: someone else's fixed listing, or their auction with a
## buy-now price.
func can_buy_now() -> bool:
	return is_open() and not mine and price > 0


## Whether the viewer can bid on it: someone else's open auction.
func can_bid() -> bool:
	return is_open() and not mine and is_auction()


## Whether the viewer can take it down: their own open listing nobody has bid on.
func can_withdraw() -> bool:
	return is_open() and mine and bids == 0


## Seconds left at [param now], never less than nought.
func seconds_left(now: int) -> int:
	return maxi(0, ends_at - now)


## Where it stands, for the viewer, at [param now].
func standing(now: int) -> String:
	var left: String = span_text(seconds_left(now))
	var words: String = "%s left" % left
	match status:
		"sold":
			if bought:
				words = "won" if is_auction() else "bought"
			else:
				words = "sold for %s" % amount_text(sale_price) if mine else "sold"
		"expired":
			words = "did not sell" if mine else "ended"
		"withdrawn":
			words = "taken down"
		_:
			if winning:
				words = "winning, %s left" % left
			elif my_bid > 0:
				words = "outbid, %s left" % left
			elif mine and bids > 0:
				words = "bid %s, %s left" % [amount_text(high_bid), left]
	return words


## The item's history in words: where it came from, then what has happened to it here.
func history_lines(library: RecipeLibrary, now: int) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var copy: String = ""
	if origin.has("serial"):
		copy = ", copy %d" % int(origin["serial"])
	match str(origin.get("kind", "")):
		"found":
			lines.append("Found on floor %d%s" % [int(origin.get("depth", 0)), copy])
		"crafted":
			lines.append("Made at the crucible from %s%s" % [_recipe_title(library), copy])
		"quartermaster":
			lines.append("Bought from the quartermaster")
		_:
			lines.append("Where it came from is not known")
	for event in events:
		var when: String = _ago(unix_of(str(event.get("at", ""))), now)
		var paid: String = amount_text(int(event.get("price", 0)))
		match str(event.get("kind", "")):
			"listed":
				lines.append("Listed at %s, %s" % [paid, when])
			"sold":
				lines.append("Sold for %s, %s" % [paid, when])
			"withdrawn":
				lines.append("Taken off the market, %s" % when)
			"expired":
				lines.append("Did not sell, %s" % when)
			"voided":
				lines.append("A sale called off, %s" % when)
	return lines


## How long [param seconds] is, as a short span: "2d 4h", "5h 12m", "12m".
static func span_text(seconds: int) -> String:
	if seconds <= 0:
		return "ended"
	if seconds < 60:
		return "<1m"
	var minutes: int = seconds / 60
	var hours: int = minutes / 60
	var days: int = hours / 24
	if days > 0:
		return "%dd %dh" % [days, hours % 24]
	if hours > 0:
		return "%dh %dm" % [hours, minutes % 60]
	return "%dm" % minutes


## A whole number of tokens, with its thousands marked: "12,500".
static func amount_text(amount: int) -> String:
	var digits: String = str(absi(amount))
	var marked: String = ""
	while digits.length() > 3:
		marked = "," + digits.right(3) + marked
		digits = digits.left(digits.length() - 3)
	return ("-" if amount < 0 else "") + digits + marked


## What a seller is paid for a sale at [param sold_for], the fee taken: whole tokens where it is
## whole, and to the hundredth where it is not. Worked in hundredths, as the server works in the
## token's least units, so it never rounds the way a float would.
static func proceeds_text(sold_for: int) -> String:
	var hundredths: int = sold_for * (10_000 - FEE_BASIS_POINTS) / 100
	var whole: String = amount_text(hundredths / 100)
	var rest: int = hundredths % 100
	if rest == 0:
		return whole
	return whole + "." + ("%02d" % rest).rstrip("0")


## How far one step moves a price of [param value]: a tenth of its leading digit's place, and
## never less than one, so 40 moves by 1, 400 by 10 and 4,000 by 100.
static func price_step(value: int) -> int:
	var step: int = 1
	var rest: int = value
	while rest >= 100:
		rest /= 10
		step *= 10
	return step


## [param value] one step up.
static func step_up(value: int) -> int:
	return value + price_step(value)


## [param value] one step down, by the step of the price below it, so 1,000 goes to 990.
static func step_down(value: int) -> int:
	return value - price_step(maxi(1, value - 1))


func _recipe_title(library: RecipeLibrary) -> String:
	var recipe_id: String = str(origin.get("recipe", ""))
	var recipe: RecipeDefinition = (
		null if library == null else library.find_recipe(StringName(recipe_id))
	)
	return recipe_id if recipe == null else recipe.title


static func _ago(at: int, now: int) -> String:
	if at <= 0:
		return "once"
	var seconds: int = maxi(0, now - at)
	if seconds < 3600:
		return "just now"
	if seconds < 86400:
		return "%dh ago" % (seconds / 3600)
	return "%dd ago" % (seconds / 86400)
