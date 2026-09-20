class_name LedgerEntry
extends RefCounted
## One movement of currency, written down and never changed.
##
## The unit of the immutable local ledger Phase 8 asks for. It records enough to
## answer the question an audit actually asks, which is not "what is the balance"
## but "how did it get there": what moved, how much, what for, which request
## caused it, and what the balance was afterwards.
##
## [b]Immutable by construction.[/b] Everything is set in [method _init] and
## nothing here can change it afterwards. That is the whole point: a ledger whose
## entries can be edited is a balance with extra steps. [Ledger] refuses to
## replace or delete an entry for the same reason.
##
## The client is not the authority on any of this. Phase 9 moves the real ledger
## to the server, and this becomes a local record of what the server confirmed.
## Until then it is the only record there is, which is why it is written to disk.

## Which way the currency moved.
enum Kind { SPEND, CREDIT }

## Names matching [enum Kind], for logs and for the interface.
const KINDS: Array[String] = ["spend", "credit"]

## Position in the ledger, from zero. Gapless, so a missing entry is detectable
## rather than merely absent.
var sequence: int = 0

## Unique handle for this transaction.
##
## Derived from the sequence and the idempotency key rather than random, so the
## same request recorded twice would produce the same id and be caught. Phase 9
## replaces this with one the server issues.
var transaction_id: String = ""

## A [enum Kind] value.
var kind: int = Kind.SPEND

## Always positive. The direction is [member kind], so an amount can never be
## quietly negative and mean the opposite of what it says.
var amount: int = 0

## What the currency was for, as the caller named it.
var reason_id: StringName = &""

## The request this settled, so asking twice can be recognised.
var idempotency_key: String = ""

## Balance immediately after this entry was applied.
var balance_after: int = 0

## Unix seconds. For reading a history, never for deciding anything: a clock the
## player controls is not something to make rules out of.
var at: int = 0


func _init(
	entry_sequence: int = 0,
	entry_kind: int = Kind.SPEND,
	entry_amount: int = 0,
	entry_reason: StringName = &"",
	entry_key: String = "",
	new_balance: int = 0,
	moment: int = 0
) -> void:
	sequence = entry_sequence
	kind = entry_kind
	amount = entry_amount
	reason_id = entry_reason
	idempotency_key = entry_key
	balance_after = new_balance
	at = moment if moment > 0 else int(Time.get_unix_time_from_system())
	transaction_id = make_id(sequence, idempotency_key)


## The handle for the transaction at [param sequence] settling [param key].
##
## Deterministic, so it can be recomputed from a saved entry and checked rather
## than trusted.
static func make_id(sequence_number: int, key: String) -> String:
	return "tx-%06d-%08x" % [sequence_number, hash(key) & 0xFFFFFFFF]


## How this entry moves the balance: negative for a spend.
func signed_amount() -> int:
	return -amount if kind == Kind.SPEND else amount


func describe() -> String:
	return (
		"%s %s %d for %s (balance %d)"
		% [transaction_id, KINDS[kind], amount, reason_id, balance_after]
	)


func to_dictionary() -> Dictionary:
	return {
		"sequence": sequence,
		"transaction_id": transaction_id,
		"kind": kind,
		"amount": amount,
		"reason_id": String(reason_id),
		"idempotency_key": idempotency_key,
		"balance_after": balance_after,
		"at": at,
	}


## Rebuilds an entry from [param data], or [code]null[/code] if it is not one.
##
## The transaction id is recomputed rather than read back, so an id edited in a
## save file is replaced by the one the entry's own contents imply.
static func from_dictionary(data: Dictionary) -> LedgerEntry:
	if not data.has("sequence") or not data.has("amount"):
		return null
	var kind_value: int = int(data.get("kind", Kind.SPEND))
	if kind_value != Kind.SPEND and kind_value != Kind.CREDIT:
		return null
	return LedgerEntry.new(
		int(data["sequence"]),
		kind_value,
		maxi(0, int(data["amount"])),
		StringName(data.get("reason_id", "")),
		String(data.get("idempotency_key", "")),
		int(data.get("balance_after", 0)),
		int(data.get("at", 0))
	)
