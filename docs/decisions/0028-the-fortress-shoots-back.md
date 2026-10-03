# 0028: The Fortress shoots back

Date: 2026-10-02
Status: Accepted. Milestone H4. The third biome built on [0026](0026-biomes-are-data-and-the-warrens-poison.md),
filling floors 7 to 9 between the Warrens and the Abyss ([0027](0027-the-abyss-webs-lurkers-and-a-spine.md)).

## Context

The design bible makes floors 7 to 9 the Black Fortress: blacksteel, royal soldiers, heavy
weapons and siege spaces. Every creature until now fought at arm's length. A siege is
fought from walls and across killing grounds, so the Fortress needed something that shoots.

## Decision

### Bolts fly where light and sight go

An attack can be loosed rather than struck (`AttackDefinition.projectile_speed`). When its
blow would land, the attacker looses a `Bolt`. The bolt flies straight until one of these:

- It strikes a body.
- It reaches a wall or a shut door. These are read from the same segments the darkness is
  cast from, so a bolt flies over a chasm exactly as a torch's light crosses one.
- It has flown its reach.

A bolt can be blocked and can't be parried; there is no blade to turn. It's hidden in the
dark like a creature. It only strikes a body it has really reached, because a body put
down in the same physics frame can be reported where it stood before it was moved.

### A shooter shoots what it sees, from where it chooses

A shooter only looses at a target its perception can see, never at a remembered position.
It turns to aim and follows its target through the aim, which is the long tell to get
behind something. It keeps its distance (`EnemyDefinition.keep_distance`): it steps back at
once from anything right on top of it, otherwise shoots, and gives ground between shots.
Darkness is the counter: soldiers see poorly without light, so a delver who closes through
the dark arrives unshot.

### The soldiers

- **Royal footmen** come in pairs behind tower shields that take most of a blow from the
  front, thrusting long narrow spears past them.
- **Fortress crossbowmen** shoot.
- **Blacksteel knights** are slow, in plate that blades barely mark, swinging a maul that
  breaks guards (`AttackDefinition.guard_break`). A hammer is the answer.

They're built in code, standing straight in plate under royal tabards. An arm can be held
out before the body (`CreatureModels.Role.AIM`) to bear a tower shield or a crossbow, while
the other swings.

### Siege spaces

- **Caltrops** fill most of the Fortress's trap points. They pierce and lame (the same hold
  as a web, but lighter and shorter), and they're never spent.
- **Rooms**: a barracks, and a gatehouse as its north to south passage, pinched into a
  killing ground with caltrops where a body has to step. The catacombs lend their entrance,
  hall, armory, flooded gallery and extraction.
- **Light**: the only biome that keeps its fires lit, because its soldiers need them. Its
  stone is iron-dark.

### Blacksteel

A blacksteel helm, cuirass and gauntlets protect more than a knight's plate and weigh and
ring more. The blacksteel longsword is the heavy weapon the bible names: slower and much
harder hitting than the iron sword, held and dropped as a model like every weapon. Royal
insignia are the trophy. Knights carry the blacksteel; footmen and crossbowmen only rarely.

## Consequences

- Floors 1 to 3 are the catacombs, 4 to 6 the Warrens, 7 to 9 the Fortress, 10 onwards the
  Abyss.
- Any creature can now be given a loosed attack by data; a later biome's archers, spitters or
  casters reuse `Bolt`.
- A bolt is drawn at one of eight headings, both as its picture and its model, so it points
  the way it flies in 3D.
