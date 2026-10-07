# 0049: Withdrawals and the signer

Date: 2026-10-07
Status: Accepted. Milestone 10e of the [Phase 10 plan](../PHASE_10_PLAN.md).
- **Built and tested** against a local Anvil chain.
- **Waiting on 10b:** running it against Robinhood Chain Testnet, which needs the deployment and an operator wallet the owner makes.

## Context

Deposits arrive by the indexer (decision 0048). Withdrawals are the other direction: coin leaving the game's ledger for the player's own wallet, paid by the vault's `release` (decision 0046).

This is where a real theft would happen, so it is built around what a thief could hold:
- **A stolen session** can play and spend. It must not be able to withdraw.
- **A stolen operator key** can call `release`. The vault's limits bound it, and the service must notice.
- **A crash at the wrong moment** must never pay a withdrawal twice, or return a player's coin while a release could still pay it.

The owner took the plan's recommendations for the rules (decision 3 of the plan): a signature from the linked wallet on every withdrawal; the linked wallet as the only destination; a 72-hour hold after a wallet changes; at most 100,000 per withdrawal and per account per day; 1,000,000 a day for everyone, which the vault also enforces; and review above 25,000. All are testnet placeholders until the owner sets mainnet numbers.

## Decision

### The flow

| Step | Who | What happens |
|---|---|---|
| 1. Ask | the game, holding its session | `POST /v1/wallet/withdrawals` with whole tokens and an idempotency key. The rules are checked and a row written with a short code, a single-use nonce and ten minutes to sign. Nothing is reserved yet |
| 2. Sign | the player's wallet, on `/withdraw?code=` | The page fetches the typed data the server wrote and has the linked wallet sign it with `eth_signTypedData_v4`. The server checks the signature: locally for an ordinary wallet, on chain for a smart-contract wallet (ERC-1271) |
| 3. Reserve | the server | In one transaction, under a lock: the rules again, then the player's purse to `outbound`. The row becomes `review` or `approved` |
| 4. Release | the signer | `release(id, wallet, amount)` from the vault, written down before it is broadcast |
| 5. Finish | the indexer | The vault's `Released` event at a final block moves `outbound` to `outside`, once, and finishes the row |

**The typed data** names a summary in words ("Withdraw 100 tokens to this wallet"), the account, the destination, the amount, a nonce and an expiry, under the domain `The Descent`, version 1, the chain id and the vault's address. The server writes it; no request can supply any part of it. The page has no field for an amount or an address.

**Statuses.** `awaiting_signature`, then `review` or `approved`, then `sent`, then `finished`. Or `expired` (never signed) or `cancelled` (reservation returned).

### The rules

| Rule | Refusal | Where it is checked |
|---|---|---|
| A vault is configured | `no_vault` (503) | asking |
| Withdrawals are not paused | `withdrawals_paused` (503) | asking, signing, and the signer |
| The account has a linked wallet | `no_wallet` | asking |
| No hold: 72 hours after a wallet is linked to an account it did not come with | `wallet_on_hold`, with `until` | asking and signing |
| At least 1 token, at most 100,000 | `too_small`, `over_limit` | asking |
| 100,000 an account a UTC day | `over_daily_limit` | asking, and again when reserving |
| 1,000,000 a UTC day for everyone | `over_global_limit` | asking, and again when reserving |
| The coin is there | `insufficient_funds` (402) | asking, and the ledger when reserving |
| The linked wallet signed exactly this | `bad_signature` (401) | signing |
| The wallet has not changed since asking | `wallet_changed` | signing |

**The hold.** Migration 0017 adds `accounts.wallet_linked_at`, set only when a wallet is linked to an account that had a different one or none. An account a wallet signed in to create came with its wallet, and has no hold. Linking the same wallet again changes nothing.

**The day.** The limits count withdrawals by the UTC day they were signed. The vault counts its own total by the UTC day of the release, so near midnight the two can disagree. The vault then refuses, and the signer tries again later.

**One at a time.** An account has at most one withdrawal waiting for a signature. Asking again replaces it.

**Review.** A person looks first at a withdrawal:
- over 25,000 (the owner's number);
- from an account less than a day old (the plan's "account age");
- from an account related, by the marks of decision 0044, to another account that withdrew in the last day.

The player is told only that a person looks first, never why. The why would say what ties accounts together.

### The signer

- **What it is:** `npm run signer`, the only process with the operator key. The API never has it.
- **Where the key lives:**
  - **On testnet:** in `services/game-api/.env.signer`, which Git ignores. The owner fills it in, for an operator wallet made only for this. The signer takes the key out of its environment as it reads it, and logs only one-line error summaries.
  - **Locally:** `SIGNER_UNLOCKED_ACCOUNT` names one of Anvil's unlocked accounts, so no key exists. It is refused on any other chain.
- **At start:** it refuses to run unless its account holds the vault's operator role. It takes a lock, so a second copy waits.

**Nothing is paid twice, and nothing is returned that could still be paid:**
1. **Written down first.** Each release is signed, and its hash, nonce and signed bytes are written to the row before broadcasting. The write is conditional: if a person cancelled the withdrawal, or withdrawals were paused, it is not written and nothing is sent.
2. **Broadcast again.** A release with no receipt is broadcast again from the bytes written down. A crash between writing and broadcasting loses nothing.
3. **Given up only when proven dead.** A release with no successful receipt is given up only when three things hold:
   - its nonce was spent without it by some block. Either its receipt says it reverted there, or the operator's nonce at a recent pinned block had passed it;
   - that block is now final, with the hash it had when the signer saw it;
   - the vault still says the withdrawal was not paid.

   Nothing can mine it after that. Only then does the row go back to `approved`, to be sent again or cancelled. A sighting the chain takes back in a reorganisation is forgotten.

   Every read is of a block header or of state at a recent block. The testnet's public RPC refuses state at the finalized block ("historical state is not available"), so a proof that read the operator's nonce there could never finish.
4. **Checked before sending.** The vault is asked whether the id is already paid, and the call is simulated. A release the vault would refuse waits a minute and is tried again. The vault can refuse because it is paused or past its limits.
5. **The vault's own guard.** `release` pays each id at most once, however often it is sent.

The signer builds every field of its transaction itself: the pending nonce, the estimate plus a fifth, and the chain's current fees. What it writes down is exactly what it broadcasts.

### The indexer finishes it

The indexer now reads the vault's `Released` events in the same blocks as the token's transfers:
- **A release matching its withdrawal** by id, wallet and amount, while the withdrawal holds a reservation, moves `outbound` to `outside` and finishes the row. It is keyed on the event, like a deposit, and on the withdrawal id in the ledger.
- **Anything else pauses withdrawals** and writes nothing to the ledger: an unknown id, the wrong wallet or amount, or a cancelled or expired withdrawal. The same goes for a withdrawal paid while still in review, which is finished, since the chain says it was paid. Only the operator key can produce any of these.

### The desk

`npm run withdrawals -- list | approve | reject | cancel | pause | resume`, for the person who looks after withdrawals:
- **`reject`** returns a reviewed withdrawal's coin.
- **`cancel`** returns an approved one with no release out. With a chain configured, it first asks the vault whether the id was paid, and refuses if it was.
- **`pause` and `resume`** set and clear the flag that the endpoints and the signer obey. Reconciliation (10f) sets it on its own.

### What the game can ask

- **`POST /v1/wallet/withdrawals`:** ask for a withdrawal. The answer includes the code and the page to sign on.
- **`GET /v1/wallet/withdrawals`:** the account's withdrawals, the rules in whole tokens, what it withdrew today, any hold, and whether withdrawals are open.
- **`GET /v1/wallet/withdrawals/:id`:** follow one, with an explorer link once it is sent.

## Tests

| Suite | What it covers |
|---|---|
| `test/withdrawals.test.ts` (18) | The flow and the typed data. Retries. Signatures from another wallet, for a changed amount, or for another withdrawal. A changed wallet. Expiry. The hold. Every limit. The three reasons for review, never shown to the player. Approve, reject, and the refusal to cancel a release that is out. Pausing. The indexer finishing once, and pausing on a release nobody asked for or one paid before review |
| `npm run test:chain` (8 new), against Anvil | The service's hand-written vault interface against the built contract. A withdrawal paid and finished once final. A crash between writing down and broadcasting, recovered with nothing paid twice. A paused vault, waited out. A release whose nonce was taken, given up only once final and then paid once. A sighting the chain took back, made with Anvil's snapshots, forgotten, and the written-down release paid once. A smart-contract wallet signing for its own withdrawal. A release nobody asked for pausing everything |

**Breaking the code on purpose.** Seven deliberate breaks were each caught:
- accepting any wallet's signature;
- skipping the hold;
- allowing a release that is out to be cancelled;
- the indexer ignoring the amount;
- never broadcasting a written-down release again;
- trusting a sighting after the chain took its block back;
- giving a release up before its sighting is final.

**Live, on this machine:**
1. The deploy script put the contracts on Anvil, with a separate operator account.
2. The API, the indexer and the signer ran as three processes.
3. A wallet signed in and deposited 50,000, credited once final.
4. It withdrew 1,000, signed through Anvil's `eth_signTypedData_v4`, which a browser wallet answers. The account was new, so it waited for review.
5. The desk approved it. The signer sent it within a second, and the indexer finished it once final.
6. A second withdrawal was signed on the real `/withdraw` page in the browser, with a stand-in wallet relaying to Anvil, and paid the same way.
7. A third was rejected on the desk, and its coin came back.
8. Pausing refused a new withdrawal until it was resumed.

## Consequences

- **The numbers are placeholders.** The limits, the hold, the review threshold and the one-day account age are testnet numbers, for the owner to set before mainnet.
- **Review needs a person.** Every withdrawal from a new account waits for one. On the testnet that is the owner, through the desk.
- **The operator wallet needs gas.** The signer pays in testnet ETH from the official faucet. A release refused for gas waits, broadcast again each half minute, and holds the rest back until the wallet is funded.
- **A release stuck below the fee** holds the queue too. The signer does not yet replace a stuck transaction at a higher fee. On this chain's sequencer a transaction is accepted or refused at once, so this should not arise. If it does, it shows as a withdrawal `sent` with no receipt.
- **Reconciliation (10f)** checks the books against the chain on a schedule and pauses on any difference, including the one an unknown release leaves.
- **Running it on the testnet** waits for 10b.
