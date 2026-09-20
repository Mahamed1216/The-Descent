# 0014: A wallet holding buys entry, and two re-rolls an item

Date: 2026-09-20
Status: Accepted. The entry requirement is a commercial and legal decision
recorded here for the owner; it is built and testable, and no mainnet
deployment is authorised.

## Context

Decision 0013 settled the currency: one token, hard capped at a billion,
players earn none of it by playing, and re-rolls burn what they hold. That left
two questions it could not answer on its own.

**How does anybody get in, and with what?** The owner's rule: players log in by
connecting a wallet and must hold at least **5,000 tokens** in it to play.

**What stops currency buying power?** `BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md`
forbids buying combat victory, and with a single currency the obvious route to
one is re-rolling a good item until it is perfect. The owner's rule: **a single
item may be re-rolled twice, at most.**

## Decision

### Entry is a holding, not a payment

The 5,000 stays in the player's own wallet and is never taken, moved or
escrowed. The server reads it and nothing else. What a player *spends* in game
comes from a separate deposit, so no re-roll ever puts a wallet prompt in front
of somebody mid-dungeon — which is what the token document means by "players
are not asked to approve a wallet prompt during ordinary gameplay".

Two pools, and the difference is worth stating plainly to players: one is the
ticket, the other is the money.

### Checked when a session is issued, and not again

The owner's call, taken with its consequence stated: **a player can hold the
minimum, sign in, sell everything, and keep playing until the session ends.**
`EntryPolicy.recheckSeconds` exists so tightening that is a configuration change
rather than a rewrite. It is off because off is what was asked for.

One thing does guard it. An observed holding goes stale after ten minutes, so
the check is against a balance seen recently rather than one true last week.
With login-only checking that freshness window is the only thing between the
rule and an old observation, which is why it is short.

### Two re-rolls an item, and no more at any price

The cap is per item and permanent. It is the load-bearing anti pay-to-win rule
in the design: currency buys a bounded number of attempts on an item that still
has to be found, and a third attempt is not for sale.

The count lives on the item, is persisted (save v5), and is clamped in **both**
directions when read — a file claiming fewer re-rolls than were spent is a file
asking for more of them.

### Wallet login stays in Phase 10

The session machinery built in 9b is unchanged. It is the machinery, not the
identity: Phase 10 links a wallet to an account and makes the signed challenge
the only way to obtain one. Device accounts remain for development and CI, so
the test suite never needs a chain.

`wallet_holdings` is written by the Phase 10 indexer with `source: 'chain'` and
by a test with `source: 'recorded'`. Same row, same rule, so the entry
requirement is fully tested now and does not change when the chain arrives.

## Consequences

- **This is a paywall, and its implications are the owner's to accept.** Players
  must acquire tokens before playing at all: no demo, no trial, and the game is
  unplayable to anyone who has not bought in. Selling access for token value
  raises securities, consumer-protection and, depending on jurisdiction,
  gambling-adjacent questions. `CLAUDE.md` requires legal, economic and
  compliance decisions to be flagged for owner approval; this one has been, and
  the answer was to proceed. Nothing about it is exercised on mainnet, which
  remains unauthorised.
- **Nothing in the API lets a client report its own holding.** A balance the
  player could tell us is not a balance worth checking. `recordHolding` is
  reachable only from the indexer and from tests.
- **Addresses are stored lower case and checked by the schema**, because one
  address stored in mixed case is one address that fails to match itself, and
  that failure looks to a player like being locked out for no reason.
- **One wallet, one account**, enforced by a unique constraint rather than by a
  handler.
- **Checking entry moves no currency**, and a test asserts exactly that by
  comparing total supply either side of the check.
- **The faucet problem from 0013 is unchanged and now sharper.** A player must
  hold 5,000 to get in and still earns no currency from playing. Until contracts
  and bounties exist, everything they spend has to be bought or earned on a
  marketplace that does not exist yet.
- **The re-roll action itself is not built.** Re-rolling changes what an item is,
  which makes it item generation, which the server owns from 9d. The rule and
  the counter are here now so they are carried rather than backfilled.
