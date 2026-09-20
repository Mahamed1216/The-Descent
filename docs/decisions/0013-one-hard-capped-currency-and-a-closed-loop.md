# 0013: One hard-capped currency, and a closed loop

Date: 2026-09-20
Status: Accepted. Economic parameters remain subject to simulation and owner
approval before any mainnet deployment, which is not authorised.

## Context

Phase 9c needed to know what a balance *is* before it could build a table to
hold one, and the answer changed the shape of the table.

The owner set the model:

- **One currency**, the project memecoin, **hard capped at 1,000,000,000**.
- **A treasury of ~100,000,000** — a tenth of supply — for burns, in-game
  events and contracts.
- **Players earn no currency from playing.** A run pays out in loot, not coin.
- **The only currency a player earns from play comes from completing a contract
  or bounty.**
- **Re-rolls and certain item actions burn** currency the player holds.

`BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md` already pointed this way: it lists
"marketplace settlement, crafting fees, rerolls, high tier repair" as token
actions, and says sinks "may burn a configurable share and route the remainder
to treasury and ecosystem rewards".

### The arithmetic that forced the question

The game currently credits `25 + 15 × (depth − 1)` on extraction. At depth five
that is 85 a run. A thousand concurrent players extracting a few times an hour
is roughly **eight million a day** — a hundred million gone in under a
fortnight, the whole billion in about four months.

**A fixed supply cannot fund a faucet.** Either the cap is real and rewards do
not mint, or rewards mint and the cap is decoration. The owner's model resolves
it by removing the faucet from play entirely, which is the version where the cap
means something.

## Decision

### The loop

```
        mint (once, to the cap)
             │
             ▼
        treasury ──── contracts, bounties, events ────▶ players
             ▲                                            │
             │                                            │
             └──── the share of every sink that is ───────┤
                   not burned                             │
                                                          ▼
   players ◀──── marketplace, player to player ────▶ burn (gone for good)
```

Three properties follow, and all three are worth having:

1. **Supply only ever falls after the mint.** Burns are permanent and the cap is
   never re-approached, so scarcity is a fact rather than a promise.
2. **The treasury is replenished** by the non-burned share of every sink, so the
   only faucet is not a countdown to zero.
3. **Most currency moves sideways.** The marketplace is player to player and
   creates nothing, so the economy's size is set by what players do, not by how
   long they have played.

### The ledger is double-entry

Every movement names where it came from and where it went. Minting has no
source; burning has no destination; everything else has both.

This is a change from the single-entry ledger the client has, and the reason is
the cap. With double entry, the invariants are arithmetic rather than
convention:

- `minted − burned = the sum of every balance`
- `minted ≤ max supply`
- **how much has been burned is a query, not an estimate**

That last one matters most. It is the number holders will care about, and it has
to be provable from the ledger at any instant rather than reconstructed.

### Amounts are base units in `numeric(78,0)`

An ERC-20 with 18 decimals represents a billion tokens as 10²⁷ base units. That
is far past what a 64-bit integer holds, and far past what a JavaScript number
holds exactly. Storing a token balance in a `bigint` is the classic
unrecoverable bug in this kind of system.

So: `numeric(78,0)` in PostgreSQL, matching an EVM `uint256`, and decimal
**strings** across the API — never JSON numbers. Phase 10 then reconciles against
the chain with no conversion and no rounding anywhere in the path.

The game displays whole tokens. Base units exist so the boundary is exact, not
so anybody has to look at them.

### The burn share is configuration

`BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md` requires that percentages live "in server
configuration rather than scattered through gameplay scripts", and that economic
parameters get simulation and owner approval. The split between burn and
treasury is therefore a per-sink configuration row, not a constant in a handler.

## Consequences

- **Extraction stops paying currency.** `EXTRACTION_REWARD`,
  `REWARD_PER_DEPTH`, `Profile.reward_for_depth` and the credit inside
  `PlayerProfile.settle` all go when the server owns settlement in 9d.
- **This leaves the game with no faucet at all until contracts and bounties
  exist**, and neither does. A new player would extract loot, hold no currency,
  and be unable to repair, insure or upgrade anything until they sold an item to
  somebody who had some. **The marketplace and a first bounty are now on the
  critical path for a playable economy**, and that is called out separately
  rather than discovered later.
- **Pay-to-win needs watching.** The token document forbids buying combat
  victory, and with a single currency the route to one is buying tokens and
  re-rolling gear until it is good. Re-rolls read as "build experimentation",
  which the document explicitly allows, but the boundary is thin enough that the
  re-roll rules want owner sign-off when they are designed.
- The client's `Ledger` and `LedgerEntry` stay as they are: a local, readable
  statement of this account's movements. They are a cache of the server's view,
  not a second authority, exactly as their docstrings already say.
- **Decimals, ticker, and the exact treasury allocation are contract decisions**
  and are not settled here. The schema stores them as data so Phase 10 sets them
  once rather than the code assuming them.
