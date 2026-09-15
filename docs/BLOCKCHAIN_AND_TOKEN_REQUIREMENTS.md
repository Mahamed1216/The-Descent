# Robinhood Chain and Memecoin Requirements

## Network target

Robinhood Chain is the target blockchain. It is a permissionless, EVM compatible Ethereum Layer 2 built using Arbitrum technology. Standard Solidity and EVM tooling can be used.

Development begins on Robinhood Chain Testnet:

Chain ID: 46630

Native gas token: testnet ETH

Mainnet, only after approval and audits:

Chain ID: 4663

Native gas token: ETH

Claude must verify current RPC, explorer, faucet, bridge, and deployment instructions using official Robinhood Chain documentation before configuring them. Never rely on copied endpoints from social media.

## Memecoin role

Create a project memecoin as a standard ERC 20 token on Robinhood Chain. It is the external game currency used for approved economy actions such as marketplace settlement, crafting fees, rerolls, high tier repair, organ surgery, binding, insurance, guild creation, special keys, cosmetics, and selected enchantments.

The design must avoid pay to win. The token can improve access, customization, trade, convenience, and build experimentation, but buying tokens must not guarantee combat victory.

## Architecture boundary

Gameplay is not a blockchain simulation. Movement, attacks, enemy state, ordinary loot, doors, torch changes, and dungeon generation remain offchain.

Blockchain responsibilities include:

1. ERC 20 custody and transfer.
2. Player deposits and withdrawals.
3. Marketplace settlement where approved.
4. Auditable burns or treasury allocation.
5. Optional provenance anchors for exceptional items.

Backend responsibilities include:

1. Authoritative in game ledger.
2. Run rewards and losses.
3. Stash and inventory validation.
4. Deposit and withdrawal reconciliation.
5. Fraud detection and rate limits.
6. Idempotent economy operations.

## Contract requirements

Use a reviewed OpenZeppelin ERC 20 base. Decide supply, minting, burning, pausing, ownership, treasury, upgradeability, and emergency controls through explicit architecture decisions. Do not leave an unrestricted owner mint function as an accidental default.

Use Foundry tests for access control, total supply invariants, transfers, burns, paused behavior, and adversarial cases. Deploy test contracts with a temporary testnet key held outside the repository.

## Wallet experience

Support an EVM wallet connection and signed login challenge. Plan for account abstraction, session keys, batching, and sponsored transactions so players are not asked to approve a wallet prompt during ordinary gameplay.

Wallet connection must be optional during the earliest gameplay prototype. A local mock economy provider enables tests and offline development.

## Currency flow

Deposit flow:

1. Player connects a wallet and signs a login challenge.
2. Player transfers tokens to the approved custody or deposit contract.
3. Backend waits for the required confirmations.
4. Indexer records the event once.
5. Authoritative ledger credits the player once.

Withdrawal flow:

1. Player requests a withdrawal.
2. Backend verifies balance, risk rules, rate limits, and destination.
3. Ledger reserves the amount with an idempotency key.
4. Secure signer submits the transaction.
5. Indexer confirms or reconciles failure.
6. Ledger finalizes exactly once.

## Token sinks and distribution

Token sinks may burn a configurable share and route the remainder to treasury and ecosystem rewards. Keep percentages in server configuration rather than scattered through gameplay scripts. Economic parameters require simulation and owner approval before mainnet.

## Prohibited shortcuts

Do not put private keys in Godot, commit secrets, trust client balances, accept transaction hashes without verifying logs and recipients, credit deposits twice, deploy unaudited contracts to mainnet, or make the rarest gear an unbeatable purchase.

