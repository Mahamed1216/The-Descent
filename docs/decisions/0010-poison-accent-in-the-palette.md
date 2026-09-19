# 0010: A poison accent ramp in the locked palette

Date: 2026-09-17
Status: Accepted.

## Context

The palette is extracted from the whole `art_reference/` collection by
`tools/art/extract_palette.gd`, with each colour weighted by how much of the
references it covers. That is what keeps the palette traceable to the approved
art instead of being a matter of taste.

It also means a colour that covers very little of the collection is not in it.
Green is exactly that: it appears in one quarter of one reference, the alchemy
lab in `The Descent_ Four Dungeon Chambers.png`, and the thirty two colour cut
has no green at all. Its nearest colours are an olive `#383010` and a gold
`#96834d`.

The design bible gives floors 4 to 6 to the Plague Warrens: poison, disease and
contaminated loot. Poison green is that biome's identity, and the alchemy lab
cannot be painted without it.

## Decision

Sample the alchemy lab quarter of that reference a second time, keeping only
pixels whose green channel clearly leads the other two, and median cut them to
**four** colours. Merge that ramp into the thirty two, and keep the whole palette
sorted darkest first. The palette is now **36** colours:
`#2f4c09`, `#516e0d`, `#618c08`, `#8bb00d` are the new ones.

Four colours, because an accent is a ramp, not a second palette: a shadow, a body,
a light and a highlight are enough to paint slime, a vat and a glow.

## Consequences

- Existing art is unchanged. Every intent colour the painters ask for is already an
  exact member of the palette, so `Palette.nearest` returns the same colour as
  before, and the checked-in tileset and prop atlas still match their painters
  byte for byte. `palette_test` asserts this directly, and the two painter tests
  compare the PNGs.
- The rule that every shipped pixel comes from the palette is unchanged; there are
  simply four more colours it may come from.
- A later biome that needs a colour the collection does not carry is added the same
  way: sampled from the part of a reference that shows it, as a small named ramp,
  never hand-picked.
