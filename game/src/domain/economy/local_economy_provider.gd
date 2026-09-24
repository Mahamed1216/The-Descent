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


func _init(profile: PlayerProfile) -> void:
	_profile = profile


## The profile this is the economy of.
##
## Asked by [Economy] to notice that the profile has been replaced - loading a
## save swaps the object, and a provider still holding the old one would report
## the balance of a game nobody is playing any more.
func get_profile() -> PlayerProfile:
	return _profile


func get_balance() -> int:
	return 0 if _profile == null else _profile.balance


## The history behind the balance. Never null, so a caller need not check.
func get_ledger() -> Ledger:
	return Ledger.new() if _profile == null else _profile.ledger


## Whether the balance still matches the history that produced it.
##
## Currency that moved without being written down is the one failure a local
## economy cannot detect any other way, so it is checkable rather than assumed.
func is_consistent() -> bool:
	return _profile == null or _profile.ledger.audit(_profile.balance, _profile.opening_balance)


## Whether [param key] has already been settled.
##
## Answered by the ledger, which is saved, so a request settled before a restart
## is still refused after one. It used to be a dictionary held in memory, which
## meant quitting the game cleared every idempotency key the session had.
func has_applied(key: String) -> bool:
	return _profile != null and _profile.ledger.has_key(key)


## Answers straight away.
##
## The request object exists for the provider that cannot, and costs this one a
## single allocation. [method EconomyRequest.settled] returns without awaiting
## anything when the answer is already there, so a local purchase is still a
## purchase that happens in the same frame the player asked for it.
func spend(amount: int, reason_id: StringName, key: String) -> EconomyRequest:
	return EconomyRequest.answered(_spend_now(amount, reason_id, key))


func credit(amount: int, reason_id: StringName, key: String) -> EconomyRequest:
	return EconomyRequest.answered(_credit_now(amount, reason_id, key))


func _spend_now(amount: int, reason_id: StringName, key: String) -> EconomyResult:
	if _profile == null:
		return EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, 0)
	if amount <= 0:
		return EconomyResult.new(EconomyResult.Reason.INVALID_AMOUNT, _profile.balance)
	var settled: EconomyResult = _already_settled(key)
	if settled != null:
		return settled
	if not _profile.try_spend(amount):
		return EconomyResult.new(EconomyResult.Reason.INSUFFICIENT_FUNDS, _profile.balance)

	return _record(LedgerEntry.Kind.SPEND, amount, reason_id, key)


func _credit_now(amount: int, reason_id: StringName, key: String) -> EconomyResult:
	if _profile == null:
		return EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, 0)
	if amount <= 0:
		return EconomyResult.new(EconomyResult.Reason.INVALID_AMOUNT, _profile.balance)
	var settled: EconomyResult = _already_settled(key)
	if settled != null:
		return settled

	_profile.credit(amount)
	return _record(LedgerEntry.Kind.CREDIT, amount, reason_id, key)


## The answer to a request that has already been settled, or [code]null[/code].
##
## Carries the original transaction id, so a caller that retries is told what
## happened the first time rather than only that it was refused.
func _already_settled(key: String) -> EconomyResult:
	var existing: LedgerEntry = _profile.ledger.find_by_key(key)
	if existing == null:
		return null
	return EconomyResult.new(
		EconomyResult.Reason.ALREADY_APPLIED, _profile.balance, existing.transaction_id
	)


## Writes the movement down, after the balance has already moved.
##
## In that order deliberately: the entry records the balance it produced, so the
## audit compares the ledger against the thing it is meant to explain.
func _record(kind: int, amount: int, reason_id: StringName, key: String) -> EconomyResult:
	var entry: LedgerEntry = _profile.ledger.append(kind, amount, reason_id, key, _profile.balance)
	var transaction: String = "" if entry == null else entry.transaction_id
	Log.info(
		"Economy", "%s %d for %s [%s]" % [LedgerEntry.KINDS[kind], amount, reason_id, transaction]
	)
	balance_changed.emit(_profile.balance)
	return EconomyResult.new(EconomyResult.Reason.OK, _profile.balance, transaction)
