# 0072: Class bodies and looks

Date: 2026-11-04
Status: Accepted. Milestone 13d of the [Phase 13 plan](../PHASE_13_PLAN.md).

## Context

The owner chose a generated body for each class, with colours over it, and looks saved by name to
wear again (decision 0069). Until now every delver was drawn as one body, the delver who is
already a ranger in leather, and the bow's draw and a spell's casting were played as the swing.
Online, other players had to be drawn as their class too, and nothing a player sends may make
anyone look like something the game does not offer.

## Decision

### A body for each class

| Class | Body | Made from |
|---|---|---|
| Knight | `knight_delver` | a Higgsfield concept, Tripo 3D body, Meshy rig |
| Ranger | `player` | the delver, as before |
| Mystic | `mystic_delver` | a Higgsfield concept, Tripo 3D body, Meshy rig |
| Assassin | `assassin_delver` | a Higgsfield concept, Tripo 3D body, Meshy rig |

- Each new body is cleaned in Blender by `tools/art/blender/gen_humanoid.py` (as the deep cast's
  were, decision 0068), rigged, and given the delver's clips: idle from its own rig, and attack,
  block, death, guard, hit and walk retargeted from the delver's, so every class moves alike.
- **Two new clips for every class body:** `draw` (Meshy's "draw and shoot from back") and `cast`
  (Meshy's "charged spell cast"). The 3D view plays them against how far the action has gone:
  the draw over the first 56% of its clip as the bow is drawn, then held at full draw; the cast
  over 90% of its clip as the spell's cast time runs, so its release lands as the spell does
  (`action_timing` on the player, the net delver and the remote delver). A body without a clip
  plays the swing, as before.
- [CharacterModels.body_of] maps a class to its body; anything it does not know is the delver.

### A look is four choices from fixed lists

- [CharacterLook]: cloth, leather, metal and skin, each a choice from a short list (9, 6, 5 and 7
  choices), nought always being the body's own colour. The lists are earthy, as the bible's palette
  is: crimson, moss, woad, ochre, bone, soot, plum and rust cloth; tan, umber, black, oxblood and
  ash leather; bright, blackened, bronze and gilt metal; six skin tones.
- **A mask for each body**, painted from its own textures by `tools/art/paint_look_mask.gd`: red
  for leather, green for metal, blue for skin, and cloth whatever is left. Metal is where the
  model's own metalness is high; skin and leather are told apart by hue, saturation and value.
- **The character shader** recolours each part in its chosen colour scaled by the painted
  light, so the folds, scratches and shading stay and only the colour changes. A part left as its
  own is untouched. The darkness rule is untouched: the look is coloured before the mask, so a body
  in the dark is as black in any colour.

### Looks kept by name

- [LookBook]: up to five looks an account keeps by name, to wear on the next character. A look
  saved under a name already kept replaces it in its place; a sixth name is refused rather than
  pushing an older one out unasked. A name is letters, numbers, hyphens and apostrophes in words a
  single space apart, at most 24 long.
- Kept on the account, not the character: a look outlives every delver who wore it.
- Offline the profile keeps them (save format 8, migrated from 7 with none kept). Online the
  server keeps them and the camp reads them each time it dresses a character.

### Dressing a character in the camp

- Making a character is now two steps ([CharacterPanel], then [LookStage]): Enter on a class goes
  on to its look; Escape goes back to the classes.
- The class's body turns on a stand in its own light, holding its kit's weapon and shield, in the
  look as it is chosen. Up and down choose a row; left and right change it; a swatch shows the
  colour chosen.
- **Saved look** wears one kept, **Save this look** asks for a name, **Forget it** forgets the one
  worn, and Enter on any other row makes the character. Pressing Enter twice makes one in its
  body's own colours, as before.

### The server keeps the lists

- The lists' sizes, the most kept and the longest name are exported to `shared/schemas/classes.json`
  (`looks`), so the service holds a look to exactly the game's lists.
- `POST /v1/characters` takes an optional `look`; one with a choice off its list, a part the game
  has not, or a choice not a whole number is refused (`bad_look`), and nothing is made. The look is
  kept on the character (`characters.look`, migration 0026).
- `GET /v1/looks`, `PUT /v1/looks/:name` and `DELETE /v1/looks/:name` keep the saved looks
  (`saved_looks`, migration 0028): five at most (`too_many_looks`), a name the game would not keep
  refused (`bad_name`), each account's own. A saved look is a preference worth nothing and never
  traded, so forgetting one deletes its row, the one place the service deletes anything a player
  made.

### Online, others see the class and the look

- The instance server is told the character's look with the loadout, and says each delver's class
  (`cls`), look (`lk`) and how far through a draw or a cast it is (`at`) in the delver's state.
- A remote delver is drawn as the body of the class named, in the look given, each choice held to
  its list: a class it does not know is the plain delver, and a colour off a list is its own. A
  player's machine can never be told to draw anyone as something the game does not offer.
- Nothing about a look is ever decided by the client: the server keeps what was chosen, and
  others are drawn from what the server says.

## Tests

- `looks_test.gd`: the lists, a look's colours and wrapping, a look held to its lists when read,
  the server's validity rule, the book's five and its names, each class's body, mask and clips,
  and a character made in a look keeping it through a save.
- `look_stage_test.gd`: the stage opens on the class's body, a row changes the body's colours,
  looks are kept, worn again, refused past five and forgotten, and the panel makes a character in
  the look chosen there; Escape goes back to the classes.
- `character_view_test.gd`: a draw is played as far as the bow is drawn; a cast releases as the
  spell lands; a look is worn and its mask loaded.
- `online_floor_parts_test.gd`: a remote delver is drawn as its class's body in its look, and an
  unknown class or an off-list colour is the plain body in its own colours.
- `save_service_test.gd`: a v7 save migrates with no looks kept and its character in its own
  colours.
- Service: `looks.test.ts` (a character made in a look, refused off the lists, saved looks kept,
  replaced, capped at five, forgotten, each account's own, names refused) and
  `instance_runs.test.ts` (the loadout carries the look).

## Not done here

- **The Assassin's leathers read as cloth.** Its body is painted in one dark brown hue, which the
  mask cannot split, so on the Assassin the leather choice changes little and the cloth choice
  colours almost all of it. Likewise the Ranger reads mostly as leather. A mask painted by hand
  would split them; the generated one is good enough to ship.
- **Gear is not recoloured by a look.** A shield, a weapon or a light keeps its own colours, and its
  dye (decision 0040).
- **The body does not change with armour.** A Knight in an Assassin's jerkin is drawn as a Knight.
  Armour models of their own are later work.

## Consequences

- Each class is drawn as its own body, offline and online, and moves with the same clips.
- Bows are drawn and spells are cast with clips of their own.
- 67.5 Higgsfield credits were spent on the three bodies and the two clips: 59.5 are left.
- No new code dependencies.
