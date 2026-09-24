# 0015: Spending is asynchronous, and reading is not

Date: 2026-09-24
Status: Accepted.

## Context

`EconomyProvider` was written in Phase 8 as a synchronous interface. Every
method answered in the same frame it was asked, because the only implementation
was a number in a local save file. Six methods, one production construction
site, and exactly the seam `CLAUDE.md` asked for:

> Create an `EconomyProvider` interface with a local mock implementation first
> and a Robinhood Chain implementation later. Core gameplay must be testable
> without a wallet or live blockchain.

Phase 9d makes the server decide. A repair now costs a round trip, and a
synchronous `try_spend` cannot express that. This is the largest shape change
Phase 9 forces on the client and it ripples into `repair.gd`,
`light_upgrade.gd`, `organ_surgery.gd` and `hub_screen.gd`, so it gets a
decision rather than being done quietly.

Three other things were unresolved and belong here with it.

**Where the provider lives.** `HubScreen` built its own `LocalEconomyProvider`
in `_ready`, which made it the one place in the game where the seam could not be
used: there was nothing to hand it anything else. A second screen would have
built a second provider, and two providers over one balance is two opinions
about what a player owns.

**What an idempotency key is.** The hub built them from
`Object.get_instance_id()`, which Godot recycles, so a new item could inherit a
freed one's id and have a legitimate purchase refused as already applied — the
player charged nothing, given nothing, and told they could not afford it. Later
they were built from the item and its condition, which is better and still
wrong: "the same request" then means "the same item in the same state", so a
retry after a dropped connection reads as a duplicate and is silently refused
rather than resolved.

**Whether the read path should move too.** It is the same interface, so the
question arises; it is not the same problem, so it gets a different answer.

## Decision

### Spending returns a request to wait on

`spend` and `credit` hand back an `EconomyRequest`, and the caller awaits it:

```gdscript
var result: EconomyResult = await economy.spend(price, &"repair", key).settled()
```

`EconomyRequest.settled()` returns immediately when the answer is already
there, which is the case that breaks the naive version: a local provider
answers before the caller has awaited anything, so awaiting a signal would wait
for an emission that has been and gone. The local provider therefore stays
instant — an offline purchase still happens in the frame the player asked for
it — while the remote one takes as long as it takes.

The alternative considered was making the methods plain coroutines and letting
callers `await` the call. Rejected because `await` on a function that is not a
coroutine returns immediately and silently: a provider that *became*
asynchronous later would start handing half-finished values to every caller
written against the old shape, with no error anywhere. The request object makes
the wait a thing you can see.

A provider-level `spend_finished` signal was also considered and rejected: it
cannot tell two requests apart, and the hub can have a repair and an upgrade in
flight at once.

### Reading stays synchronous

`get_balance()` still answers in the frame. A balance the interface blocks on
HTTP to draw is worse than a cached one refreshed in the background, and
`balance_changed` already existed for exactly that. The remote provider returns
the last figure the server sent and refreshes when a screen opens or a spend
comes back.

This can be briefly stale. That is a display problem and never a correctness
one: the server refuses a purchase the player cannot afford regardless of what
the client last drew.

### One provider per session, in an autoload

`Economy` owns the choice. With a server configured the game plays against it;
without one it plays against the local save file, which is what keeps the whole
Godot suite runnable with no network — `CLAUDE.md` requires it and the suite is
the proof. `HubScreen.set_economy` survives for tests.

Offline is not a way to get rich. Signed in, the local file is a cache and the
server is the truth; a player who edits it changes nothing anybody else can see.
Decision 0012 says this where it belongs.

### The client mints the idempotency key, and the server scopes it

Only the client knows whether a call is a new act or a retry of one whose answer
it never received, so only the client can say. Keys come from
`Crypto.generate_random_bytes`, fresh per action.

Deriving the key on the server was tried and is worse than it looks. Keying on
account, sink and the item's version seems safest — the version distinguishes
the second repair of a sword from a retry of the first — and is exactly
backwards: a genuine retry arrives *after* the first call committed and bumped
the version, so it computes a fresh key and charges twice. A test caught it; the
reasoning is written down here because it will look tempting again.

What the server owns is the scope. The key is prefixed with the account and the
sink, so a player can only ever collide with their own earlier requests, which
is what idempotency is for, and can reach nothing of anybody else's.

### The screen refuses a second act while one is in flight

`HubScreen._busy`. The idempotency key means the server charges once regardless,
but four requests and four messages on screen from one held key is not what
anybody asked for. Refused rather than queued: a player who presses repair twice
wants one repair, not two in a row.

## Consequences

**The ripple is real and it is done.** `Repair.repair`, `LightUpgrade.upgrade`,
`OrganSurgery.install` and `.remove` are coroutines, and so are the four hub
methods that call them. GDScript makes this statically infectious — a function
containing `await` *must* be called with `await` — so every test that calls one
had to change too. That was 23 call sites and it is the honest cost of the
change; there is no version of this that does not touch them.

**A refusal now has two meanings and needs two messages.** A failed connection
and a refused purchase are different problems: one is "try again in a moment"
and the other is "you cannot afford it". `EconomyResult` gained `UNAVAILABLE`
and `REFUSED` and a `can_retry()` to tell them apart, because sending somebody
to do the wrong thing is worse than saying nothing.

**The remote provider needs a subject the interface has no room for.** A spend
applies to an item, and `spend(amount, reason, key)` has nowhere to say which.
`RemoteEconomyProvider.target_item_id` is set immediately before the call. It is
awkward, and it is named rather than hidden, because a value set on one line and
read on the next is the kind of thing that rots quietly. Changing every
signature for the one provider that needs it was the alternative and was worse.

**`credit` has no server behind it, on purpose.** Decision 0013 removed the
faucet: there is no endpoint that pays a player, so the remote provider refuses.
The one caller that wanted it — refunding an organ removal with no room in the
stash — now has to check for room first, which is the better shape anyway and is
what the server-side removal does.

**Reason codes are appended, never reordered.** They are written into save files
and read back, so an existing number never changes meaning.

**A stale provider was a real bug and is now a real test.** `Economy` first
captured whichever `PlayerProfile` existed when it chose, so loading a save left
it reporting the balance of a game nobody was playing. It re-chooses when the
profile object is replaced.
