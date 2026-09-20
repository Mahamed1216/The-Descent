class_name Ledger
extends RefCounted
## Every movement of currency, in the order it happened.
##
## Append only. There is deliberately no method here that edits or removes an
## entry, because a ledger you can rewrite is a balance with extra steps and
## proves nothing. The only way in is [method append], and it refuses anything
## that would break the two properties worth having:
##
## 1. **Gapless.** Entries are numbered from zero with no holes, so a missing
##    one is detectable rather than merely absent.
## 2. **Idempotent.** An idempotency key appears at most once, so asking twice
##    settles once. That is what makes a double click, a retried request and a
##    replayed message all safe.
##
## Together those give [method audit]: the signed entries must add up to the
## balance. If they ever do not, currency moved without being written down, and
## that is the bug this whole class exists to make impossible to hide.
##
## [b]This is a local mock, not money.[/b] No token, no chain, no network. The
## authoritative ledger is Phase 9's and lives on the server; this one is what
## lets the vertical slice be played and tested without either.

## Refused reasons, so a rejected append says why rather than returning null.
enum Refusal { NONE, DUPLICATE_KEY, INVALID_AMOUNT }

var _entries: Array[LedgerEntry] = []
var _by_key: Dictionary = {}
var _refusal: int = Refusal.NONE
var _dropped: int = 0


## How many entries there are, which is also the next sequence number.
func size() -> int:
	return _entries.size()


func is_empty() -> bool:
	return _entries.is_empty()


## Every entry, oldest first. A copy, so a caller cannot reach in and edit one.
func entries() -> Array[LedgerEntry]:
	return _entries.duplicate()


## The most recent entry, or [code]null[/code] when nothing has happened yet.
func last() -> LedgerEntry:
	return null if _entries.is_empty() else _entries[_entries.size() - 1]


## Whether [param key] has already been settled.
func has_key(key: String) -> bool:
	return not key.is_empty() and _by_key.has(key)


## The entry that settled [param key], or [code]null[/code].
##
## What makes a duplicate request answerable rather than merely refused: the
## caller can be told what happened the first time.
func find_by_key(key: String) -> LedgerEntry:
	return _by_key.get(key, null)


## Why the last [method append] was refused.
func last_refusal() -> int:
	return _refusal


## Writes one movement down. Returns the entry, or [code]null[/code] if refused.
##
## [param key] may be empty for something that genuinely cannot be repeated, but
## everything the game does passes one.
func append(
	kind: int, amount: int, reason_id: StringName, key: String, balance_after: int
) -> LedgerEntry:
	if amount <= 0:
		_refusal = Refusal.INVALID_AMOUNT
		return null
	if has_key(key):
		_refusal = Refusal.DUPLICATE_KEY
		return null

	_refusal = Refusal.NONE
	var entry: LedgerEntry = LedgerEntry.new(
		_entries.size(), kind, amount, reason_id, key, balance_after
	)
	_entries.append(entry)
	if not key.is_empty():
		_by_key[key] = entry
	return entry


## Whether the entries add up to [param balance], starting from
## [param opening_balance].
##
## The check the ledger exists for. A balance that does not match its history is
## currency that moved without being recorded, and the save is not trustworthy.
func audit(balance: int, opening_balance: int = 0) -> bool:
	return running_total(opening_balance) == balance


## The balance the entries imply, from [param opening_balance].
func running_total(opening_balance: int = 0) -> int:
	var total: int = opening_balance
	for entry in _entries:
		total += entry.signed_amount()
	return total


## Whether the sequence numbers run 0, 1, 2 with no holes and no repeats.
func is_gapless() -> bool:
	for index in _entries.size():
		if _entries[index].sequence != index:
			return false
	return true


func to_array() -> Array:
	var saved: Array = []
	for entry in _entries:
		saved.append(entry.to_dictionary())
	return saved


## Rebuilds a ledger from [param data].
##
## Entries that cannot be read, or that break the gapless or single-key rules,
## are dropped rather than imported: a corrupt history is worth less than a short
## one, and importing it would let a hand edited save reuse a spent key. The
## count of what was dropped is returned by [method dropped_on_load] so a test,
## or a log, can notice.
static func from_array(data: Array) -> Ledger:
	var ledger: Ledger = Ledger.new()
	for row: Variant in data:
		if not (row is Dictionary):
			ledger._dropped += 1
			continue
		var entry: LedgerEntry = LedgerEntry.from_dictionary(row as Dictionary)
		if entry == null or entry.sequence != ledger._entries.size():
			ledger._dropped += 1
			continue
		if ledger.has_key(entry.idempotency_key):
			ledger._dropped += 1
			continue
		ledger._entries.append(entry)
		if not entry.idempotency_key.is_empty():
			ledger._by_key[entry.idempotency_key] = entry
	return ledger


## How many rows were refused the last time this was loaded from a save.
func dropped_on_load() -> int:
	return _dropped
