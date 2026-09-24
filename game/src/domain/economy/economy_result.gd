class_name EconomyResult
extends RefCounted
## What happened to a request to move currency.
##
## Returned as data rather than thrown or asserted, because refusing is a normal
## outcome. Not being able to afford a lantern is an answer, not a fault.

## Appended to rather than reordered: the numbers are written into save files
## and read back, so an existing value never changes meaning.
##
## [b]UNAVAILABLE[/b] and [b]REFUSED[/b] arrived with the authoritative server
## and are the two answers a local provider can never give. They are kept apart
## because they need different words: one is "try again in a moment" and the
## other is "that is not allowed", and telling a player the wrong one sends them
## to do the wrong thing.
enum Reason {
	OK,
	INSUFFICIENT_FUNDS,
	INVALID_AMOUNT,
	ALREADY_APPLIED,
	NO_PROVIDER,
	UNAVAILABLE,
	REFUSED,
}

## Names matching [enum Reason], for logs and for the interface.
const REASONS: Array[String] = [
	"ok",
	"not enough currency",
	"invalid amount",
	"already applied",
	"no economy available",
	"could not reach the vault",
	"refused",
]

var reason: int = Reason.OK

## Balance after the request, whether or not it changed anything.
var balance: int = 0

## The ledger entry this settled, empty when nothing was written down.
##
## Set on a duplicate too, and to the same value: asking twice is answered with
## what happened the first time rather than with silence, which is what makes a
## retry safe to send.
var transaction_id: String = ""


func _init(outcome: int = Reason.OK, new_balance: int = 0, transaction: String = "") -> void:
	reason = outcome
	balance = new_balance
	transaction_id = transaction


func is_ok() -> bool:
	return reason == Reason.OK


## Whether the request was refused because it had already been applied.
##
## Distinct from a failure: the caller asked twice and got the same answer, which
## is what an idempotency key is for.
func was_duplicate() -> bool:
	return reason == Reason.ALREADY_APPLIED


## Whether the request failed for a reason that might not fail next time.
##
## Worth asking separately, because it is the one failure where offering to try
## again is the right thing to do. Every other refusal means the player has to
## change something first.
func can_retry() -> bool:
	return reason == Reason.UNAVAILABLE


func describe() -> String:
	return REASONS[reason] if reason < REASONS.size() else "unknown"
