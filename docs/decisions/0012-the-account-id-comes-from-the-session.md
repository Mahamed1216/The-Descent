# 0012: The account id comes from the session, never from the request

Date: 2026-09-20
Status: Accepted.

## Context

Everything a player owns is decided on their own machine. The stash, the
balance, the ledger and every item that has ever dropped live in
`user://saves/player.save.json` — unsigned, unencrypted, pretty-printed JSON —
and the client rolls its own loot from a seed it takes off the wall clock.
Setting `"balance": 9999999` works. Adding a maximum-roll Named Unique to the
stash works, and passes every validation on the way in, because the values are
all in range; they simply were never earned.

The owner's instruction opening Phase 9 was to "lock everything down, no player
should be able to alter other players' stats by hacking", and to build something
that holds for thousands of players.

`CLAUDE.md` has said the shape of the answer from the beginning: "the
authoritative game server validates inventory, extraction, rewards, marketplace
actions, deposits, and withdrawals. The client never decides balances."
`TECHNICAL_ARCHITECTURE.md` adds the list of what the server owns and the
instruction to "never trust client supplied item IDs, values, damage, extraction
status, wallet ownership, or balances."

## Decision

Build `services/game-api/` as the authority, and hold three rules in it without
exception.

**1. The account id comes from the session, never from the request.**

`requireSession` is the only thing in the service that ever sets an account id
on a request. It reads it from Redis, under a token that would have to be stolen
rather than guessed, and every query is then scoped `WHERE account_id =
$session_account`. There is no field anywhere in the API — body, query, header —
through which a player can name another account.

This is the rule that answers the owner's question. Altering another player's
state is not made difficult by it; it is made unavailable, because there is
nothing to say and nowhere to say it. Two tests in `test/sessions.test.ts` name
the attack directly and require that asking as one account while naming another
returns the asker.

**2. The client proposes, the server disposes.** A client may say "I opened a
container" or "put this at 3,4". It may never say what the container held or
what anything is worth.

**3. The ledger is append-only at the database privilege level.** `REVOKE
UPDATE, DELETE ON ledger_entries` from the application role, so rewriting
history is not something the service is capable of doing wrong. (Lands with the
ledger in 9c.)

### Identity, before wallets

A device account. On first launch the client asks for an account and is given
one, with a refresh token to keep. No password, no email, no name: the least
personal data that can own a stash. Phase 10 links a wallet to the same account
row, so nothing here is unpicked for it.

**Opaque tokens, not JWTs.** A JWT saves a Redis lookup and cannot be withdrawn
before it expires. This service has to be able to end a session *now* — on
suspension, on a refresh token being presented twice, on a player signing out
everywhere — so the access token is an opaque string looked up in Redis on every
request, and the refresh token is stored only as a SHA-256 hash. At a thousand
concurrent players a Redis GET is a fraction of a millisecond, which is a cheap
price for being able to say no. There is consequently no session signing secret
at all, and a secret that does not exist cannot leak.

The refresh token rotates on every use. A token presented twice is either a bug
or a copy, and either way the session ends.

### Stack

As `TECHNICAL_ARCHITECTURE.md` specifies: TypeScript, Fastify, PostgreSQL,
Redis, a background worker. Plain SQL migrations, forward only, with no ORM —
the security properties of this schema *are* database constraints, and a tool
that generates schema from model classes hides the lines doing that work. Every
dependency is justified in `services/game-api/README.md`, per engineering rule
ten.

## Consequences

- **The client keeps working with no network at all**, which `CLAUDE.md`
  requires for tests. `LocalEconomyProvider` stays; the remote one is a second
  implementation behind the same interface. Player progression, though, becomes
  online-only: an unsigned local file is not evidence that anything was earned,
  so it can never sync up. Existing saves stay on disk and are used only by
  offline and developer mode.
- **`ItemInstance` needed identity before any of this could start**, and adding
  it (9a) turned up two live bugs. Insurance had never paid out after a restart,
  because a policy bound to its item by object reference while only the item's
  *definition* was saved. And idempotency keys built from
  `Object.get_instance_id()` could refuse a legitimate purchase, because Godot
  recycles those handles.
- **Fastify's defaults had to be turned off in two places.** It strips unknown
  properties rather than refusing them, and it coerces `"5"` into `5`. Both are
  reasonable for a web form and wrong for a service that decides what people
  own: an unexpected field arriving is worth hearing about, and amounts should
  be sent as numbers rather than talked into being read as numbers.
- **Suspension is checked against the database on every authenticated request**,
  not only at sign-in. The alternative is a suspended player continuing to take
  loot until their access token happens to expire.
- **This does not close everything, and the limit is worth stating.** A modified
  client can still lie about its own run — claim a container it never walked to,
  or survive a fight it should have lost. It gains time, not value: the loot for
  a run is decided by the server before the client can ask for any of it (9d).
  Closing the rest needs server-side simulation, which is Phase 11.
- **The repository gains its first CI.** `format.ps1 -Check` and `lint.ps1` were
  written as "the CI mode" long before anything ran them.
- Integration tests run against real PostgreSQL and Redis rather than fakes,
  which is also why `docker compose up -d` is now a prerequisite for the backend
  suite. There is no mocking library, matching the Godot half of the repository.
