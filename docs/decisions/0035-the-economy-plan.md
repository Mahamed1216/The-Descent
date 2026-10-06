# 0035: The economy plan

Date: 2026-10-04
Status: Accepted by the owner in chat. Numbers (daily treasury payout, the burn and treasury
split per cost, prices) are still to be set, through simulation and the owner's approval, before
the milestones that use them.

Amended by [0038](0038-the-owners-numbers-entry-caps-and-crafting.md): the entry holding is
50,000 tokens, contracts are capped at 9,999 tokens per account per day and unfunded for now,
and **crafting costs tokens, which are burnt**, rather than gold.

Settled by [0043](0043-the-night-market.md): the marketplace is the Night Market, its fee is 5%
of a sale (half burnt, half to the treasury), and the other sinks keep the split they have.

## Context

Decisions [0013](0013-one-hard-capped-currency-and-a-closed-loop.md),
[0014](0014-a-wallet-holding-buys-entry-and-two-re-rolls-an-item.md) and
[0019](0019-gold-is-a-soft-currency-beside-the-token.md) set the economy's shape:

- **Gold** is the game's own soft currency. It is earned by playing, has no cap, and never
  becomes the token.
- **The token** is capped at a billion, with a hundred million treasury. Players earn none of
  it from play except contracts and bounties.
- **Entry** requires holding 5,000 tokens.
- **Re-rolls** are limited to two per item.

Two gaps remained:
- The client still decides gold, loot and the stash on the player's machine.
- There is no way to earn the token, so every token cost is unreachable in real play.

The owner asked for a plan, and chose among the options offered.

## Decision

### What costs gold and what costs the token

Split by weight.

- **Gold** pays for upkeep: supplies, basic repair, crafting and salvage. A new player can play
  on gold alone once past the entry requirement.
- **The token** pays for permanent or premium actions: re-rolls, organ surgery, insurance,
  binding, high-tier repair, cosmetics, and all player-to-player trading.

This changes 0019's note that every service costs coin. Which repairs count as "basic" is
priced in milestone E3.

### Gold is never traded or converted

Gold cannot pass between players and is never exchanged for the token, in either direction.
0019 stands unchanged. The marketplace trades items for the token only. This keeps gold
farming and gold sold for real money out of the game.

### Contracts: tokens for hard ones, gold for easy ones

Contracts and bounties rotate daily and weekly. Each one is checked by the server against a run
it has settled. Routine contracts pay gold. Hard ones (bosses, deep floors, rare finds) pay a
small token reward from the treasury, capped per account per day and in total per day.

This is the only way the token enters play, and it is "play to earn" in a regulator's eyes. It
is built on testnet, and needs legal review before anything is live.

### Build order

1. **E1.** The server owns gold, loot, runs, extraction and the stash. The client signs in and
   settles through the service, which mints gold from loot and floor piles. Offline mode stays
   for tests. This finishes Phase 9's client half, and parties need it too.
2. **E2.** Contracts and bounties, the token's only source, paid within the daily caps.
3. **E3.** Salvage and crafting, the gold loop. Gear breaks down into materials, and recipes turn
   materials and gold into supplies, condition and tier upgrades.
4. **E4.** The premium token actions not yet built: binding, high-tier repair and cosmetics.
5. **E5.** Economy simulation: thousands of players over months, measuring gold inflation,
   treasury drain, burn rate and how long a new player takes to afford things. It sets the
   numbers; Phase 13 requires it before mainnet.

Then the marketplace: player-to-player in tokens, listings held in escrow, a fee split between
burn and treasury, and item history on every listing. Its name is chosen with that milestone.

## Consequences

- E1 needs the service running locally, so Docker for its database.
- The quartermaster keeps selling supplies for gold. Basic repair moves from tokens to gold in E3.
- Two owner decisions are still open and will be asked before their milestones: the treasury's
  daily payout cap (before E2), and the burn and treasury split for each cost (before the
  marketplace; today it is a placeholder half and half).
- The 5,000-token entry requirement and contracts paying tokens both need legal review before
  mainnet, which remains unauthorised.
