class_name RemoteEconomyProvider
extends EconomyProvider
## The economy, as the authoritative server sees it.
##
## The other half of the seam [EconomyProvider] exists for. Nothing about the
## screens or the sinks changed to make this work: they ask the same questions
## and await the same [EconomyRequest].
##
## [b]The client decides nothing here.[/b] It does not know what a repair costs,
## does not subtract anything, and does not write a ledger entry. It names an
## item and an act, and is told what happened. Prices are computed on the server
## from the item's own row, because a sink that prices from client-supplied
## values is a sink that prices whatever the client likes.
##
## [b]The balance is a cache.[/b] [method get_balance] returns the last figure
## the server sent, refreshed by [method refresh] and whenever a spend comes
## back. Drawing a screen must not block on HTTP, and [signal balance_changed]
## already existed for exactly this. It can therefore be briefly stale, which is
## a display problem and never a correctness one: the server refuses a purchase
## the player cannot afford regardless of what the client last drew.

## The sink each reason maps to, and therefore which endpoint it is.
##
## The client says which act it is performing and never what it is worth. An id
## missing from here is a spend the server has no sink for, which is refused
## rather than guessed at.
const SINKS: Dictionary = {
	&"repair": "repair",
	&"insurance": "insure",
	&"light_upgrade": "upgrade-light",
	&"surgery": "install-organ",
	&"organ_removal": "remove-organ",
	&"reroll": "reroll",
	&"bind": "bind",
	&"dye": "dye",
}

## Decimal places the token has. Matches the asset row the service reads.
##
## The wire carries a decimal string of base units, never a JSON number: a
## billion tokens with eighteen decimals is past what a double represents
## exactly, and a balance that is approximately right is a balance that is wrong.
const DECIMALS: int = 18

## The item the next spend applies to.
##
## Set by the caller immediately before spending. Awkward, and deliberately so:
## the interface was written for a currency-only economy where a spend needed no
## subject, and the alternative was changing every signature for the one provider
## that needs it. Named rather than hidden, because a value set on one line and
## read on the next is the kind of thing that rots quietly.
var target_item_id: String = ""

## Anything else the act needs beyond the item, sent as the body: which dye, for a dye. Never a
## price or a value. Set immediately before the spend, like [member target_item_id].
var target_detail: Dictionary = {}

## What the server said of the last spend it took, or empty when it refused or was not reached.
## A re-roll's answer carries the item as the server drew it, which only the server can know.
var last_answer: Dictionary = {}

## Whole tokens the server last said this account holds.
var _balance: int = 0

var _api: Node = null


## [param api] is the [GameApi] autoload, passed in rather than reached for, so
## a test can hand over one that is switched off.
func _init(api: Node) -> void:
	_api = api


func get_balance() -> int:
	return _balance


## Asks the server what the balance is now.
##
## Called when a screen opens rather than while it draws. Returns the balance so
## a caller that genuinely needs to wait can, and emits so everything else does
## not have to.
func refresh() -> int:
	if _api == null:
		return _balance

	var response: GameApi.Response = await _api.get_json("/v1/economy/balance")
	if not response.is_ok():
		return _balance

	_set_balance(_whole_tokens(str(response.body.get("balance", "0"))))
	return _balance


## Performs one paid act on one item.
##
## [param key] is the caller's idempotency key. It is sent as given: the server
## scopes it to the account, so it can only ever collide with this player's own
## earlier requests, which is exactly what idempotency is for.
##
## [param amount] is ignored, deliberately, and the parameter is kept because it
## is part of the interface every other provider implements. A price the client
## sent would be a price the client chose.
func spend(_amount: int, reason_id: StringName, key: String) -> EconomyRequest:
	var request: EconomyRequest = EconomyRequest.new()
	_spend_on_server(request, reason_id, key)
	return request


## The server has no "pay the player" endpoint, and that is the design.
##
## Decision 0013 removed the extraction faucet: with a hard-capped supply that
## nobody mints, currency reaches a player through a contract, a bounty or
## another player — never through the client asking for it. A refund on a failed
## act is handled by the act itself never having charged.
func credit(_amount: int, _reason_id: StringName, _key: String) -> EconomyRequest:
	Log.error("Economy", "the server does not pay out; see decision 0013")
	return EconomyRequest.answered(EconomyResult.new(EconomyResult.Reason.REFUSED, _balance))


func _spend_on_server(request: EconomyRequest, reason_id: StringName, key: String) -> void:
	if _api == null or not _api.is_signed_in():
		request.complete(EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, _balance))
		return

	var sink: String = str(SINKS.get(reason_id, ""))
	if sink.is_empty() or target_item_id.is_empty():
		Log.error("Economy", "no server sink for %s" % reason_id)
		request.complete(EconomyResult.new(EconomyResult.Reason.REFUSED, _balance))
		return

	var path: String = "/v1/items/%s/%s" % [target_item_id, sink]
	last_answer = {}
	var response: GameApi.Response = await _api.post(path, target_detail, key)
	if response.is_ok():
		last_answer = response.body
	request.complete(_read(response))


## Turns one answer into an [EconomyResult].
##
## The codes are the server's own refusal names. Anything unrecognised becomes
## REFUSED rather than OK: a failure nobody has written a case for is still a
## failure, and defaulting the other way would let an unknown answer read as a
## successful purchase.
func _read(response: GameApi.Response) -> EconomyResult:
	if response.was_unreachable():
		return EconomyResult.new(EconomyResult.Reason.UNAVAILABLE, _balance)

	if response.is_ok():
		var body: Dictionary = response.body
		if body.has("balance"):
			_set_balance(_whole_tokens(str(body["balance"])))
		var duplicate: bool = bool(body.get("wasDuplicate", false))
		var outcome: int = (
			EconomyResult.Reason.ALREADY_APPLIED if duplicate else EconomyResult.Reason.OK
		)
		return EconomyResult.new(outcome, _balance, str(body.get("charged", "")))

	match response.error_code():
		"insufficient_funds":
			return EconomyResult.new(EconomyResult.Reason.INSUFFICIENT_FUNDS, _balance)
		"not_found", "not_yours":
			return EconomyResult.new(EconomyResult.Reason.REFUSED, _balance)
		_:
			return EconomyResult.new(EconomyResult.Reason.REFUSED, _balance)


func _set_balance(value: int) -> void:
	if value == _balance:
		return
	_balance = value
	balance_changed.emit(_balance)


## Base units to whole tokens.
##
## The interface deals in whole tokens, so the fraction is dropped for display
## and nothing here ever does arithmetic on it. Parsed by string length rather
## than by dividing, because the number it is dividing does not fit in an int.
func _whole_tokens(base_units: String) -> int:
	var digits: String = base_units.strip_edges()
	if digits.is_empty() or not digits.is_valid_int():
		return _balance
	if digits.length() <= DECIMALS:
		return 0
	return int(digits.substr(0, digits.length() - DECIMALS))
