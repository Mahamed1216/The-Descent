# CLAUDE.md: Master Build Instructions

You are the lead engineer for The Descent. Read every document in `docs/` before implementing anything. Treat these files as the source of truth. If two requirements conflict, stop and explain the conflict before changing code.

## Product goal

Build a polished, dark fantasy, top down extraction RPG in Godot 4.x, with the world drawn in real time 3D and a pixel art interface. The owner chose the 3D rendered look over pixel art for the world; see `docs/decisions/0020-the-floor-is-drawn-in-3d.md`. A session should create a story: players descend through dangerous procedural floors, collect equipment and rare organs, decide whether to risk going deeper, and try to extract alive.

The key identity is darkness, physical rooms and doors, equipment defined roles, extraordinarily rare rule changing organs, and extraction risk. Do not turn it into a generic stat driven action RPG.

## Nonnegotiable visual rule

Darkness must conceal information. If a room has no active torch, spell, environmental light, or valid special vision effect, players must not see its contents. Unlit rooms beyond closed doors must remain black. Long corridors must disappear beyond the current light and line of sight. Do not use ambient lighting that reveals the whole map.

## Engine and initial stack

Use Godot 4.x and GDScript. Use GdUnit4 for automated tests, Pixelorama for pixel assets, and GDScript Toolkit for formatting and linting. Add Beehave only when enemy behavior trees become useful. Add Netfox and Nakama only after the single player vertical slice is stable. Add Sentry or equivalent error reporting later.

## Solana and currency requirement

This game is tied to Solana. The owner moved it from Robinhood Chain on 29 December 2026; see `docs/decisions/0075-the-token-moves-to-solana.md` and `docs/SOLANA_PLAN.md`. The project will have a memecoin implemented as a Solana token, and that token will be the external game currency.

Use a local validator first, then Solana devnet. SOL is the native fee token. Mainnet stays refused. Until the Solana plan's milestones replace it, the chain code in the repository is still the Ethereum version: do not extend it or deploy it. Keep chain configuration in environment variables and verify all endpoints against official Solana documentation before use.

The token integration must be modular. Create an `EconomyProvider` interface with a local mock implementation first and a Solana implementation later. Core gameplay must be testable without a wallet or live blockchain.

Never store seed phrases, private keys, custodial signing secrets, or privileged API keys in the Godot client. The authoritative game server validates inventory, extraction, rewards, marketplace actions, deposits, and withdrawals. The client never decides balances.

Do not put combat actions, movement, ordinary loot pickups, or every marketplace search onchain. Use the chain for token custody, deposits, withdrawals, settlement, ownership proofs where appropriate, and auditable high value actions. Keep high frequency gameplay offchain and server authoritative.

No mainnet deployment, liquidity launch, public token sale, unrestricted minting, or real money transaction is authorized during normal development. Build and test programs on devnet. Flag legal, economic, security, and compliance decisions for owner approval.

## Engineering rules

1. Work in small milestones and keep the game runnable.
2. Before editing, state the milestone, files to change, acceptance criteria, and tests.
3. Prefer data driven resources over hardcoded items, enemies, affixes, and rooms.
4. Use typed GDScript wherever practical.
5. Separate domain logic from scenes and presentation.
6. Use deterministic random seeds for procedural generation tests.
7. Never silently weaken a requirement to make implementation easier.
8. Add tests for inventory value, loot generation, extraction, darkness visibility, save migration, and economy transactions.
9. Keep secrets in local environment files excluded by Git.
10. Do not add a dependency without explaining why it is needed.

## Definition of the first vertical slice

The first slice is complete when one player can enter a procedural catacomb floor, move and use stamina, equip a melee weapon, carry a torch, open and close doors, fight skeletons, loot containers, manage limited inventory, choose to descend or extract, and return extracted loot to a persistent stash.

The slice must include a functional darkness and line of sight system, three room templates, one locked door, one trap, three skeleton variants, four weapons, two armor sets, one accessory, one rare organ, one extraction point, seeded run generation, save and load, and automated tests for the critical rules.

Use a local mock token ledger during the vertical slice. The Solana devnet adapter comes only after the gameplay loop is stable.

## Completion discipline

At the end of every milestone, provide:

1. A summary of what works.
2. Exact files changed.
3. Commands and manual steps used for verification.
4. Known limitations.
5. The next recommended milestone.

