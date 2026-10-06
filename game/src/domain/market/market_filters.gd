class_name MarketFilters
extends RefCounted
## What the Night Market is asked to show: a kind of thing, a way of selling, the least rarity,
## an order, words to find in a name, and a page of what matches. Decision 0043.
##
## Each choice goes round its list one step at a time, as the market's chips are clicked, and
## any change but the page goes back to the first page.

enum Filter { KIND, FORMAT, RARITY, SORT }

## The kinds the server files listings under, with nothing for any kind.
const KINDS: Array[String] = [
	"",
	"weapon",
	"shield",
	"armour",
	"light",
	"organ",
	"relic",
	"recipe_book",
	"recipe_page",
	"trophy",
	"draught",
]
const KIND_NAMES: Array[String] = [
	"all kinds",
	"weapons",
	"shields",
	"armour",
	"lights",
	"organs",
	"relics",
	"books",
	"pages",
	"trophies",
	"draughts",
]
const FORMATS: Array[String] = ["", "fixed", "auction"]
const FORMAT_NAMES: Array[String] = ["any sale", "fixed", "auctions"]
## The least rarity, with a negative for any.
const RARITIES: Array[int] = [
	-1,
	ItemRarity.Tier.UNCOMMON,
	ItemRarity.Tier.RARE,
	ItemRarity.Tier.EPIC,
	ItemRarity.Tier.LEGENDARY,
	ItemRarity.Tier.MYTHIC,
]
const SORTS: Array[String] = ["ending", "newest", "price_low", "price_high"]
const SORT_NAMES: Array[String] = ["ending", "newest", "cheapest", "dearest"]

## How many listings one page holds. The server gives no more than fifty at once.
const PAGE: int = 40
## The furthest page, where the server stops counting.
const LAST_PAGE: int = 1000 / PAGE
## The longest search, in letters; the server takes up to sixty-four.
const MOST_SEARCH: int = 24

var kind: int = 0
var format: int = 0
var rarity: int = 0
var sort: int = 0
var search: String = ""
var page: int = 0


## Moves [param which] [param by] steps round its list, and back to the first page.
func cycle(which: Filter, by: int) -> void:
	match which:
		Filter.KIND:
			kind = wrapi(kind + by, 0, KINDS.size())
		Filter.FORMAT:
			format = wrapi(format + by, 0, FORMATS.size())
		Filter.RARITY:
			rarity = wrapi(rarity + by, 0, RARITIES.size())
		Filter.SORT:
			sort = wrapi(sort + by, 0, SORTS.size())
	page = 0


## What [param which] is set to, in words.
func label_of(which: Filter) -> String:
	match which:
		Filter.KIND:
			return KIND_NAMES[kind]
		Filter.FORMAT:
			return FORMAT_NAMES[format]
		Filter.RARITY:
			return "any rarity" if rarity == 0 else ItemRarity.to_name(RARITIES[rarity]) + "+"
	return SORT_NAMES[sort]


## Moves [param by] pages on, never before the first or past the last. Whether it moved.
func turn_page(by: int) -> bool:
	var turned: int = clampi(page + by, 0, LAST_PAGE)
	var moved: bool = turned != page
	page = turned
	return moved


## Adds [param letter] to the search, if it is one a name can hold and there is room. Whether it
## was taken.
func type_letter(letter: String) -> bool:
	if letter.length() != 1 or search.length() >= MOST_SEARCH:
		return false
	var code: int = letter.unicode_at(0)
	var fits: bool = (
		(code >= 0x61 and code <= 0x7a)
		or (code >= 0x41 and code <= 0x5a)
		or (code >= 0x30 and code <= 0x39)
		or letter in [" ", "'", "-"]
	)
	if fits:
		search += letter
		page = 0
	return fits


## Takes the last letter off the search.
func erase_letter() -> void:
	search = search.left(maxi(0, search.length() - 1))
	page = 0


## What the server is asked for, by the names [method MarketApi.browse] sends.
func to_query() -> Dictionary:
	var query: Dictionary = {"sort": SORTS[sort], "limit": PAGE, "offset": page * PAGE}
	if kind > 0:
		query["kind"] = KINDS[kind]
	if format > 0:
		query["format"] = FORMATS[format]
	if rarity > 0:
		query["rarity_min"] = RARITIES[rarity]
	if search.strip_edges() != "":
		query["q"] = search.strip_edges()
	return query
