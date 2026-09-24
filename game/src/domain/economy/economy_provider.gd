class_name EconomyProvider
extends RefCounted
## Where currency comes from and goes.
##
## An interface with a local mock behind it, which `CLAUDE.md` requires: "Create
## an `EconomyProvider` interface with a local mock implementation first and a
## Robinhood Chain implementation later. Core gameplay must be testable without a
## wallet or live blockchain."
##
## Everything in the game that costs money goes through this, so there is exactly
## one seam to replace when the authoritative server owns balances. Gameplay code
## never reads a balance directly and never subtracts from one.
##
## [b]Hard limits, restated here because this is where they get broken.[/b] No
## implementation in the Godot client may hold a private key, a seed phrase or a
## signing secret. No mainnet deployment, token sale or real money transaction is
## authorised. The only implementation that exists today is
## [LocalEconomyProvider], which moves a number in a local save file and touches
## no network at all.
##
## Every mutating call takes an idempotency key. Phase 8 turns that into a real
## immutable ledger with transaction ids; today it prevents a double click
## charging twice, which is the same bug at a smaller scale.
##
## [b]Spending is asynchronous and reading is not.[/b] From Phase 9d a spend can
## take a round trip to a server, so [method spend] and [method credit] hand
## back an [EconomyRequest] to wait on. Reading does not: a balance the
## interface blocks on HTTP to draw is worse than a cached one refreshed when
## [signal balance_changed] fires, and that signal already existed for exactly
## this. See decision 0015.

## Emitted whenever the balance changes.
signal balance_changed(balance: int)


## What the player has. Never negative.
##
## Deliberately still synchronous. This is read while drawing, and the number a
## remote provider returns is its last known one, refreshed in the background.
func get_balance() -> int:
	return 0


## Takes [param amount] away for [param reason_id], once per [param key].
##
## [param reason_id] is what the money was for, recorded so the ledger has
## something to say beyond the number.
##
## Await the returned request:
## [codeblock]
## var result: EconomyResult = await economy.spend(price, &"repair", key).settled()
## [/codeblock]
func spend(_amount: int, _reason_id: StringName, _key: String) -> EconomyRequest:
	return EconomyRequest.answered(EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, 0))


## Pays [param amount] in, once per [param key].
func credit(_amount: int, _reason_id: StringName, _key: String) -> EconomyRequest:
	return EconomyRequest.answered(EconomyResult.new(EconomyResult.Reason.NO_PROVIDER, 0))


## Whether [param key] has already been applied.
func has_applied(_key: String) -> bool:
	return false


## The history behind the balance. Never null.
##
## Part of the interface rather than of the local mock, because the server that
## replaces it will have one too, and the screens that read a history should not
## have to be rewritten when the history starts coming from somewhere else.
func get_ledger() -> Ledger:
	return Ledger.new()


## Whether the balance still matches the history that produced it.
func is_consistent() -> bool:
	return true
