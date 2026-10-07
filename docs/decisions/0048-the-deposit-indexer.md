# 0048: The deposit indexer

Date: 2026-10-07
Status: Accepted. Milestone 10d of the [Phase 10 plan](../PHASE_10_PLAN.md).
- **Built and tested** against a local Anvil chain.
- **Waiting on 10b:** running it against Robinhood Chain Testnet, which needs the deployment.

## Context

The plan keeps every in-game token in one vault and has the ledger keep the books inside it. A deposit is a plain token transfer into the vault from a wallet, made from any wallet app.

Something has to read those transfers from the chain and credit them. That reader has to meet five requirements:
- credit each deposit exactly once, through restarts, rescans and a second copy running;
- never credit anything the chain could still take back;
- never take a client's word for a transaction;
- keep the ledger equal to the chain it mirrors;
- read the linked wallets' holdings, for the entry rule.

The owner chose that a deposit counts at the `finalized` block. On the testnet that block lagged the newest by about 16 minutes when measured.

## Decision

### The ledger mirrors the chain

Migration 0016 adds four system purses, each opened on first use:

| Purse | Holds |
|---|---|
| `outside` | the ledger's picture of every token on chain outside the vault |
| `outbound` | withdrawals reserved and not yet confirmed (10e) |
| `burn_pending` | burns the sinks made and the vault has not settled (10f) |
| `suspense` | tokens a person must decide about |

Two invariants follow, and reconciliation (10f) will check them:
- the vault's balance equals every purse except `outside`;
- the token's supply equals every purse, `outside` included.

### What each transfer writes

| On chain | To the game | In the ledger |
|---|---|---|
| a linked wallet into the vault | a deposit | `outside` to the wallet's account |
| any other address into the vault | unattributed | `outside` to `suspense` |
| the treasury minted into the vault | genesis | nothing: matched, once, to the ledger's own genesis entry |
| anything more minted into the vault | a mint | a mint into `suspense` |
| a mint to a wallet | a mint | a mint into `outside`; testers get their tokens this way |
| a wallet burning its own tokens | a burn | a burn from `outside` |
| the vault paying a wallet | a release | nothing yet: recorded, for 10e to match to its withdrawal |
| the vault burning | a vault burn | nothing yet: recorded, for 10f to match to its batch |
| one wallet to another | nothing | nothing |

Nothing sends a release or a vault burn until 10e and 10f exist. If either appears, it is recorded and waits. Reconciliation will then show the difference, rather than the indexer guessing what it was.

### Credited exactly once

There are three guards, and any one alone is enough:
1. **The event's key.** Each log has a `chain_events` row, keyed by chain, transaction and log index. A log with a row is never acted on again.
2. **The ledger's key.** The ledger entry's idempotency key is the same triple (`chain:<chain>:<tx>:<log>`), under the ledger's existing unique index.
3. **Taking turns.** A batch takes a transaction lock for its chain and token, then re-reads the cursor. Two indexers take turns, and the second skips a range the first already read.

The indexer process also holds a session lock for its whole life. A second copy started beside it waits, and takes over when the first stops.

### Only what is final, and a tripwire

**What it reads.** Each pass reads Transfer logs from the block after the cursor up to the `finalized` block (`DEPOSIT_CREDIT_AT`), at most `INDEXER_BATCH_BLOCKS` at a time. One transaction mirrors them and moves the cursor.

**The tripwire.** The cursor keeps the hash of its block. Before every pass, the indexer asks the chain for that block again. If the hash differs, or the block is gone, it throws `ChainRewritten`, and the process stops with exit code 2 for a person to look. It does not try to repair a rewritten history.

**Starting late.** A deposit larger than what `outside` holds is refused loudly. That means the indexer began after tokens had left the vault, so it must start at the deployment block (`CHAIN_START_BLOCK`).

### Holdings

After each batch, the indexer reads again the holdings of the linked wallets it saw move. It reads them at the `safe` block, the same as sign-in, so a holding is never taken back to an older value.

### What the game can ask

- **`GET /v1/chain`:** the chain id, the explorer, the token and vault addresses, and decimals. All public, so the game ships with no chain settings.
- **`GET /v1/wallet/deposits`:** the deposits credited to the account asking, newest first, with explorer links when an explorer is configured.

### The process

- **What it is:** `npm run indexer`, a worker apart from the API. It holds no secret and cannot move a token.
- **What it reads:**
  - `CHAIN_RPC_URL`;
  - `TOKEN_CONTRACT_ADDRESS` and `VAULT_CONTRACT_ADDRESS`;
  - `CHAIN_START_BLOCK`, from `contracts/deployments/<chain id>.json`;
  - `DEPOSIT_CREDIT_AT`, `INDEXER_BATCH_BLOCKS` and `INDEXER_POLL_MS`.
- **Failures:** an RPC failure is retried, waiting longer each time up to a minute. A rewritten block stops the process.
- **Replaced setting:** `DEPOSIT_CONFIRMATIONS` is gone. On a chain with a block every 0.145 seconds, twelve confirmations last under two seconds.

## Tests

| Suite | What it covers |
|---|---|
| `test/indexer.test.ts` (10) | Every row of the table above, with made-up transfers: one log seen three times credits once; the late-start refusal; a scripted day that keeps both invariants; the two endpoints |
| `npm run test:chain` (6 new), against Anvil | A deposit not credited until finalized, then credited once; no second credit after a full rescan, or with two indexers at once; a stranger's deposit in suspense; holdings read again; the books equal to the vault's balance and the supply on chain; a reorganisation, made with Anvil's snapshots, stopping the indexer |

**Breaking the code on purpose.** Three deliberate breaks were each caught:
- crediting at the newest block instead of the finalized one;
- removing the tripwire;
- removing the once-only check. The ledger's key still guarded, and the tests failed loudly on the duplicate.

**Live, on this machine:**
1. The deploy script put the contracts on Anvil.
2. A wallet signed in through the real sign-in flow, with Anvil signing for it.
3. The admin minted it 60,000, and it deposited 20,000.
4. The running indexer matched the genesis, mirrored the mint and credited the deposit once.
5. The credit showed in `/v1/wallet/deposits` and in the balance. The entry rule then refused the wallet, which had kept 40,000, under the 50,000 required.
6. A second indexer waited on the lock, took over when the first was stopped, and credited nothing twice.

## Consequences

- **Withdrawals and burns:** until 10e and 10f, nothing should leave the vault. If a release or vault burn is seen, it is recorded and waits.
- **Suspense needs a person.** Deposits from unlinked addresses are held, not returned. Players should be told to deposit only from their linked wallet, and the vault page (10g) will say so.
- **The indexer trusts its RPC for finality.** Reconciliation (10f) asks a second provider for the same finalized block, as the plan says, so one provider cannot mislead it alone.
- **Running it on the testnet** waits for 10b: the deployment, the addresses and the start block.
