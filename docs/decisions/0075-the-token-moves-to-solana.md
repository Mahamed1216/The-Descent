# 0075: The token moves to Solana

Date: 2026-12-29
Status: Accepted. The owner asked for the move on 2026-12-29. The same day the owner settled supply, decimals and who pays for withdrawals. Built by the [Solana plan](../SOLANA_PLAN.md).

## Context

Phase 10 built the token, vault, wallet sign-in, indexer, signer, reconciliation and vault page for Robinhood Chain, an Ethereum layer 2, and tested them on a local chain. The testnet deployment (10b) never ran, so nothing exists on a public chain.

## Decision

- **Solana replaces Robinhood Chain.** The token is a Solana token and the vault a Solana program. The game does not support two chains.
- **Devnet first.** Mainnet stays refused by the service and unauthorised.
- **The safety rules carry over unchanged:** the ledger is the authority, deposits are credited once, withdrawals are signed and paid once, the vault enforces its own limits, and any difference pauses withdrawals.
- **Supply:** a hard cap of a billion, all minted once. 100M goes to the vault as the treasury and 900M to the open market, not to a wallet the owner holds. The mint authority is then given up for good.
- **6 decimals.**
- **The player pays** the network costs of a withdrawal.
- **10b is cancelled.** The Ethereum code stays until its Solana replacement passes equal tests, and is then removed.

## What this replaces

| Decision | What changes |
|---|---|
| 0013 | 18 decimals become 6. The billion cap stands, but the 900M is now minted, for the open market |
| 0046 | The Solidity token and vault. The vault's rules stand |
| 0047 | Ethereum sign-in. The browser device flow stands |
| 0048 | Reading `Transfer` logs. Crediting once, at finality, stands |
| 0049 | EIP-712 and nonces. Signed, limited, once-only withdrawals stand, but the player signs and pays for the transaction itself |
| 0050 | Walking back through logs. Batched burns and the pause stand |
| 0051 | Chain names and links on the vault page |

Those records stay as written: they describe the code until each milestone replaces it.

## Consequences

- Contract tests, the chain suite and the chain-facing service code are rewritten, and the vault needs a fresh security review.
- No mainnet launch, sale or pool is authorised by this. Those, with legal advice, remain the owner's.
- Every stored amount and address format changes, in one migration.
- Rust and Anchor join the toolchain; Foundry and `viem` leave it.
