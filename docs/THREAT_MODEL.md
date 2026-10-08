# Threat model

What this system is meant to withstand, what it is not, and how each claim is
checked. Written at the end of Phase 9, when the authoritative service exists
but before a wallet, a token, a marketplace or any real value does.

`TECHNICAL_ARCHITECTURE.md` asks for this before mainnet. It is written now
because it is far easier to write while the reasoning is fresh than to
reconstruct later, and because the honest version of "we locked it down" is a
list of what remains open.

**No mainnet deployment, liquidity launch, public token sale, unrestricted
minting or real money transaction is authorised.** Everything below concerns a
testnet-and-local system. Several items are flagged for the owner rather than
solved, because they are commercial or legal decisions rather than engineering
ones.

## What is worth attacking

In rough order of what an attacker gains:

1. **Another player's assets.** Their stash, their balance, their account.
2. **Currency from nothing.** Minting, duplicating, or spending without paying.
3. **Loot from nothing.** Items that no run produced.
4. **Better loot than a run earned.** Rarity, quality, depth, or seed shopping.
5. **Denying service.** Making the game unplayable for others.
6. **The treasury and the contract**, once either exists. Phase 10.

## Trust boundary

One sentence: **the client proposes, the server disposes.**

The client may say *"I opened container four"* or *"put this at 3,4"*. It may
never say what the container held, what anything is worth, how deep it is, or
which account is asking.

Three rules carry this, and each is enforced somewhere it cannot be forgotten:

| Rule | Enforced by |
|---|---|
| The account comes from the session, never the request | `accountOf(request)`; every query scoped `WHERE account_id = $1` |
| Items exist only as server-written rows | `items` table; no endpoint accepts a rarity, quality, affix or definition |
| The ledger is append-only | `REVOKE UPDATE, DELETE ON ledger_entries FROM descent_app` |

The third is worth dwelling on. It is a *database grant*, not application
discipline: rewriting history is not something this service is capable of doing
wrong. That is a stronger claim than "it does not".

## Threats, and what answers them

### T1 — Reaching another account

**Attack.** Name another account in a body, a query string or a path; reuse a
token; guess an id.

**Answer.** The account id is read from the session and from nowhere else. There
is no route parameter or body field anywhere in the API through which one player
names another. Unknown fields are *refused* rather than stripped
(`removeAdditional: false`), so an attempt is a 400 rather than a silent
success. Anything belonging to somebody else answers **404, not 403** — a 403
confirms the thing exists, which is itself a fact about another account.

**Checked by.** `cheat.test.ts` → *forging an identity*, *reaching another
account*. Six tests, each of which must fail to get through.

**Residual.** A stolen access token is that account until it expires or the
session is revoked. Tokens are opaque and Redis-backed precisely so revocation
works; they are never logged (`redact` in `server.ts`).

### T2 — Manufacturing currency

**Attack.** Spend without paying; repeat a credit; name a price; edit the save
file.

**Answer.** One function writes currency (`record`/`recordIn`) and it moves the
purse and writes the entry in one transaction. Prices are computed on the server
from the item's own row; no sink endpoint accepts an amount — a body carrying
one is refused. Idempotency is by key, scoped to the account. The save file is a
cache once signed in; editing it changes nothing anybody else can see.

**Checked by.** `cheat.test.ts` → *altering its own balance*; `sinks.test.ts`;
`ledger.test.ts`.

**Residual, and flagged for the owner.** Extraction pays no currency (decision
0013). The one faucet is contracts and bounties (decision 0037), paid from the
treasury within the caps decision 0042 funded; T10 covers farming them. The Night
Market (decision 0043, T13) moves tokens between players and creates none.

### T3 — Manufacturing loot

**Attack.** Ask for an item; replay a claim; claim past the floor; open many
runs at once; claim from a finished run.

**Answer.** An item exists only as a row the server wrote in answer to a claim
against a run it issued. The loot for an index is *derived from the run's seed*,
so it is the same items whenever it is asked for — which is what makes a claim
safe to repeat. `UNIQUE (run_id, claim_index)` makes asking twice settle once. A
trigger refuses a claim past the floor's budget. One live run per account, by
partial unique index, so the budget cannot be multiplied by opening twenty runs.

**Checked by.** `cheat.test.ts` → *manufacturing loot*; `lifecycle.test.ts`;
`runs.test.ts`.

### T4 — Getting better loot than the run earned

**Attack.** Shop for a seed; inflate depth; claim the best container first;
re-roll until perfect.

**Answer.** The seed is server-minted from `randomBytes` and **never sent to the
client**, so the manifest cannot be derived and claiming in a clever order buys
nothing: opening every source the instant a run starts yields exactly what
playing properly yields, only sooner. Depth moves only through `/descend`.
Re-rolls are capped at two per item, in the service *and* by a CHECK constraint
on the column, and a re-roll keeps the item's rarity.

**Checked by.** `cheat.test.ts` → *cannot ask for the loot it wants*, *cannot go
deeper without descending*, *cannot get a third re-roll at any price*.

**Why the cap matters more than it looks.** With a currency that is bought
rather than earned, an uncapped re-roll is the short path from spending money to
owning the best item in the game — exactly what
`BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md` forbids. It is the load-bearing anti
pay-to-win rule in the design, which is why it is guarded twice.

### T5 — Lying about the journey — **closed online by decision 0055**

**Attack.** A modified client claims a container it never walked to, survives a
fight it should have lost, moves at impossible speed, or opens a locked door
without the key.

**Answer (decision 0055, milestone 11d).** Online, every run is played in an instance, and the
instance server runs it: movement, combat, creatures, doors, traps, every opening and every pick-up.
A player's machine sends input and nothing else. A container is opened only from within reach, a
locked door only with its key, and a fight is won or lost by the server's own rules. The service
refuses the routes through which a player's machine once drove its own run (`410
played_in_instances`), and a testnet server cannot be started to allow them. What follows is kept
as the record of what was open until then; offline, nothing is at stake.

**What it is worth.** Time, and since the Night Market (decision 0043) time is
value. The loot for a run is decided before the client can ask for any of it,
and the budget caps a floor, so a cheater ends a floor with the same items a
patient player would have had. But a script that clears floors ten times faster
gathers ten times the loot an hour, and items now sell for the token, as do the
contracts it finishes (T10). Raised again by the sweep of decision 0044: this is
the largest exploit left, and the market makes it worth money.

**Why it is acceptable for now, and what could narrow it first.** Closing it
needs server-side simulation of movement, line of sight and combat, which is a
phase of work rather than a patch. Until then, each of these narrows it at a
cost to honest play, and each is the owner's to choose:
- a least time on a floor before descending, which would also stop a player
  fleeing down the stairs;
- a ceiling on runs or claims a day, which would also stop the most devoted;
- flags rather than refusals: claims faster than hands can open, floors cleared
  in impossible times, for review rather than refusal.

Stated here rather than left as an impression that Phase 9 is airtight.

### T5a — Declaring a richer floor — **closed online by decision 0055**

Added with decision 0036, when the server stopped guessing what a floor held and began
asking.

**Attack.** The client builds each floor and then declares what is on it: so many of each
container, these creatures, so many piles of gold. A modified client declares a floor of the
richest containers and the toughest creatures, the most a floor of the biome ever holds.

**Answer.** The server checks every declaration against limits exported from the game itself:
the containers and creatures the biome has, the most of each and of all containers together a
floor of it holds (found by generating sixty floors, with fifteen percent headroom), and the
most bodies and gold piles. A floor over any limit is refused, and a declared floor can never be
changed. What each source holds is still rolled only by the server, from the secret seed.

**What it is worth.** A floor at the biome's ceiling rather than its average: more of the
richer containers than a real floor of that layout had. Bounded, and the same kind of gain as
T5, which already lets a client claim every source on a floor without walking to it.

**Not the rare loot (decision 0042).** Rare, Epic and Legendary gear, named uniques, organs,
relics and every recipe book are a floor's treasure: how many a floor hides is drawn once for
the floor, from its depth and the run's secret seed, never from how many sources it declared.
A floor declared at the ceiling hides no more treasure than an ordinary one, only spreads it
over more places. What a richer declaration still buys is ordinary loot, now thinned to the
containers a floor really holds.

**Checked by.** `runs.test.ts` → *a declared floor* (refusing too many of a container, every
container at its most at once, unknown containers and creatures, too many bodies or piles, and
a floor kept once).

**Closed with** T5 (decision 0055): the instance server builds the floor itself and tells the
service its sources under the instance's own credential; the service still checks them against the
biome's limits, in case an instance server is ever wrong. A player's machine is no longer asked.

### T5b — Banking what was used up or left behind

**Attack.** Drink a draught the server minted, or drop an item on the floor, and extract: the
server, which counts everything claimed as carried, banks it anyway.

**Answer.** A used item is reported (`/runs/:id/use`), moved to `lost`, and cannot be banked (`gold.test.ts` → *does not come home once it was used up on the run*).
Items left lying on the floor, and gold scattered but never picked up, are banked: the server
counts a claim as carried, as it always has. Worth nothing a patient player would not have had.

### T6 — Denial of service

**Attack.** Hammer claims or sinks; open enormous bodies; hold connections.

**Answer.** Per-account token buckets in Redis, keyed by account once there is a
session and by address before there is one — without the account key everyone
behind one NAT shares a bucket. Limits are tightest where the damage is
(`/v1/runs` 10/min, sinks 60/min) and loosest where the game genuinely is busy
(claims 240/min, since the manifest is the real cap). Bodies are capped at 64 KB
and statements at 10 s.

**Residual.** No global circuit breaker, and no WAF. The load test
(`npm run test:load`) sets the p99 budget; anything beyond that is deployment
work.

### T7 — The entry gate

**Attack.** Play without holding the 50,000 tokens decisions 0014 and 0038 require.

**Answer.** `mayPlay` is checked when a run starts, reading a holding recorded
by the server and never reported by a client.

**Residual, flagged and accepted by the owner.**

- The holding is checked **at login and at run start only**, so a player may
  sell immediately after and keep playing until their next run. The owner chose
  this.
- `allowAccountsWithoutWallet` is currently **true**, so a device with no wallet
  is admitted. This is for development and CI. Phase 10 makes a wallet the only
  way to obtain an account at all, at which point it goes false. There is a test
  asserting the current behaviour so that the day it changes, something says so.
- A 50,000-token holding requirement is a **paywall with legal implications**
  (securities, gambling and consumer-protection regimes differ by jurisdiction).
  Raised with the owner, who chose to proceed. It remains an owner decision, not
  an engineering one.

### T8 — Secrets

**Attack.** Extract a key from the client or the repository.

**Answer.** There are none to extract. The client holds an opaque access token
and nothing else — no private key, seed phrase, signing secret or privileged API
key, in the client, the repository, a committed `.env`, the logs or a prompt.
`game_api.gd` says so at the top, because it is the file the rule is most likely
to be broken in.

Configuration has no production defaults: the service refuses to boot without
`DATABASE_URL` and `REDIS_URL`, and `DESCENT_ENV` will not accept `mainnet` at
all — refusing to start is a better guard than a comment saying not to.

### T9 — Content drift

**Attack.** Not an attack. A failure mode worth listing because it produces the
same damage.

The server mints from `shared/schemas/`, exported from the Godot resources. A
stale export is a server dropping the wrong item into somebody's bag. A test in
the Godot suite compares the checked-in files against a fresh export in both
directions and fails if they disagree.

This was not theoretical: the relic's `protects_gear_on_death` was missed on the
first pass, so the server had the charge count for a protection it could not
know about. There is now a test for that field specifically.

### T10 — Farming contracts — **bounded, needs the owner's call before mainnet**

Added with decision 0037, when contracts became the token's only source.

**Attack.** A modified client lies about its journey (T5, T5a) to finish contracts it did not
earn: it searches a declared bone hulk's body without fighting it, or declares a floor and
extracts at once. Hard contracts pay the token, so this turns into tokens drawn from the
treasury.

**Answer.**
- **Proof:** progress counts only from runs the server settled as extracted. Every count is
  read from the server's own rows, never sent by the client.
- **One payout:** each contract pays once per account per board.
- **Daily caps:** token payouts are held to a per-account cap and a cap for every account
  together. Both are summed under a lock on the treasury purse, and a test races collections
  against them.
- **Fail closed:** with a total cap of nought, no contract pays the token. The owner left
  contracts unfunded (decision 0038), then funded them at 250,000 tokens a day for every
  account together, on testnet and locally (decision 0042); mainnet remains unauthorised.
- **Hard to finish:** the goals were tuned with the economy simulation so a hard contract is
  finished by roughly one player in ten who is offered it (decision 0042).

**What it is worth.** At most the per-account cap, 9,999 tokens, per account per day. Making more accounts
costs the entry holding (decision 0014) for each, which is the only thing that keeps the
number of farming accounts down until Phase 11. The total cap bounds the treasury's daily loss
whatever happens.

**Checked by.** `contracts.test.ts`:
- *does not move for a death or for walking away*;
- *counts a run once, however often it is settled*;
- *holds every token payout to the per-account cap*, and *to the cap for all accounts
  together*;
- *never passes a cap when collections race*;
- *pays no token at all while no cap is set*.

**For the owner.** Before mainnet, choose either to keep the per-account cap small against the
entry holding, or to leave token contracts unfunded until Phase 11, when the server simulates
the run and this closes. The simulation puts an honest hardcore player at about 410 tokens a day
played from contracts; a farm that lies about its runs could do better, up to the caps.

### T11 — Cheating the crucible

Added with decision 0039, when crafting became a token sink and the rarer recipe books a fixed
number of things worth owning.

**Attack, and answer, one at a time.**
- **Choosing the result.** A modified client reports a craft as having taken, or at a better
  rarity. *Answer:* online the client says only what goes in. The server finds the recipe, rolls
  whether it takes and what it comes out as from a fresh random seed the client never sees, and
  puts the item in the stash itself.
- **Free ingredients.** The client claims reagents or trophies it does not have. *Answer:* the
  server locks the wallet rows and the stash rows it uses up and refuses an attempt that is
  short, before charging anything.
- **Minting past a cap.** A twenty-sixth copy of a book of twenty-five, or a second of the one of
  a kind. *Answer:* every capped book, page and outcome is minted against `item_supply`, whose
  check constraint is the cap. No update can take a count past it. Copies are numbered as minted.
- **Paying once, crafting twice.** A retried request with the same key. *Answer:* every attempt
  is recorded in `crafts` with its idempotency key, under a lock on the purse; a retry is told
  what happened the first time and charged nothing.
- **Brute-forcing recipes.** Trying mixtures until something takes. *Answer:* every attempt
  costs its fee, burnt, and uses up what went in, so discovering a recipe this way costs real
  tokens and real ingredients. The crucible does say how close a failure came, deliberately: that
  is the game of discovery, and it is priced.
- **A recipe made public.** Once one player reads a recipe it can be posted anywhere. *Answer:*
  this is expected rather than prevented. Without the book an exact mixture takes a quarter of
  the time, or 85% with every page, so the book keeps its value as the method.

**What leaks.** Refusing a capped outcome that has been made as often as it ever will be says
the mixture was that recipe; this is limited to the Relic, Artifact and one of a kind recipes,
whose outcomes are public history anyway. The room check and the fee are the same for every
attempt, so neither says what an experiment would make.

**Offline.** Nothing is counted against a cap and nothing is numbered. Offline items never reach
the server, so this cannot mint a copy that counts.

**Checked by.** `crafting.test.ts`: a craft from the book; trophies used up; nothing stirs;
the wrong measure; pages and the recorded chance; refusals that cost nothing; a retry charged
once; copies minted within a cap and an exhausted book giving way to a page; the one of a kind
made once; reagents banked at the gate and lost with a death.

### T12 — Gaming the premium acts

Added with decision 0040.

- **Naming a price.** The client sends which act and which item, and for a dye which dye. The
  server prices a binding from the item's own row and a dye from the exported dye book, so no
  request says what anything costs.
- **Paying in the cheaper currency.** The repair split is enforced on the server in both
  directions: a coin repair below Epic and a gold repair at Epic and above are both refused.
- **Spending gold that is not there.** `changeGold` takes a spend only from a wallet holding at
  least as much, so an account with no gold record cannot spend any. Found while adding the
  basic repair: the first spend from a new account used to succeed.
- **Escaping death with binding.** A bound item is never forfeit, but it comes home broken, and
  mending it costs a repair. It can never be dropped or traded, so binding cannot be used to
  pass an item to anyone else.
- **Buying power with cosmetics.** A dye is an id on the item and nothing else; a test proves a
  dyed item's numbers are the undyed item's.

**Checked by.** `premium.test.ts`; `premium_test.gd`; `repair_test.gd`.

### T13 — Trading at the Night Market — **priced, not prevented, where players collude**

Added with decision 0043, when items began to change hands for the token.

**Attack, and answer, one at a time.**
- **Paying less than the price, or nothing.** *Answer:* the client names the listing and, for a
  bid, the amount. The server prices a purchase from the listing's own row. The buyer's tokens
  move in the transaction that moves the item, so either both happen or neither does. A buyer
  who cannot pay is refused with nothing moved.
- **Selling one item twice, or two buyers getting it.** *Answer:* the listing row is locked
  before any change. A partial unique index allows one open listing per item, and a listed item
  leaves the stash, so it cannot be carried, crafted or sold to the quartermaster meanwhile. Of
  two buyers who ask at once, one gets it and the other is told it has closed.
- **Paying twice for one purchase or one bid.** *Answer:* each carries an idempotency key the
  client mints. A retry is told what happened the first time and charged nothing more.
- **Keeping a beaten bid's tokens, or winning without paying.** *Answer:* a bid's tokens go into
  escrow when it is placed, and a beaten bid is returned in the same transaction that beats it,
  so only the highest bid is ever held. An auction is settled from escrow, so the seller is only
  ever paid tokens the winner already put up. A buy-now returns the highest bid.
- **Selling what may not be sold.** *Answer:* the server checks the item is in the seller's stash.
  It refuses a bound item (T12), an organ in the seller's body, and what the quartermaster sold
  for gold. The quartermaster never runs out, so reselling his goods would turn gold into tokens.
- **Sniping.** A bid placed in the last second. *Answer:* a bid in the last five minutes moves
  the end to five minutes after it.
- **Trading with oneself.** *Answer:* within one account it is refused by the service and by two
  database constraints, `listing_no_self_sale` and `listing_no_self_bid`.
- **Trading with one's own other accounts.** This covers moving items from a farming account to
  a main one, shill bidding to raise a price, and faking a price history with sales between
  them. *Answer (decision 0044):* refused between accounts that look like one player's.
  - **The rule:** a purchase or a bid is refused when the two accounts signed in from one install
    of the game, or both traded or played from one network address in the last 30 days that at
    most five accounts used. An auction its seller's other account won, found out after the bid,
    is voided at settlement: the bid goes back and the item to its seller.
  - **What is kept:** keyed hashes of the install id and the address (`account_marks`), never
    returned, forgotten after 180 days.
  - **What it cannot catch:** a second computer on a second network with a second wallet. For
    those the fee still applies, half burnt, so a sale at a made-up price costs real tokens, and
    every second account that farms the dungeon needs its own entry holding.
  - **The price history:** a kind's history reports the median, so one made-up sale moves it
    little.
  - **Audit:** the server keeps both sides of every sale in `item_events`, so trading that slips
    past the rule can still be found by looking for the same accounts trading back and forth.
    Nothing looks yet.
- **Cornering a capped item.** Buying every copy of a numbered book and relisting it dear.
  *Answer:* allowed; that is what a market is. The caps are public. It is an economic edge,
  not a security one.
- **Finding people.** *Answer:* no account id, wallet or name is ever returned. A listing says
  only whether it is the viewer's own, whether the viewer's bid leads and whether they bought it.
- **Spam and denial of service.** *Answer:*
  - **Listings:** at most 20 open per account.
  - **Rate limits:** each route has its own (30 listings, 60 purchases and 60 bids a minute).
  - **Browsing:** at most 50 a page and no further than 1,000 in.
  - **Search:** words are matched against the catalogue's names, never put into SQL as text.
  - **Settling:** ended listings are settled 100 at a time, skipping rows another transaction
    holds.
- **Turning gold into tokens.** *Answer:* gold is never listed, bid or paid, and the
  quartermaster's goods are not resold. Tokens become gold one way only, by buying an item and
  selling it to the quartermaster.

**What leaks.** Deliberately, a listing shows its whole item, the number of bids and the item's
history: the floor it was found on, the recipe it was made from, its copy number, and every
earlier price. That is the provenance the design asks for. Whether the viewer's bid leads is shown
to the viewer alone.

**Offline.** There is no market offline, so nothing can be traded against a local save.

**Checked by.** `market.test.ts`:
- escrow on listing, idempotent listing, and every refusal, store goods included;
- the fee's split, and a refused purchase that moves nothing;
- two buyers at once, and a retried purchase charged once;
- escrowed and returned bids, raising one's own bid, sniping, and buy-now returning the bid;
- settling to the winner or back to the seller, and withdrawing;
- the history, and browsing without the seller;
- related accounts: one install, one home network lately, a crowded network that ties nobody,
  an IPv6 household, an auction voided at settlement, and marks kept only as keyed hashes;
- price history: a kind's sales, nobody named, and sales older than thirty days forgotten.

In the game: `market_listing_test.gd`, `market_filters_test.gd`, `market_sell_form_test.gd`,
`market_api_test.gd` (every refusal the service can make has words) and
`night_market_screen_test.gd`.

**Residual, and flagged for the owner.**
- **The entry holding.** The market asks for a session, not the entry holding, which is checked
  only when a run starts. An account that may not descend can still buy and sell.
- **Legal review.** A secondary market in items for a token that may have money value needs it
  before mainnet: gambling, securities, money transmission, consumer protection, tax and
  anti-money-laundering.
- **Wash-trading checks.** Related accounts are refused; looking for trades that slip past the
  rule is not built.
- **Households.** Two people on one home network cannot trade with each other: the market
  cannot tell them from one player. Allowing it is one constant, and the owner's call.
- **Privacy.** Hashed addresses and install ids are still personal data. A privacy notice
  should say what is kept, why and for how long.

### T14 — Forged addresses, floods and the endpoints anybody may ask

Added with decision 0044, from the sweep that found each of these.

- **Naming one's own address.** The service believed `X-Forwarded-For` from any client, so a
  script could claim a fresh address on every request: registering accounts without limit past
  the five-an-hour limit, and passing any check keyed by address. *Answer:* only the proxies
  `TRUST_PROXY` names may say who a client is; none may by default, and `true` is refused.
- **Sharing one allowance.** Limits were counted before the session was read, so all of them
  fell back to the address and every player behind one carrier address shared one allowance.
  *Answer:* limits are counted after the session, per account.
- **Routes with no limit.** Most reads had none. *Answer:* every route has a ceiling of 300 a
  minute unless it names a tighter one; the health checks are exempt.
- **Making the database add up every balance.** The unauthenticated audit summed every purse on
  each request, unthrottled, and the open `/metrics` ran it on every scrape. *Answer:* the
  audit's answer is kept for ten seconds and the endpoint takes 30 a minute; supply takes 60;
  `/metrics` asks for `METRICS_TOKEN`, and a testnet server without one does not serve it.

**Checked by.** `auth.test.ts` (*the address a request comes from*); `economy.test.ts` (*what
anybody may ask without a session*).

**Also fixed in that sweep**, though not attacks: a fitted organ that stayed in the stash
(decision 0044 moves it into the body), a claim that raced a run's settlement and lost its loot
(the claim now locks the run), the statement's order and paging, and stash placements that
claimed success they had not had. Each has a test that failed before its fix.

### T15 — The token and the vault — **built and tested locally, not deployed**

Added with decision 0046. The contracts exist and are tested against a local chain. Nothing is on
the testnet, and mainnet is not authorised.

- **Minting past the cap, or by anyone else.**
  - *Answer:* the cap is a constant in the token, and every mint checks it.
  - Only `MINTER_ROLE` mints, and the admin holds it on testnet.
  - Renouncing the role fixes the supply for good.
- **Paying a withdrawal twice,** by a retry, a replay or a resent transaction.
  - *Answer:* the vault pays each withdrawal id at most once, ever, whoever sends it and however
    often.
- **Stealing the operator key.**
  - *Answer:* the vault holds even its own operator to its limits: per release, per day of
    releases, and per day of burns.
  - Without the burn limit, one call could have burnt the whole vault.
  - The guardian can pause at once, and only the admin can unpause.
  - Until the pause, a thief can take at most one day's worth, or two across midnight UTC.
- **Seizing or freezing players' tokens.**
  - *Answer:* the token has no pause, freeze, blocklist or upgrade path, and a test looks for
    each.
  - The vault cannot rescue the game's own token.
  - The vault cannot be upgraded.
- **Deploying somewhere it should not go.**
  - *Answer:* the deployment script refuses every chain but a local Anvil and Robinhood Chain
    Testnet.
  - It signs only with a key given on the command line, never one from a file.

**Checked by.** `forge test` in `contracts/`:
- unit and fuzz tests for every role and refusal;
- seven invariants over 256 random runs of 100 calls.

Five deliberate breaks to the vault were each caught by both kinds of test. `chain_numbers.test.ts`
holds the cap and the treasury to the ledger.

**Open.**
- **Mainnet:** an audit, an admin that is a multisig behind a timelock, and the owner's decision
  on the mint role.
- **The EVM target:** proving the Shanghai target on the chain itself, in 10b.

### T16 — Wallet sign-in — **built and tested locally**

Added with decision 0047.

- **Replaying a signature.**
  - *Answer:* every message carries a single-use nonce, and the sign-in moves on once one is used.
  - A signature replayed on the same sign-in is refused (`not_challenged`), and on another sign-in it carries the wrong nonce (`wrong_nonce`).
- **A message for elsewhere.**
  - *Answer:* the server writes the whole message, naming its own origin (`PUBLIC_ORIGIN`), the chain, the code and five minutes.
  - A message for another domain, another chain, or past its time is refused by name. So is one changed in any other way, character for character.
  - Wallets warn when the domain in a message is not the page they are signing on.
- **Signing for somebody else's wallet.**
  - *Answer:* a signature must recover to, or be accepted by, the wallet the message was issued to. A smart-contract wallet is asked on chain (ERC-1271 or ERC-6492).
  - With no chain to ask, a smart-contract wallet is refused rather than guessed at.
  - Six tries end a sign-in.
- **A message issued but never signed.**
  - *Answer:* only an approved sign-in finishes. Anyone can have a message issued to any address; only a signature makes it theirs.
  - A test covers this. The first round of tests missed it, and deliberately breaking the code found the gap.
- **Stealing the session.**
  - *Answer:* only the device code collects a session. It is 32 random bytes, kept by the game and stored here only as a hash.
  - The page never sees it, and nothing the page can call hands out a session.
- **Slipping a stranger's wallet onto an account.** Anyone holding a live short code could approve it with their own wallet.
  - *Answer:* the game shows the wallet that signed, short and in full, and nothing is linked or signed in until its player says yes.
  - The full address matters, because a short form could be matched by a generated wallet.
  - A linking account with a wallet keeps it, and a wallet belongs to one account.
- **Phishing with a code.** Someone sends a player their own code to sign.
  - In a plain sign-in, that only signs the player into the sender's account. The page warns against signing a code anyone sent.
  - For a link, the sender's game would have to confirm the player's wallet, which it shows in full.
- **Script on the page.**
  - *Answer:* the content security policy runs only the page's own script and connects only to this server. Framing is refused.
  - Wallet names are drawn as text, and icons only from `data:image/` addresses.

**Checked by.**
- `wallet.test.ts`: every refusal, and the confirmation.
- The chain suite (`npm run test:chain`, against Anvil): smart-contract wallets and holdings at the safe block.
- Four deliberate breaks to the sign-in, each now caught.

**Open.**
- **Phone wallets:** they wait for WalletConnect, a third-party relay the owner deferred.
- **The testnet:** the testnet run waits for 10b and a host serving https.

### T17 — Deposits — **built and tested locally**

Added with decision 0048.

- **Crediting a deposit twice**, by a restart, a rescan or a second indexer.
  - *Answer:* each log is acted on once. Its `chain_events` row and its ledger entry are both keyed by chain, transaction and log index.
  - Batches take a transaction lock, so two indexers take turns. The process holds a lock for its life, so a second copy waits.
- **Crediting what the chain takes back.**
  - *Answer:* only blocks up to the finalized block are read, by the owner's choice.
  - The indexer also checks the hash of the last block it read before every pass, and stops for a person if the chain ever answers differently.
- **Claiming somebody else's deposit, or inventing one.**
  - *Answer:* a deposit is credited to the account whose linked wallet sent it, read from the chain by the indexer itself. No endpoint takes a transaction hash or a sender from a client.
  - A deposit from an address no account owns waits in `suspense` for a person.
- **The books drifting from the chain.**
  - *Answer:* every mint and burn on chain is mirrored, so the vault's balance equals every purse but `outside`, and the supply equals every purse.
  - A deposit `outside` cannot cover is refused loudly rather than conjured.
  - Releases and vault burns are recorded for 10e and 10f to match. They are never guessed at.

**Checked by.**
- `indexer.test.ts`: each kind of transfer, once-only, and the invariants.
- The chain suite: finality, rescans, two indexers, suspense, holdings, the books against the chain, and a reorganisation.
- Three deliberate breaks to the indexer, each caught.

**Open.**
- **Reconciliation** is built (T19).

### T18 — Withdrawals and the signer — **built and tested locally**

Added with decision 0049.

- **Withdrawing with a stolen session.**
  - *Answer:* every withdrawal needs the linked wallet's own signature, as EIP-712 typed data the server wrote: the amount, the destination, a single-use nonce and ten minutes. A session can ask but cannot sign.
  - A signature from any other wallet is refused, and so is one over a changed amount or for another withdrawal.
- **Cashing out to the thief's wallet.**
  - *Answer:* the destination is only ever the linked wallet. No request names an address.
  - A wallet newly linked to an account waits 72 hours before it can withdraw. A wallet changed after a withdrawal was asked for cannot sign it.
- **Draining faster than anyone can react.**
  - *Answer:* 100,000 a withdrawal, 100,000 an account a day, and 1,000,000 a day for everyone. The vault enforces its own daily total and release maximum as well.
  - A person looks first at anything over 25,000, at new accounts' withdrawals, and at those from accounts related to another that withdrew lately. The player is never told why.
- **Paying twice, or refunding what is paid.**
  - *Answer:* the vault pays each id once. The signer writes each release down before broadcasting it, and broadcasts it again after a crash.
  - It gives a release up only once its nonce was spent without it by a block that is now final, with the hash it was seen with, and the vault still says the withdrawal is unpaid. Only then can a person cancel it.
  - The desk asks the vault again before cancelling.
- **A stolen operator key.**
  - *Answer:* the vault's limits bound what it can release in a day, and the guardian can pause the vault.
  - The indexer pauses withdrawals the moment it sees a release that matches no withdrawal, or one paid before its review.
  - The key lives only in the signer's process, from a git-ignored file the owner fills in. It is never in the API, the repository or a log.
- **Leaking a provider's key through logs.**
  - *Answer:* chain failures are logged as viem's one-line summary, never its full text, which names the RPC address.

**Checked by.**
- `withdrawals.test.ts` (18): the rules, the signatures, the reviews, the desk and the indexer's matching.
- The chain suite (8): paying from a real vault, crash recovery, a paused vault, a dead release, a sighting taken back by a reorganisation, a smart-contract wallet, and an unknown release.
- Seven deliberate breaks, each caught.

**Open.**
- **The owner's numbers for mainnet:** the limits, the hold, the review threshold and the account age.
- **A secret manager** for the operator key, in place of the git-ignored file, before any mainnet thought.
- **Replacing a stuck release at a higher fee.** It is not built. On this chain's sequencer a transaction is accepted or refused at once.

### T19 — Burns and reconciliation — **built and tested locally**

Added with decision 0050.

- **Books that drift from the chain**, by a bug, a missed event or a hand-made entry.
  - *Answer:* reconciliation compares the vault's balance with every purse but `outside`, and the supply with every purse, at the indexer's cursor, a final block. It also pairs every release, vault burn, finished withdrawal, settled batch and credited deposit with its event.
  - A difference seen twice pauses withdrawals and the signer until a person resumes them. The indexer checks every ten minutes, and `npm run reconcile` checks on demand.
- **Burning in the ledger what the vault still holds.**
  - *Answer:* with a vault, the sinks' burns wait in `burn_pending`. They leave the ledger only when the vault's `BurnSettled` event for their batch is final.
- **Burning twice, or more than was burnt.**
  - *Answer:* the vault settles a batch id once.
  - A batch is everything waiting when it was gathered, with one open at a time, up to the vault's daily total.
  - The indexer settles a batch only on a matching id and amount, once. Anything else pauses withdrawals.
- **One provider feeding a false history.**
  - *Answer:* the block the books are checked at must still have the hash the indexer read.
  - A second provider, when named, must have it final with the same hash.
- **A node that keeps no old state**, as the testnet's public one does not.
  - *Answer:* nothing reads state at an old block. Reconciliation reads at the newest block, pinned by number, and walks back through the Transfer logs. The signer proves a call dead from a sighting at a recent block, once that block is final.
- **A false alarm at deployment.**
  - *Answer:* nothing is compared until the indexer has read the vault's first mint, the treasury. The live run found this.

**Checked by.**
- The three sinks' tests, each with a vault.
- `burns.test.ts` (3).
- The chain suite (5): a scripted day, the vault's daily total, and a planted difference.
- Seven deliberate breaks, each caught.

**Open.**
- **Coin moved wrongly inside the vault**, between two purses, changes neither total. The ledger's single door and its audit answer that, not reconciliation.
- **The owner's numbers** for batches and checks, and the choice of a second provider.

### T20 — Usernames and impersonation — **built and tested locally**

Added with decision 0052, the first milestone of Phase 11.

- **Passing for the game's staff or its partners.**
  - *Answer:* a reserved word may not begin or end a name, or be one of its words: admin, moderator, official, support, staff, Robinhood, the game's own name and the rest of `content/names.json`.
  - Short ones such as mod and gm count only as a whole word, so ordinary names that hold them still work.
- **Passing for a wallet.**
  - *Answer:* nothing that reads as an address is allowed. `Ox` and hex digits are refused, a letter O standing in for the zero.
- **Passing for another player.**
  - *Answer:* names are unique ignoring case.
  - Only ASCII is allowed, so no letter from another alphabet can pass for a Latin one.
- **Taking a name the moment its owner gives it up.**
  - *Answer:* a given-up name is held for 30 days, and only its last owner may take it back.
- **Renaming to shed a reputation.**
  - *Answer:* the first change is free, then one every 30 days.
  - Skulls (11e) will belong to the account, so a new name carries the old one's skulls.
- **Offensive names.**
  - *Answer:* the word list, with digits read as the letters they imitate.
- **Two players racing for one name.**
  - *Answer:* the database's unique index decides, and the loser is told the name is taken.
- **Naming somebody else's account.**
  - *Answer:* the name goes on the session's own account. The request's schema refuses any other field.
- **Flooding the endpoint.**
  - *Answer:* 20 requests an hour.

**Checked by.**
- `usernames.test.ts` (10), including two players asking for one name at once.
- The game's `username_choice_test.gd` and `wallet_panel_test.gd`.
- Eight deliberate breaks, four to the service and four to the game, each caught.
- The live wallet smoke, which names an account against a local server.

**Open.**
- **A moderator's rename, and reports.** These come with chat in 11f. Until then, a name that slips past the lists stays until its owner changes it.
- **Word lists in other languages**, and a confusables check if names ever allow more than ASCII.
- **Squatting with many accounts.** Each holds one name, and making accounts is limited to five an hour from one address. Reclaiming unused names is the owner's call.

### T21 — The instance server and a modified client — **built and tested locally**

Added with decision 0053, milestone 11b.

- **Seeing through the dark:** a wallhack, a radar, a map of rooms never entered.
  - *Answer:* a client is given only what its player can see, worked out on the server by the game's own sight rules. Ground comes a tile at a time once seen, and other players only while lit and in line of sight. The floor's seed and plan never leave the server.
  - A modified client has nothing hidden to reveal. The smoke test checks that a player in the dark is told nothing of another.
- **Moving faster than a delver can, or through walls.**
  - *Answer:* the server decides where every delver is, from input only. Steering is cut to one unit and steering that is not a number is none; sprinting needs stamina; collision is the server's.
  - The smoke test measures a player steering fifty times too long, from the server's own reports, and finds no more than a sprint.
- **Steering somebody else's delver, or forging the server's word.**
  - *Answer:* Netfox takes input only for what the sender owns, and state only from the server.
  - The feed's server-to-player calls run only for the server, and relaying between clients is off.
- **Getting in without being let in, or as somebody else.**
  - *Answer:* nothing crosses until a ticket signed by the service is checked, in Godot's authentication step.
  - A ticket names one account and one instance, lasts minutes, and is compared in constant time. One account can hold only one connection.
- **Opening doors from afar, or doors never seen.**
  - *Answer:* the server opens only a door the player was shown and is within reach of, and a locked door stays locked.
- **Lying about what was found or carried out.**
  - *Answer (decision 0055):* the instance server settles every run and reports it to the service under its own credential. See T23.

**Checked by.**
- `instance_ticket_test.gd`, `sight_ledger_test.gd`, `known_ground_test.gd`, `delver_step_test.gd` and `online_floor_parts_test.gd`.
- `node game/tools/instance_smoke.mjs`, against a live server.
- Six deliberate breaks, each caught.

**Open.**
- **Floods.** A client can send as many packets as it likes: rate limits and dropping a flooding peer are 11h.
- **Load.** Eighteen players an instance, measured in 11h.
- **Creatures, loot and settlement** are built (T23). Reconnecting is built (T22).

### T22 — Matchmaking and the instance credential — **built and tested locally**

Added with decision 0054, milestone 11c.

- **A seat or a ticket for somebody else.**
  - *Answer:* PLAY seats only the session's own account, after the entry rule and with a name.
  - A ticket names that account and one instance, is signed under a secret only the service and the instance servers hold, and lasts two minutes.
- **Forging what an instance reports:** freeing a seat, ending an instance, or keeping someone held.
  - *Answer:* the events endpoint takes only an instance's own credential. That is a random token the service started the server with, passed in its environment and kept by the service only as a SHA-256 hash, compared in constant time.
- **Overfilling an instance, or splitting players who should meet,** by asking at once.
  - *Answer:* the decision is made under a database lock, and one account holds one live seat by a unique index.
- **Learning who is inside.**
  - *Answer:* PLAY never answers with a count, and the floor's seed stays on the instance server.
- **Coming back as someone held.**
  - *Answer:* a held delver is picked up only by a ticket naming its account, which only PLAY on that account's session can mint.
- **Leaking the secret.**
  - *Answer:* `INSTANCE_TICKET_SECRET` and each instance's credential go only in environments, never on a command line, in the repository or in a log.

**Checked by.**
- `instances.test.ts` (12).
- The game's `entrance_picker_test.gd` and `instance_roster_test.gd`.
- `node game/tools/play_smoke.mjs`, against the real service and its launcher.
- Four deliberate breaks, each caught.

**Open.**
- **Many machines.** A host agent, and opening the instance servers' UDP ports to the internet: deployment work.
- **The secret rotating.** One secret for every instance server; rotating it ends the instances running under the old one.

### T23 — Runs in instances: loot, deaths and the instance credential — **built and tested locally**

Added with decision 0055, milestone 11d.

- **Minting loot through the instance server.**
  - *Answer:* the instance server never rolls anything. What a source holds is rolled by the service from the instance's own loot seed, which never leaves the service. Each source is opened once, by the first to reach it.
  - A repeated claim by the same player answers as before; a claim by another is refused.
  - The floor itself is checked against the biome's limits, as a declared floor was.
- **Claiming loot never reached, or carrying more than fits.**
  - *Answer:* the instance server opens a source or picks an item up only from within reach of the delver it moves, and only if the bag has room, by the game's own grid.
  - An arrangement from a player's machine is taken only if it holds exactly what is carried and fits.
- **Passing items between accounts.**
  - *Answer:* only by being picked up from the floor. A bound item can be neither put down nor taken.
  - A dead player's gold is lost rather than dropped, since gold is never traded (decision 0035).
  - *Open for the owner:* a player can pass gear from one of their own accounts to another by dying with it. The related-account rule of decision 0044 covers the Night Market, not a death.
- **Keeping insured gear by having a friend loot it.**
  - *Answer:* cover pays only when the instance ends and only for an item nobody took. One somebody took is theirs, and its policy records that another looted it.
- **Losing gear to a failure that is not a death.**
  - *Answer:* a run whose instance never started, or whose player never came in before their ticket ran out, is cancelled and its gear goes home.
  - A run left open by an instance server that died is settled when its instance is ended, by its report or by the launcher seeing its process stop.
- **Death without a cause, or a kill nobody answers for.**
  - *Answer:* every death is recorded with the player whose blow killed, the creature, or the trap; walking away is a death caused by nothing. 11e counts skulls from these records.
- **Speaking for an instance.**
  - *Answer:* every route under `/v1/instances/:id/` takes only that instance's own credential, compared in constant time against its hash, and nothing once the instance is over. A player's session opens none of it.
- **Test hooks reaching a real instance.**
  - *Answer:* only an instance server started with `--test-hooks` moves a test player about. The service passes it only where `INSTANCE_TEST_HOOKS=1`, and a testnet server refuses to start with it, as it refuses `ALLOW_CLIENT_RUNS`.

**Checked by.**
- `instance_runs.test.ts` (18).
- The game's `delver_actions_test.gd`, `delver_pack_test.gd`, `sight_ledger_test.gd` and `instance_floor_test.gd`.
- `node game/tools/instance_smoke.mjs` and `node game/tools/play_smoke.mjs`.
- Nine deliberate breaks, each caught.

**Open.**
- **Floods, and impossible rates of claims or pick-ups** from one instance server: 11h. The service bounds the instance routes at 6,000 a minute per instance.
- **Many machines:** the instance credential crosses the network only to the service, which on one machine is local. Across machines it needs TLS, as every service route does.

### T24 — Parties and skulls — **built and tested locally**

Added with decision 0056, milestone 11e.

- **Giving yourself, or a rival, a skull, or shedding one.**
  - *Answer:* only the service writes a skull, from a kill an instance server reports under its own credential. The instance server judges each killing from the blows and leavings it saw itself.
  - A game counts a skull down only after five minutes in the dungeon, and never the game that earned it, so going in and out again sheds nothing.
- **Dodging the purple skull by leaving first.**
  - *Answer:* a killing of anybody in a party the killer left in the last minute is a betrayal all the same.
- **Learning where a party member, or anybody else, is.**
  - *Answer:* the party bars carry name, skulls, health and whether a member is in, held or down. Never a position.
  - A name and its skulls are drawn only over a player the server shows, which is only one in sight.
- **Inviting from across the floor, or somebody never seen.**
  - *Answer:* the server sends an invitation only if the inviter is shown the player now and stands within twelve tiles.
- **Flooding invitations.**
  - *Answer:* one open invitation from a party to a player at a time, in the menu and in the dark. The menu routes are rate-limited per account.

**Checked by.**
- `parties.test.ts` (9), `kill_judge_test.gd` and `instance_parties_test.gd`.
- The instance smoke and the play smoke.
- Four deliberate breaks, each caught.

**Open.**
- **Collusion.** Two friends can each kill the other's alts unprovoked, or trade kills, to farm nothing; skulls cost only reputation. Whether a skull should cost more, a fee or a mark the market sees, is the owner's call.

### T25 — Chat — **built and tested locally**

Added with decision 0057, milestone 11f.

- **Learning who or where an unseen player is.**
  - *Answer:* a line from a speaker the listener is not shown carries the words alone: no name, no id, no position. The server, not the client, decides who is shown.
  - Party members are told each other's names, never their positions.
  - A line from the dark can be muted and reported, never blocked: a block lists the name in the menu, and would tell who it was.
  - The answer to *mute* and *unmute* reads the same whether or not the player was muted, so asking learns nothing.
- **Hearing from across the floor or through walls.**
  - *Answer:* the server judges range and walls itself, twelve tiles through open air and four through a wall, by the same rule as every noise. A party line reaches the party, and only them.
- **Slurs and harassment.**
  - *Answer:* every line is cleaned of the service's slurs on the server before it goes anywhere, and not carried at all until the server has the list. The milder words are hidden too, by default.
  - Mute lasts the instance. Block lasts for good, works both ways, and stops party invitations both ways.
  - Report keeps what was said.
- **Text that misleads.**
  - *Answer:* control characters, joiners and the marks that turn text round are stripped.
  - A line is 120 letters at most, and one a second. A payload past four times the limit is dropped unread.
- **False or flooding reports, and blocks made for others.**
  - *Answer:* a player's machine cannot report directly. It asks; the instance server sends the lines it delivered itself.
  - Reports come once per pair and five per player in an instance, and the service takes one only about two players who held seats in that instance. The same holds for blocks.
- **Keeping what people say.**
  - *Answer:* nothing said is stored but a report's lines: fifty at most, deleted after thirty days.
  - Instance servers keep the last fifty lines said to each player in memory, for the instance's life only.

**Checked by.**
- `chat.test.ts` (9), `chat_filter_test.gd`, `chat_rules_test.gd`, `chat_room_test.gd` and `chat_box_test.gd`.
- The instance smoke and the play smoke.
- Five deliberate breaks, each caught.

**Open.**
- **Reviewing reports.** Nobody can read a report yet but through the database, and what a report leads to is the owner's to decide.
- **The word lists.** Both are short and English. A maintained list could replace either.
- **Flooding RPCs** of every kind, chat included: per-peer limits arrive with 11h.

### T26 — Voice — **built and tested locally**

Added with decision 0058, milestone 11g.

- **Learning who or where an unseen player is by their voice.**
  - *Answer:* a voice from a speaker the listener is not shown comes under a number below nought, new for each thing said. It plays from nowhere in particular, at one loudness.
  - Only a speaker in sight is named, by the id of what is seen, and played from where they stand.
  - The voice itself can still be known by its sound; that is the speaker's to risk.
- **Hearing across the floor, or through walls.**
  - *Answer:* the server judges reach and walls itself, as for chat: twelve tiles, and four through a wall, muffled.
- **Attacking other players' decoders with crafted packets.**
  - *Answer:* the server passes on only what reads as one mono Opus frame of 20 ms, 400 bytes at most; everything else is dropped.
  - It never decodes anything itself.
- **Flooding.**
  - *Answer:* sixty frames a second at most per speaker, and the rest dropped.
- **An open microphone.**
  - *Answer:* the microphone opens only while the voice key is held, and closes when the window loses the keys.
- **Recording.**
  - *Answer:* nothing is recorded or kept, on the server or any machine.
- **Harassment.**
  - *Answer:* mute and block from chat govern voices too. A report carries chat, not voice, since none is kept.

**Checked by.**
- `voice_rules_test.gd`, `voice_traffic_test.gd` and `voice_round_trip_test.gd`.
- The instance smoke's fourth instance.
- Five deliberate breaks, each caught.

**Open.**
- **The library.** TwoVoIP 6.5 is native code, and only as safe as it is. 6.6's fixes wait on an upstream guard.
- **Abuse by voice.** It cannot be reported with evidence: there is nothing to report. Mute and block are the answer, and the owner may want more.

### T27 — Floods, load and reconnection — **built and tested locally**

Added with decision 0059, milestone 11h.

- **Flooding the instance server with requests.**
  - *Answer:* every request a player's machine can make passes an allowance per kind before anything is done for it.
  - A machine refused a hundred times in five seconds is let go at once, what it still sent dropped, and its player held.
  - Chat's and voice's own limits stand beneath.
- **Flooding Netfox's inputs.**
  - *Answer, partly:* Netfox keeps a bounded history and ignores what it does not expect. It is not rationed by the gate. *Open.*
- **Making the server slow for everybody.**
  - *Answer:* eighteen players hold at thirty ticks a second on four cores of this machine, with a pass at 27 to 29 ms of a 33 ms tick.
  - That headroom is thin. *Open*, for the owner: native code for sight, more cores, or fewer players.
- **Moving faster than allowed, or teleporting.**
  - *Answer:* the server simulates every step from inputs it bounds. Steering is cut to one unit, sprinting needs stamina, and a dodge is one a press on its cooldown.
  - Unchanged since 11b and 11d, and tested by the delver suites and the instance smoke's sprint.
- **Taking over somebody's place.**
  - *Answer:* only with a fresh ticket for that player, signed by the service for their session and short-lived. Anybody holding it could play as them anyway.
- **Being locked out after a crash.**
  - *Answer:* a fresh ticket takes over from the old connection, and six connections are kept spare for it.

**Checked by.**
- `rpc_gate_test.gd`, and the new sight and vision tests that the shortcuts hide nothing in sight.
- `tools/instance_load.mjs` with eighteen players, a flooder and a storm of reconnections.
- Five deliberate breaks, each caught.

**Open.**
- **Headroom under a full instance.** See decision 0059.
- **Netfox's inputs** are unrationed.

### T28 — A server strangers can reach — **built and rehearsed locally**

Added with decisions 0061 and 0062, milestones B1 and B2 of the beta track.

- **Running a public server on development defaults.**
  - *Answer:* `DESCENT_ENV=beta` is held to every testnet rule that guards players. It refuses to start without its own mark key, or with an origin that is not https, test hooks, client runs, mainnet, a chain other than the testnet, or a download address that is not https.
  - `/metrics` is not served without its token, and Caddy answers it with 404 from outside anyway.
- **Reading or changing traffic on the way.**
  - *Answer:* HTTPS through Caddy, with a certificate from Let's Encrypt, and HSTS.
  - The build script refuses a plain-http server address for anything but this machine.
  - The game verifies the certificate: it had to be given the rehearsal's local authority to trust it.
- **Naming one's own address to dodge a rate limit.**
  - *Answer:* only one proxy hop is trusted (`TRUST_PROXY=1`): Caddy's word, and nobody else's.
- **An instance server taking the service down.**
  - *Answer:* a game binary that cannot be started is now heard and reported. Unheard, the error would have stopped the whole service.
  - A server that never starts is logged with what it printed, and its port given back.
- **Instance servers signing in as players.**
  - *Found and closed:* every instance server registered a device account as it started, spending the sign-up rate limit. A process holding an instance credential never signs in now.
- **Old builds talking to a newer server.**
  - *Answer:* `MIN_CLIENT_BUILD`. A request naming an older build is refused before anything is done for it.
  - A request naming no build is let through: the browser's sign-in page and the operator's tools are not the game. Every build handed out names itself.
- **Losing everything with the server.**
  - *Answer, partly:* a daily dump, written whole or not at all, kept fourteen days, and checked restorable by the rehearsal.
  - *Open:* they sit on the same machine until the owner copies them off.

**Checked by.**
- `config.test.ts` (10), `launcher.test.ts` (4), `client_build.test.ts` (7) and `client_build_test.gd` (8).
- `deploy/rehearse.mjs`: 25 checks against the whole stack running locally.
- Four deliberate breaks, each caught.

### T29 — Telemetry and crash reports — **built and rehearsed locally**

Added with decision 0063, milestone 12c.

- **Collecting from somebody who never agreed.**
  - *Answer:* nothing is even held before the player says yes, and a no lets go of everything waiting. Only a build with a server asks.
- **Tying what is sent to a person.**
  - *Answer:* a random id made for telemetry alone. It is not the account or the install mark, and travels with no session.
  - The tables have no column for an account, an address or an install mark.
  - The rehearsal checked that nothing sent named the account.
- **Leaking a player's name, address or keys in a log.**
  - *Answer:* folders under a person's name, emails, wallet addresses, long hex, key-shaped tokens and IP addresses are taken out on the player's machine before sending.
- **Smuggling data, or filling the database.**
  - *Answer:* every field of every kind is listed and limited. One unlisted field refuses the whole batch, and words are printable ASCII.
  - Batches are capped at fifty events, crash logs at 20,000 characters.
  - Rate limits apply per address, and nothing older than ninety days is kept.
- **Somebody deleting somebody else's telemetry.**
  - *Answer:* deletion is by the random 128-bit id only that game knows. The answer is the same whether there was anything.

**Checked by.**
- `telemetry.test.ts` (9), `telemetry_rules_test.gd` (12) and `telemetry_test.gd` (9).
- The rehearsal: session, crash, scrubbing and forgetting.
- Three deliberate breaks, each caught.

### T30 — The beta's door and its operator — **built and rehearsed locally**

Added with decision 0064, milestone B3.

- **Playing without being invited.**
  - *Answer:* every signed-in route but the door's own answers `not_invited` until a code is redeemed, in the session check every route already passes.
- **Guessing or sharing codes.**
  - *Answer:* eighty-bit codes, kept only as SHA-256, with one answer for unknown, used up and expired, and ten tries an hour.
  - Each code has a number of uses taken under a row lock, and who redeemed it is kept, so a code passed around can be withdrawn.
- **Playing without agreeing to the terms, or under age.**
  - *Answer:* `terms_needed` until the version served is accepted with `adult: true`. A change to the pages changes the version, and everybody accepts again.
  - *Open:* the age is a player's word. Checking it is the owner's and counsel's.
- **Abuse by a player.**
  - *Answer:* reports are read on the server, and an account is suspended with a reason, for a time or until lifted. Every request it makes is refused at once.
  - *Open:* there is one operator at a terminal, and no policy yet for what a report leads to.
- **The operator's command reached by others.**
  - *Answer:* it is not on HTTP at all. It runs on the server with the database's credentials, by somebody already trusted with them.

**Checked by.**
- `beta.test.ts` (8) and `beta_door_test.gd` (8).
- The rehearsal: terms, invite, suspension and restore.
- Two deliberate breaks, each caught.

## Phase 10 and beyond

Out of scope here, listed so nothing is assumed to be covered. [PHASE_10_PLAN.md](PHASE_10_PLAN.md) proposes answers to the first three, which become threats here as they are built:

- **Wallet signature verification** — built, so it is now T16.
- **Deposits and withdrawals** — both are built, so they are now T17 and T18.
- **The token contract** — built for the testnet, so it is now T15. For mainnet: who holds mint
  authority, ownership and timelocks. All require owner approval and an audit before any mainnet
  action.
- **The marketplace on chain** — the Night Market (T13) trades on the server's
  ledger. Settling sales or proving ownership on chain is not built, and would
  bring the chain's own attacks: front-running, replay and reorgs.
- **Server-authoritative simulation** — built for online play by decision 0055 (T5, T5a, T23).

## How to check these claims

```bash
cd services/game-api
docker compose up -d
npm test            # the whole suite, against real PostgreSQL and Redis
npx vitest run test/cheat.test.ts   # the attacks, all of which must fail
npm run test:load   # k6 to 2,000 concurrent
```

```powershell
# The client, which must stay green with no network at all
.\scripts\run_tests.ps1
```

The integration tests run against a real database rather than fakes, because
half of what makes this service trustworthy is enforced by PostgreSQL — unique
constraints, foreign keys, triggers and the append-only grant — and a fake would
wave every one of them through.
