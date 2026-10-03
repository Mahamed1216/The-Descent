# 0030: The deep biomes, finished

Date: 2026-10-02
Status: Accepted. A pass over every limitation flagged in [0026](0026-biomes-are-data-and-the-warrens-poison.md)
to [0029](0029-fire-burns-and-fire-is-light.md), before The Void.

## Context

Each biome milestone shipped with known limitations. The owner asked for all of them to be
dealt with before the next floor.

## Decision

### Hazards strike whatever is in them

Clouds and flame jets catch creatures as well as delvers, by the same doses and resistances
(a rat takes no poison, a salamander no fire). A bolt strikes whoever is in its path, never
its own shooter, so a shooter only looses with a clear line (`Enemy.has_clear_shot`). A
delver can stand behind a knight. Webs and caltrops stay the delver's problem: spiders
cross their own webs, and soldiers know where their caltrops lie.

### Fire is left burning

A drake's breath leaves the stone it washed over burning, and an ember bursts into fire
where it stops (`AttackDefinition.leaves_fire`, `FirePatch`). The fire sets alight whatever
stands in it, lights its room while it burns, and dies down. A missed breath shows a delver
the room they're in.

### Large monsters have more than one blow

A creature can have a close blow for whatever comes in under its main one
(`EnemyDefinition.close_attack`). The crypt drake sweeps its tail all the way round at
anything near or behind it, so getting behind a drake is a choice with its own cost.

### Lines and lurkers

- A pack can hold a line (`EnemyDefinition.holds_formation`): royal footmen come up shield
  beside shield, the second on the leader's right, the third on the left.
- A hanging lurker is made out only from close beneath it (`Enemy.SPOT_RANGE`). Torchlight
  on the floor below doesn't show the vault above, but an alerted lurker's eyes still glint.

### Climbing

`ClimbEnd` pairs carry a delver from one place to another at a climber's pace (`Crossing`),
doing nothing else on the way:

- **Web lines** across the abyss's chasms: a second way over, avoiding the walkway's web.
- **Siege ladders** over the fortress's masonry: round the gatehouse's killing ground. A
  climber is drawn up over the wall, and sees from the side they left until they're down the
  other side, because eyes inside stone would see nothing (`VisibilityController.sight_origin`).

The fortress also gains a **rampart**: a line of barricades a crossbowman shoots over,
because a barricade stops a body and not a bolt.

### The look

- A cloud of foul air is drawn see-through in 3D (`prop_veil.gdshader`), as wide as it
  spreads. A lying model can be drawn at its picture's width (`PropModel.fits`), and so can
  fire left burning.
- A roaring jet burns with drawn, moving fire seated on its mouth, not a solid cone.
- Creatures built in code breathe at rest and crouch into a blow as they wind it up.
- Each deep biome has its own entrance stair, dressed as that biome, without the catacombs'
  blood.

### The numbers

Every biome holds about the catacombs' 36 bodies a floor, counting packs, and a test keeps it
there. The Warrens had held about 49.

### Testing deep

A debug build started with `-- --start-floor=N` begins its run on floor N. A release build
ignores the argument: where a run starts decides what it can find, and that is never the
client's to choose for a real run.

## Consequences

- Hazards, bolts and fire are now as dangerous to creatures as to delvers. That opens
  tactics, and means a careless crossbowman can shoot its own footman, if it ignores its clear
  shot.
- The fixture atlas grew to 512 by 448.
