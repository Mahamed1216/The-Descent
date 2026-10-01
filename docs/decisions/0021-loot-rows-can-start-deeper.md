# 0021: Loot rows can start on a deeper floor

Date: 2026-09-29
Status: Accepted.

## Context

The owner asked for the crypts, weapon racks and armour stands dressing every floor to be
lootable, "rarity of loot and actual loot dependent on floor".

Rarity already depended on the floor: the rarity bands shift their weights with depth, a
table can roll more picks per floor down, and gold grows per floor. What a table could
drop did not. A weapon rack on the first floor could hold the same steel as one on the
fifth, only rolled better, so a knight's plate could turn up in the first room of a run.

## Decision

### A row says the shallowest floor it drops on

[LootEntry] has `min_depth`, one by default. Above that floor the row is left out of the
table altogether rather than weighted to nothing, so the chance of nothing stays exactly
what the table says. A guaranteed row waits for its floor too. Every row written before
this starts on the first floor, so every older table rolls exactly as it did at every
depth; `loot_depth_test.gd` holds that.

The server's roll (`services/game-api/src/items/roll.ts`) applies the same rule, read from
the exported `min_depth`. The server keeps its own random streams and never has to agree
with the client item for item, only rule for rule, so it can never mint a row above its
floor either; `roll.test.ts` holds that.

### Furniture that holds something is searched, not broken

Sarcophagi, tombs, weapon racks and benches, armour stands, potion shelves and bone niches
carry loot tables and are built as the same [LootCrate] that crates and barrels are, with
a verb of "Search". Stone and iron have no toughness: a blow lands on nothing, and a
searched tomb still stands in the way, where splinters do not. Each is drawn emptied once
searched, from art painted for it in [PropPainter], so a floor can be read for what has
already been gone through.

| Furniture | Table | Deeper rows |
|---|---|---|
| Sarcophagus, tomb | `tomb_loot` | knight's helm and mantle from floor 2, the Pallid Seal from floor 3 |
| Weapon rack, bench | `weapon_rack_loot` | iron sword and hammer from floor 2, grave shield from floor 3 |
| Armour stand | `armour_stand_loot` | grave shield from floor 2, knight plate from floor 3 |
| Potion shelf | `potion_shelf_loot` | none |
| Bone niche | `bone_shelf_loot` | hulk jawbone from floor 3 |

## Consequences

- The per-floor limit the server exports in `floors.json` still counts only urns. Crates,
  barrels and furniture add sources beyond it, so it must be recomputed before the client
  sends loot claims to the server. It does not today; see the design bible.
- Tuning which rows start where is a content change, not a code change.
