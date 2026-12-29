# Phase 10 plan: Robinhood Chain testnet

Date: 6 October 2026
Status: **Superseded on 29 December 2026** by the [Solana plan](SOLANA_PLAN.md) ([decision 0075](decisions/0075-the-token-moves-to-solana.md)). 10b is cancelled. Accepted as the plan. The owner took all four decisions at the end on 6 October 2026, each as recommended.

**Progress:**
- **10a is built:** the token and the vault, tested and deployed to a local Anvil chain ([decision 0046](decisions/0046-the-token-and-the-vault.md)).
- **10b waits for the owner's testnet wallet.**
- **10c is built:** wallet sign-in through the browser, against a local server and Anvil ([decision 0047](decisions/0047-wallet-sign-in.md)). Its testnet run waits for 10b.
  - **Added:** the game shows the whole address to confirm, not only the short form.
  - **Added:** a run reads a stale holding again until the indexer (10d) keeps holdings fresh.
  - **Added:** tests and tools keep a session file of their own.
- **10d is built:** the deposit indexer, against Anvil ([decision 0048](decisions/0048-the-deposit-indexer.md)). Deposits are credited once at the finalized block, with a reorg tripwire.
  - **Added:** the treasury minted into the vault is matched to the ledger's own genesis entry, once.
  - **Added:** releases and vault burns are recorded for 10e and 10f to match.
- **10e is built:** withdrawals and the signer, against Anvil ([decision 0049](decisions/0049-withdrawals-and-the-signer.md)). Each is signed by the linked wallet, reserved, released once and finished at the finalized block.
  - **Added:** the coin is reserved when the wallet signs, not when the game asks, so an unsigned withdrawal holds nothing.
  - **Added:** a release is written down before it is broadcast, and given up only once its nonce is final and the vault says it is unpaid.
  - **Added:** the indexer pauses withdrawals on a release that matches no withdrawal.
  - **Added:** a desk for the person who reviews: list, approve, reject, cancel, pause and resume.
- **10f is built:** burns settled on chain and reconciliation, against Anvil ([decision 0050](decisions/0050-burns-and-reconciliation.md)). With a vault the sinks' burns wait in `burn_pending` until the signer burns them in batches; the books are checked against the chain at the indexer's cursor, and any difference pauses withdrawals and the signer.
  - **Changed:** the testnet's public RPC keeps no state at the finalized block, so reconciliation walks back from the newest block through the Transfer logs, and the signer proves a call dead from a sighting at a recent block (decision 0049 updated).
  - **Added:** nothing is compared until the treasury's mint into the vault is final. The live run found the need.
  - **Added:** a batch is capped at the vault's daily burn total; pausing stops burns as well as releases.
- **10g is built:** the game's vault page, against a local server, indexer and signer ([decision 0051](decisions/0051-the-vault-page.md)). VAULT in the main menu shows the balances, the vault's address, the deposits and withdrawals with links on chain, and the warnings; a withdrawal takes two clicks and the wallet's signature in the browser.
  - **Added:** the page works out how much a player may deposit and still keep the 50,000 the entry needs.
  - **Added:** `tools/vault_smoke.tscn`, the game's own vault code run against a live server: signed in, deposited, withdrew and saw it arrive.
- **Phase 10 is built locally.** Everything left is 10b, the testnet, which waits on the owner's wallets.
- **Not yet:** no contract is on the testnet, and no key exists.

## What Phase 10 is for

**From the roadmap:**
- contracts built with Foundry from reviewed libraries;
- an ERC-20 test token on Robinhood Chain Testnet;
- wallet challenge login;
- deposit indexing, withdrawals and reconciliation;
- testnet explorer links.

**Acceptance (roadmap):** deposits and withdrawals reconcile exactly once, secrets remain server side, and all contract tests pass.

**Left to Phase 10 by earlier decisions:**
- **Entry from the chain:** the indexer fills `wallet_holdings` from the chain, so the 50,000 entry holding is read from the chain rather than written by a test (decision 0014).
- **Wallet-only accounts:** outside local play and CI, a wallet becomes the only way to get an account, and `allowAccountsWithoutWallet` turns off (decision 0014).
- **The rest of the supply:** whether the other nine tenths is ever minted (decision 0013).

**Not in Phase 10:**
- anything on mainnet;
- a token sale or liquidity;
- settling the Night Market on chain;
- gameplay on chain;
- server-authoritative simulation, which is Phase 11.

The official pages were read on 6 October 2026, and the testnet's block time and finality were measured. Both are recorded in [OFFICIAL_CHAIN_REFERENCES.md](OFFICIAL_CHAIN_REFERENCES.md).

## What exists to build on

| Piece | Where | State |
|---|---|---|
| Ledger: one capped asset, double entry, append only, idempotency keys | `migrations/0002`, `src/economy/ledger.ts` | Built. Base units in `numeric(78,0)`; 18 decimals, a placeholder |
| Genesis: the 100M treasury allocation minted, the rest not | `migrations/0003` | Built, off chain only |
| A wallet on each account, `wallet_holdings`, `recordHolding`, `linkWallet` | `migrations/0004`, `src/economy/entry.ts` | Built; filled only by tests and `dev:grant` |
| The entry rule: 50,000 held, observations fresh for 600 s | `src/economy/entry.ts` | Built; `allowAccountsWithoutWallet` is on |
| Opaque sessions, refresh tokens, device sign-in | `src/auth/` | Built. Wallet sign-in issues the same sessions |
| Related-account marks | `src/accounts/marks.ts` | Built (decision 0044); useful for withdrawal risk rules |
| A client with no keys and a balance the server owns | `game_api.gd`, `RemoteEconomyProvider` | Built |
| Environment names | `.env.example` | `CHAIN_*`, `TOKEN_CONTRACT_ADDRESS`, `DEPOSIT_CONTRACT_ADDRESS`, `DEPOSIT_CONFIRMATIONS`, `SIGNER_KEY_ID` |

## The design

### Custody: one vault, mirrored by the ledger

The game keeps every in-game token in one contract, the **vault**.

**The ledger** keeps doing what it does now. Every balance, spend and trade between players stays off chain and instant.

**The chain sees only what crosses the boundary:**
- **Deposits:** a wallet sends tokens to the vault.
- **Withdrawals:** the vault sends tokens to a wallet.
- **Burns:** the vault burns what the sinks burnt, in batches.

**Four new purses, in one migration:**
- `outside`: the ledger's picture of every token on chain that is not in the vault. A deposit moves tokens from `outside` to a player's purse; a withdrawal moves them back.
- `outbound`: withdrawals reserved and not yet confirmed on chain.
- `burn_pending`: what the sinks burnt that the vault has not burnt yet. Settling a batch turns it into a true burn, an entry with no destination.
- `suspense`: tokens that reached the vault from an address no account owns.

**The invariants.** Reconciliation checks them at a block the chain can no longer change:
1. The vault's token balance equals the sum of every purse except `outside`.
2. The token's total supply equals the sum of every purse, `outside` included.
3. Every credited deposit has exactly one matching Transfer log. Every finished withdrawal has exactly one matching `Released` event.

**Attributed by the sending wallet, not by an address per player.** Deposit addresses per player would let anyone deposit from anywhere, but every address needs sweeping, with gas and a key. Attributing a deposit by the wallet it came from is simpler, and it is the wallet the player signed in with.

### The contracts (`contracts/`, Foundry)

#### `DescentToken`: an OpenZeppelin ERC-20

- **Cap:** 1,000,000,000, hard in the contract (`ERC20Capped`).
- **Burnable** (`ERC20Burnable`): the vault burns its own balance.
- **Minting:** owner decision 1. The recommendation for testnet:
  - 100M minted to the vault at deployment as the treasury allocation, matching the ledger's genesis;
  - a `MINTER_ROLE` held by the testnet admin, which can never pass the cap.
- **No pause, no upgrade proxy and no blocklist on the token.** Freezing a token everyone holds is a power nobody should have to trust. Emergency stops live on the vault.
- **Name and symbol:** placeholders, "Descent Test Token" and `tDESCENT`, until the owner names it.

#### `DescentVault`: holds the game's tokens

- **`release(id, to, amount)`** sends a withdrawal. Only the operator can call it.
  - It refuses an `id` it has seen before, so a withdrawal is paid at most once however often it is sent.
  - It refuses past a per-release maximum and past a daily total.
- **`settleBurn(batchId, amount)`** burns from the vault's own balance. Only the operator can call it, once per batch id, and never past a daily burn total. That last limit was added in 10a: without it, a stolen operator key could burn the whole vault in one call.
- **`pause()`:** the guardian can pause, which stops releases and burns. Only the admin unpauses.
- **Limits:** set by the admin. On mainnet the admin would be a multisig behind a timelock; on testnet it is the deployer.
- **Deposits need no function.** A plain ERC-20 transfer to the vault is a deposit, and any wallet app can make one. The token's own Transfer event is what the indexer reads.
- **Mistakes:**
  - The vault refuses ETH.
  - The admin can return any other token sent to it by mistake, but never the game's own.
- **Not upgradeable.** A flaw means a new vault and a move. That is slower, which is the point.

#### Roles on testnet

| Role | Can | Held by |
|---|---|---|
| Admin | grant roles, set limits, unpause | the deployer wallet, the owner's |
| Operator | release withdrawals, settle burns | the server's signer key |
| Guardian | pause | the deployer, and later a monitoring job |
| Minter, if kept | mint up to the cap | the deployer |

#### Contract tests (Foundry)

- **Unit tests:** every role and every refusal.
- **Fuzz tests:** amounts.
- **Invariant tests:**
  - supply never passes the cap;
  - a release id is never paid twice;
  - the daily total is never exceeded;
  - a paused vault moves nothing.

### Wallet sign-in

The game uses EIP-4361, Sign-In with Ethereum, and never holds a wallet, a key or a signing library.

1. **A sign-in code.** The game asks the server for two codes: a secret device code it keeps, and a short code to show. This is the device grant of RFC 8628.
2. **The browser.** The game opens the player's browser at `/connect`, a page the game server serves, which shows the same short code.
3. **Signing.** The page:
   - connects a browser wallet, found through EIP-6963;
   - asks the server for a SIWE message bound to the page's domain, chain 46630, a single-use nonce and a short expiry;
   - has the wallet sign it.
4. **Checking.** The server checks the message and the signature. Smart-contract wallets are checked through ERC-1271 and ERC-6492, which matters on a chain that features ERC-4337 accounts.
5. **The session.** The game polls with its device code and receives an ordinary session for the account that owns the wallet.
   - A new wallet gets a new account.
   - A player already signed in on a device account can link the wallet to it instead.

**Points that matter:**
- **No wallet code in the game.** The page is plain HTML and a little script. It is served by the game server with a strict content security policy and no third-party scripts.
- **Phishing:** the short code must match what the game shows, and the SIWE domain binding makes wallets warn on a look-alike site.
- **Phone wallets**, Robinhood Wallet among them, need WalletConnect, a third-party relay with its own project id. That is owner decision 2.
- **Device accounts** remain for local play and CI. On the testnet server `allowAccountsWithoutWallet` turns off, so an account without a wallet cannot start a run.
- **The entry holding:**
  - At sign-in, the server reads the wallet's balance at the `safe` block and records it with `source: 'chain'`.
  - The indexer refreshes it on every Transfer that touches a linked wallet.
- **Prompts:** a player sees a wallet prompt to sign in and to deposit, and never during play. Spending stays on the ledger, as the token document asks.
- **ERC-4337 later:** the chain's support could sponsor the gas for a deposit, so a player needs no ETH. That is later work, not Phase 10.

### Deposits

**The indexer** is a worker process.
- It reads the token's Transfer logs with `eth_getLogs`, up to the credit horizon.
- It keeps a cursor in Postgres.
- It holds a database lock, so only one runs at a time.

**The credit horizon** is a block the chain cannot take back. It is owner decision 4.
- **Recommended:** `finalized`, measured at about 16 minutes behind the head.
- **Why it is safe:** nothing below the horizon can reorganise, so a credit never has to be undone.
- **A tripwire anyway:** the indexer stores each block hash it has passed, and stops loudly if one ever changes.

**A Transfer into the vault from a linked wallet** credits that wallet's account once.
- The ledger entry's idempotency key is `deposit:46630:<tx hash>:<log index>`.
- The ledger's existing unique index makes a second credit impossible, whether from a rescan, a restart or a second indexer.

**A Transfer from an address nobody has linked**, such as an exchange or a mistake, goes to `suspense`. Reconciliation counts it, and it waits for a person to decide.

**The server never takes a transaction hash from a client as proof.** It credits only what its own indexer read from the chain, as the token document requires.

**The vault page warns before a deposit** that leaves less than 50,000 in the wallet. The holding is the ticket and the deposit is the money (decision 0014), so emptying the wallet into the vault would stop a player starting runs.

**`DEPOSIT_CONFIRMATIONS` is replaced by `DEPOSIT_CREDIT_AT`**, set to `finalized` or `safe`. Twelve blocks on this chain last under two seconds.

### Withdrawals

1. **The request.** The player asks to withdraw an amount, with an idempotency key.
2. **The checks:**
   - **The wallet's own word:** the linked wallet signs the withdrawal itself (amount, nonce, expiry, as EIP-712 typed data) on the same browser page as sign-in. A stolen session can play and spend, but it cannot withdraw.
   - **Destination:** only the linked wallet, never an address typed in. A recently changed wallet puts a hold on withdrawals, so a stolen session cannot be cashed out to a new address.
   - **Balance.**
   - **Limits:** per withdrawal, per account per day, and for all accounts per day.
   - **Risk:** the account's age, and the related-account marks from decision 0044.
3. **The reservation.** The server moves the amount from the player's purse to `outbound`, in the same transaction that writes a `withdrawals` row. Above a review threshold the row waits for a person.
4. **The release.** A signer process, the only process with the operator key, sends `release(id, wallet, amount)` and records the transaction hash.
5. **Finishing.** The indexer sees `Released(id)` at the horizon and finishes the withdrawal: `outbound` to `outside`, once, keyed by the withdrawal id.
6. **A failed release** is retried later. A release can fail because the vault is paused or past its daily total.
   - A withdrawal is cancelled and its reservation returned only when the vault says its id was never used.
   - The signer's own transaction must also be provably dead: confirmed failed, or replaced at its nonce.

**Gas:** the signer's wallet pays, in testnet ETH from the official faucet, and its balance is watched.

**The limits are placeholders.** They are owner decision 3.

### Burns and the treasury

- **Sinks** keep their split. The burnt share goes to `burn_pending` instead of straight to a burn.
- **Settlement:** a job burns the pending total on chain with `settleBurn`, once a day or past a threshold. It records the batch with its explorer link, so every burn can be audited on chain.
- **Local play** settles at once, with no chain.
- **The treasury** stays a purse inside the vault. Contract payouts move tokens from it to players off chain, as now. Tokens leave the vault only by withdrawal.

### Test tokens for testers

Once a wallet is the only way in, a tester needs 50,000 in their wallet to start a run.
- **On testnet, the mint role provides it.** The admin mints test tokens straight to a tester's wallet, within the cap.
- **The indexer mirrors every mint it sees.** A mint to anyone but the vault lands in the ledger's `outside` purse, so the second invariant still holds. The vault's own burns settle `burn_pending` the same way.
- **The treasury is never used for this.** It stays what contracts and bounties pay from.

### Reconciliation

- **When:** a job checks the three invariants at the horizon block every few minutes and after every settlement. `npm run reconcile` runs it by hand.
- **On any difference** it stops withdrawals, both the signer and the endpoint, and raises an alert. Only a person restarts them.
- **A second provider:** a second RPC, Alchemy if the owner gets a key, is asked for the same finalized block hash. One provider then cannot feed the indexer a story on its own.

### The game

**A vault page in the menu** shows:
- the linked wallet, shortened;
- the coin balance the server reports;
- where to deposit: the vault's address, with copy and explorer buttons;
- deposits and withdrawals, each with its state and an explorer link;
- a withdrawal form that takes two clicks.

**Sign-in with a wallet** goes on the start screen and opens the browser, as above.

**Chain details** come from a new `/v1/chain` endpoint: the chain id, the explorer, the token and vault addresses, and decimals.
- The game ships with none of them.
- The game never talks to the chain itself.

## Milestones

| | Milestone | Needs | Acceptance |
|---|---|---|---|
| 10a | Contracts, on a local chain | Foundry, OpenZeppelin | The Foundry suite passes: unit, fuzz and invariant tests. The deploy script runs against Anvil |
| 10b | Testnet deployment | the owner's testnet wallet, and testnet ETH | Token and vault are on 46630 and verified on the testnet explorer, with their addresses in `contracts/deployments/46630.json` |
| 10c | Wallet sign-in | viem | Sign-in with a browser wallet works against Anvil and testnet. Replayed, expired, wrong-chain and wrong-domain messages are refused, and an ERC-1271 wallet is accepted |
| 10d | Deposit indexer | nothing new | Each deposit is credited exactly once across restarts, rescans and two indexers. Unlinked deposits wait in suspense. Holdings fill `wallet_holdings` |
| 10e | Withdrawals and the signer | the signer key, on the server only | Each withdrawal is reserved, released and finished exactly once. Failures are retried, a cancellation happens only when provably unpaid, and limits and review hold. A withdrawal the wallet did not sign is refused |
| 10f | Burns and reconciliation | nothing new | The invariants hold after a scripted day of deposits, spends, withdrawals and settlements, and a planted difference stops withdrawals |
| 10g | The game's vault page | nothing new | A player signs in, deposits, sees the credit, withdraws and sees it arrive, with an explorer link at every step. Captures are reviewed |

Each milestone ends with the usual summary, files, verification, limits and next step, and keeps the game runnable offline.

## Tests

- **Contracts:** `forge test` in `contracts/`, run in CI.
- **The service's chain code:** a separate vitest project, `npm run test:chain`.
  - It starts Anvil, deploys the real contracts, and runs the real indexer and signer against them.
  - Reorganisations are rehearsed with Anvil's snapshots.
- **Chain-free suites:** the main service suite (`npm test`) and the Godot suite stay free of any chain. `CLAUDE.md` requires core gameplay to be testable without a wallet or a live chain.
- **A live testnet smoke** (`npm run chain:smoke`):
  - it prints the vault's address and waits, like the market smoke;
  - the owner sends a deposit from a browser wallet, so no second key is needed;
  - it checks the credit at the horizon, makes a withdrawal and watches it arrive;
  - it ends with a clean reconciliation.
- **New cheat tests**, each of which must fail:
  - credit a deposit twice;
  - claim someone else's deposit;
  - report a fake transaction hash;
  - withdraw to another address;
  - withdraw with a session but no signature from the wallet;
  - withdraw past a limit;
  - replay a sign-in.

## Dependencies, and why

| Dependency | For | Why this one |
|---|---|---|
| Foundry (forge, cast, anvil) | building, testing and deploying the contracts; a local chain for the service's chain tests | The token requirements name it: "Use Foundry tests". It is a toolchain, shipped in neither the game nor the service, and CI pins its version |
| OpenZeppelin Contracts 5.x, pinned to a release | the ERC-20, roles and pausing | The requirements say "Use a reviewed OpenZeppelin ERC 20 base" |
| viem 2.x, service only | RPC calls, decoding logs, sending transactions, SIWE messages, checking signatures including ERC-1271 | One typed library covers the indexer, the signer and sign-in. It is maintained and named in the chain's own docs. ethers v6 would also do, with SIWE from a second package |
| WalletConnect (Reown), only if decision 2 says so | phone wallets on the sign-in page | A third-party relay with its own project id |

Nothing chain-related goes into the Godot project.

## Keys

| Key | Where it lives | Who sees it |
|---|---|---|
| Deployer and admin (testnet) | the owner's machine, in a Foundry encrypted keystore (`cast wallet import`) | the owner only: never the repository, a prompt or a chat |
| Operator (testnet) | a git-ignored env file, read only by the signer process | nobody else; the API process never has it |
| Operator (mainnet, later) | a cloud KMS that signs without revealing the key | nobody |
| Alchemy API key, if used | the server's env | server side only, because it is a privileged key |

`SIGNER_KEY_ID` keeps its meaning: the name of the key in the secret manager, never the key itself.

## Risks

- **The signer key is the soft spot.** Whoever holds it can release up to the vault's daily total each day until the guardian pauses. The vault's limits bound that loss, which is why they live on chain and not only in the server.
- **The public RPC is rate limited** and "not for production". Polling logs every few seconds may hit the limit; an Alchemy key is the fallback.
- **The refresh token sits in a plain file**, `user://session.cfg`. Once an account holds tokens that can leave the game, that file is worth stealing.
  - A wallet signature on every withdrawal means a thief with the file cannot take tokens out. They could still spend them in the game.
  - Keeping the token in the operating system's keyring needs native code Godot does not have. It belongs on the list before mainnet.
- **Withdrawals let in-game coin leave the game.** Contract rewards earned by play become transferable tokens.
  - On testnet they are worth nothing.
  - Before mainnet, this joins the legal review list, with the entry holding, contracts, the market and re-rolls (decisions 0014, 0037, 0043 and 0045).
  - Whether withdrawals need identity checks joins the same list.
- **On mainnet the entry holding needs tokens in wallets.** The only tokens minted are the treasury's, inside the vault, and playing is the only way to earn. On testnet the mint role fills testers' wallets. On mainnet, only the decision about the other 900 million can, as the bible's tokenomics section sets out.
- **Testnets reset and faucets run dry.** The deploy script and the indexer start from a configured block, so a redeployment is a configuration change.
- **Where the testnet server runs is not decided.** A wallet page needs HTTPS anywhere but localhost. Until there is a host, the service runs on this machine against the real testnet, and `http://127.0.0.1` is enough for browser wallets.
- **A change from `TECHNICAL_ARCHITECTURE.md`, flagged.** The page puts the indexer in its own `services/indexer/`. This plan puts the indexer, the signer and the reconciler in `services/game-api` instead, as worker processes.
  - They share the ledger's code and its migrations.
  - They run as separate processes with separate secrets, which is the isolation that matters.
  - The architecture page would change with 10d.

## Decisions for the owner

**Decided on 6 October 2026.** The owner chose the recommendation in all four:
- **Minting:** capped at 1B; 100M minted to the vault; a capped mint role on testnet.
- **Sign-in:** browser wallets first, WalletConnect later.
- **Withdrawals:** the guarded placeholders.
- **Deposits:** credited at `finalized`.

The options as they were put:

1. **Minting.**
   - **Recommended:**
     - a capped token of 1B;
     - 100M minted to the vault at deployment, matching the ledger;
     - a mint role kept by the testnet admin, which can never pass the cap.
   - **Alternatives:**
     - mint all 1B at once, with no mint function;
     - mint 100M with no mint function ever, which changes the cap in decision 0013 to 100M.
   - Mainnet is decided separately, with an audit.
2. **Wallet sign-in.**
   - **Recommended:** the browser page with browser wallets now; WalletConnect, for phone wallets and Robinhood Wallet, later.
   - **Alternative:** WalletConnect from the start, which is a third-party service.
3. **Withdrawal rules.** The recommended placeholders:
   - a signature from the linked wallet on every withdrawal;
   - linked wallet only;
   - a 72-hour hold after a wallet change;
   - at most 100,000 per withdrawal, and 100,000 per account per day;
   - 1,000,000 a day for all accounts, also enforced by the vault;
   - a person reviews anything over 25,000.
4. **When a deposit counts.**
   - **Recommended:** at `finalized`, about 16 minutes.
   - **Alternative:** at `safe`, about 11 minutes.

**Also needed for 10b, from the owner and nobody else:**
- **A testnet wallet:** a new wallet used only for the testnet. Fund it from the official faucet, `faucet.testnet.chain.robinhood.com`, and import it into a Foundry keystore on the owner's machine. The owner runs the deploy command; the key never appears in the repository, a prompt or a chat.
- **Optional:** an Alchemy API key for the testnet, kept in the server's `.env`.
- **The token's name and symbol**, or approval of the placeholders.
