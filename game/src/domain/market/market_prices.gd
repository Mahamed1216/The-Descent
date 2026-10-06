class_name MarketPrices
extends RefCounted
## What one kind of item, one base at one rarity, has sold for at the Night Market lately: how many
## sold, their median, lowest and highest price, and the latest sales with when. Decision 0044.
##
## Read from the server's answer. It names nobody, because the server never says who bought or
## sold. The median rather than the average, as the server gives it, so one sale at a made-up
## price moves it little.

## Within this share of the median, a price is about the median.
const NEAR: float = 0.05

var definition: StringName = &""
var rarity: int = 0
## How far back it reaches, in days.
var days: int = 30
var sold: int = 0
var median: int = 0
var low: int = 0
var high: int = 0
## The latest sales, newest first: {"price", "at"}, with "at" in Unix seconds.
var recent: Array[Dictionary] = []


static func from_server(row: Dictionary) -> MarketPrices:
	var prices: MarketPrices = MarketPrices.new()
	prices.definition = StringName(str(row.get("definition", "")))
	prices.rarity = int(row.get("rarity", 0))
	prices.days = int(row.get("days", 30))
	prices.sold = int(row.get("sold", 0))
	prices.median = int(row.get("median", 0))
	prices.low = int(row.get("low", 0))
	prices.high = int(row.get("high", 0))
	for sale: Variant in row.get("recent", []):
		if sale is Dictionary:
			var entry: Dictionary = sale as Dictionary
			var at: int = MarketListing.unix_of(str(entry.get("at", "")))
			prices.recent.append({"price": int(entry.get("price", 0)), "at": at})
	return prices


func is_empty() -> bool:
	return sold == 0


## How many sold and their median: "12 sold, median 1,150", or "none sold".
func summary() -> String:
	if is_empty():
		return "none sold"
	return "%d sold, median %s" % [sold, MarketListing.amount_text(median)]


## The span they sold across: "900 to 1,400", or the one price when it never moved.
func range_text() -> String:
	if is_empty():
		return ""
	if low == high:
		return "all at %s" % MarketListing.amount_text(low)
	return "%s to %s" % [MarketListing.amount_text(low), MarketListing.amount_text(high)]


## The latest sales' prices, oldest first, as a chart reads them left to right.
func oldest_first() -> Array[int]:
	var prices: Array[int] = []
	for index in range(recent.size() - 1, -1, -1):
		prices.append(int(recent[index]["price"]))
	return prices


## How [param asking] compares with the median, short enough to sit beside it: "about the
## median", "12% below", "40% above" or "3x the median". Nothing when nothing sold.
func compare(asking: int) -> String:
	if is_empty() or median <= 0 or asking <= 0:
		return ""
	var ratio: float = float(asking) / float(median)
	if absf(ratio - 1.0) <= NEAR:
		return "about the median"
	if ratio >= 2.0:
		return "%sx the median" % ("%.1f" % ratio).rstrip("0").rstrip(".")
	var percent: int = roundi(absf(ratio - 1.0) * 100.0)
	return "%d%% %s" % [percent, "below" if ratio < 1.0 else "above"]
