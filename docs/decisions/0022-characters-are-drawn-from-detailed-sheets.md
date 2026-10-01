# 0022: Characters are drawn from detailed sheets

Date: 2026-10-01
Status: Accepted. Builds on [0020](0020-the-floor-is-drawn-in-3d.md), which named the cast
as the step after props; this does it with the art that already exists, before any models.

## Context

With the floor drawn in real time 3D, the owner asked for the character and monster designs
to "look less pixelated and more real like", because "the charachter designs and
enviornment designs dont match well".

They did not match. The stone is rendered: smooth relief, soft light and full colour at the
display's own resolution. The cast was still the pixel art of
[0017](0017-characters-are-drawn-from-the-elevated-camera.md): a figure snapped to the
palette and twenty four shades, with a hard edge and a dark outline, sampled pixel by pixel
on its card. Sixty four pixels tall in a 1920 by 1080 picture, every pixel of it was a
visible block, a sprite pasted onto a rendered room.

The pictures the pixel sheets are cut from are not pixel art. Every pose of every character
was generated as a detailed 3D render from the elevated camera, and is kept in
`art_review/strips_high*`. The player's walk is 487 pixels tall there and 64 on the sheet:
seven pixels in eight of what was drawn are thrown away, and then the colour, then the edge.

## Decision

### A detailed sheet beside every pixel sheet

`process_sprite.gd --detail=4` cuts a second sheet from the same pictures, into
`assets/characters/detail/<id>.png`. Its cells are exactly four times the pixel sheet's and
every figure stands on the same spot in them: the same feet, the same middle. It skips every
pixel step: no palette, no shades, no hardened alpha, no outline. [DetailFrames] cuts the
background and trims exactly as the pixel frames are, then scales smoothly (Lanczos) on the
same scale the pixel frame was scaled by, and brightens over the same range of light and
dark, so the two are one character drawn at two sizes. The player is 256 pixels tall on it,
which is about two texels to each screen pixel at 1080p.

A figure generated on white has its edge blended into the white. Lifted off it, that blend
was a pale line round the figure, plain against a dark floor. [DetailFrames.unmatte] reads
each pixel within two of the figure's edge as a blend of the figure's own colour near it and
the background, splits it back into the two, and keeps the share it covered as its alpha.
A figure as pale as its background (closer than 0.15) is left alone rather than unmatted at
random, which only affects the palest bone.

### The pixel sheet is still what a character is measured from

The detailed sheet is drawn; the pixel sheet still says everything that is read:

- **where the hands are.** [HandFinder] reads the pixel sheet, as before; the torch is
  placed in pixel sheet pixels and the fingers drawn back over its handle are cut from the
  detailed frame at four times those coordinates;
- **which poses are drawn.** A detailed sheet is compressed for the graphics card and cannot
  be read back, so [CharacterFrames.build] is told what is drawn by the pixel sheet;
- **which way the body faces the light.** The detailed sheet is lit through the pixel
  sheet's normal map, which lines up with it at a quarter of the size, sampled smoothly so
  the light rolls round the body rather than stepping across it.

All of that holds only while the two sheets line up, so [CharacterArt] draws from a detailed
sheet only when it is exactly four times its pixel sheet, and `character_detail_test.gd`
fails when one is missing, the wrong size, draws a pose the other does not, or stands a
figure somewhere else.

### Drawn smoothly, a quarter of the size

[CharacterArt.attach] scales a detailed sprite to a quarter and filters it linearly through
its mipmaps, so the character is exactly the size and on exactly the spot its pixel sheet
gave it. A card takes its sampling from the node it stands for: [CardView] reads the
sprite's texture filter, and a smooth one is drawn with `card_smooth.gdshader`, the card
shader sampling through mipmaps. Everything else, including the torch in a hand and every
prop, is still pixel art and still sampled pixel by pixel. Both shaders share
`card_body.gdshaderinc`, so the darkness mask, the upright depth test and the fire are one
piece of code.

The sheets are imported VRAM compressed (BC7) with mipmaps: about 69 MB on the graphics card
for the four characters, a byte a pixel rather than four.

## Measured

On the owner's machine, walking on floor 1234 at High, with the detailed sheets and then
with them moved aside, one run straight after the other: 55 to 66 frames a second with them
and 55 to 67 without. No difference beyond the noise of the run.

## Consequences

- The pixel sheets stay, unchanged byte for byte, and remain the source of hands, poses
  and normal maps. A pixel sheet cut again must be cut with `--detail=4` beside it.
- Props, fixtures, items and the torch in a hand are still pixel art, and now look it
  next to the cast. Real models for them remain the next step of 0020.
- The normal map is the pixel sheet's: the large forms of a body are lit, the fine
  folds come from the painting. A detailed normal map would light the folds too.
- The four sheets add about 14 MB of PNG to the repository.
