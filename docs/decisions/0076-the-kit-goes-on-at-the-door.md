# 0076: The kit goes on at the door

Date: 2026-12-29
Status: Accepted. The owner asked for the first two findings of
[decision 0074](0074-the-class-playtest-pass.md) to be fixed.

## Context

The playtest found two ways a new player lost their class in the first minute:

1. A new character arrived with their kit in the pack: no weapon in hand, no armour, no light.
2. ENTER THE DARK TOGETHER, on the party panel, went straight down with nothing packed. The player
   got the issued sword and torch, and the class's kit stayed in the stash.

## Decision

### Packed kit is put on as a run begins

- `ClassKit.put_on` puts each kit piece in the bag into its slot, if the slot is free. Offline
  `RunState.start_run` calls it; online the instance server does, as it builds a player's pack. It is
  one rule in one place, and online the server decides it.
- **Every run, not only the first.** The camp has no way to wear anything, so a character who came
  home with their kit would otherwise arrive unarmed on the second run too.
- **Only kit.** Found and bought gear is left where it was packed: which of two swords to wear is the
  player's choice. So is anything in the safe box, which was put there to be kept.
- **The torch before the shield.** The Knight's kit has both, and they share a hand. A Knight alone
  behind the shield sees nothing, so the torch is in hand and the shield in the pack, one swap away.

### The party goes by the camp

- The party panel's button now reads PACK FOR THE DARK and leads to the camp, which says why. Going
  down from the camp already seats a party together (decision 0056).
- A player with no name is still asked for one first, because the camp cannot ask.

## Tests

- `kit_at_the_door_test.gd`: every class arrives armed, dressed and lit with nothing lost or doubled;
  the Knight's torch and shield; found gear, the safe box and filled slots left alone; the instance
  server follows the same rule, and the torch can still be traded for the shield.
- `main_menu_test.gd`: the camp says why the party sent the player there, once; nobody is sent
  anywhere when the vault does not answer.
- `class_playtest.mjs` checks what each class wears on arrival, through a real service.

## Consequences

- The Knight's guard needs a swap in the pack. A strap-on light for the Knight, or a line on the
  camp's card saying "Shield or torch: one hand", is still the owner's to choose (finding 3 of 0074).
- A player who goes down from the camp having packed nothing still gets the issued sword and torch,
  and leaves the kit in the stash. The camp's message asks them to pack.
- Someone still held in a dungeon returns to it by the camp as well.

## Verification, 2026-12-29

- The whole game suite: 2,201 of 2,201 tests passed. Lint is clean.
- Live, through a real service: the Knight, the Ranger and the Assassin each arrived wearing four
  pieces. **The class playtest has not passed in full.** The machine had run out of free local
  network ports (about 30,000 closed connections Windows had not released), and requests failed at
  random. The Mystic lost its connection before its pack arrived, two runs did not end, and the
  Ranger came home with 27 arrows where 24 were left.
- To do after a restart: run `node game/tools/class_playtest.mjs` again. If the arrow count is still
  wrong, it is a bug of its own; if not, a lost request can still leave the service's count behind.
