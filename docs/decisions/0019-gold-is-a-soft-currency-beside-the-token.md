# 0019: Gold is a soft currency beside the token

Date: 2026-09-28
Status: Accepted by the owner in chat. Where gold goes next — player trading, or
any exchange with the token — is not decided and needs the owner's approval.

## Context

[0013](0013-one-hard-capped-currency-and-a-closed-loop.md) made the project
memecoin the only currency and took every faucet out of play. A fixed supply cannot
fund a reward on every extraction, so a run pays in loot and the token reaches a
player only through a contract, a bounty or another player.

After playtesting, the owner asked for gold on the floor that can be picked up.
Asked what gold should be, the owner answered: gold should be in the game, to buy
things like health potions, door keys and ropes for faster extraction, and it needs
a proper store.

That is a second currency. 0013 allowed one. So this decision records what gold is,
and it draws the line that keeps 0013's hard cap intact.

## Decision

### Gold is the game's own soft currency, and never the token

Gold is earned by playing and spent in the game. It has no supply cap, because it
is not a claim on anything. Nothing converts gold into the token or the token into
gold, in either direction:

- Gold earned by playing can never become a claim on the hard-capped supply.
- The token cannot buy gold, so gold cannot become a way to spend real money on a
  run.

`PlayerProfile.gold` and `PlayerProfile.balance` are separate fields. No code path
moves value between them, and the store's rules never read the coin balance. Tests
hold that selling and buying move gold and leave the coin balance untouched.

**Any exchange between gold and the token, and any trading of gold between players,
is an owner decision.** Either would change what gold is legally and economically,
so neither is built.

### Where gold comes from

- **Loose piles on the floor.** Laid on loot points the urns did not take, eight to
  a floor. The amounts come from the floor's seed and grow with depth.
- **Loot.** Every loot table has a chance of gold and a range for it. The gold is
  rolled from the source's own stream, so it never changes what items a body or a
  crate held. Rattlers carry a few coins sometimes, warriors more, and a hulk
  always carries some.
- **Selling** to the quartermaster:
  - A trophy fetches its value.
  - Worn gear fetches more the rarer and better kept it is.
  - A supply fetches a third of its shelf price, so buying and selling back never
    makes gold.
  - Organs and relics are refused. So is anything a run was only issued.

### Where it goes

The quartermaster in the hub sells supplies for gold:

| Supply | Price | What it does |
|---|---|---|
| Healing Draught | 30 | Restores 75% of your health, drunk with Q |
| Skeleton Key | 60 | Opens any one locked door, then breaks |
| Climbing Rope | 150 | Climb out from anywhere: six seconds standing still, heard while climbing; a step or a blow brings you down |

The shelf is a `StoreStock` resource, so prices and supplies are data.

### Gold is carried like loot

Gold picked up on a run is in the run's purse (`CarriedLoadout.gold`) and is at
risk like the bag. It comes home through the gate, or under a relic that saves the
run, and a death takes it. No insurance policy covers it. Settlement banks it once
per run id, like everything else.

## Consequences

- Runs pay in gold as well as loot, and the supplies that make a run survivable
  have a price. The token economy of 0013 is unchanged: coin is still earned only
  through contracts, bounties and other players.
- **Gold is decided on the player's machine for now, as the token was before Phase
  9.** It is in the local save, like the stash. Before parties share a floor, the
  authoritative server has to own gold: minting it from loot and floor piles as it
  mints items, and settling it with a run. The exported schemas already carry the
  gold fields (`gold_chance`, `gold_range`, `gold_pile_count`) for that.
- The existing token sinks (repair, insurance, torch upgrades, surgery) still cost
  coin. Whether any of them should take gold instead is the owner's call, and it is
  not assumed here.
- The save format moved to v6. A v5 profile migrates with no gold, because there was
  none to earn.
