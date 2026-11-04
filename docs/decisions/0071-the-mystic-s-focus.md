# 0071: The Mystic's focus

Date: 2026-11-04
Status: Accepted. Milestone 13c of the [Phase 13 plan](../PHASE_13_PLAN.md). Every class is now
playable.

## Context

The owner allowed damage spells, paid for in mana, with mana draughts "that act the same way as
health potions but slightly more limited", different spells costing different amounts, and asked
that it follow how games of this kind do it (decision 0069). The plan's magic section took its
rules from Dark and Darker, Elden Ring, Path of Exile 2 and Diablo IV: in a game of attrition,
magic must be something a run spends, not a tap that refills.

## Decision

### Mana

- [ManaPool]: every delver has some, its class's ([member ClassDefinition.mana]): a Knight 20, an
  Assassin or a Ranger 30, a Mystic 100. Gear adds none yet.
- It is paid up front as a cast begins. It returns at 2 a second, and only after 4 seconds without
  casting or being struck.
- **Meditating** brings it back at 10 a second: the key held (Z by default), standing still, and
  no light burning in hand, which is how this game says "in the dark". A meditating delver moves
  nowhere and raises no guard: they are open. A blow breaks it, and it is not taken up again until
  the key is let go and pressed anew.

### A focus is a weapon that carries spells

- [FocusItem] is a [WeaponItem] with [member FocusItem.spells]. Gear still decides what a delver
  can do: the focus in hand is what casts, and its spells are the ones a delver has. Any class can
  cast from one as far as its mana goes.
- **A tap** of the attack casts the spell chosen; **a hold** swings the focus as the staff it is
  (its light blow, a pierce jab with its foot, for no mana). R or the mouse wheel steps through the spells it carries.
- **Casting** slows the caster to the focus's attack pace and turns them to their aim, the floor
  under the pointer. **A stagger breaks a cast**, and half its mana is lost.
- The **ash staff** (the Mystic's kit) carries Spark, Wisp Light and Ward. Two found foci carry the
  rest: the **Cinder Rod** (Ember Bolt and Spark), from salamanders, and the **Rime Staff** (Frost
  Nova, Ward and Wisp Light), from witches. Both are drawn as the ash staff in their own colour
  until they have pictures of their own.

### The spells

The plan's table, as [SpellDefinition] resources:

| Spell | Tier | Mana | Cast | What it does |
|---|---|---|---|---|
| Spark | 1 | 8 | 0.3 s | a quick, short, weak bolt: 9 fire (12 since decision 0073), no burning, 320 px, a faint light |
| Wisp Light | 1 | 12 | 0.5 s | a wisp thrown 240 px ahead (short of stone), lighting 200 px for 30 s |
| Ember Bolt | 2 | 22 | 0.7 s | a slower bolt: 24 fire and burning, 420 px, lighting what it passes |
| Ward | 2 | 20 | 0.4 s | the next blow within 10 s is turned, up to 30 ([Barrier]) |
| Frost Nova | 3 | 40 | 0.9 s | everything within 110 px in sight takes 6 pierce and is slowed to 40% for 3 s; 12 s before it is ready again |

Spark and Ember Bolt are fire and Frost Nova a pierce of ice, so no new kind of damage was needed, and none is blunt: the bible gives breaking bones to the hammer alone, and a content test holds every weapon to it. A bolt is a
[Bolt], as an arrow is, and keeps the darkness rule the same way: what it strikes is struck, and
the caster is told nothing the dark hides. Creatures can now be slowed ([member Enemy.snare]),
which is how the nova's blow works on them.

### The darkness rule holds

- **Wisp Light** is a light by the darkness rule and nothing more: a [Torch] in everything but its
  picture, registered with the darkness like any torch. A test throws one into a dark room: a
  skeleton within its light is seen; one beyond it stays hidden.
- **Spark and Ember Bolt** carry light as they fly (48 px and 120 px), as the salamanders' embers
  already do. A spell's light is a light like a torch's: it shows what it falls on while it passes,
  and nothing beyond.

### Mana draughts

[ManaDraughtItem], kept apart from [DraughtItem] so the drink key, which takes the first healing
draught, never drinks one by mistake. Half the pool back at once, against a healing draught's three
quarters of health; refused at full mana. Sold for 45 gold against a healing draught's 30, put in
the loot tables that hold healing draughts at half their weight (barrels, crates, potion shelves,
urns), and never issued. Drunk from the belt.

### The Mystic

Health 100, stamina 90, mana 100, pace ×1.00, carry 20. Kit: the ash staff, a **novice's robe**
(new: chest armour of no set, little protection, quiet), two mana draughts and a pitch torch.

### Online, the server decides every cast

- Mana is rollback state on the [NetDelver], as stamina is, and the cast under way, the spell
  chosen and meditation are part of [DelverActions], so a player's own machine feels a cast at
  once. The spell chosen and the meditation key are part of the input.
- The instance server lands each cast once, when it is done ([member DelverActions.cast_done_id]):
  a bolt on the floor among its walls, said to be the caster's; a wisp; a ward; a nova.
- What the server decides that changes mana or movement is written against the tick, as a stagger
  is: a blow holds mana back and breaks meditation (`rest`), a mana draught puts mana back
  (`mana`), and a slowing blow slows (`snare`, its ticks and the speed it leaves in one number).
  Webs now slow online too, as they always did offline.
- A wisp is a passing thing ([SightLedger] `WISP`) seen by what it lights, as a lamp is, and drawn
  on a player's machine as a wisp that burns until the server says it is gone. Its light counts in
  the server's sight like any torch on the floor.
- **Drinking by kind:** the drink request carries a kind, so a belt key drinks the draught on it,
  healing or mana, online as well as offline. Belt keys did nothing online until now.
- The service needs nothing new: a mana draught is an item like any other, used up through the
  route a healing draught uses, and the Mystic's kit is minted from `classes.json`.

### Not done here

- **Casting is drawn with the delver's swing**, as the bow's draw is; a casting clip comes with the
  class bodies in 13d.
- **Gear that adds mana**, and foci of their own pictures, wait for 13e and later loot work.

## Consequences

- All four classes are playable, offline and online.
- Mana draught prices and weights, and every spell's numbers, are placeholders for 13e's duel and
  economy simulations. The 45 gold price is put to the owner, as the arrows' was.
