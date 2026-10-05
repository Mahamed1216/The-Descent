# 0037: Contracts and bounties

Date: 2026-10-05
Status: Accepted. Milestone E2 of the economy plan ([0035](0035-the-economy-plan.md)). The
owner then set the per-account cap at 9,999 a day and left contracts unfunded
([0038](0038-the-owners-numbers-entry-caps-and-crafting.md)), which replaces the caps section
below; the reward amounts are still placeholders.

## Context

Decision 0013 took the faucet out of play, and the design names contracts and bounties as the
only way the token reaches a player from playing. Until now nothing paid the token at all, so
every coin price in the game was unreachable.

The plan (0035) settled the shape:

- **Routine contracts** pay gold. **Hard ones** pay a small token reward from the treasury.
- **The treasury payout** is capped per account per day, and in total per day.
- **Every contract** is checked against runs the server has settled.

The owner has not chosen the daily caps yet.

## Decision

### One board for everyone, chosen from the date

The server chooses the board from the date alone, so every player sees the same one and it is
never stored.

- **Daily contracts:** three routine and one hard. They turn over at midnight UTC.
- **Weekly bounties:** two routine and two hard. They turn over between Sunday and Monday (ISO
  weeks).
- **The pool** is data: `services/game-api/content/contracts.json`, 26 contracts at present.
  When the service starts, it checks every contract against the game's content (creatures,
  biomes, rarities), so an unfinishable contract stops the service rather than sitting on the
  board.

### Only what you bring home counts

Progress moves inside the settlement's own transaction, and only when a run is settled as
extracted. A death or walking away counts for nothing, and settling a run twice counts it
once. Everything is read from rows the server wrote:

| Goal | Counted from |
|---|---|
| slay | bodies of the named creatures searched on the run: a kill counts when its body is searched |
| reach | the deepest floor the run reached |
| explore | a floor declared in the named biome |
| open | containers searched |
| extract | the extraction itself |
| find | items of at least the named rarity found on the run and banked by it, never ones carried in |

### Collected at the board

A finished contract waits at the board until it is collected, then pays once. Retries are told
what happened the first time.

- **If a board turns over first,** the contract stays collectable for three days, and the game
  collects it on arriving at camp.
- **Routine contracts** pay gold through the gold record.
- **Hard ones** move the token from the treasury to the player's purse through the ledger, with
  the reason `contract`. The ledger's audit still balances afterwards.

### The daily caps

The caps are summed from today's `contract` entries while the treasury purse is locked, so
collections at the same moment cannot both slip under a cap. A test races five collections
against a cap that allows two.

The owner has not set the caps, so they are configuration rather than a number in code:
`CONTRACT_TOKEN_CAP_PER_ACCOUNT` and `CONTRACT_TOKEN_CAP_TOTAL`, in whole tokens. Both must be
set, or neither.

| Server | Caps |
|---|---|
| Local play and tests | a labelled placeholder: 100 per account, 50,000 in total |
| Testnet | none unless configured, and **then no contract pays the token at all**. Hard contracts can still be finished, and wait to be collected. |
| Mainnet | refused, as before |

A refusal says which limit stopped it. The contract stays finished and unpaid, so it can be
collected once the cap allows, within its grace days.

### The game

The camp screen gains a contract board below the stash. Today's contracts sit beside this
week's bounties, each with its progress, its reward and the time until its board turns over.

- **Collecting:** clicking a finished contract collects it. Hovering one shows what it asks.
- **After a run:** the camp screen names the contracts the run finished.
- **Offline:** the board says it is kept at the vault.

## Consequences

- **The token now has a source**, and it is "play to earn" in a regulator's eyes. It needs
  legal review before anything is live; mainnet remains unauthorised.
- **Contracts are only as honest as the run** they count from. Until Phase 11 a modified
  client can lie about its journey (threat model T5 and T5a), so it can finish contracts it did
  not earn. The per-account cap bounds what one account can draw. The entry holding bounds how
  many accounts are worth making. This is written into the threat model as **T10**, with a
  recommendation for the owner.
- **Before E2's numbers mean anything,** the owner sets the caps, and the simulation (E5) sets
  the rewards.
- **Kills count when the body is searched.** The server has no other record of a kill until it
  simulates combat.
