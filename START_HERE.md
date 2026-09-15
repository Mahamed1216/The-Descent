# The Descent

This folder is the development handoff for Claude Code.

## First steps on a new PC

1. Install Git, Godot 4.x, Node.js LTS, and Claude Code.
2. Open this folder in a terminal.
3. Initialize Git with `git init` if this is not already a repository.
4. Open Claude Code from this folder.
5. Tell Claude: `Read CLAUDE.md and every file in docs before changing anything. Then begin Phase 0 from docs/IMPLEMENTATION_ROADMAP.md.`
6. Let Claude finish one milestone at a time. Run the game and commit after each verified milestone.

## Important project facts

The Descent is a dark, top down pixel art extraction RPG built in Godot. Darkness is a gameplay system. Without a torch or a special vision ability, the player must not see other rooms or far down corridors.

The game will connect to Robinhood Chain, an EVM compatible Ethereum Layer 2. A project memecoin implemented as an ERC 20 token will be the external game currency. Gameplay must remain server authoritative, and private keys must never be stored in the Godot client.

Start on Robinhood Chain Testnet. Do not deploy contracts to mainnet or create irreversible token economics without the owner's explicit approval.

## Folder contents

`CLAUDE.md` is the master instruction file Claude should read first.

`docs/GAME_DESIGN_BIBLE.md` defines the game, systems, classes, loot, darkness, and progression.

`docs/TECHNICAL_ARCHITECTURE.md` defines the Godot, backend, testing, and security architecture.

`docs/BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md` defines the Robinhood Chain and memecoin integration.

`docs/IMPLEMENTATION_ROADMAP.md` gives Claude an ordered build plan.

`docs/ART_DIRECTION.md` defines the pixel art and visibility rules.

