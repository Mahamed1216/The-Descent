# 0040: Binding, dyes, and the repair split

Date: 2026-10-05
Status: Accepted. Milestone E4 of the economy plan ([0035](0035-the-economy-plan.md)). Every price is a placeholder until the economy simulation (E5) and the owner set it.

## Context

The economy plan left three token actions for E4: binding, high-tier repair and cosmetics. It also said basic repair would move from the token to gold.

The design bible names binding twice:
- As a rule that keeps loot through a death: "A player who dies loses carried loot unless a specific protection, binding, or insurance rule applies".
- As something the economy charges for.

Repair, until now, cost coin for everything, from a worn dagger to a battered Legendary.

## Decision

### The repair split

| Gear | Repair | Paid in | Where |
|---|---|---|---|
| Worn to Rare | basic | gold | the quartermaster |
| Epic and above | high-tier | coin | the camp |

- **Price:** both use the same formula as before: what the item is worth whole, times its wear, times 0.55.
- **Key:** one key (C) mends the item in hand, and the camp says which currency it took.
- **Enforced both ways:** the server refuses a coin repair below Epic and a gold repair at Epic and above, so neither side can be routed around.

### Binding

Binding ties a piece of gear to its owner, for coin.

- **Price:** half of what the item is worth whole, never less than 25 coin. A battered item costs as much to bind as a whole one.
- **Permanent:** a binding that could be undone would be insurance with no premium.
- **What can be bound:** gear that is worn or held. Not organs, not supplies issued for a run, and not something already bound.

**What a bound item does:**
- **On death:** it is never forfeit. On a lost run (a death, or walking away) it comes home broken, at condition nought.
  - Getting it back into a fight costs a repair, and for the high tier that repair is in coin. So binding protects an item without making death free.
  - No insurance policy is spent on it.
  - Settlement handles it before insurance, in the game and on the server alike.
- **On extraction:** it comes home whole, like anything else.
- **It never leaves its owner:**
  - It cannot be dropped on a floor where someone else could take it.
  - The marketplace will refuse it when it is built.
  - It can still be sold to the quartermaster for gold, which is not trade between players.

### Dyes: the first cosmetics

| Dyes | Price each |
|---|---|
| 4 Common | 40 coin |
| 3 Uncommon | 80 coin |
| 2 Rare | 160 coin |
| Ember Gold (Epic) | 320 coin |
| Void Black and Sunlit Silver (Legendary) | 640 coin |

- **Applying one:**
  - **Where:** the dyer's tray, Y with an item in hand.
  - **What it changes:** the item's dye id. Its picture is tinted wherever items are drawn: the stash, the pack, the paper doll, the floor. A weapon, shield or light also shows the dye on its held model in the 3D view.
  - **Washing out:** free.
- **Cosmetic only:** a dye changes nothing about what an item does, and a test holds that. It is a coin sink that cannot buy power.
- **Data:** the dyes are data (`resources/cosmetics/dyes.tres`), exported to the server in `premium.json` with the binding and repair numbers.

### Where the coin goes

Binding and dyes use the default sink split: half burnt, half returned to the treasury, like repair and insurance. Crafting stays wholly burnt, as the owner decided (decision 0038). The split per sink is still the owner's to set before the marketplace.

## Consequences

### Death costs less for those who pay, but still costs
- **What a death takes:** unbound loot still goes with a death, so the extraction gamble remains for everything found on the way down.
- **What binding does:** it lets a player carry a favourite piece with less dread, in exchange for coin and a repair after every death.
- **Owner's call:** whether binding should be limited further is open. For example, one bound item per run, or a cap on how many an account may hold. Simulation (E5) should look at how much binding players buy.

### Trade
A bound item has no market value, because it can never be sold to another player. A player choosing to bind is choosing to keep.

### Visual limits
Armour dyes show on icons but not on the 3D character, whose body is one model with no separate armour. Held weapons, shields and lights show their dye.

### Fixed in passing
- **A gold bug from E1:** spending gold from an account with no gold record succeeded and left the balance at zero. A spend now fails unless the gold is there (`changeGold`).
- **The lint and format scripts:** they passed every file on one command line, and failed once the project passed Windows' command-line length. They now run in batches.
- **The `Online` autoload:** it passed the public method limit, so the camp's calls moved to `CampApi`. These are the quartermaster, the dyer, the crucible and the contract board.
