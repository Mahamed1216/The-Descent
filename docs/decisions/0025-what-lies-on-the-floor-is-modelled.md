# 0025: What lies on the floor is modelled

Date: 2026-10-02
Status: Accepted. The last of the painted cards in the 3D view after
[0023](0023-furniture-is-modelled-in-code.md) and [0024](0024-the-cast-are-rigged-models.md).
Milestone G4.

## Context

After G3 the furniture and the cast were solid and everything that lay on the floor was
still a picture laid flat on the stone: the bones and skulls of the dead, rubble, grates,
the runners in the halls, spider eggs and cocoons, every item dropped as loot, gold, keys,
the plates of the spike traps, and the arch of the extraction gate. Lit by the same fires as
the models round them, they read as stickers on the floor.

## Decision

### They are built in code, as the furniture is

`RemainsModels` builds the remains and the clutter, `LootModels` the loot, gold and keys,
and `FixtureModels` the trap plates and the gate, from the boxes, turned shapes and cut
outlines of `ModelMeshes`, in the floor's own finishes. Bone is carved stone tinted ivory, as
on the bone shelves; rubble is the walls' own stone; armour is drawn in its set's colours,
as its icon is.

### A model stands for the picture it replaces

Each is named for the picture the 2D world draws: a prop or fixture as `PropPainter` and
`FixturePainter` name them, an item by its id as `ItemPainter` names its icon. So the 3D view
finds the model from the picture, as it does for the furniture, and a trap's armed plate
becomes its sprung one exactly when the 2D world says it has fired.

### What lies flat lies on the middle of the floor its picture covers

A picture laid flat covers floor north of its anchor, not a footprint behind its front edge,
so these models are built lying on the floor centred on their anchor (`PropModel.lying`) and
put on the middle of the floor the picture covered. The remains of a floor's dressing are
turned a little by where they lie, so the dead of a floor do not all lie the same way.

A weapon, a shield or a light dropped as loot lies as the very model it is held as, on its
back with its face up and its foot to the south, rather than staying a picture.

### A trap reads by its shape

Armed, its teeth stand up out of the plate and catch the torchlight; sprung, they lie snapped
shut across a plate sunk into the slab, over old blood. The difference is the shape, not the
colour, as in its picture, so it can be read in torchlight.

### The gate's veil is part of the gate

The light standing in the extraction gate's arch was a picture drawn only while the gate
stands open. The gate's model has the veil in its opening as a surface that is nearly black
while the gate is shut and burns blue while the 2D world draws the light, through the same
means a brazier's coals glow while its flame burns (each model now says the colour its glow
burns, `PropModel.glow`).

### Darkness and shadow as before

Every one is made through `WorldMaterials.prop`, so it is blacked out wherever the player
cannot see, like the stone; loot, gold and armed traps still hide themselves through
`Concealable` and take their models with them. None throws a shadow.

## What stays a card

Webs: thin and seen through, a web is a picture. Stains are decals. Fire is drawn fire.

## Consequences

- The 2D view, and everything the game plays by, is unchanged.
- `prop_models_test.gd` holds every new model to the rules every model keeps: every face
  outward, every finish painted, what lies down lying low and centred, the armed trap taller
  than the sprung one, the gate's veil the one surface that glows.
- An item added without a model keeps its icon as a card until it is given one.
