# 0017: Characters are drawn from the elevated camera

Date: 2026-09-25
Status: Accepted.

## Context

[0016](0016-art-is-lit-through-normal-maps.md) lit every character through a normal
map made from its sheet, and kept the shading of the rendered figures the sheets were
cut from. It left one thing open and said so: the strips in `art_review/strips*` were
drawn at eye level, with the camera at a character's chest, while the floor they
stand on is seen from above. The owner asked for the characters and monsters to look
more like the pre-rendered sprites of the old isometric RPGs, and then for the
elevated angle to be drawn.

What reads as solid in those sprites is that the camera looks down on the figure: the
top of the head and the shoulders are the largest shapes in it, the legs are short
and the feet are seen from above. A figure drawn at eye level and then scaled to
sixty four pixels is a cut-out stood on a floor it is not seen from the same place as.

## Decision

### Every strip redrawn from one camera, from its own eye level strip

Each of the sixty strips was re-rendered by an image model from two references: the
eye level strip it replaces, which holds the poses, their order, their count and the
facing, and one strip of the same character already redrawn from the new camera,
which holds the camera, the proportions and the rendering. Anchoring every strip of a
character to one approved elevated strip is what keeps the camera from drifting
between a walk and an attack.

The first elevated strip of each character, walking towards the viewer, was made from
its eye level strip and the concept art `art_reference/Torchlit Catacomb Descent.png`
as a reference for the camera alone, with the prompt describing what the camera shows
rather than naming an angle: the top of the head and the shoulders seen from above,
the face under a hood or brim, the legs foreshortened, the feet seen from above.
Asked only for "45 degrees", both models tried moved the camera barely at all.

The model is GPT Image 2.5 at 2k, high quality, through the owner's image service.
Nano Banana Pro was tried on the same strip and returned it almost unchanged. Every
prompt follows one template, kept in `docs/DEVELOPMENT.md` under *Drawing a character
from the elevated camera*, so a new pose or a new character is made the same way: its
eye level strip, the character's anchoring elevated strip, and the template.

One strip was redrawn: the warrior's walk to the east came back turned towards the
camera, which in game would read as walking sideways while facing the viewer. It was
made again against the warrior's side on idle rather than its forward walk.

### The strips are kept beside the originals, and the sheets are cut from them

`art_review/strips_high`, `strips_high_rattler`, `strips_high_warrior` and
`strips_high_hulk` hold the redrawn strips and are carried in history, like the eye
level strips beside them and for the same reason: generated art cannot be made again
as it is. The sheets in `assets/characters` are processed from the elevated strips at
the heights the characters always had (64, 52, 60 and 88), with the same eye colours
kept, and their normal maps remade. Every strip came apart into the frames its poses
ask for without adjustment.

They are kept at half the size the model returns them, 1344 by 760, which is the size
of the eye level strips beside them. At full size the sixty came to 199 MB, which
every clone of the repository would carry for ever; halved they are 59 MB, and a
sheet cut from the halved strips cannot be told from one cut from the full ones,
because either is reduced some fifteen times on the way. The full size originals are
kept on the machine that made them, in `art_review/_fullres`, which git ignores.
Losing them would lose nothing the game uses.

A figure seen from above is wider for its height, so the sheets' cells grew: the
player's from 97 by 95 to 116 by 99, the hulk's from 109 by 133 to 123 by 120.
Nothing reads a sheet's size from anywhere but the sheet.

### A carried torch is held out beside the head

The flame of a carried torch was drawn centred on the torch node at chest height,
which covered the character from the belt to the chin: most of a character drawn from
above. It is drawn beside the head now. Only the art moved; the light stays on the
torch node, so what it lights and what the game reveals are where they were.

*Superseded on 25 September 2026.* Playtesting found the flame beside the head still
read as a large image rather than a torch. The carried light is now drawn as the
equipped item's own icon, small enough to sit in a fist, with a half size flame on a
torch. It is held in the hand on the side the player faces, and behind the body when
they face away. The light itself still stays on the torch node.

## Consequences

- The cast reads as seen from the same place as the floor: hoods, skulls and helmets
  from above, broad foreshortened shoulders, short legs, feet on the ground.
- About 175 credits were spent: sixty three strips and pilots at 2.75, one at 2. A
  submission refused for the service's rate limit creates no job and costs nothing.
- The side views drift towards three quarter views turned to the right rather than
  true profiles. At game scale that reads as facing east, and the one strip that
  turned too far was redrawn; any new side view should be checked for the same drift.
- The idle strips facing away came out a little steeper than the walks. The sheets
  are sized by painted area rather than height, so the character keeps its size, but
  the camera is one of the first things to check when a strip is added.
- The eye level strips remain the source of every pose. A new animation is drawn at
  eye level first, then redrawn from the elevated camera against the anchor.
