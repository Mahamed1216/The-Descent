# Official Chain References

## Solana

The target chain since [decision 0075](decisions/0075-the-token-moves-to-solana.md). Check the official pages again before configuring or deploying anything.

### Read on 29 December 2026

| Fact | Source |
|---|---|
| Devnet RPC `https://api.devnet.solana.com`. Application developers should target devnet; its tokens are not real and its ledger may be reset | https://docs.anza.xyz/clusters/available |
| Testnet is for Solana's core contributors, not for applications | the same page |
| Mainnet RPC `https://api.mainnet-beta.solana.com`. Recorded for reference only; no mainnet action is authorised | the same page |
| Finalized: over two thirds of stake has voted for the block, and at least 31 confirmed blocks are built on it. Under the newer Alpenglow consensus, confirmed and finalized are the same. The page does not say which mainnet runs | https://docs.anza.xyz/consensus/commitments |
| Token program `TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA`. Setting the mint authority to none fixes the supply for good; setting the freeze authority to none ends freezing for good | https://www.solana-program.com/docs/token |
| Token-2022 program `TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb`. Its extensions include transfer fees, a permanent delegate, transfer hooks and pausing | https://www.solana-program.com/docs/token-2022 |
| Sign In With Solana: message format, nonces of 8 or more characters, `solana:devnet` as a chain id, Ed25519 signatures | https://github.com/phantom/sign-in-with-solana |
| Faucet: at most 2 requests every 8 hours, more with a GitHub sign-in. It asks AI agents not to use it, so the owner funds the wallets | https://faucet.solana.com |
| Anchor 1.2.2 in its examples; Windows needs WSL | https://www.anchor-lang.com/docs/installation |

npm's latest on the same day: `@solana/kit` 8.7.0, `@solana-program/token` 0.19.0, `@anchor-lang/core` 1.2.2, `litesvm` 1.6.6.

### Still to read

solana.com refused automated reading that day (HTTP 429). Confirm these on the official pages in the milestone that needs them:
- **S1:** program upgrade authority and how to remove it (https://solana.com/docs/programs/deploying); token amounts as 64-bit integers (https://solana.com/docs/tokens).
- **S4:** `getSignaturesForAddress`: its order, page limit and history (https://solana.com/docs/rpc/http/getsignaturesforaddress).
- **S5:** how long a blockhash lasts. A search summary of the official retry guide gave 150 blocks (https://solana.com/docs/advanced/retry).
- **S8:** the public RPC's rate limits (https://solana.com/docs/references/clusters).

# Robinhood Chain (no longer the target)

Kept because the code, until it is replaced, was built against these facts. Do not configure or deploy anything from them.

Claude must check these official pages before adding network configuration or deploying contracts:

Robinhood Chain overview: https://docs.robinhood.com/chain/

Network connection details: https://docs.robinhood.com/chain/connecting/

Contract deployment: https://docs.robinhood.com/chain/deploy-smart-contracts/

Wallet network setup: https://docs.robinhood.com/chain/add-network-to-wallet/

Gas and fees: https://docs.robinhood.com/chain/gas-and-fees/

Bridging: https://docs.robinhood.com/chain/bridging/

Official support page: https://robinhood.com/us/en/support/articles/robinhood-chain-mainnet/

Network facts recorded for this package on September 15, 2026:

Mainnet chain ID: 4663

Testnet chain ID: 46630

Native gas token: ETH

Treat current official documentation as authoritative if these details later change.

## Verified on 6 October 2026

Read from the pages above for Phase 10 planning. Re-check them before deploying anything.

### Testnet: Robinhood Chain Testnet

| | Value | Source |
|---|---|---|
| Chain ID | 46630 | connecting, add-network-to-wallet |
| Native currency | ETH | connecting |
| Public RPC | `https://rpc.testnet.chain.robinhood.com`: rate limited, not for production | connecting |
| Alchemy RPC | `https://robinhood-testnet.g.alchemy.com/v2/{API_KEY}` (needs a key) | connecting |
| Alchemy WebSocket | `wss://robinhood-testnet.g.alchemy.com/v2/{API_KEY}` | connecting |
| Sequencer feed | `wss://feed.testnet.chain.robinhood.com` | connecting |
| Sequencer | `https://sequencer.testnet.chain.robinhood.com` | connecting |
| Explorer | `https://explorer.testnet.chain.robinhood.com` (Blockscout) | connecting |
| Verification API | `https://explorer.testnet.chain.robinhood.com/api/`, Foundry `--verifier blockscout` | deploy-smart-contracts |
| Faucet | `faucet.testnet.chain.robinhood.com` | support article |

### Mainnet: Robinhood Chain

Recorded for reference only. No mainnet action is authorised.

| | Value | Source |
|---|---|---|
| Chain ID | 4663 | connecting, support article |
| Public RPC | `https://rpc.mainnet.chain.robinhood.com`: rate limited, not for production | connecting |
| Explorer | `https://robinhoodchain.blockscout.com` | connecting |
| Verification API | `https://robinhoodchain.blockscout.com/api/` | deploy-smart-contracts |

### What the pages say about the chain

- **Status:** the overview says "Robinhood Chain is live". The support article says the testnet remains available for development and testing, and that testnet tokens have no real-world value.
- **Stack:** built on Arbitrum's framework for dedicated chains. It is EVM compatible and works with standard tooling: Foundry, Hardhat, ethers.js, viem.
- **Sequencing:** first come, first served, by arrival time at the sequencer.
- **Account abstraction:** first-class ERC-4337 support, including gas sponsorship, batching and session keys.
- **Fees:**
  - Every transaction pays an L2 execution fee plus an L1 data fee, in one gas payment.
  - `eth_estimateGas` covers both.
- **Bridging to and from Ethereum** (mainnet): deposits take about 10 minutes and withdrawals about 7 days (the challenge period). Routes are the Arbitrum canonical bridge and partner bridges.
- **Not stated anywhere in the docs:** block time, finality, how many confirmations to wait, and token decimals for testnet ETH.

### Measured on the testnet's public RPC

Read-only JSON-RPC calls made at about 12:20 UTC on 6 October 2026. These are single readings, not guarantees.

| Measure | Reading |
|---|---|
| `eth_chainId` | `0xb626` (46630) |
| Mean time per block, over the last 1,000 blocks | 0.145 s |
| `safe` block behind `latest` | 4,912 blocks, 680 s |
| `finalized` block behind `latest` | 7,204 blocks, 990 s |
| Gas price | 0.01 gwei |

**What follows from these readings:**
- Blocks come in fractions of a second, so a confirmation count means little here. The 12 confirmations `.env.example` once set (`DEPOSIT_CONFIRMATIONS`) would last under two seconds; decision 0048 replaced them with `DEPOSIT_CREDIT_AT`.
- The RPC answers the `safe` and `finalized` block tags. A deposit can therefore wait for its batch to be final on the parent chain, which took about 16 minutes in this reading.
- The `l1BlockNumber` the blocks report is consistent with Ethereum Sepolia as the parent chain. The docs do not say so.

**State at older blocks.** These are read-only calls made at about 13:45 UTC on 7 October 2026, while building decision 0050:
- `eth_getBalance` and `eth_call` at the finalized block's number, and at blocks 100,000 and 2,000,000 before it, answered `historical state ... is not available`.
- The `finalized` tag answered once and failed once. The `safe` tag failed.
- Blocks up to 3,000 behind the newest answered.
- Ten tries a second apart: `safe` answered 4 times and was refused 6; `finalized` was refused all 10.

The RPC is load-balanced across nodes that keep different amounts of state. Reconciliation and the signer (decisions 0049 and 0050) therefore read state only at a recent block, pinned by number, plus headers and logs, which every node keeps.

**Open for 10b.** Wallet holdings for the entry rule are still read at `safe` (decision 0047). On this RPC, more than half of those reads would be refused. A refused read keeps the last reading, and a run re-reads one that is stale. Before the testnet run, the owner chooses one of two answers:
- a provider that keeps recent state;
- reading holdings at a recent pinned block instead of `safe`. That accepts that a sequencer reorganisation could take back a transfer counted toward the entry.
