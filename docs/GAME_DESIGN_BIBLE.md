# The Descent: Condensed Game Design Bible

## High concept

The Descent is a top down pixel art dark fantasy extraction RPG. Players enter a shifting underground world alone or in small parties. They explore, fight monsters and rival groups, collect equipment and biological relics, descend for better loot, and extract before death takes everything they carried.

The memorable part of the game is not simply finding higher damage. Rare items change how players interact with darkness, movement, rooms, enemies, and risk.

## Player experience pillars

1. Darkness makes information valuable.
2. Every floor creates a leave or descend decision.
3. Combat rewards aim, positioning, timing, stamina, and environment use.
4. Equipment changes behavior and role rather than only increasing numbers.
5. Rare organs create dramatic rule changes.
6. Extraction turns valuable loot into tension.
7. Items accumulate history and economic identity.

## Camera and presentation

Use a top down perspective similar in readability to classic creature collecting RPGs, but with dense modern dark fantasy pixel art. The camera follows the player without revealing undiscovered rooms. Walls, doors, elevation, fog, lighting, and line of sight must preserve uncertainty.

## Core run loop

1. Prepare equipment, consumables, one protected item, and party composition.
2. Enter the current dungeon instance.
3. Explore rooms while managing light, sound, health, stamina, weight, and durability.
4. Fight monsters, solve environmental problems, detect secrets, and loot.
5. Decide whether to extract or descend.
6. Extract successfully to secure carried items and currency rewards.
7. Repair, trade, craft, perform organ surgery, and prepare again.

## Darkness and information

No perfect minimap exists. Players do not automatically know extraction positions, the next room, enemies, traps, or other parties.

Torches illuminate nearby geometry and create risk by revealing the party. A carried torch occupies a hand unless attached equipment permits otherwise. Torches can be placed, extinguished, thrown, or destroyed. Closed doors block light and vision. Corners and walls block line of sight. Ambient dungeon art may show only a faint boundary immediately around the player, never readable enemies or loot in unlit space.

Special abilities can bend the rule with tradeoffs. The Eye of Cthulhu provides complete darkness vision but creates severe sensitivity to bright light. A Void Lantern produces darkness rather than light. Ranger equipment improves distant clarity inside valid visible space.

Eyes adjust to the dark. A player standing still in complete darkness, lit by nothing but their own faint glow, slowly comes to see 1.3 times as far around themselves; moving or stepping into light resets it. The price is stillness, and carrying no light. Two set bonuses deepen this, each at four pieces. The Archer set's Keen Sense sees 2.5 times as far once still and 1.8 times while moving, so the ranger's gift keeps rewarding observation. The Assassin set sees 3 times as far once still. Only the strongest applicable bonus counts; they do not multiply. Whatever this reveals is sight, not light: it never lights the player up for anything else.

## Combat

Combat is real time, deliberate, and skill based. Characters aim attacks, block, parry, dodge, manage stamina, control distance, and use doorways, bridges, furniture, traps, and elevation.

Running, heavy attacks, blocking, dodging, climbing, and jumping use stamina. Heavy armor protects well but is loud and expensive to move in. Light armor improves mobility and stealth but provides little forgiveness.

Weapon families have physical identities:

1. Swords are flexible and defensive.
2. Daggers are fast, quiet, and lethal from advantage.
3. Axes break armor, shields, doors, and objects.
4. Hammers punish plate and skeletons with stagger.
5. Spears and polearms control corridors but collide with cramped walls.
6. Bows reward vision and preparation.
7. Crossbows provide high ambush burst with long reloads.
8. Shields create cover, block sightlines, and protect teams.
9. Fist weapons enable mobility and environmental manipulation.
10. Magic focuses on utility, control, support, perception, and terrain.

## Archetypes

A character is made as one of them, its class, chosen in the camp; the Knight and the Assassin
first, the Ranger and the Mystic as their bow and focus arrive (decision
[0069](decisions/0069-characters-and-classes.md), the [Phase 13 plan](PHASE_13_PLAN.md)). A class
sets the body's numbers and the kit it is given once; what it can do is still its gear's. The
Ranger's bow came first (decision [0070](decisions/0070-the-ranger-s-bow.md)): drawn and loosed at
the pointer, arrows counted out of the pack a bundle at a time, and a shot into the dark hits what
is there and tells the archer nothing of it. The Mystic's focus followed (decision
[0071](decisions/0071-the-mystic-s-focus.md)): spells paid for in mana that returns slowly, or fast
to a delver kneeling in the dark, and a wisp of light that is a light by the darkness rule and
nothing more. Each class is drawn as a body of its own, dressed in the camp in colours from short
earthy lists and seen so by others (decision [0072](decisions/0072-class-bodies-and-looks.md)); a
look changes the colour and never the light, so a delver in the dark is as black in any of them.

Knight: blocks passages, moves heavy objects, breaks reinforced doors, and protects allies.

Assassin: scouts silently, uses darkness, flanks, and punishes distracted targets.

Ranger: detects distant threats, identifies weak points, and controls long sightlines.

Thief: finds traps, opens locks, detects secrets, and improves loot movement.

Berserker: creates pressure through stagger, low health play, and aggressive recovery.

Cleric: identifies curses and undead, produces light, supports revives, and resists corruption.

Mystic: interacts with magical structures, controls space, and manipulates information.

## Items and rarity

Each item combines a base item, equipment tier, rarity, stat rolls, affixes, condition, and possibly a special trait. Tier represents material and dungeon depth. Rarity represents unusual rolls and mechanics. A high roll Rare can outperform a poor Legendary in raw use.

Rarities are Worn, Common, Uncommon, Rare, Epic, Legendary, Mythic, Relic, Artifact, and Named Unique. Legendary items guarantee an identity defining trait. Mythic and higher items should introduce unusual tactics. The rarest items must not simply multiply damage.

**The rare is decided by the floor, not by the container** (decision [0042](decisions/0042-treasure-by-the-floor.md)). A container or a body gives up only Worn, Common and Uncommon gear and other ordinary loot. Rare, Epic and Legendary gear, named uniques, organs, relics and every recipe book are a floor's treasure: each floor draws once how many of each it holds and hides them among its own containers and bodies, likelier on a knight than in a barrel. So a run has a chance of holding a Legendary at all: about 5% for a run to the sixth floor, a little under a quarter for one to the thirteenth. Most runs hold none. Mythic and above come only from the crucible.

Example relics include Gatekeeper, a plantable tower shield; Horizon, a bow that reveals distant targets while holding aim; Bellringer, a hammer whose shockwaves attract distant enemies; Nothing, a dagger that produces no sound; and Hands of Atlas, which changes object and weapon handling.

## Armor sets

Set bonuses encourage behavior. Knight sets reward blocking doorways and protecting allies. Assassin sets reward concealment and broken line of sight. Archer sets, the ranger's armour, reward stationary observation and distance. Thief sets reward interaction, secrets, inventory management, and escape.

Mixed sets must remain competitive. A hybrid using two Knight, two Assassin, and two Archer pieces should have a legitimate purpose.

## Organs

Rare monster organs can be surgically installed. Surgery is expensive and risky. Organs create powerful tradeoffs and are major economic sinks.

Eyes modify vision. Hearts modify survival and recovery. Brains modify information and fear. Lungs modify stamina, gases, water, or breath abilities. Spines modify carrying, climbing, falling, and weapon handling.

Examples include Eye of Cthulhu, Golden Heart, Vampire Heart, Leviathan Lung, Spider Spine, Titan Spine, Oracle Brain, and Dragon Eye.

## Inventory, weight, and extraction

Inventory uses a limited grid. Large objects occupy multiple cells. Weight affects movement and stamina. Valuable heavy objects create escort decisions.

Extraction points vary. Some open periodically, need keys, require an item, follow a boss, or allow only one player. A player who dies loses carried loot unless a specific protection, binding, or insurance rule applies.

## Dungeon progression

Floors 1 to 3: Forgotten Catacombs. Iron, leather, bones, undead, basic secrets.

Floors 4 to 6: Plague Warrens. Poison, disease, rats, thieves, and contaminated loot.

Floors 7 to 9: Black Fortress. Blacksteel, royal soldiers, heavy weapons, and siege spaces.

Floors 10 to 12: Spider Abyss. Webs, vertical paths, poison, climbing, and strange organs.

Floors 13 to 15: Dragon Crypt. Fire, dragon equipment, elite armor, and large monsters.

Floors 16 to 18: The Void. Reality bending rooms, curses, assassins, and ancient organs.

Floor 19 and beyond: The Ancient City. Artifacts, uniques, hidden history, and world changing discoveries.

Hidden biomes include the Drowned Temple, Crystal Cavern, Blood Cathedral, Titan Graveyard, Moon Temple, Upside Down Library, Dragon Nursery, Merchant Vault, Forgotten Prison, and Celestial Observatory.

## PvPvE

The target is **six parties of three, eighteen players, in one instance**. Teams might never meet, but sound, opened doors, extinguished torches, corpses, and missing loot reveal activity. Proximity voice can create negotiation, deception, cooperation, and betrayal.

Build and balance the PvE vertical slice before multiplayer.

### Floor size is set by the party count

Eighteen players in one instance is a design constraint on the generator, not only a server number. **Meeting another party must read as an event rather than as the default.** A floor small enough that six parties are on top of each other from the first minute turns every descent into a deathmatch, which is not the game: the tension is supposed to come from not knowing whether anyone else is down there.

That is what sets floor size, and it is why floor size cannot wait for multiplayer. Every room template and every generator rule authored against a twelve room floor would have to be redone once the floor grew, so **the floors grow first and the multiplayer that needs them stays Phase 11**.

### Six parties need six ways in

A second consequence, recorded now so the generator is not built twice against a single entrance assumption: the floor currently has exactly one entrance, hardcoded to the first room grown. Six parties arriving through one door arrive on top of each other however large the floor is, so the generator eventually needs **several entry points, chosen far apart on the room graph**. The implementation is Phase 11; the assumption it invalidates is in the generator today.

## Economy

The economy includes equipment trading, crafting, repair, upgrading, rerolling, enchantment, binding, insurance, organ surgery, dungeon keys, cosmetics, and marketplace fees.

The external project memecoin is the blockchain based game currency. Currency design must not make the game pay to win. Powerful gear should create options and specialization, while player skill remains decisive.

### Entry, earning, and the limit on re-rolls

Players log in by connecting a wallet and must **hold at least 50,000 tokens** in it to play (raised from 5,000 by [decision 0038](decisions/0038-the-owners-numbers-entry-caps-and-crafting.md)). The holding is a condition, never a payment: it stays in the player's wallet and is never taken. What a player spends in game comes from a separate deposit, so ordinary play never asks for a wallet signature.

**Players earn no currency from playing.** A run pays out in loot. The only currency earned from play comes from completing a contract or bounty. Everything else a player holds was bought, or earned by selling an item to another player.

**A single item may be re-rolled twice, at most.** This is the rule that keeps the game from being pay to win. With a currency that is bought rather than earned, an uncapped re-roll is the short path from spending money to owning the best item in the game; a cap turns currency into a bounded number of attempts on gear that still has to be found. A third re-roll is not for sale at any price.

See [decision 0013](decisions/0013-one-hard-capped-currency-and-a-closed-loop.md) for the supply model and [decision 0014](decisions/0014-a-wallet-holding-buys-entry-and-two-re-rolls-an-item.md) for entry and re-rolls.

Major items retain provenance such as finder, dungeon depth, prior owners, player kills, and boss kills. Famous weapons can earn permanent names through play.

### Tokenomics: supply, custody and flow

**Sources:**
- the supply: [decision 0013](decisions/0013-one-hard-capped-currency-and-a-closed-loop.md);
- the entry holding: decisions 0014 and 0038;
- the sinks: decisions 0035 and 0038;
- the contract caps: decision 0042;
- how the token lives on Robinhood Chain: the [Phase 10 plan](PHASE_10_PLAN.md). The owner made its four choices on 6 October 2026.

**The token is moving to Solana** ([decision 0075](decisions/0075-the-token-moves-to-solana.md)). The chain details below describe the Robinhood Chain build and change with the [Solana plan](SOLANA_PLAN.md): it will have 6 decimals; all 1B is minted once, with 900M going on the open market and 100M to the treasury; and the player pays a withdrawal's network costs. Where the text below differs, the plan is right.

Nothing here is on mainnet. No token sale, liquidity or mainnet deployment is authorised.

**Supply.**
- **The token:** one ERC-20 on Robinhood Chain.
  - It is hard capped at **1,000,000,000** by the contract itself.
  - It has 18 decimals, the ERC-20 norm, which the ledger already assumes.
- **The treasury:** **100,000,000**, a tenth of the cap, is minted at deployment straight into the game's vault. That matches the genesis the ledger already holds.
- **The other 900,000,000 is not minted.**
  - On testnet, a mint role held by the owner's admin wallet can mint up to the cap and no further. That is how testers are given the 50,000 their wallets need to play.
  - Whether any of the rest is ever minted on mainnet, for what, and to whom, is the owner's decision, taken separately and after an audit.
- **Name and symbol:** placeholders, `tDESCENT` on testnet, until the owner names the token.

**Two pools for every player** (decision 0014).
- **The wallet** holds the 50,000 that buys entry. The game reads it from the chain, and never takes or moves it.
- **The vault** holds what the player deposited to spend.
- Emptying the wallet into the vault would stop a player starting runs, so the game warns before a deposit that would.

**Inside the vault, the ledger keeps the books.**
- **What it holds:** every balance in the game is an entry in the server's double-entry ledger. That covers players, the treasury, bids held at the market, and fees.
- **No friction:** spending, trading and contract payouts are instant, cost no gas, and never show a wallet prompt.
- **What the chain sees:** only what crosses the vault's edge, which is deposits, withdrawals and burns.

**In and out.**
- **Depositing** is a plain transfer from the linked wallet to the vault, made from any wallet app.
  - It is credited once, when its block is final on the parent chain, about 16 minutes on testnet.
  - Tokens from an address no account owns are held aside for a person to resolve.
- **Withdrawing** goes to the linked wallet only, and that wallet signs each withdrawal. The testnet limits:
  - 100,000 per withdrawal, and 100,000 per account per day;
  - 1,000,000 a day for all players together, which the vault contract also enforces;
  - a 72-hour hold after a wallet changes;
  - a person reviews anything over 25,000.

  All of these are placeholders until the owner sets mainnet values.

**Earned only two ways** (decisions 0013, 0037 and 0042).
- **Hard contracts and bounties** pay from the treasury: at most 9,999 per account a day, and 250,000 for everyone together. At that cap, the treasury pays out at most about 91 million a year.
- **Selling to another player** at the Night Market.
- A run pays loot, never tokens, and gold never becomes tokens.

**Spent, and partly burnt** (decisions 0035, 0038, 0040 and 0043).

| Where tokens go | Burnt | To the treasury |
|---|---|---|
| Re-rolls, high-tier repair, insurance, light upgrades, organ surgery and removal, binding, dyes | half | half |
| The crucible | all | none |
| The Night Market's 5% fee on each sale | half | half |

- **Burns are auditable.** They are written to the ledger at once, then burnt on chain by the vault in daily batches. Each batch has an explorer link, so anyone can check the burnt total.
- **The split is settled.** The owner kept it in [decision 0043](decisions/0043-the-night-market.md).

**The loop.** The treasury pays contracts and bounties, and the sinks' other half refills it. Burns only ever shrink the supply, so unless the owner mints more, supply only falls.

**What the simulation says** ([decision 0042](decisions/0042-treasure-by-the-floor.md)):
- With 10,000 players, the treasury loses about 115,000 a day, which is about two years of runway.
- With three times as many players, the sinks return more than the cap pays out, and the treasury grows.

**The entry holding and the supply pull against each other.**
- **The cap:** every player's wallet must hold 50,000, so a billion tokens caps concurrent players at about 18,000 (decision 0042).
- **What exists today:** the only tokens minted are the 100 million of treasury, inside the vault.
- **The consequence:** on mainnet, nobody could meet the entry holding until tokens reached wallets some other way. Playing is the only route to earning, and playing needs the holding first.
- **The decision a launch hangs on:** whether the other 900 million reaches players at all, and how. That decision is the owner's, with legal review.

**Who holds what power** (testnet).
- **The vault** releases withdrawals and burns only when the server's signer key asks. That key lives on the server, never in the game, and the vault never goes past its own limits.
- **The owner's admin wallet** sets those limits and can pause the vault.
- **The token itself** cannot be paused, frozen, blocklisted or upgraded. A power to freeze a token everyone holds is one nobody should have to trust.
- **On mainnet**, the admin would be a multisig behind a timelock, after an audit.

**Still the owner's, before any mainnet:**
- the 900 million;
- the mainnet withdrawal limits;
- whether withdrawals need identity checks;
- legal review of the entry holding, the market, paid re-rolls, and contract rewards, which can now leave the game as tokens.

### Binding, dyes, and the repair split

Decision [0040](decisions/0040-binding-dyes-and-the-repair-split.md).

- **Repair** is split by rarity. Rare and below is the basic repair, mended for gold; Epic and above is the high-tier repair, for coin.
- **Binding** ties a piece of gear to its owner for coin, permanently. A death never takes a bound item; it comes home broken, needing a repair. A bound item can never be dropped or traded.
- **Dyes** are the first cosmetics: twelve colours for gear, for coin, purely visual. Washing one out is free.

### The crucible

Crafting is its own section of the main menu, apart from the quartermaster ([decision 0039](decisions/0039-the-crucible.md)). It costs tokens, which are burnt (decision 0038), so what it makes is good: nothing worn comes out below Uncommon, and the rarer recipes reach Mythic, Relic and Artifact, the rungs no drop reaches.

**What goes in** is found in the dungeon. Forty two reagents, six to a biome, from creatures' bodies and containers, are kept in a satchel and counted like gold: at risk on a run, banked through the gate, lost with a death. The game's eleven trophies are ingredients too, taken from the stash.

**What is known** comes from recipe books and torn pages, found in the dungeon (bone shelves and potion shelves above all) and banked like any other loot. Thirty seven recipes run from six basic books, which can be found forever, to one book that exists once. The rarer books exist in a fixed number of numbered copies: 2,000 of each Rare, 500 Epic, 100 Legendary, 25 Mythic, 10 Relic, 3 Artifact, 1 Named Unique, with each page capped at three times its book.

**Whether it takes**: a mixture makes something only when it is exactly a recipe. The book makes it certain. Each page held makes it likelier (a quarter of the time with none, 85% with all three). The crucible shows the rarity chances, how likely it is to take and the fee before anything is spent, and every attempt burns its fee and uses up what went in, whether it takes or not.

**Pay to win.** Tokens alone make nothing: every recipe needs what only the dungeon gives, the deepest of it from the deepest floors. The edge to watch is the Night Market (below), where books and crafted gear sell for tokens. The rarest outcomes are capped (50 Relic, 15 Artifact, one of a kind once) partly for that reason.

### The Night Market

Players sell each other what they found, made or won, for tokens ([decision 0043](decisions/0043-the-night-market.md)). It is its own section of the main menu, beside the crucible.

- **How things sell.** At a fixed price, or at auction with an opening bid and a buy-now price if the seller wants one. A bid's tokens are held until it is beaten, when they come back, or wins. A bid in the last five minutes keeps the auction open five minutes more.
- **The fee.** The seller pays 5% of each sale: half is burnt, half goes to the treasury.
- **What cannot be sold.** Gold is never traded. Nor is a bound item, an organ in its owner's body, or anything the quartermaster sold for gold, since he never runs out and reselling his goods would turn gold into tokens.
- **Every item tells its story.** A listing shows where its item was found or made and every time it was sold before, with prices and dates, and never who: the market is for trading items, not for finding people.
- **What things fetch.** Every listing shows what its kind of item sold for in the last thirty days: how many, the median, and how this price compares ([decision 0044](decisions/0044-price-history-related-accounts-and-the-sweep.md)).
- **Never with yourself.** Accounts that share a machine, or a home network lately, cannot trade with each other, so nobody passes loot from a second account to a first or bids up their own auction.
- **Pay to win.** Tokens buy what other players found or made, never power the dungeon did not give someone first. What anyone can buy, someone carried up from below.

## Seasons

Do not wipe valuable player items each season. Seasons introduce wings, monsters, bosses, organs, item families, environmental rules, and events. Examples include Blood Moon, Golden Depth, Dragon Hunt, Plague, Eclipse, and Goblin Market.


---

## Build status — 29 September 2026

What actually exists, as distinct from what is designed above. Everything in the
rest of this document that is not listed here is still a plan.

### Playable now, offline

A run: descend into a generated floor, move, sprint, dodge, use stamina, carry a
torch, open and close doors, fight three skeleton variants, loot urns and
corpses, manage a grid inventory, take the stairs down or extract, and come home
to a stash that survives a restart. One locked door per four, with a key. Traps.
An organ that changes how you see, installed at a cost and removable.

**Floors are 48 rooms** with corridors between the chambers, sized for the
PvPvE target above rather than for one player. **Darkness is the real system**:
a visibility polygon with line of sight, light radius, door state and explored
memory, and unlit rooms stay black however close you stand.

**The floor is drawn in 3D.** Stone walls stand up out of worn flagstones, doors swing
on their hinges, torches, braziers and sconces are real lights that throw shadows and
stop at walls, and flames burn and bloom, all seen from above through a tilted camera
that never turns. The game itself is still played on its 2D plane underneath, and the
darkness rule holds three ways: no ambient light at all, every light kept to its game
reach, and a mask drawn from the game's own sight polygon, so a lit room behind a shut
door is black on screen. Stone that would hide floor the player can see dissolves.
The furniture, the cast and everything lying on the floor have models of their own; only
webs stand in the 3D world as lit painted cards. See decision 0020.

**The cast is drawn as rendered figures.** The delver and every skeleton have detailed
sheets: the same rendered figures the pixel sheets were cut from, at four times the size,
in full colour. The 2D view draws them, and in 3D they are what a character without a model
is drawn from. See decision 0022.

**The furniture is solid.** Every piece of furniture is a real 3D model built in code:
statues, crates, barrels, urns, coffins and tombs, braziers, candelabra and candles, weapon
racks, armour stands, tables, shelves of skulls and of bottles, barricades and stills. Lit by
the torches, it is smashed or opened or emptied exactly when the game says, with fires
burning in bowls and on candles and coals glowing while they burn. Banners, chains, shields,
cages and sconces hang on the faces of the walls, and the torch, the lantern and the shields
a delver carries are models in their hand. Nothing modelled throws a shadow, because a prop
blocks no light in the game. See decision 0023.

**So is everything lying on the floor.** The bones, skulls and skeletons of the dead,
rubble, drain grates, runners of carpet, spider eggs and cocoons; every item dropped as loot,
lying as what it is, a sword on its back or a helm on its brim; heaps of gold and the keys to
locked doors; the plates of the spike traps, their teeth up while armed and snapped shut once
sprung; and the extraction gate, a stone arch whose veil burns blue while it stands open.
Only webs, thin and seen through, are still painted. See decision 0025.

**The cast are solid too.** The delver and the dead are rigged, animated 3D models generated
from their approved concept art. They turn as they move, walk as fast as they cross the
floor, swing so the blow comes down in the moment it can land, raise a shield to guard,
flinch and fall. The delver holds what is equipped, the weapon in the right hand and a torch
or a shield in the left, and the warrior its cleaver and round shield. They stand at their
real size among the furniture, throw no shadow, and are hidden by the dark exactly as before.
See decision 0024.

Everything else is drawn by code: the stone's surfaces, tiles, props, fixtures, item icons,
the interface font, and the character sheets the 2D view draws. The interface stays pixel art at 960x540.
There is no hand-drawn asset anywhere in the game.

**Light models what it falls on.** Every piece of art in the world has a normal map
made from it, so a torch lights the side of a stone or a body that faces it and leaves
the far side dark, and characters keep the shading of the rendered figures they were
made from and stand on a shadow. Flat floor is lit exactly as the darkness rule says;
see decision 0016.

**The cast is drawn from the camera the floor is seen from.** Every character strip
was redrawn looking down on the figure, so hoods, skulls and helmets are seen from
above and bodies are foreshortened, as in the pre-rendered sprites of the old
isometric RPGs; see decision 0017.

**The game tells the player what they can do.** A prompt shows what E will do to
whatever is in reach. Locked doors say they are locked and need a key, and a search that
finds nothing says so. An item lying on the floor is drawn as itself and has its name over
it in its rarity's colour when it is near, or when Alt is held; a name is never written
over anything the darkness is hiding. In the pack, the item picked up or pointed at shows
which part of the body it is for and what it does, from the numbers the game plays by. The
carried torch is a small torch held in the hand the sprite shows. M opens a map that
starts blank and holds only what the player has seen lit, with no creature, loot or trap
on it; see decision 0018.

**Loot varies, and the furniture holds some of it.** Rattlers drop bones and scraps,
warriors their shields, weapons and armour, and a hulk always leaves its jawbone. Crates
and barrels open with the interact key or break under blows, and hold draughts and spare
gear. Sarcophagi, tombs, weapon racks and tables, armour stands, and potion and bone shelves
are searched rather than broken, and are drawn emptied once searched. What any of them
holds depends on the floor: rarer finds are likelier deeper, and some of it, such as knight's
plate or the Pallid Seal, is never found above the floor it starts on; see decision 0021.
Shields take the off hand, so a shield and a torch are a choice. Every run is issued a
Healing Draught that Q drinks for three quarters of the player's health.

**The floor answers the player, and looks fought over.** A creature in a fight shows its
health over it, and only while the player can see it. Candelabra and candles stand unlit
until a player brings a flame to them, and then light the room like any other fire. Blood
and old bones lie on the flagstones, thickest in the rooms a template marks as bloody, and
only where there is light and sight to see them by.

**The game opens on a menu.** A candlelit crypt behind the game's name, and the way into
everything: play, the stash and quartermaster, the party, the settings, and quit. The
settings change the window, the frame rate, whether the floor is drawn in 3D and how well,
the sound, and every key a player uses, and are kept as soon as they are chosen. The party
shows its four places and says plainly that inviting a friend waits for multiplayer, which
is Phase 11 and not built.

**Escape in a run opens a menu that does not pause anything.** Resume, the settings, or
abandon the run. The floor is shared in PvPvE, so it keeps going while the menu is open,
and abandoning is settled exactly as a death: only extraction brings loot out.

**The pack is Diablo's, without the attributes.** The gear is worn on a doll of slots, the
bag sits beside it, and a panel adds up what the gear gives: its blows, the guard, the
armour, what it costs and the light. There are no stats to put points into. A delver is
what they wear, on a body their class sets: a character's class fixes its health, stamina,
mana, pace and carrying room when it is made, and the gear adds to them (the owner's
decision, [0069](decisions/0069-characters-and-classes.md)). Draughts and ropes are used straight from the pack, and a belt
of four slots on the number keys uses them in a fight.

**A shield is held, and it takes the hand a torch would.** It is drawn on the player and
raised in front of them to guard, and while it is in the off hand there is no torch in
hand to light; a lantern strapped on is what lets a delver have both. Attacking with the
guard held strikes from behind the shield: the weapon's light swing, with the shield still
up to turn a blow, for a share of the damage set by the shield: a quarter behind the grave
shield (decision [0073](decisions/0073-balancing-the-classes.md)), and more behind the light
buckler.

**A delver can take a third more punishment than at first:** 130 health, raised from 100
after the owner's playtest.

**The player can lock on.** A key turns the player to the creature in front of them and
keeps them facing it, so swings and the guard go straight at it while they circle, back
off or strafe. The lock lets go when the creature dies, gets away, or goes dark.

**Gold is the game's own currency, and never the token.** It lies in piles on the floor,
drops from bodies and containers, and comes from selling trophies and gear to the
quartermaster in the hub. It is carried at risk and banked at the gate. The quartermaster
sells draughts, skeleton keys that open any one locked door, and climbing ropes that get a
player out from anywhere after six seconds standing still. See decision 0019.

### The server, and what the game hands it

**The authoritative server** (`services/game-api/`) owns identity, the balance,
the ledger, item rows, gold, runs, loot claims, the whole run lifecycle — start,
claim, descend, extract, die, abandon — settlement, the stash, the contract
board, the crucible, the premium acts, the Night Market and every currency sink.
It mints loot from the game's own content, exported to `shared/schemas/`.
372 tests, against a real PostgreSQL and a real Redis rather than fakes,
because half of what makes it trustworthy is enforced by database constraints.

**The game hands it everything it owns whenever it has an address** (decision
0036 onwards). Set `DESCENT_API_URL` and the game signs in with a device account,
the server issues each run its seeds, the client declares each floor's
containers, bodies and gold and the server decides what they hold, and
settlement, the stash, the quartermaster, contracts, crafting, the market and
every purchase are the server's. Leave it unset and the game runs entirely
offline, which is how the 1,810-test Godot suite runs and what `CLAUDE.md`
requires of the slice.

**The currency ledger**: one hard-capped token, double entry, append-only at the
database privilege level, with the treasury allocation minted and the rest
deliberately not. Every sink splits what it takes between a burn and the
treasury, so the loop closes. The books are audited on every metrics scrape,
which is new — the integrity check written in Phase 8 had never actually run
outside its own test.

**The entry requirement**: connect a wallet, hold 50,000 (decision 0038). Checked when a run
starts, against a holdings table that Phase 10's indexer will fill from the
chain.

**The attacks are written down and they fail.** `test/cheat.test.ts` is the
acceptance criterion as a list of attempts — forge an account id, replay a
claim, claim past the floor, open twenty runs, name a price, buy a third
re-roll, read somebody else's stash. Every one is refused.
`docs/THREAT_MODEL.md` says what is covered and what is not.

### Known gaps, and they are the interesting ones

**The token is earned only through hard contracts.** Decision 0037 built the
contract board: routine contracts pay gold, and hard ones pay a little coin from
the treasury, within daily caps the owner set at 9,999 per account and 250,000
for every account together (decisions 0038 and 0042). The rewards themselves are
still placeholders. The Night Market (decision 0043), the other way coin moves,
moves it between players and creates none.

**Re-rolling has a bench in the camp** (decision 0045). The act is priced and
capped at two per item — enforced in the service *and* by a database
constraint, because it is the load-bearing anti pay-to-win rule. X with gear in
hand opens the bench: it shows the price, takes two clicks, and shows the item
before and after. Only gear that is worn or held, and not a named unique, can be
re-rolled. A paid random outcome is flagged for the owner's legal review with
the entry holding and the market.

**Its price is a guess and is flagged as one.** Every other price here was
carried over from the game's existing balance numbers. The re-roll never had
one, so `REROLL_FRACTIONS` is new: 0.6 of the item's value for the first
attempt, 1.4 for the second. The *shape* — bounded attempts, each dearer than
the last — is deliberate. The numbers want the economy simulation the token
document asks for, and owner approval before they mean anything in real value.

**The client still simulates its own run.** Movement, combat and death are
decided on the player's machine. The server owning outcomes means a modified
client cannot create an item or alter a balance, but it can still claim a
container it never walked to, and it declares each floor's containers, which the
server holds to the biome's limits (threat model T5a). That buys time, not value —
the loot for a run is decided before the client can ask for any of it — but since
the Night Market gives items a price, time is worth more than it was. Closing the
rest is Phase 11.

**Wallet sign-in works locally, not yet on testnet** (decision 0047). A wallet signs
in through the browser and the game confirms it; a device account can link one.
Locally and in CI an account with no wallet still plays. On a testnet server the
flag is off, so only a wallet with its holding can start a run. Phone wallets wait
for WalletConnect, and the testnet run waits for the deployment (10b).

**The entry gate is checked at login and at run start.** A player who sells
immediately after starting a run keeps playing until the next one. Raised with
the owner, who chose this.

## What needs to be done — as at 6 October 2026

Ordered by what blocks what, not by size.

**Done since 24 September:** the game wired to the server (decision 0036);
contracts and bounties as the token's only source (0037), with the owner's caps
(0038, 0042); the crucible, binding, dyes and the repair split (0039, 0040); the
economy simulation and its retune (0041, 0042); the Night Market with price
history and no trading between one player's accounts (0043, 0044); and the
re-roll bench (0045).

### 1. The token on Solana

**Next.** The [Solana plan](SOLANA_PLAN.md) moves the token to Solana (decision 0075). The owner settled its three decisions on 29 December 2026.

**The Robinhood Chain build it replaces:** 10a, the token and the vault
([decision 0046](decisions/0046-the-token-and-the-vault.md)), 10c, wallet sign-in through
the browser ([decision 0047](decisions/0047-wallet-sign-in.md)), and 10d, the deposit indexer
([decision 0048](decisions/0048-the-deposit-indexer.md)), are built and tested on a local chain. [PHASE_10_PLAN.md](PHASE_10_PLAN.md) sets out contracts
from reviewed libraries, a testnet deployment, wallet sign-in through the
browser, deposits read from the chain and credited once, withdrawals through a
vault with limits on chain, burns settled on chain, reconciliation, and a vault
page in the game. The owner settled its four decisions on 6 October 2026: a
capped token with 100M minted to the vault, browser wallets first, guarded
withdrawal limits, and deposits credited at `finalized`. The deployment still
needs a testnet wallet that only the owner holds. It is also what turns
`allowAccountsWithoutWallet` off and makes a wallet the only way to obtain an
account.

### 2. Approve the economic numbers

**Owner decision.** `BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md` requires simulation
and owner approval for economic parameters before mainnet. The simulation exists
(decision [0041](decisions/0041-the-economy-simulation.md), `npm run sim`), and the
owner approved its loot retune and contract caps (decision 0042). Outstanding:

- the **re-roll price** (`REROLL_FRACTIONS`, 0.6 then 1.4 of item value) — new,
  not carried over from existing balance, and flagged as a guess;
- **legal review of re-rolls**: a paid random outcome, which some jurisdictions
  treat under loot-box rules (decision 0045);
- **whether trading needs the entry holding**: the Night Market asks for a session,
  so an account that may not descend can still buy and sell (decision 0043);
- **legal review of the Night Market**: a secondary market in items for a token
  that may have money value, before mainnet (decision 0043);
- the **50,000-token entry requirement** (raised from 5,000 by decision 0038), which is a paywall with securities,
  gambling and consumer-protection implications that differ by jurisdiction.
  Raised; the owner chose to proceed. It remains theirs, not engineering's;
- **gold sinks**: after the retune gold made is still about six times gold spent,
  and closing it is a design choice (decision 0042);
- the **contract rewards**, still placeholders: an honest hardcore player earns
  about 410 tokens a day played from them, which wants legal review before mainnet,
  and which Phase 10's withdrawals would let leave the game;
- **whether token contracts stay unfunded on mainnet** until Phase 11 closes T5
  (threat model T10);
- **whether withdrawals need identity checks** before anything on mainnet.

### 3. Phase 11 — server-authoritative simulation

The one thing Phase 9 deliberately did not close: a modified client can still
claim a container it never walked to or survive a fight it should have lost. It
buys time, not value, because the loot for a run is decided before the client
can ask for any of it — but items now have a price at the Night Market, so time
is worth more than it was (threat model T5). Closing it needs movement, line of
sight and combat to move server-side, which is a phase of work rather than a
patch. Until then the owner can choose stopgaps: a least time per floor, daily
caps on what a run may bank, or flags for review.

### 4. Phases 12 and 13 — content, polish, production review

Much of the content is in: every biome in this bible, the cast as rigged models,
the furniture, the game's audio and its first trailer. Onboarding, accessibility,
telemetry and balancing remain. Phase 13's production review — audits, legal and
privacy review, load tests, rollback plans and multisignature controls — comes
before any mainnet or real-value release.

### Standing constraints

No mainnet deployment, token sale, liquidity launch, unrestricted minting or
real money transaction has been made or is authorised. The service refuses to
boot with `DESCENT_ENV=mainnet` at all, which is a better guard than a note
saying not to.
