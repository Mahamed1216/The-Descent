# 0068: The deep cast are generated, and rigged here

Date: 2026-10-28
Status: Accepted. Supersedes the modelling half of
[0066](0066-the-deep-cast-modelled-in-blender.md); its clips, its rigs' bone names and the way the
game draws the deep cast stand.

## Context

[0066](0066-the-deep-cast-modelled-in-blender.md) remade the eighteen creatures of floors 4 and
down in Blender, sculpted by script from clay. They were a step up from the code-built ones, but
still read as built rather than alive beside the catacombs' generated cast
([0024](0024-the-cast-are-rigged-models.md)). The owner put more Higgsfield credits on the account
and asked for the lower floors' monster designs to be made better.

## Decision

### Each body is generated from a drawn concept

For each creature a concept is drawn (gpt-image 2.5, 0.25 credits): the whole body on a plain grey
ground, every limb clear of the others. Tripo H3.1 image-to-3D (18 credits) turns it into a
textured body of about two million triangles with colour, normal and packed occlusion, roughness
and metal maps. A concept that hides a limb loses it: the first web weaver came out with seven
legs and the first lurker with six, so both were drawn again from above with all eight legs
splayed, and generated again.

### Blender brings it into the game's terms

`tools/art/blender/generated_kit.py`:

- **Imported merged.** A generated body comes split at every seam of its thousands of texture
  pieces; imported with `merge_vertices` it is one piece again, and does not crack as it moves.
- **Brought down** to ten to eighteen thousand triangles, keeping the generator's own unwrapping:
  re-unwrapping a generated body cuts it into thousands of slivers. Only the surface detail the
  lost triangles carried is baked, as a normal map; the colour and the packed map are the
  generator's, scaled to 1024 square. (A Blender trap: setting an image's colour space reloads it
  from where it came, so a baked image goes black and a scaled one returns to its old size; the
  colour space is settled first.)
- **Stood up** at the height [CharacterModels] lists, facing -y. A figure is measured to the top of
  its head, not of the lamp pole it holds up.

### Humanoids are rigged by Meshy, and what they hold is made rigid

The eight figures go to Higgsfield's `3d_rigging` (Meshy, 8 credits with its idle), told their
whole height including what they hold above their heads, and come back on the same humanoid
skeleton the catacombs' cast and the delver have, so `build_character.gd` retargets the delver's,
the rattler's or the hulk's clips onto them as before. Meshy weights a held spear or staff to
every bone near it, so it bends at the knee; `fix_gear.py` catches what each figure holds by a
simple shape measured on its rigged body (a capsule round a shaft or a blade, a box round a shield,
a crossbow or a lantern), kept in `generated_gear.json`, and weights it wholly to the hand that
holds it. Where the held thing touches the body (a spear's butt on a boot, a blade's edge against a
thigh), the faces joining them are cut, or they would stretch into a line across the floor.

### Beasts are rigged by measuring them

The rat, the spiders, the drakes, the salamander and the rift horror keep their 0066 skeletons and
clips, bone for bone: only where each joint sits is measured from the generated body
(`gen_plague_rat.py`, `gen_animals.py`):

- the feet are the ends of the body furthest along its surface from the middle of its back, held up
  or down (the lurker rears its hind pair), and far out where no fang reaches;
- a spider's legs are traced up from the feet along the surface until the bands widen into the
  body; a beast's legs until the body is half as thick as its trunk, measured by casting a ray
  inward from each vertex, since its toes spread and its thighs run into it too smoothly for width
  to tell;
- tails, necks, wings and tentacles are the middles of rings measured from their far ends;
- the clips read each leg's reach and stance from the rest pose rather than the hand-built numbers,
  so a measured body walks as a built one did.

### What the game sees

Nothing changes for the game: each creature is still one skinned mesh with the same poses, notes
and heights, and the deep cast's model and view tests pass unchanged. `capture_cast` now frames
each character by its listed height, so a drake and a cave spider can both be reviewed.

## Consequences

- The eighteen look of a piece with the catacombs' cast: real anatomy, cloth, armour and wear.
- The remake cost about 340 Higgsfield credits (twenty bodies, a dozen rigs, two dozen concepts);
  127 remain.
- The character assets grew from 68 to 94 MB in the repository; the generated sources (concepts,
  dense bodies, rigged bodies) stay in `art_review/`, out of git, as the catacombs' cast's did.
- 0066's sculpting scripts stay: their clips drive the generated beasts, and any one of them can
  still rebuild its hand-made creature.
- A generated rig is only as good as its measurements: a creature whose limbs touch or whose feet
  are hidden needs its concept drawn again, as the two spiders did.
- **For the owner:** the bodies, rigs and concepts are Higgsfield's generators' output under the
  account's plan, as the catacombs' cast is. Commercial use rests on Higgsfield's terms for that
  plan; that is the owner's to confirm before launch.
