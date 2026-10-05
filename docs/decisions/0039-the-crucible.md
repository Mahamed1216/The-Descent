# 0039: The crucible: ingredients, recipe books, torn pages, and crafting in tokens

Date: 2026-10-05
Status: Accepted. Milestone E3 of the economy plan ([0035](0035-the-economy-plan.md)), as the owner reshaped it (see 0038). Every price and chance below is a placeholder until the economy simulation (E5) and the owner set it.

## Context

The owner asked for:

- **A fully fleshed out crafting mechanism** with ingredients and outcomes.
- **Good outcomes**, because crafting costs tokens and burns them.
- **Random crafting that can fail** without the right ingredients in the right quantity.
- **Recipe books found on floors**, extracted and used from the main menu, in a section apart from the quartermaster.
- **Books and outcomes worth auctioning** on the public market for tokens.
- **Hard caps on the rarer books**, with torn pages holding part of a recipe.
- **Rarity chances shown** before crafting.
- **Some basic books.**

## Decision

### Ingredients

There are two kinds of ingredient. The full list, with where each is found, is in the content catalogue (the published page linked from this milestone).

**Reagents (42), six to a biome.**
- **Where they live:** a reagent is counted in a satchel rather than carried in cells, like gold. A pinch of dust takes no room in the pack.
  - **On a run:** reagents are at risk, banked through the gate, and lost with a death.
  - **At home:** they sit beside the stash.
- **Where they're found:** each reagent says which loot tables it turns up in, on which floors, and how often (`ReagentItem`). A loot table only says how often it gives up any reagent at all (`reagent_chance`). Adding a reagent never means editing a dozen tables.
- **Rarity:** reagents run from Common to Mythic. The deeper the biome, the rarer its reagents.

**The 11 trophies** already in the game (skulls, silk, scales, shards, the idol) are ingredients too. They stay in the stash and keep their gold value. A recipe takes them from the stash.

### Recipes, books and torn pages

**37 recipes across all nine tiers**, from Basic to Named Unique:

| Book tier | Recipes | Copies of the book | Rarity of what it makes |
|---|---|---|---|
| Basic | 6 | no limit | Uncommon 45%, Rare 40%, Epic 15% |
| Uncommon | 6 | no limit | Rare 50%, Epic 35%, Legendary 15% |
| Rare | 7 | 2,000 each | Rare 30%, Epic 45%, Legendary 25% |
| Epic | 6 | 500 each | Epic 45%, Legendary 40%, Mythic 15% |
| Legendary | 5 | 100 each | Epic 20%, Legendary 50%, Mythic 25%, Relic 5% |
| Mythic | 3 | 25 each | Legendary 40%, Mythic 40%, Relic 15%, Artifact 5% |
| Relic | 2 | 10 each | Mythic 45%, Relic 40%, Artifact 15% |
| Artifact | 1 | 3 | Relic 50%, Artifact 50% |
| Named Unique | 1 | 1 | Named Unique, and made only once |

Draughts, keys and ropes come out as they are, several at a time.

**Pages:**
- Each recipe has three torn pages, each naming some of its lines with their quantities.
- A capped recipe's pages are capped at three times its book.
- The Relic and Artifact recipes' outcomes are capped too: 50 and 15 ever made. The one of a kind is made once.

**Books and pages are items like any other:**
- They are found, carried, banked, and one day sold.
- They are never authored twice: `RecipeLibrary` makes each book and page from its recipe, and `ItemCatalogue` asks the library for any id it does not hold, so a saved book loads like a saved sword.

**How they're found:** a container or body with a library chance (`library_chance`) may give one up.
- **Which recipe:** one found at that depth, chosen by its find weight.
- **Book or page:** the whole book, by its tier's book share (40% for Basic, falling to 8% for the one of a kind), otherwise one of its pages.
- **Where libraries are richest:** bone shelves and potion shelves, then tombs. Elite creatures sometimes carry one.

**New items, made only at the crucible:**
- the Greater Healing Draught;
- Eclipse Edge and the Heart of the Drake (Relic);
- Kingsbane (Artifact);
- Oathbreaker, the one of a kind.

### The crucible's rules

**What makes something.** A mixture makes something only when it is exactly a recipe: every line, in exactly its quantity, and nothing else.

**How likely it is to take:**

| What the stash holds | Chance |
|---|---|
| The recipe's book | certain |
| Its torn pages, and not the book | 25%, plus 20% per page held (85% with all three) |
| Nothing of it, but the mixture is exactly right | 25% |

**Why the book stays valuable.** Once one player knows a recipe, it can be posted anywhere, and anyone can try the mixture. If the list alone were the recipe, the book would be worthless the day it was first read. The book holds the method: it is what makes a craft certain, so it keeps its value at auction however widely the list is known.

**Every attempt costs:**
- **The fee, burnt.** The fee is set by what goes in:

  | | Coin |
  |---|---|
  | Every attempt | 25 |
  | Each unit of a Common ingredient | 5 |
  | Uncommon | 12 |
  | Rare | 30 |
  | Epic | 75 |
  | Legendary | 180 |
  | Mythic | 450 |

  An experiment costs the same as the recipe it turns out to be, so the price says nothing about what the mixture is.
  - **Examples:** a basic recipe costs about 50 coin, a Legendary one 200 to 500, and the one of a kind 2,695.
  - **Where it goes:** the owner said the fee is burnt (decision 0038), so the burn share is 1.0. It is one number to change.
- **What went in, used up.** Reagents and trophies alike, whether the attempt takes or not.

**A failure says how close it came:**

| What happened | What the crucible says |
|---|---|
| No recipe calls for these together | "nothing stirs" |
| The right things in the wrong measure | "something stirs, then settles" |
| An exactly right mixture without the method | "it almost took" |

**Room first.** Before any attempt, the stash must have room for the largest thing the crucible makes: two cells by three. It is asked of every attempt alike, so it reveals nothing either.

### The rungs above Legendary, and traits for everything

**New rarity bands.** The rarity table stopped at Legendary. Mythic, Relic and Artifact bands now exist, with higher quality floors and no loot weight. Only a recipe reaches them.

**Traits for every family.** The design bible says Legendary and above must carry a trait, but only daggers, hammers and boots had any. Every other Legendary item broke the rule, dropped or made. Seven traits close the gap:

| Trait | For |
|---|---|
| Heartseeker | swords |
| Sundering | axes |
| Bulwark | shields |
| Steady Flame | torches and lanterns |
| Unyielding | armour |
| Shadowed | armour |
| Ward of the Deep | charms and seals |

They are added to every loot table's affix pool, so drops keep the rule as well as crafts.

### The screen

**THE CRUCIBLE** is a main-menu entry of its own, between the stash and the party.

- **Left:** the recipes the stash knows something of, each marked as book or pages held, plus an Experiment row.
- **Middle:** every reagent and trophy there is to put in.
- **Right:** the mixture.
  - **A chosen recipe:** its known lines show what is held against what is needed, and its unknown lines show as unknown.
  - **Before committing:** the screen shows what it makes, its rarity chances as bars, how likely it is to take, and the fee.
- **After a craft:** the screen says what came of it, and the item goes straight into the stash.

### On the server

Online, the server makes every attempt:

- **One transaction:** the fee is burnt in the ledger with the reason `craft`, the reagents and trophies are used up, the roll is made from a fresh random seed the client never sees, the item is placed in the stash, and the attempt is recorded in `crafts`.
- **Retries:** an attempt is idempotent through its key.
- **Caps:** capped books, pages and outcomes are minted against `item_supply`, whose check constraint is the cap. Each copy is numbered: copy 7 of 25. An exhausted book gives way to one of its pages, and an exhausted page to nothing.
- **Reagents:** claims count reagents into `run_reagents`, and settlement banks them into `reagent_wallets` with an append-only record.

### The market

Books, pages and everything the crucible makes are server-owned items. The rarer ones carry serial numbers, and crafted items record the recipe they came from. They are ready to be listed when the marketplace is built, which is the milestone after E5. This milestone does not build the auction house.

## Consequences

- **A new token sink:** crafting is the first sink a player reaches for as soon as they have a recipe. Its fees and chances want simulating in E5 with the rest.
- **Experimenting costs tokens:** brute-forcing recipes is bounded by the fee and the ingredients each attempt uses up. Recipes will become public knowledge. The book keeps its value by holding the method, as above.
- **Offline is a sandbox:** books found offline are not numbered, and nothing there counts against a cap. The caps hold online, where the server mints every copy.
- **Threat model:** brute-force discovery, a rigged roll, minting past a cap, and a retried attempt are covered in T11.
- **Known limitations:**
  - Reagents weigh nothing on a run.
  - The quartermaster neither sells nor buys them.
  - Books and pages are drawn from one painted book and one painted page, tinted by tier, until they have art of their own.
