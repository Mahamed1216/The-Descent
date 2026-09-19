class_name LocalEconomyProvider
extends EconomyProvider
## The only economy that exists during the vertical slice.
##
## A number in the local save file. No wallet, no network, no token, no key. The
## blockchain requirements are explicit that "a local mock economy provider
## enables tests and offline development", and the roadmap keeps the real ledger
## in Phase 8 and the chain adapter in Phase 10.
##
## It is deliberately not a stub that always says yes. Refusing a purchase the
## player cannot afford, and refusing the same purchase twice, are the two
## behaviours everything built on top of this depends on, so they are real here
## and tested here rather than waiting for a server.
##
## Backed by [PlayerProfile] rather than holding its own number, so the balance
## and the stash are saved together and cannot disagree after a crash.

var _profile: PlayerProfile

## Idempotency keys already applied, so a double click charges once.
var _applied: Dictionary = {}


func _init(profile: PlayerProfile) -> void:
	_profile = profile


func get_balance() -> int:
	return 0 if _profile == null else _profile.balance


func has_applied(key: String) -> bool:
	return _applied.has(key)


func try_spend(amount: int, reason_id: StringName, key: String) -> EconomyResult:
	if _profile == null:
		return EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, 0)
	if amount <= 0:
		return EconomyResult.new(EconomyResult.Reason.INVALID_AMOUNT, _profile.balance)
	if has_applied(key):
		return EconomyResult.new(EconomyResult.Reason.ALREADY_APPLIED, _profile.balance)
	if not _profile.try_spend(amount):
		return EconomyResult.new(EconomyResult.Reason.INSUFFICIENT_FUNDS, _profile.balance)

	_record(key)
	Log.info("Economy", "spent %d on %s" % [amount, reason_id])
	balance_changed.emit(_profile.balance)
	return EconomyResult.new(EconomyResult.Reason.OK, _profile.balance)


func credit(amount: int, reason_id: StringName, key: String) -> EconomyResult:
	if _profile == null:
		return EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, 0)
	if amount <= 0:
		return EconomyResult.new(EconomyResult.Reason.INVALID_AMOUNT, _profile.balance)
	if has_applied(key):
		return EconomyResult.new(EconomyResult.Reason.ALREADY_APPLIED, _profile.balance)

	_profile.credit(amount)
	_record(key)
	Log.info("Economy", "credited %d from %s" % [amount, reason_id])
	balance_changed.emit(_profile.balance)
	return EconomyResult.new(EconomyResult.Reason.OK, _profile.balance)


## Remembers a key.
##
## Kept in memory only. A key that survived a restart would need the immutable
## ledger this is standing in for, and pretending otherwise would make Phase 8
## look like it had less to do than it does.
func _record(key: String) -> void:
	if not key.is_empty():
		_applied[key] = true
