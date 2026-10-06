# 0045: The re-roll bench

Date: 2026-10-06
Status: Accepted. The two prices are still placeholders: decision [0013](0013-one-hard-capped-currency-and-a-closed-loop.md) and the note on `REROLL_FRACTIONS` both ask for the owner's sign-off on the re-roll rules before they mean anything in real value.

## Context

Re-rolling has been a server sink since Phase 9:
- **The cap:** two per item, ever, from decision [0014](0014-a-wallet-holding-buys-entry-and-two-re-rolls-an-item.md). The service, the database and the save file all enforce it.
- **The price:** 0.6 of what the item is worth for the first, 1.4 for the second.
- **The draw:** the server draws the new quality and affixes from a seed of the item and the attempt, so asking again cannot change the answer.

The game had no way to buy one. `Reroll` only counted what was left.

## Decision

### The bench

X with a piece of gear in hand opens the bench over the camp.

**What it shows:**
- How many re-rolls the item has left, out of two.
- The item, and one line on what a re-roll does: it keeps the base, the rarity and the wear, and draws the affixes and the quality again.
- The item as it is: quality, worth and affixes.
- The price of the next re-roll.

**Paying takes two clicks.** A re-roll spends coin and cannot be undone.
- The first click arms the button, which then reads "CLICK AGAIN TO PAY N COIN".
- The second click pays.
- Any other click disarms it.
- A right click, Escape or X closes the bench.

**After a re-roll**, the bench shows BEFORE and AFTER side by side. The AFTER column is green when the item came out worth more and orange when it came out worth less.

**A third re-roll is not for sale.** The button reads "NO RE-ROLLS LEFT" and does nothing.

### Who draws

| | Pays | Draws |
|---|---|---|
| Online | the server | the server, from its seed; the game copies the answer onto the item in hand (`Reroll.take`) |
| Offline | the mock economy | the game, from the item's rarity band (`Reroll.apply_local`) |

`RemoteEconomyProvider.last_answer` keeps the server's reply to the last paid act, so the camp can read the item the server returned.

### The price the bench shows is the price charged

- The bench works out the price with the server's formula: `Reroll.price`, from `ItemValue.market_value`. The server's own price is what is charged.
- A unit test reads the cap and the two fractions out of `sinks.ts`, so changing one side without the other fails the suite.
- The live smoke (`tools/market_smoke.gd`) re-rolls a sword it has just bought. It checks that the charge equals the bench's price, that the same request sent twice charges once, and that the stash holds what the bench took.

### Gear only, on both sides

Only gear that is worn or held, and not a named unique, can be re-rolled. The server answers anything else with `wrong_kind`.

Until this milestone the server re-rolled anything in the stash:
- **A trophy, a draught or a book** carries no affix. Because it keeps the weapon slot it was minted with, a re-roll could give it a weapon's affixes.
- **A named unique** has no rarity band of its own. A re-roll fell back to the lowest band and spoiled it, at a price set by what it had been worth.

## Consequences

### Currency now buys attempts in the client

The boundary decision 0013 called thin is now live in the game. Two things still hold it:
- the two-attempt cap;
- the item having to be found first.

The owner's sign-off on the prices remains open.

### A paid random outcome (flagged for the owner)

A re-roll takes tokens and returns a random result, which can be worse than what was there.
- **The risk:** some jurisdictions regulate paid random outcomes under loot-box rules. Belgium and the Netherlands have acted on them.
- **What softens it:**
  - the bench always shows exactly what the player has;
  - the price is fixed and shown before paying;
  - only two attempts are ever sold.
- **What it needs:** this belongs on the legal review list with the entry holding (decision 0014) and the market. It must be cleared before real value is involved.

### Offline draws are not reproducible

Offline, the seed comes from `randi()`. Offline play is single player and its balance is a mock, so there is nothing to protect. Online, the server's seeded draw is the one that counts.

### Fixed in passing

The dyer's tray and the bench are drawn fully opaque. At 0.97 alpha, the camp's brightest words showed through both.
