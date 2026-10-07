# 0050: Burns settled on chain, and the books reconciled

Date: 2026-10-07
Status: Accepted. Milestone 10f of the [Phase 10 plan](../PHASE_10_PLAN.md).
- **Built and tested** against a local Anvil chain.
- **Waiting on 10b:** running it against Robinhood Chain Testnet, which needs the deployment.

## Context

The sinks burn part of what they take:
- half of every repair and premium act;
- all of a craft's fee;
- half of the Night Market's fee.

(Decisions 0035, 0038 and 0043.) Until now a burn was a ledger entry to nothing, and the supply fell at once.

With a vault, that is no longer true. Every token the game holds is on chain, in the vault, and the ledger cannot destroy one by itself. A burn the ledger made alone would leave the vault holding tokens the books say are gone. That breaks the first invariant of decision 0048: the vault's balance equals every purse except `outside`.

The plan also asks for reconciliation. The books are to be checked against the chain at a block neither can change, and withdrawals stop on any difference.

## Decision

### Burns wait for the chain

`burnDestination` (`src/economy/burns.ts`) is where every sink sends its burnt share:
- repairs and the other premium acts (`sinks.ts`);
- the crucible's fee (`craft.ts`);
- the Night Market's fee (`market.ts`).

It is set once at boot. With a vault configured, a burn moves to `burn_pending`. With none, as in the suites and a local server without a chain, a burn is a burn at once.

What waits in `burn_pending` still counts as supply, because on chain it still is.

### Batches, burnt by the signer

Migration 0018 adds `burn_batches`. The signer (decision 0049) now has a second duty:
- **Gathering:** it gathers what waits in `burn_pending` into a batch once 10,000 tokens wait (`BURN_SETTLE_AT`), or once a day has passed since the last batch (`BURN_SETTLE_EVERY_HOURS`).
- **One at a time:** one batch is open at a time, so a batch is everything waiting when it was gathered.
- **The vault's daily total:** a batch is never more than the vault's daily burn total. Anything over waits for the next batch.
- **Burning:** it sends `settleBurn(batchId, amount)`, with the same care as a release. The call is written down before it is broadcast, broadcast again after a crash, given up only when proven dead, and checked against the vault and simulated first. A batch the vault refuses waits and is tried again. The vault refuses when it is paused or past its daily total.
- **Matching:** the indexer reads the vault's `BurnSettled` event at a final block. If it matches its batch by id and amount, it burns the batch from `burn_pending`, once, and the batch is settled.
- **Anything else:** a settlement matching nothing writes nothing to the ledger and pauses withdrawals, as an unknown release does.

Every burn the game makes is then on chain, by batch, for anyone to audit.

**Pausing stops the signer entirely.** It releases nothing and burns nothing. Burning on books that disagree with the chain could destroy tokens that back players' coin.

### Reconciliation

`reconcileOnce` (`src/chain/reconcile.ts`) compares the ledger with the chain at the indexer's cursor, a final block.

**The snapshot.** The indexer mirrors every event up to its cursor and moves the cursor in one transaction. So the ledger, read in one `REPEATABLE READ` snapshot, is the chain as of that block.

**What must be equal there:**
- the vault's balance, and every purse except `outside`;
- the token's supply, and every purse.

**What must pair up:**

| These | must equal |
|---|---|
| releases out of the vault | `Released` events, matched or flagged |
| burns from the vault | `BurnSettled` events |
| finished withdrawals | matched releases |
| settled batches | matched settlements |
| credited deposits | deposit entries in the ledger |

**The block must still be the chain's**, by hash. When `RECONCILE_SECOND_RPC_URL` names a second provider, that provider must also have the block, final, with the same hash. One provider alone then cannot have fed the indexer a history nobody else shares.

**Seen twice.** A difference must be seen twice in a row to count. A reorganisation of the newest blocks between two reads could show one once. Anything real is still there on the second look.

**Then it pauses withdrawals**, with the difference in words, and only a person resumes them.

**Nothing to check before the treasury.** The ledger has held the 100M treasury since its genesis, but the chain only holds it once the deployment's mint into the vault is final. Until the indexer has read the vault's first mint, there is nothing to compare, and nothing is paused.

If that first mint was not the treasury, the indexer held it in suspense. The comparison then shows the treasury missing from the vault.

**Where it runs:**
- **The indexer:** once caught up, every `RECONCILE_EVERY_MS` (ten minutes unless set). It logs the verdict.
- **`npm run reconcile`:** for a person, such as before resuming. It exits 0 when the books agree, 3 on a difference (and it has paused withdrawals), and 1 when it could not look.

### The testnet keeps no old state

Measured on 7 October 2026: the testnet's public RPC answers `historical state ... is not available` for state at the finalized block, and often at `safe`. It is load-balanced, and its nodes differ. Only recent state is dependable.

Nothing in Phase 10 may therefore read state at an old block:
- **Reconciliation** reads the vault's balance and the supply at the newest block, pinned by number. It then walks back to the cursor's block through the token's Transfer logs in between, which every node keeps. OpenZeppelin's token logs every change to a balance and to the supply as a Transfer, so the walk is exact.
- **The signer's proof that a call is dead** (decision 0049) was changed for the same reason. It now records a sighting: a recent block by which the call's nonce was spent without it. The call is given up once that block is final with the same hash.

A provider that keeps state, such as a keyed one, would also work. The design no longer needs one.

## Tests

| Suite | What it covers |
|---|---|
| `test/sinks.test.ts`, `test/crafting.test.ts`, `test/market.test.ts` (one new each) | With a vault, each sink's burn waits in `burn_pending`, the supply is unchanged, and the ledger audits |
| `test/burns.test.ts` (3) | A settlement burns its batch once, however often it is seen. A wrong amount, an unknown batch or a second settlement of one batch pauses withdrawals and burns nothing |
| `npm run test:chain` (5 new), against Anvil | Nothing to compare before the treasury mint is final. The books equal the chain after deposits, with a second provider agreeing. A scripted day: two repairs, a withdrawal and a settled burn, agreeing before the indexer has read them and after. A batch capped at the vault's daily total, refused, burnt the next day, with the rest in the next batch. A planted difference pausing withdrawals and the signer until it is undone and resumed |

**Breaking the code on purpose.** Seven deliberate breaks were each caught:
- the market's fee burning at once with a vault;
- the indexer settling a batch whatever its amount;
- reconciliation not walking back from the newest block;
- reconciliation comparing only the supply;
- a batch not held to the vault's daily total;
- a second batch gathered while one is open;
- reconciling before the treasury mint is final.

**Live, on this machine:**
1. The deploy script put the contracts on Anvil, and the API, the indexer and the signer ran as three processes.
2. The indexer's first check found the books equal to the chain.
3. A wallet signed in and deposited 50,000, credited once final.
4. Two repairs burnt 33 tokens each. The signer gathered the first into a batch and burnt it from the vault, then the second once the first was settled. The indexer settled both, and `burn_pending` emptied.
5. A withdrawal of 700, signed through Anvil, was approved on the desk, paid and finished.
6. The books equalled the chain at every check, to the base unit.
7. A difference planted in the ledger made `npm run reconcile` exit 3 and pause withdrawals. The endpoint refused a withdrawal, and the signer stopped. Undoing it made the books agree again, and the desk resumed them.

**The live run found a bug.** The first live run reconciled right after the deployment, before the treasury mint was final. It paused withdrawals over the treasury the ledger already held. The rule above came from it, with a chain test.

## Consequences

- **Every burn is on chain**, in batches, by the vault's `BurnSettled` event.
- **The numbers are placeholders:** 10,000 tokens or a day for a batch, and ten minutes between checks.
- **A difference needs a person.** Nothing repairs the books by itself. A person finds the cause with `npm run reconcile` and the desk, puts it right, and resumes.
- **What reconciliation cannot see:** coin moved wrongly between purses inside the vault, such as from one player to another, changes neither total. The ledger's own audit and its single door (decision 0013) answer that, not this.
- **A second provider is recommended on the testnet**, and is the owner's choice. A keyed provider's address is a secret and lives in the server's environment, never in the repository.
- **Running it on the testnet** waits for 10b.
