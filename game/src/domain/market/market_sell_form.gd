class_name MarketSellForm
extends RefCounted
## What a seller means to put up at the Night Market, before the server is asked: the item, a
## fixed price or an auction, the prices, and how long it lasts. Decision 0043.
##
## It says what is wrong with the terms and what a sale would pay, so a seller asks for something
## the server will take. The server checks every term again, and it alone charges the fee.

## The prices a seller sets: a fixed listing's price, an auction's opening bid, and its buy-now.
enum Field { PRICE, START_BID, BUY_NOW }

## The prices the server takes, in whole tokens.
const LEAST_PRICE: int = 1
const MOST_PRICE: int = 10_000_000
## What a price starts at, before a seller sets one.
const FIRST_PRICE: int = 100

var item: ItemInstance = null
var auction: bool = false
var price: int = FIRST_PRICE
var start_bid: int = FIRST_PRICE
## An auction's buy-now price; nought for none.
var buy_now: int = 0
var hours: int = MarketListing.DURATIONS[1]


static func is_price(value: int) -> bool:
	return value >= LEAST_PRICE and value <= MOST_PRICE


## What is wrong with the terms, in words, or nothing when the server should take them.
func refusal() -> String:
	var problem: String = ""
	if item == null:
		problem = "Choose something from the stash to sell."
	elif item.bound:
		problem = MarketListing.REFUSALS["bound"]
	elif item.is_kit():
		problem = MarketListing.REFUSALS["kit"]
	elif not is_price(start_bid if auction else price):
		problem = "A price is from 1 to 10,000,000."
	elif auction and buy_now != 0 and (not is_price(buy_now) or buy_now <= start_bid):
		problem = "Buy now must be more than the opening bid, or none."
	elif not MarketListing.DURATIONS.has(hours):
		problem = MarketListing.REFUSALS["bad_duration"]
	return problem


## What the server is asked for.
func to_payload() -> Dictionary:
	var payload: Dictionary = {
		"item": "" if item == null else item.item_id,
		"format": "auction" if auction else "fixed",
		"hours": hours,
	}
	if auction:
		payload["start_bid"] = start_bid
		if buy_now > 0:
			payload["buy_now"] = buy_now
	else:
		payload["price"] = price
	return payload


## What a sale would pay the seller, in words, and where the rest goes.
func proceeds_words() -> String:
	var fee: String = "%d%%" % (MarketListing.FEE_BASIS_POINTS / 100)
	if auction:
		return (
			(
				"Sold at the opening bid, it pays you %s. The market keeps %s: half burnt, half"
				% [MarketListing.proceeds_text(start_bid), fee]
			)
			+ " to the treasury."
		)
	return (
		"Sold, it pays you %s. The market keeps %s: half burnt, half to the treasury."
		% [MarketListing.proceeds_text(price), fee]
	)


func value_of(field: Field) -> int:
	match field:
		Field.START_BID:
			return start_bid
		Field.BUY_NOW:
			return buy_now
	return price


## Sets [param field] to [param value], held to what the server could take. Buy-now may be nought,
## for none; while a price is typed it may be nought on its way to more.
func set_value(field: Field, value: int) -> void:
	var held: int = clampi(value, 0, MOST_PRICE)
	match field:
		Field.START_BID:
			start_bid = held
		Field.BUY_NOW:
			buy_now = held
		_:
			price = held


## Moves [param field] one step up or down. Buy-now steps up from none to a step above the
## opening bid, and down to none from there.
func step(field: Field, up: bool) -> void:
	var value: int = value_of(field)
	if field == Field.BUY_NOW:
		var least: int = MarketListing.step_up(maxi(start_bid, LEAST_PRICE))
		if up:
			set_value(field, least if value < least else MarketListing.step_up(value))
		else:
			set_value(field, 0 if value <= least else MarketListing.step_down(value))
		return
	var moved: int = MarketListing.step_up(value) if up else MarketListing.step_down(value)
	set_value(field, maxi(LEAST_PRICE, moved))


## Types [param digit] into [param field]: the first digit typed after choosing the field
## replaces it, and the rest go on the end, until it would be too much.
func type_digit(field: Field, digit: int, first: bool) -> void:
	var value: int = digit if first else value_of(field) * 10 + digit
	if value <= MOST_PRICE:
		set_value(field, value)


## Takes the last digit off [param field].
func erase_digit(field: Field) -> void:
	set_value(field, value_of(field) / 10)
