# 0057: Talking in the dark

Date: 2026-10-07
Status: Accepted. Milestone 11f of the [Phase 11 plan](../PHASE_11_PLAN.md).
- **Built and tested** on this machine, end to end: the service, instance servers and scripted players, and the game itself, windowed.

## Context

The owner asked on 7 October 2026 for proximity chat: players near each other can talk, and what a player types shows over their head for five seconds. Voice is milestone 11g; this is text.

The plan's acceptance for 11f:
- lines reach only those near enough to hear them, through walls only from close by;
- a line shows over the speaker's head for five seconds;
- the party can talk wherever its members are;
- slurs are filtered, and a player can mute, block and report another.

Two rules bear on it. The darkness rule: *darkness must conceal information*. The economy rules: the client decides nothing that matters. Chat must not become a way round either.

## Decision

### A line is said aloud

- **Writing.** The chat key, Enter, opens a line, and Enter says it. A line may be up to 120 letters, and a player may say one a second.
- **Near.** A line carries twelve tiles through open air: as far as a party invitation, and as far as `InstanceParties.SPEAKING_RANGE`, which now reads it from [`ChatRules`](../../game/src/domain/net/chat_rules.gd). A wall or shut door between takes 256 pixels of that, so a line is heard through a door only from within four tiles. It is the same flat rule every noise keeps ([`Hearing`](../../game/src/domain/perception/hearing.gd)).
- **Party.** A line begun with `/p ` goes to the speaker's party, wherever they are in the instance, on any floor.

The instance server decides who hears what ([`InstanceChat`](../../game/src/scenes/net/instance_chat.gd)). A player's machine only asks.

### Seen, or only heard

- **Seen.** A listener the server shows the speaker to now is told who spoke, with their skulls, and sees the line over the speaker's head for five seconds.
- **Only heard.** A listener who hears the speaker in the dark is told only the words, as *(unseen)*: never a name, an id or a position. A line is a sound, and the dark hides who made it.
- **Party members** are always told who speaks. They know each other already, and are still never told where.

The speaker sees their own line over their own head, as the others were shown it.

### What is hidden

- **Slurs, from everybody.** The instance server cleans every line of the words no username may hold before it goes anywhere. The words come from the service's `names.json` `offensive` lists (`GET /v1/instances/:id/chat-filter`). Until the server has them, nothing said is carried. An instance with no service behind it, as tests start, reads the same lists from the service's folder beside the game.
- **The milder words, if the player chooses.** `content/chat_words.json` lists them. The instance server gives them to each player's machine, which hides them too while the settings' new TALK tab says *Strong language: Hidden*, the default.
- **How a word is read** ([`ChatFilter`](../../game/src/domain/net/chat_filter.gd)) is lenient, since people write round filters:
  - case is ignored;
  - digits, `@`, `$`, and Cyrillic and Greek letters drawn like ours read as the letters they stand for;
  - marks inside a word are skipped;
  - a run of single letters is read as the word it spells.
- **Whole words.** Words innocent inside longer ones (*hell* in *hello*) are hidden only whole, or with an ending such as *-s*, *-ed* or *-ing*.
- **Numbers.** A word of digits alone is never hidden.
- **What is not writing.** [`ChatRules.tidy`](../../game/src/domain/net/chat_rules.gd) strips control characters, joiners, the marks that turn text round (which could make a line seem to say what it does not), and stacked accents.

### Mute, block, report

Right-clicking a player in sight now opens a menu ([`PlayerMenu`](../../game/src/scenes/ui/player_menu.gd)), which replaces the single *Invite* offer:

| Choice | What it does |
|---|---|
| **Invite** | As before. |
| **Mute** | For the instance: their lines stop reaching the player. *Unmute* lets them through again. |
| **Block** | For good, and both ways: neither hears the other again, and neither can invite the other, in the dark or in the menu. The service keeps it (`account_blocks`). |
| **Report** | Sends the last lines that player said to the reporter, as said, before any word was hidden, for a person to read. |

Reports are kept in `chat_reports` and deleted after thirty days. A report:
- holds fifty lines at most;
- is made once per pair, and at most five times by one player, in an instance;
- is accepted from the instance server only about two players who both held seats in it.

**About a line.** While writing, right-click a line in the list to mute or report whoever said it. A line from somebody unseen can be muted and reported, but never blocked. A block would name them in the menu's list, and the dark would have told who it was.

**Unblocking.** The camp's PARTY page lists whom the player has blocked, to unblock (`GET /v1/blocks`, `POST /v1/blocks/:id/unblock`).

### On the wire

The `TalkFeed` node carries four new RPCs: `say`, `act` (mute, unmute, block, report), `hear`, and `give_words`. The server drops a line over four times the limit before tidying it. 11h adds per-peer rate limits on every RPC.

## Tests

| Suite | What it covers |
|---|---|
| `chat.test.ts` (9) | Blocking by name from the menu, once however often, and unblocking; refusing yourself, nobody and anyone not signed in; the loadout telling the instance server whom a player blocked, and blocking for them in the dark; two players either of whom blocked the other unable to invite each other; refusing an instance server speaking of players who never met in it; a report keeping the lines; refusing more than fifty lines, a line over 120 letters, a stranger and yourself; forgetting reports after thirty days; the four word lists |
| `chat_filter_test.gd` (6) | Hiding a word anywhere, letter for letter; written round the filter with digits, marks, spaces and look-alike letters; whole words only whole or with an ending; a number never hidden; an empty filter changing nothing; every look-alike reading as a letter |
| `chat_rules_test.gd` (5) | Tidying what is not writing; a hundred and twenty letters at most; twelve tiles through open air; through a wall only from close by; as far as a party may be asked |
| `chat_room_test.gd` (6) | A line a second; a mute one way and lifted; a block both ways; fifty lines kept, and found by number; a report once each and five at most; a player gone forgotten while their blocks and lines stand |
| `chat_box_test.gd` (7) | A line named only when the server named it; the milder words hidden only if chosen; a long word broken across rows; `/p ` going to the party; Escape giving up; an unseen line offered only mute and report; a muted player offered unmute |

**The instance smoke** adds a third instance, dark:
- Lit, what Mira says reaches Nell with her name, over her head.
- In the dark, the words reach Nell with no name, id or position.
- A word from the service's list arrives as stars.
- A line for the party reaches Oak on the floor below, named, and none of what Mira said aloud does.
- Pell, far off and of no party, hears nothing.
- A line said within a second of another is refused.
- Once Nell blocks Mira, nothing Mira says reaches her.
- Nell reports a line from the dark without being told whose it was.

**The play smoke**, against the real service:
- Hale's slur reaches Iris as stars, with the words fetched from the service.
- Iris blocks and reports Hale. The service keeps the block, and the report keeps both lines.

**The game, windowed,** was pictured with a line over a speaker's head and the chat list.

**Deliberate breaks:** five were made and each was caught:
- walls not muffling a line;
- a block working one way;
- an unseen speaker named;
- the slur filter skipped;
- a report accepted about a stranger.

**Found while testing:** a player's own faint glow, 44 pixels, shows the head of another standing just below them in the dark. So the third member of a party, placed nearer the second, can be seen by them without light, and is rightly named. This is the darkness rule working, not a leak; the smoke places its speakers side by side.

## Consequences

- **Sound tells something.** Hearing a line at all says somebody is within twelve tiles, or four through a wall, as footsteps do. The words and the fact of them are given, never who or where.
- **Nothing said is kept**, except the lines of a report. Instance servers hold the last fifty lines said to each player in memory, for the instance's life only, so a report can carry them.
- **The lists are starting lists**, in English. A maintained list, or a service, could replace either file.

### For the owner to decide

1. Unseen speakers are anonymous, shown as *(unseen)*.
2. Reports keep the lines as said, slurs included, for thirty days.
3. *Strong language: Hidden* is the default.
4. There is no tool yet for a person to read reports, nor a rule for what a report leads to. Both need an owner and a policy.
