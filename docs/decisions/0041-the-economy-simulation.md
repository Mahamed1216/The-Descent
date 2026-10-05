# 0041: The economy simulation

Date: 2026-10-05
Status: Accepted as a tool. Milestone E5 of the economy plan ([0035](0035-the-economy-plan.md)). Its recommendations are for the owner to approve; no price, loot table or cap in the game changed.

## Context

The economy plan made E5 the simulation that "sets the numbers": thousands of players over months, measuring gold inflation, treasury drain, burn rate and how long a new player takes to afford things. `BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md` requires simulation and owner approval for every economic parameter before mainnet, and Phase 13 requires it before any real value.

Several numbers wait on it:
- the treasury-wide daily contract cap, `CONTRACT_TOKEN_CAP_TOTAL`, unset since decision 0038;
- the burn and treasury split per sink;
- every placeholder price from E2 to E4.

## Decision

### A simulator beside the server

`services/game-api/src/sim/`, run with `npm run sim`. It needs no database.

**What it reads from the game:** every loot table, floor, creature, rarity band, price, recipe, cap and contract. It loads them from the same `shared/schemas/` files and `content/contracts.json` the server boots from.

**What it prices with the server's own functions:**
- `sellPrice`, `repairCost`, `insurancePremium`, `marketValue`, `bindingCost`, `feeOf`, `chanceOf`;
- the board's `boardFor`, `advanceOf` and `targetOf`;
- the rules of `mintFind` and of the two contract caps.

**What it assumes:** how players behave, and three things about the dungeon itself. All of it is written in `scenario.ts` and repeated in the report.
- **Players:** three kinds, casual, regular and hardcore. Each has a share of players, how often they play, how long they play, how long they keep playing, nerve, thoroughness, deposits and habits of spending.
- **Danger:** a floor at a player's comfort depth kills 13% of the time, growing by a factor of 1.22 per floor past it. Comfort depth comes from gear rarity, condition, skill, a lantern and an organ. The curve was set so about a quarter of runs end in a death.
- **Pace:** crossing a floor takes 4 minutes, plus 3 seconds per container and 9 per body searched. A run must fit both the session and the server's three-hour limit, so going deeper means searching less.

**How it rolls loot:** from the rules, not with dice. Rolling hundreds of millions of containers through the server's BigInt generator would take hours. Instead, `loot_model.ts` works out exactly, from each table's rules, what one search gives up on average: items by slot and rarity, gold and its variance, reagents, books and pages. A run then draws what it found from those averages.
- `test/sim.test.ts` holds the model to the server's own rolls: 3,000 real rolls per table across seven tables and the gold piles, within four standard errors.
- Breaking one rule in the model (ignoring the extra rolls deeper floors give) fails three of those tests.

**One addition to the game's export:** `export_schemas.gd` now writes `container_means` beside each biome's caps: the average of each container a floor holds, from the same 60 generated floors the caps come from. The caps alone said only the most a floor could hold. A floor turned out to hold 55 to 190 containers, not the 20 urns its `container_count` names.

**Other guarantees:**
- **Deterministic:** a scenario and its seed always give the same answer.
- **Conservation:** tests check that every coin and gold piece moved is accounted for, that no capped book, page or outcome is ever minted past its cap, and that unfunded contracts pay nothing.
- **Output:** `summary.json` and `report.html`, written to `sim-out/`, which git ignores. `--render` rebuilds the page from a saved summary.

### What it found

The baseline: 10,000 players joining over 180 days, about 2,975 playing at any time and 1,800 on a given day. Contracts are unfunded, and prices and loot are as they stand.

**Gold has nowhere to go.**

| Gold, per day played | |
|---|---|
| Dropped by containers and bodies | 5,891 |
| Loose piles | 3,902 |
| Sold to the quartermaster | 3,552 |
| Routine contracts | 497 |
| **Made** | **13,842** |
| Supplies bought | 389 |
| Basic repairs | 3 |
| **Spent** | **392, or 2.8%** |

By day 90 the median player holds 61,913 gold if casual, 401,203 if regular, and 1.9 million if hardcore.

**Floors give up far more than the loot tables assumed.** The tables were tuned as if a floor had a few dozen sources. It has 55 to 190 containers and 18 to 36 bodies. A fully searched first floor yields about 124 pieces of gear, 143 reagents and 8 books or pages. As a result:
- a regular player finds a first Legendary in a median of 2 runs, and a casual player in 3;
- a regular player has Epic gear in every slot within 7 runs.

**The capped books run out in weeks.**

| Tier | Books run out | Every page runs out |
|---|---|---|
| 4 (500 books each) | day 9 to 11 | day 17 to 22 |
| 3 (2,000 books each) | day 16 to 22 | day 37 to 53 |
| 5 (100 books each) | day 83 to 99 | day 136 to 147 |

Uncapped tier 1 and 2 books number about 180 per player.

**Coin.**
- Players deposited 37.6M and spent almost all of it: 20.5M burnt, 14.5M back to the treasury, and 2.6M still held at the end.
- Spending broke down as insurance 52%, high-tier repair 21%, crucible fees 17% and everything else 10%.
- Because deposits are the limit, that breakdown reflects the order the model spends coin in. The total does not.

**Deposits set the burn, not prices.**
- Halving the crucible fee changes total burn by −6%; doubling it changes it by +8%.
- What the fee does decide is how much is crafted: 97,777 things at half the fee, 76,707 as it stands, and 58,533 at double.
- Burning half the crucible fee instead of all of it would move 3.0M of the 20.5M burnt to the treasury.

**What contracts would draw.** At today's rewards, finished hard contracts would pay about 205 to 213 tokens a day played.

| Funding | Paid per day played | Treasury after 180 days | Runway at that rate |
|---|---|---|---|
| Empty treasury, 250,000 a day | 77, all the sinks return | 0 | pays only what comes in |
| 100M treasury, 250,000 a day | 137 | 88.8M | about 3.8 years |
| 100M treasury, no total cap | 213 | 71.1M | about 1.2 years |
| 100M treasury, 250,000 a day, 30,000 players | 45 | 118.2M | growing |

- **Per player:** a regular player earns 128 tokens a day played at 250,000 a day, but only 41 at three times the players. A fixed cap divides between more players.
- **The per-account cap of 9,999 never binds.** The most the boards can pay one player in a day is 5,400.

**Hard contracts are either farms or out of reach.**
- Daily hard contracts are finished by 35% to 70% of the players offered them. Hulk Breaker is at 61% and A Rare Thing at 70%.
- The weekly ones run from 35% (Lurker Bane) down to 0% for the three that need floor 19 and beyond.

**The entry holding limits the player base.**
- 2,975 players at once need 148.8M tokens, 15% of the billion, sitting in wallets.
- Even if every token outside the treasury were held by players, no more than 18,000 could play at once.

**Danger matters, but changes none of the above.**
- Half again as deadly gives 34.4% deaths, 21% less gold made, and 18% less contract demand.
- A third less deadly gives 20.7% deaths, 20% more gold, and 14% more contract demand.

### Recommended numbers, for the owner to approve

1. **Thin the loot.** Retune the loot tables so each source yields about 15% of today's items, gold and reagents, and the library about 3% of its chance. Fewer containers on a floor would do the same. The proposed scenario tests this with contracts funded at 250,000 a day:
   - a regular player's first Legendary takes a median of 5 runs, and a casual player's 8;
   - gold sinks take 16% of gold made;
   - no tier 3, 4 or 5 book runs out within 180 days. Tier 4 would still run out in about eight months (2,279 of 3,000 found), so its find weight or caps want a further look.
2. **Set `CONTRACT_TOKEN_CAP_TOTAL` to 250,000 a day** from the planned 100,000,000 treasury. That is about 3.5 to 3.8 years of runway at this population. As the player count grows, sinks return more and the treasury stops draining. Each player earns less, though, so revisit the cap and the rewards together.
3. **Rework the hard contracts.**
   - The daily ones should need a deeper floor or a bigger single-run count.
   - The weekly ones should come within reach of the floors players actually work, 12 to 16, or be kept knowingly as near-impossible trophies.
4. **Give gold a purpose.** Even thinned, gold made is about six times gold spent. Add gold sinks that fit the dark, such as lantern oil by the floor, stash space, or reagents from the quartermaster. Otherwise gold is a score, not a currency.
5. **Reconsider the high-tier repair line.** Epic gear is common, so coin repair is the norm rather than a premium, and players who run short of coin leave their best gear broken. Moving the line to Legendary is one option.
6. **Decide the entry holding and the expected player count together.** At 50,000 tokens each, the supply caps how many can play at once.
7. **Leave the crucible fee where it is.** It barely moves the burn; what it decides is how much is crafted. Crafting stays wholly burnt, as decision 0038 set, unless the owner wants the treasury's extra share.
8. **Replace the assumptions with playtest telemetry before mainnet.** The death rate, minutes per floor, runs per day and deposits decide most of the above.

## Consequences

### Limits of the model
- **Behaviour is assumed, not measured.** The report says so beside every conclusion.
- **Not modelled:**
  - the marketplace, so a book, a page or a crafted piece can be kept or sold to the quartermaster, never traded;
  - parties and other players on a floor, and withdrawals;
  - token price, since everything is counted in tokens;
  - the entry holding as a limit on who joins.
- **Simplified:** supplies, the safe box, organs and relics.
- **Floors deeper than 30** are taken to give up what floor 30 does.

### How it is kept current
- Run `npm run sim` again after any change to loot, prices, recipes or contracts. The page it writes matches the run.
- The loot test fails if a roll changes in a way the model does not follow.
- The game's schema test fails if a biome exports a container it caps with no average, or an average above its cap. It does not regenerate the floors to check the averages' values, as it does not for the caps; re-export after changing a room or a floor.

### What the retune needs
Approving recommendation 1 means editing the loot tables in the game's resources (nothing weights, gold chances and ranges, reagent and library chances), re-exporting, and running the simulation again. That is its own milestone, after approval.

### Fixed in passing
Nothing in the game or the server's behaviour.
- The catalogue now reads `container_means` and `gold_pile_count`; no claim uses them.
- The schema export tool prints a compile error before it runs, because the domain scripts behind `DyeBook`, `Binding` and `Repair` use the `Log` autoload, which a tool run does not have. It has done so since E4. The error is harmless, and every file is written.
