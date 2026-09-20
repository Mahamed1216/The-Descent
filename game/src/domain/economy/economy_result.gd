class_name EconomyResult
extends RefCounted
## What happened to a request to move currency.
##
## Returned as data rather than thrown or asserted, because refusing is a normal
## outcome. Not being able to afford a lantern is an answer, not a fault.

enum Reason { OK, INSUFFICIENT_FUNDS, INVALID_AMOUNT, ALREADY_APPLIED, NO_PROVIDER }

## Names matching [enum Reason], for logs and for the interface.
const REASONS: Array[String] = [
	"ok",
	"not enough currency",
	"invalid amount",
	"already applied",
	"no economy available",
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


func describe() -> String:
	return REASONS[reason] if reason < REASONS.size() else "unknown"
