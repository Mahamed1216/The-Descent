# 0042: Treasure by the floor, thinner loot, and funded contracts

Date: 2026-10-05
Status: Accepted. The owner approved the economy simulation's recommended numbers ([0041](0041-the-economy-simulation.md)), and asked that the rare be a chance a run rather than a near certainty on every one. Milestone E6.

## Context

The simulation found that the loot tables were tuned as if a floor had a few dozen sources. Floors hold 55 to 190 containers and 18 to 36 bodies, and each source rolled its own small chance of something rare, so the rare became certain:
- a first Legendary arrived within about 2 runs;
- every tier 4 book was found by day 11;
- gold sinks took 3% of gold made.

The owner, approving the numbers: "Just because an ultra rare loot is still up for grabs, does not mean it has to be available to find on every run. a single run should have a x percentage of having it in the dungeon, same goes for other rarities."

## Decision

### Treasure: the rare decided by the floor

**The rule.** A container or a body now rolls only ordinary loot: Worn, Common and Uncommon gear, trophies, supplies, gold and reagents. Everything rare is the floor's **treasure**:
- Rare, Epic and Legendary gear;
- named uniques, organs and the relic;
- every recipe book and torn page.

**How a floor decides it.** Each kind has a rate per floor: how many a floor holds on average at its first floor, rising by so much for each floor deeper. The floor draws how many it holds of each kind, once, then hides each find in one of its own sources.
- **The chance of any:** a floor holds at least one of a kind with chance 1 − e^−rate, so a small rate is nearly the chance itself.
- **Where it lies:** a source is chosen by its loot table's **treasure weight**: a knight's body is weighted 6, a tomb 3, an urn 1, a barrel 0.3. A book or page lies by the table's library chance, which is now a weight rather than a chance.
- **What it is:** a find is something the source's own loot could have been: a sword lies on a knight, not in a barrel.
- **The count does not grow with the sources:** a floor of two hundred urns holds no more treasure than a floor of twenty.

| Treasure | Per floor at its first floor | Each floor deeper | Floors |
|---|---|---|---|
| Rare gear | 0.6 | +0.08 | 1 and deeper |
| Epic gear | 0.02 | +0.012 | 1 and deeper |
| Legendary gear | 0.002 | +0.003 | 1 and deeper |
| A named unique | 0.01 | +0.002 | 19 and deeper |
| An organ (at Legendary) | 0.0008 | +0.0004 | 1 and deeper |
| The relic (at Epic) | 0.004 | | 1 and deeper |
| Tier 1 book or page | 0.08 | | 1 to 8 |
| Tier 2 | 0.05 | | 2 to 9 |
| Tier 3 | 0.02 | | 7 to 13 |
| Tier 4 | 0.01 | | 12 to 17 |
| Tier 5 | 0.002 | | 16 to 19 |
| Tier 6 | 0.0008 | | 19 and deeper |
| Tier 7 | 0.0003 | | 19 and deeper |
| Tier 8 | 0.0001 | | 20 and deeper |
| Tier 9 | 0.00003 | | 21 and deeper |

**What a run holds.** The chance that a run reaching each floor holds at least one, on any floor on the way. Finding it takes searching: a regular player searching about two sources in three finds roughly two thirds of it.

| In the dungeon at all, reaching floor | 3 | 6 | 10 | 13 | 16 | 20 |
|---|---|---|---|---|---|---|
| Rare gear | 87% | 99% | >99% | >99% | >99% | >99% |
| Epic gear | 9% | 26% | 52% | 70% | 83% | 93% |
| Legendary gear | 1.5% | 5.5% | 14% | 23% | 32% | 46% |
| A named unique | | | | | | 2.2% |
| An organ | 0.4% | 0.4% | 0.8% | 1.8% | 2.4% | 3.9% |
| A tier 3 book or page | | | 7.7% | 13% | 13% | 13% |
| A tier 4 book or page | | | | 2.0% | 4.9% | 5.8% |
| A tier 5 book or page | | | | | 0.2% | 0.8% |

Organs appear only on floors with a creature that carries one: bone hulks, abyss lurkers and rift horrors.

**Where it lives:**
- **Data:** `game/src/resources/items/treasure.tres`, exported to `shared/schemas/treasure.json`. Each loot table gains `treasure_weight`.
- **Server:** it rolls a floor's treasure from the run's secret seed over the sources the floor declared. Every claim recomputes the same answer and hands over what lies in that source; a capped book or page is minted against its supply as before (decision 0039).
- **Game:** it rolls the same rules for offline play, as it always has for loot.

### Thinner loot

Everything a source rolls itself is 15% of what it was, by the numbers decision 0041 recommended:
- **Items:** each table's chance of nothing is raised so an ordinary item turns up 15% as often.
- **Gold:** a table's chance of gold is ×0.3 and its amount ×0.5. A floor's loose piles are a quarter as many and 60% as large.
- **Reagents:** a table's chance of a reagent is ×0.15.

### Contracts: reworked and funded

**Funded.** `CONTRACT_TOKEN_CAP_TOTAL` defaults to the owner's 250,000 tokens a day for every account together, beside the 9,999 a day for one account. A total of nought leaves contracts unfunded. This applies on testnet and locally; no mainnet deployment is authorised.

**Reworked.** The goals were tuned against the simulation until a daily hard contract is finished by 15% to 26% of the players offered it and a weekly one by 4.5% to 15%. Routine contracts now run from 21% to 78%. Rewards are unchanged.

| Contract | Before | Now |
|---|---|---|
| Hulk Breaker (daily) | 2 hulks in a run | 5 hulks in a run that reaches floor 7 |
| Carrier Burner (daily) | 3 carriers in a run | 4 in a run that reaches floor 8 |
| Knight Fall (daily) | 2 knights in a run | 4 in a run |
| The Twelfth Stair (daily) | reach floor 12 | The Eleventh Stair: reach floor 11 |
| A Rare Thing (daily) | bring home a Legendary | bring home an Epic from floor 8 or deeper |
| Drake Slayer (weekly) | 2 drakes in a run | 1 drake |
| Lurker Bane (weekly) | 5 lurkers below floor 10 | 7 |
| Horror's End (weekly) | 2 rift horrors in a run | Blacksteel Reckoning: 14 knights, below floor 7 |
| Sentinel Toppled (weekly) | 2 sentinels in a run | The Fifteenth Stair: reach floor 15 |
| The Deep Road (weekly) | reach floor 20 | The Dragon's Door: reach floor 13 |
| Relic of the Deep (weekly) | bring home a Mythic or better | a Legendary from floor 10 or deeper |

Routine goals that nearly everyone or nearly no one met were moved as well: Bone Tally, Lamp and Ledger, Home Alive, Into the Warrens, Web Cutter, Ten Returns, Hoarder's Count, Five Fine Things, and Crypt Walk, which became Fortress Walk.

### What the simulation says now

The baseline is 10,000 players over six months, about 3,000 playing at once. Loot rows compare both games with contracts unfunded; contract rows compare them funded at 250,000 a day.

| | Before | Now |
|---|---|---|
| Runs that end in a death | 27% | 29% |
| Floors reached, on average | 8.7 | 5.4 |
| Gold made a day played | 13,842 | 2,224 |
| Share of gold made that sinks take | 2.8% | 16.5% |
| A regular player's first Legendary | 2 runs, 99% within 30 days | 26 runs, 51% within 30 days |
| Regular players with Epic in every slot by day 90 | 95% | 0% |
| Tier 3 / 4 / 5 books found in six months | every one | 1,599 / 26 / 0 |
| Daily hard contracts finished by | 35% to 69% | 15% to 26% |
| Weekly hard contracts finished by | 0% to 35% | 5% to 15% |
| Treasury after six months, from 100M | 88.8M | 81.9M |

**Earnings and runway with contracts funded:**
- **Per player:** a casual player earns about 2 tokens a day played from contracts, a regular 59 and a hardcore player 411.
- **Treasury:** it loses about 115,000 a day at this population, which is about 2.0 years of runway.
- **Growth:** at three times the players, sinks return more than the cap pays out and the treasury grows, but each player earns about a third as much.
- **Unpaid contracts:** on the busiest days the cap is reached, and 6.7M tokens of finished contracts went unpaid in six months.

## Consequences

### The rare is a story again
Most runs to the sixth floor hold no Epic, and a Legendary is a find a regular player waits weeks for. Mythic and above still come only from the crucible's deep recipes, whose books now last for years.

### Declaring a richer floor buys less
A client that declares the most sources a floor can hold (threat model T5a) no longer gets more rare loot: a floor's treasure is drawn for the floor, not per source.

### Still the owner's to decide
- **Gold sinks.** Gold made is still about six times gold spent. Sinks worth about 1,900 gold a day played would close the gap. Lantern oil by the floor, stash space and reagents from the quartermaster are candidates, each a design choice.
- **The burn split.** The crucible is now the largest coin sink and burns all of its fee. Sending half to the treasury would stretch the runway from about 2 years to about 5.6.
- **Contract rewards.** They are unchanged placeholders. The cap binds on busy days, and a hardcore player's 410 tokens a day played reaches the 50,000 entry holding in about four months. That is play to earn at a scale that needs legal review before mainnet.
- **The entry holding against the player count.** At 50,000 tokens each, the billion caps concurrent players at about 18,000.
- **The high-tier repair line stays at Epic.** Epic gear is treasure now, so coin repair is the premium it was meant to be.

### Nothing migrates
Items already found keep their rarity. Only what floors give up from now on changes.
