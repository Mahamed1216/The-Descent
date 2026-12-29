# Technical Architecture

## Repository layout

Use a monorepo only when the blockchain and backend work begins.

`game/` contains the Godot project.

`services/game-api/` contains the authoritative backend.

`services/indexer/` reads confirmed chain events.

`contracts/` contains the Solidity contracts and tests, until `programs/`, the Solana vault, replaces it ([SOLANA_PLAN.md](SOLANA_PLAN.md)).

`shared/schemas/` contains versioned API and economy schemas.

`docs/` contains decisions, threat models, and runbooks.

## Godot architecture

Use small scenes and typed scripts. Keep global autoloads limited to stable services such as RunState, SaveService, AudioService, SceneRouter, and EconomyProvider.

Core domain resources should include ItemDefinition, ItemInstance, AffixDefinition, OrganDefinition, EnemyDefinition, RoomDefinition, LootTable, DungeonModifier, and ExtractionRule.

Separate deterministic simulation logic from animation, audio, particles, and UI. Critical formulas should be unit testable without loading full scenes.

## Procedural dungeon

Generate a room graph first, then instantiate compatible room templates. Validate connectivity, extraction reachability, door alignment, spawn safety, and minimum route length. Use a reproducible seed and record it with every run.

The visibility system must combine light radius, line of sight, wall occlusion, door state, and explored state. Explored does not mean currently visible. Previously visited unlit rooms may appear only as noninformational map memory, never with live enemies, players, loot, or traps.

## Authoritative backend

The server owns player identity, stash contents, loadouts, run entry, loot minting, extraction results, deaths, marketplace state, token deposits, withdrawals, and transaction reconciliation.

Use idempotency keys for economy operations. Store immutable ledger entries rather than updating balances without history. Every external transaction records chain ID, transaction hash, block number, confirmation state, wallet, amount, asset contract, operation ID, and reconciliation status.

## Suggested backend stack

Use TypeScript with a minimal API framework, PostgreSQL, Redis for queues and short lived locks, and a background worker. Use `@solana/kit` for Solana communication and Anchor for the vault program and its tests; `viem` and Foundry leave with the Ethereum code. Keep providers behind interfaces.

## Testing

Unit tests cover item rolls, affix compatibility, inventory placement, weight, damage, stamina, darkness, line of sight, extraction, and ledger math.

Property tests cover procedural generation connectivity and item generation constraints.

Integration tests cover run completion, duplicate extraction requests, wallet deposits, failed withdrawals, chain reorganization handling, and marketplace settlement.

End to end tests cover entering a dungeon, obtaining loot, extracting, seeing the stash update, depositing test tokens, and spending them through an authorized sink.

## Security

Never trust client supplied item IDs, values, damage, extraction status, wallet ownership, or balances. Authenticate every state changing request. Use signed wallet challenges with expiration and nonce protection. Rate limit sensitive endpoints. Keep privileged signers isolated. Require multisignature control and deployment review for production contracts.

Create a threat model before any mainnet launch. Audit smart contracts and economy services independently.

