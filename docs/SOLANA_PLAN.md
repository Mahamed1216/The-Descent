# Solana plan: moving the token off Robinhood Chain

Date: 29 December 2026
Status: The move itself is the owner's decision ([0075](decisions/0075-the-token-moves-to-solana.md)). The owner settled supply, decimals and withdrawal costs the same day (see the end). Nothing below is built.

**Replaces** milestone 10b (the Robinhood testnet deployment), which never ran. No contract was ever on a public chain, so there are no tokens, holders or balances to migrate.

## What stays

The ledger's rules do not depend on the chain, and none of them is weakened:

- the server's double-entry ledger is the authority, and the client never decides a balance;
- one vault holds every in-game token, and the chain sees only deposits, withdrawals and burns;
- a deposit is credited once, from what the indexer reads at a final block;
- a withdrawal goes only to the linked wallet, which signs each one, and is paid at most once;
- the limits, the 72-hour hold, the review desk and the pause on any difference;
- the operator key lives only in the signer's process;
- the browser sign-in with a short code, confirmed in the game;
- the local mock economy, so gameplay needs no wallet or chain.

The game client barely changes: the text naming the chain, the address and signature formats, and the explorer links.

## What cannot be carried over as it is

| Today | Why it breaks on Solana | What replaces it |
|---|---|---|
| 18 decimals | Solana token amounts are unsigned 64-bit. A billion tokens at 18 decimals is 10^27, and the most that fits is about 1.8 x 10^19 | 6 decimals; every stored amount is rescaled |
| Addresses and hashes lowercased everywhere, and checked against `0x...` | Solana addresses and signatures are base58, where case matters: lowercasing one makes a different address | Kept exactly as given, and checked by decoding to 32 or 64 bytes |
| `DescentVault.sol` | Solidity does not run there | An Anchor program with the same rules |
| A cap written into the token contract | A standard Solana token has a mint authority and no cap | All 1B minted once, then the mint authority given up for good |
| `released[id]` inside the vault | Solana programs keep state in accounts | One receipt account per withdrawal and per burn batch, whose address comes from the id. It can be created only once |
| The indexer reads every `Transfer` log by block range | There is no log query of that kind | Read the vault token account's own finalized transactions, in order, and work out each transfer from the transaction |
| `outside` follows every mint and burn on the token | Following every holder's transactions is not practical | `outside` is checked against total supply less the vault's balance; burns by holders are booked from the supply |
| The signer proves a lost call dead by its nonce | There is no account nonce | A transaction expires with its blockhash. It is dead once the finalized block height has passed its last valid height and no receipt account exists |
| Ethereum sign-in and EIP-712 withdrawals | Different wallets and signatures | Sign In With Solana, a plain-text message the service verifies itself. A withdrawal is signed as the transaction itself (below) |
| Smart-contract wallets sign through ERC-1271 | A Solana multisig cannot sign a message | Refused, with a clear reason |
| Chain ids 31337, 46630 and 4663 | Solana has clusters | Local validator, then devnet. The service checks the cluster's genesis hash and refuses mainnet |

One open problem goes away: the Robinhood testnet's RPC refused more than half of the holding reads at `safe`. Solana serves balances at `finalized` directly.

## The vault program

The same powers and limits as [decision 0046](decisions/0046-the-token-and-the-vault.md):

- `release`: needs the operator's signature, once per id, to the linked wallet's token account, within the per-release and daily limits. The player's wallet signs too, and pays the network costs;
- `settle_burn`: operator only, once per batch, within the daily burn limit;
- `pause` by the guardian, `unpause` and `set_limits` by the admin;
- `rescue` for any token except the game's.

**Checks Solana adds:** every account passed in is verified by owner, mint and derived address. The program accepts the one mint fixed at setup and refuses one with a freeze authority, since that could lock the vault. Events are emitted as inner instructions, because plain logs can be truncated.

**Upgrades:** today's vault cannot be upgraded, and that rule holds. Solana programs can be until that right is removed. The owner's wallet keeps it on devnet; it must be removed, or put behind a multisig and a delay, before any mainnet.

## A withdrawal the player pays for

The owner decided that the player pays the network costs. On Solana the payer must sign the transaction, so the order changes:

1. The game asks, and the service checks the limits, hold and review rules as now.
2. On the browser page the service gives the wallet the exact release transaction, with the player's wallet as the payer. The page shows the cost first, and says so if the wallet holds too little SOL.
3. The wallet signs. That one signature is both the player's consent and their payment.
4. The service checks that the signed transaction is exactly the one it wrote, reserves the coin, writes it down, adds the operator's signature and sends it.

**What this must keep:**
- The operator signs last and never hands out a transaction it has signed, so nothing can be sent behind the service's back.
- A transaction lasts only about a minute at most before it expires. A withdrawal that needs review is therefore signed after a person approves it, not before; the coin is reserved from the request's confirmation instead.
- One that expires costs the player nothing and is signed again.
- The costs are the network fee, the small deposit for the receipt, and a token account if the wallet has none.

Burns are the game's own, so the game pays for those.

## Milestones

| | Milestone | Done when |
|---|---|---|
| S1 | Toolchain and vault program, in `programs/` | Every rule in the Solidity suite has an equal test, including the adversarial and invariant ones, on a local validator |
| S2 | Units and addresses: a migration for decimals and base58, with the service's types and checks | The whole service suite passes; the migration rescales exactly, and stops if any amount would be rounded or any chain row exists |
| S3 | Sign-in: Sign In With Solana on the connect page | A browser wallet signs in; replayed, expired, wrong-domain and wrong-cluster messages are refused |
| S4 | Deposit indexer and holdings | Credited once through restarts, rescans and two indexers; nested transfers and several transfers in one transaction are read correctly |
| S5 | Withdrawals and the signer | Paid once through a crash at every step; an altered transaction is refused; the player pays and the operator's SOL is untouched; an expired one is signed again only after it is proven dead |
| S6 | Burns and reconciliation | Any injected difference pauses withdrawals |
| S7 | Vault page wording, cleanup | `vault_smoke` passes live; `viem`, `contracts/` and Foundry in CI are removed; bible, threat model and development guide are rewritten |
| S8 | Devnet | The owner deploys; every smoke passes on devnet, with links on Solana Explorer |

The Ethereum code stays until S7, so its tests are there to compare against and the service stays runnable. After that, Git history keeps it.

## New tools and dependencies, and why

- **Solana CLI, Rust and Anchor**, to build and test the program. Anchor's guide requires WSL on Windows, so these go in a pinned Docker image and nothing is installed on Windows itself. The same image runs the local validator that replaces Anvil.
- **`@solana/kit` and `@solana-program/token`**, replacing `viem`, in the service only.
- **No wallet library in the browser pages.** Wallets announce themselves through the Wallet Standard, which the pages can handle directly, as they do EIP-6963 now.

## Risks to prove early

- **Wallets that change a transaction.** Some add their own fee instructions before signing. The service must accept only an exact match, so test with real wallets in S5.
- **Sending to the vault from a wallet app.** The vault's address is derived and has no private key, and some wallets may warn or refuse. Test it with real wallets in S4. If they refuse, the browser page prepares the deposit for the wallet to sign.
- **Tokens sent to a second token account** owned by the vault would be missed by an indexer watching one account. Reconciliation must look for these.
- **Cost per withdrawal.** The receipt, and the player's token account if they have none, each need a small SOL deposit. Measure it in S1.
- **Devnet can be reset.** The genesis hash check and the indexer's cursor must stop on one rather than carry on.

## Decided by the owner on 29 December 2026

1. **Supply.** Hard cap of 1,000,000,000. The 900,000,000 outside the treasury goes on the open market, where anyone can buy and sell it, and not to a wallet the owner holds. This replaces decision 0013's rule that it is not minted.
2. **Decimals: 6.**
3. **The player pays** the network costs of a withdrawal.

**How this is built.** One deployment mints all 1B, puts 100M in the vault and 900M in a public trading pool, then gives up the mint authority for good. The same steps run on devnet, where testers buy from the pool with free SOL.

**Still the owner's, before any mainnet launch.** None is authorised yet, and none blocks S1 to S8:
- **Own pool or launchpad.** A pool of our own keeps the 100M treasury exact, but somebody must supply the SOL on the other side of it, and that amount sets the opening price. A launchpad such as pump.fun needs little money up front, but sets its own terms, and the treasury would have to be bought. Recommended: our own pool.
- **Whether the pool's liquidity is locked.** If it can be withdrawn, whoever holds it can empty the market. Recommended: locked for good, or for a long published term.
- **Legal advice** on selling the token, the 50,000 entry holding, paid re-rolls, and rewards that can be sold.
- **The 50,000 entry holding.** 900M covers at most 18,000 players holding 50,000 each, and its price in money will move with the market.

**Needed for S8, from the owner and nobody else:** a devnet-only wallet, funded from the official faucet, whose key never appears in the repository or a chat.

## Outside the code

- **The launch trailer** says "Built for Robinhood Chain" ([BETA_LAUNCH.md](BETA_LAUNCH.md)). It needs a re-cut before it is shown again.
- **Public posts** drafted from older material may still name Robinhood Chain.
