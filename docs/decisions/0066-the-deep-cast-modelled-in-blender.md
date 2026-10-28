# 0066: The deep cast are modelled in Blender

Date: 2026-10-13
Status: Accepted. The art pass [0026](0026-biomes-are-data-and-the-warrens-poison.md) left for
later: the creatures of floors 4 and down were built in code from boxes and lathed shapes. Their
sculpted bodies are superseded by generated ones ([0068](0068-the-deep-cast-generated.md)); the
skeletons and clips here still drive them.

## Context

The catacombs' cast (the delver, the skeletons, the hulk) are generated, rigged and animated
models ([0024](0024-the-cast-are-rigged-models.md)). The eighteen creatures of the six deeper
biomes were built in code ([CreatureModels]), a handful of solid parts turned by hand, so a
biome cost no generation credits. Seen in the launch trailer's close shots, the owner judged
them blocky and not of a piece with the rest of the game, and asked for them to be remade
"more 3d and real with a lot of details" in Blender, from reference.

## Decision

### Blender, run by script, is the tool

Blender 5.2.2 LTS (portable, `tools/blender/`, kept out of git; downloaded from
download.blender.org and checked against its published SHA-256) builds every creature from a
Python script in `tools/art/blender/`, run headless. Nothing of Blender ships with the game;
it is a tool, as Godot's export templates are. The scripts are the source of the art: a
creature is remade by editing numbers and running its script, as the code-built ones were.

The references are the owner's own art package first (the Shadowed Monster Bestiary's plague
rat and spider, the armour sheets' knights, the classes sheet's assassin and mystic), then
public photographs for anatomy (Wikimedia Commons' brown rats).

### Each creature is sculpted, baked, rigged and animated

- **Sculpted** (`descent_kit.Clay`): balls, ellipsoids and coils laid like clay, fused by a
  voxel remesh and smoothed at the seams, carved by booleans (a mouth, an eye socket). Hard
  parts (teeth, claws, horns, quills, eyes, blades) are made apart and kept crisp; cloth is
  lofted as a sheet through rings ([humanoid_kit.garment]) with its openings, folds and a torn
  hem.
- **Detailed** with array noise over every vertex at once: fur that flows from head to tail,
  scales, scutes, cracks, veins, chain links, weave. Boils are raised out of the skin, not
  stuck on it ([descent_kit.swell]).
- **Painted** per vertex (colour, roughness, metal) from where each vertex is: bare skin, sores,
  markings, rust, soot.
- **Baked** onto a game mesh of six to fourteen thousand triangles: albedo darkened in its
  crevices by the baked occlusion, a tangent normal map, and roughness and metal packed as glTF
  packs them, each 1024 square.
- **Rigged.** Animals, spiders, drakes and the rift horror get skeletons of their own and
  clips posed in code: a trot of diagonal pairs, a spider's alternating fours, a lizard's
  sideways wave, each foot reaching for the floor with two-bone inverse kinematics so it stays
  planted through the stride. Humanoids are built round the catacombs' generated skeletons and
  move with their clips: the thief with the rattler's, the carrier and the sentinel with the
  hulk's, everyone else with the delver's. Clothes and armour take their weights from the body
  under them; stone moves whole with the bone under it.

### The game draws them as it draws the cast

`build_character.gd` brings each in as it brings in a generated character. A `notes.json` beside
a creature's clips gives what cannot be measured from bones: a rat's ground speed, when a bite
lands. Each creature is listed with its height in [CharacterModels]; the code-built model stays
in [CreatureModels] behind it and is drawn wherever a creature has no model yet.

[CharacterView] learned what the deep cast does that the catacombs' cast did not: hanging from
the ceiling upside down (the abyss lurker), a close blow swept with the tail as a clip of its
own (`sweep`, the drakes), and a sleeper standing stone still (the sentinel, frozen in its idle
or held in a `dormant` clip). A creature with no sheet is found by the picture that names it
([CardView]).

The darkness rule is unchanged: every model is drawn with the character material, masked by
what the delver sees, and casts no shadow.

## Consequences

- Eighteen models, each a few seconds of script to rebuild; a full creature takes one to three
  minutes on the development machine, most of it the bake.
- Humanoids walk and swing as the delver does. The crossbowman fires with the delver's sword
  slash; a clip of its own would need posing.
- Metal is painted half metal: with no sky in the dungeon to reflect, wholly metal plate shows
  only highlights and is black between them.
- The owner's Higgsfield credits are not spent; a creature can still be swapped for a
  generated model later by replacing its files.
