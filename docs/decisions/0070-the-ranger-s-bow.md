# 0070: The Ranger's bow

Date: 2026-11-04
Status: Accepted. Milestone 13b of the [Phase 13 plan](../PHASE_13_PLAN.md). The Ranger is now
playable; the Mystic waits on 13c.

## Context

The owner chose four classes for Phase 13, with the bows of Phase 12's milestone 12e built here
(decision 0069). Phase 12's decision 3 made arrows items that take bag space, some of which can be
picked up again. The plan's 13b row asks for bows, arrows as items, draw and loose, projectiles
decided by the server, and the darkness rule on shots: "A shot loosed into the dark hits what is
there. The shooter learns of it only by sight or by the hearing rule."

## Decision

### A bow is drawn by the swing's own hold

- A bow is a [WeaponItem] whose two blows are loosed, not struck: the light one is the snap shot,
  let go before full draw, and the heavy one the full draw, held 0.8 s (the weapon's
  `heavy_hold_time`). A full draw flies further and faster and hits harder. (The snap shot takes
  0.12 s and 8 breath to loose since decision 0073, which found it outfought a dagger point blank.)
- Holding a bow drawn costs stamina each second (`draw_cost_per_second`) and slows the archer to the
  bow's attack pace, with no sprint. Offline in [Player], online in [DelverActions], tick by tick in
  the rollback state, so a player's own machine feels it at once.
- An arrow cannot be parried (there is no blade to turn) and can be blocked.
- **Aim** is where the pointer is on the floor ([WorldView] `to_plane_from_screen`), or the
  creature locked on to offline, or the way the delver faces. The left button is already the
  attack, so a bow aims where the hand already is. Online the aim is part of the player's input
  ([DelverInput] `aim`) and the server makes a unit vector of it again rather than trust its
  length. The archer turns to face the aim while drawing.

### Arrows are a counted bundle

- [AmmoItem] `arrows`: one cell, light, twenty to a bundle. How many a bundle holds is its
  `charges_remaining`, the count relics already keep, so saves, the service's items and the market
  carry it without a new field. A loaded or minted bundle is held between one and its stack.
- [Quiver] holds the rules, the same offline and on the instance server: a shot spends from the
  bundle holding fewest, and a bundle spent to nothing is gone; a bundle picked up goes whole into a
  carried bundle of the same arrows with room for all of it, or takes a cell of its own, never
  split.
- A character's kit arrows keep to themselves: found arrows never merge into kit (which would make
  them unsellable), and kit never merges into found (which would let kit outlive its character).
- **An arrow that falls whole and is picked up again is a found arrow, not kit.** One loosed is
  spent; the third or so that come back are new bundles. A new character could shoot their thirty
  kit arrows and sell back the ten or so recovered for about four gold. This is named here rather
  than left for someone to find: the value is trivial, and following each arrow's kit mark onto the
  floor and into other players' bags would cost far more than it saves.
- **Value by share.** A part bundle is worth its share of a whole one, at the quartermaster and in
  [ItemValue] alike, so buying twenty, shooting nineteen and selling the last is never a way to make
  gold. The quartermaster sells a bundle for 25 gold (a placeholder until 13e).

### About a third fall whole

[AmmoItem] `recover_share` is 0.34. Each arrow that stops (against stone, on a body, or at the end
of its reach) is rolled for from a seeded stream (the run's offline, the instance's online), and
one that falls whole is laid where it stopped, with arrows already lying within 40 px if they have
room. Lying there it is loot like any other: hidden in the dark, seen where light and sight allow.

### Into the dark

An arrow is a [Bolt], as the crossbowmen's are: it stops at walls and shut doors, read from the
segments the darkness is cast from, and it is hidden where the dark hides, as a creature is. What it
strikes is struck through the target's [Combatant]. **Nothing about a hit comes back to the
archer**: no `attack_landed`, no word, no lock, so a bow is no way to find what the dark hides. The
archer learns of a hit only by seeing it or hearing it by the hearing rule. A test shoots a
skeleton standing in an unlit room: it is hurt, and it, the arrow and every word stay hidden.

### Online, the server decides every arrow

- The instance server's [NetDelver] looses the arrow when the swing's blow is due, from its
  player's bag ([InstanceActs] `spend_arrow`), on the floor itself among its walls: the server's
  delvers stand apart from the floor, and an arrow loosed among them would find no stone to stop at.
- Arrows and bolts in flight are a new passing thing ([SightLedger] `BOLT`), told only to those who
  see them, with where they are, which way and how fast they fly. A player's machine draws each as
  an inert [Bolt] that flies on between the server's words, strikes nothing and ends only when the
  server says it is gone. The crossbowmen's bolts, invisible online until now, are shown the same
  way. A stopped arrow is kept unseen for three seconds so every viewer who saw it is told it is
  gone, then let go.
- **The service keeps the count honest** (migration 0027):
  - `POST /v1/instances/:id/ammo` lowers a carried bundle to the count it holds now, a second at a
    time; it never raises one, so a late or doubled word changes nothing. What it falls by is the
    run's `ammo_spent`, and a bundle spent to nothing is consumed.
  - `POST /v1/instances/:id/fallen-arrows` lays arrows fallen whole on the floor, as a new bundle
    or added to one lying close by, never more than the run has loosed (`ammo_fallen` never above
    `ammo_spent`, held by the table as well).
  - `POST /v1/instances/:id/pickups` takes `into`, a carried bundle to merge into: whole, or
    refused (`cannot_merge`). The merged bundle is consumed and names the bundle that took it
    (`items.merged_into`). Nothing is deleted.
  - The settlement takes `ammo`, each bundle's count as the run ends, applied in the same
    transaction, so a run never settles on a count a second out of date.
- A new Ranger's thirty arrows are minted as two bundles (twenty and ten), marked as kit, by the
  service and by [ClassKit] alike; store and loot mint a whole bundle ([chargesWhenMade]).

### Not done here

- **The bow takes one hand**, so a Ranger can carry a torch. A two-handed bow that makes the archer
  set the torch down to shoot would be truer to "bows reward vision" and is left to 13e's balance.
- **The model draws a bow with the delver's swing.** A draw clip, retargeted to each class body,
  comes with the bodies in 13d.
- **Arrows look like bolts in flight.** Their own model can follow; at the camera's height they
  read the same.

## Consequences

- The Ranger is playable offline and online: hunting bow, thirty arrows, worn archer hood and
  jerkin, and a pitch torch. The class panel lists the kit's arrows.
- A crash of an instance server loses at most the last second of arrows spent: the sweep settles
  the run on the counts last told.
- Balance (damage, draw cost, recover share, price) is placeholder, for 13e with the duel and
  economy simulations.
