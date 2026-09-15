# Instructions for Claude Opus — External Repositories

Read the root `CLAUDE.md`, `START_HERE.md`, and this file before implementation.

## Project constraint

The Descent is a top-down pixel-art PvPvE extraction dungeon game. Darkness is
a gameplay system: without a light source, players must not see unexplored
rooms, through closed doors, around opaque walls, or indefinitely down long
corridors.

The game is planned to connect to the **Robinhood Ethereum-compatible chain**
and use a game-themed meme coin as an economic currency. Treat chain name,
RPC, chain ID, explorer, bridge, wallet support and production status as
configuration that must be verified against current official Robinhood
documentation before deployment. Never hard-code unverified chain values.

## Dependency rules

1. Use Godot 4.x and typed GDScript for the first playable build.
2. Use **GdUnit4**, not GUT, so there is only one test framework.
3. Use `gdtoolkit` for formatting and linting.
4. Godot demo projects and Game Programming Patterns are references. Do not
   paste example projects wholesale into the game.
5. Add Beehave only when enemy AI has outgrown a small explicit state machine.
6. Treat LDtk as optional. Godot-native rooms are preferred until the content
   pipeline proves LDtk is necessary.
7. Add Netfox, Nakama and Sentry only after the offline vertical slice works.
8. Keep authoritative combat, inventory, extraction and loot validation on the
   server once multiplayer begins.
9. Keep blockchain outside the real-time game loop. The server/database owns
   live-run state; settlement services handle wallet and chain operations.
10. Never put a private key, treasury key, deployer key or seed phrase in the
    Godot client, repository, `.env` committed to Git, logs or Claude prompts.
11. Smart contracts use Foundry tests and established OpenZeppelin primitives.
    Do not invent custom token, access-control or upgrade mechanisms casually.
12. `viem` belongs in the backend/settlement service, not gameplay scripts.
13. A meme coin must not determine combat power. Keep the economy optional and
    design for legal, platform, security, botting and anti-money-laundering
    review before anything with real value launches.

## Required first milestone

Build a fully offline vertical slice with:

- one playable class;
- one melee weapon and one ranged or utility option;
- two normal enemies and one elite;
- four modular rooms connected by doors;
- line-of-sight and wall occlusion;
- short torch radius with falloff and no remote-room leakage;
- loot, inventory pressure, death and extraction;
- deterministic tests for loot tables and save/load.

Only then propose multiplayer or chain integration. Every proposal must state
the added dependency, threat model, failure behaviour and test plan.

