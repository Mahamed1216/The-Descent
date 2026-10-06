# 0044: Price history, no trading between one player's accounts, and the sweep

Date: 2026-10-06
Status: Accepted. The owner asked for price history, for buying and selling between a player's own accounts to be prohibited, and for a sweep of the whole game for bugs and exploits. Milestone E8.

## Context

The owner: "Add price history for the items, prohibit buying and selling between own accounts. Then do a full game sweep to test everything and make sure everything works as intended and identify and bugs or problems that need to be fixed. Also dont want any exploits or hacking".

The Night Market (decision [0043](0043-the-night-market.md)) showed each item's own history and nothing else, so a seller priced by guessing. A player could trade with their own second account: to move items from a farming account to a main one, to bid up their own auctions, or to fake a price.

## Decision

### Price history

**What a kind sold for.** A kind is one definition at one rarity. For the last 30 days the server reports how many sold, their median, lowest and highest price, and the latest 20 sales with their dates. It never names a buyer or a seller. It gives the median rather than the average, so one sale at a made-up price moves it little.

**Where it is.** `GET /v1/market/prices?definition=&rarity=`, and inside a listing's own page.

**In the game.**
- **The listing pane:** shows SOLD IN 30 DAYS, with a bar chart of the latest sales and the listing's price drawn across it, the median, and how the price compares ("12% below", "about the median", "3x the median").
- **The sell form:** says what the item's kind sold for and how the seller's price compares.

### No trading between one player's accounts

**The rule.** A purchase or a bid is refused (`related_account`, 403) when the buyer and the seller:
- signed in from **one install of the game**, at any time; or
- both traded or played from **one network address** in the last 30 days, and at most five accounts did. Past five, an address is a shared one, such as a mobile carrier, a university or a café, and says nothing about who anybody is.

An auction is checked again when it ends. A winner found to be the seller's other account since the bid is not paid for: the bid goes back, the item waits for its seller, and its history records a sale called off.

**What is noticed.**
- **The install:** a random 32-digit id the game makes once and keeps in `user://install.cfg`. It is sent with every request as `X-Install-Id`. It is random rather than read from the machine, so it says nothing about who the player is. It is noted at registration, at each session refresh, and at each run and trade.
- **The address:** noted only when an account starts a run or trades. Both need the entry holding, coin or an item, so empty accounts made for the purpose cannot crowd an address into saying nothing. An IPv6 address counts by its /64, the part one household keeps. A loopback address is never noted.
- **The wallet:** a wallet links to one account only (the column is unique), so a wallet alone never ties two accounts together. Links on the chain itself, such as one wallet funding another, are Phase 10.

**How it is kept.** In `account_marks`, as HMAC-SHA-256 under the server's `ACCOUNT_MARK_KEY`, which a testnet server must be given. The table holds no address or install id anyone could read back or guess. Nothing in it is ever returned to a client. A mark is forgotten 180 days after it was last seen.

**What it cannot do.** A second computer on a second network with a second wallet looks like a stranger to any server. This stops the easy way, on the server, where the client has no say.

### Fixed in the sweep

Each fault has a test that failed before its fix and passes after.

**1. A client could name its own address (high).** The server trusted `X-Forwarded-For` from anybody (`trustProxy: true`).
- **What it allowed:** a script could claim a fresh address on every request and register accounts without limit, past the five-an-hour limit, and could fake any address-based check.
- **Fix:** `TRUST_PROXY` names the proxies that may say who a client is; none may by default, and `true` is refused.

**2. Players behind one address shared one allowance (high).** Rate limits were counted before the route read the session, so every limit fell back to the network address. A busy mobile carrier's players shared one allowance.
- **Fix:** limits are counted after the session is read.

**3. Most routes had no limit at all (medium).** One account could call them as fast as it could send.
- **Fix:** every route has a ceiling of 300 a minute unless it names a tighter one. The health checks are exempt.

**4. Anybody could have the database add up every balance (medium).** The unauthenticated audit summed every purse, one per account, on every request, with no limit. `/metrics` was public and ran the same audit on every scrape.
- **Fix:**
  - the audit's answer is kept for 10 seconds, and the endpoint is limited to 30 a minute;
  - supply is limited to 60 a minute;
  - `/metrics` sits behind `METRICS_TOKEN`, and a testnet server without one does not serve it.

**5. A fitted organ stayed in the stash (medium).**
- **What went wrong:**
  - The game showed it a second time.
  - It could be carried into a run, thrown away, or fitted again for a second fee while still fitted.
  - A new install of the game could not tell which organ was fitted.
- **Fix:**
  - A fitted organ is now in the `body`, an item location of its own.
  - Removal finds room in the stash before it charges.
  - The stash answer names the fitted organ.
  - The camp checks for room before paying, and stops telling a player who has the coin that they cannot afford it.

**6. A claim racing a run's settlement lost its loot (medium).** It read the run as open before the settlement committed, and minted into a run already settled. Its loot was neither carried home nor lost, and a capped book could use up one of its numbered copies.
- **Fix:** a claim locks the run and checks again that it is open and on the same floor.

**7. The statement was out of order and could not page (low).**
- **Out of order:** entries were sorted by their id as text, so "9" came before "54".
- **No paging:** every page after the first was refused as malformed, because the query string was declared a number and the service converts nothing it is sent.
- **Fix:** both corrected.

**8. Stash placement claimed success it had not had (low).** A placement for an item that was not in the stash was accepted and counted as done, though nothing moved.
- **Fix:** it is refused.

**9. The run's HUD flooded a headless log (low).** It asked the display for the keyboard layout on every frame it drew. A headless process, as a tool or a future server-side simulation runs, has no layout, and logged an error each time.
- **Fix:** headless, it reads keys as a US keyboard would.

**10. The capture pass stopped at the first warning (tooling).**
- **What went wrong:**
  - The capture tools and the test runner share one profile, kept apart from the player's.
  - The crucible capture left it with a balance its ledger did not explain, so the next tool warned as it loaded.
  - Windows PowerShell turns any stderr line into an error, and under "Stop" that warning ended `capture_all.ps1` before the market, organ, interface and 3D scenes.
- **Fix:**
  - a test or tool process now starts from an empty profile;
  - the script lets a warning pass and judges by the images written.

**11. Tests.**
- Organ surgery, a token sink, had no server tests; it has four now.
- Two tests passed or failed by chance since loot was thinned (decision 0042): one about reagents, one about treasure. They no longer do.

### Checked and sound

- **The account comes from the session.** Every route takes it from there, every query is scoped to it, and a refusal never confirms that someone else's item or run exists.
- **Requests are checked.** Every body and query has a schema, and a field nobody designed for is refused.
- **No input reaches SQL text.** No user input is written into SQL: interpolations are constant column lists and a sort chosen from a fixed table.
- **Spending is safe to retry.** Every spend carries a key scoped to the account and the act. Every token movement goes through the ledger's one door, and the audit holds.
- **Item moves are serialized.** Listing, selling to the quartermaster, carrying into a run, crafting, discarding and repairing each lock the item and check where it is, so two of them racing for one item are decided one after the other.
- **The market is sound.** Bids are held in escrow, a seller can never trade with their own account, and fees split exactly.
- **The re-roll cap holds.** It is enforced by the service and again by the database.
- **The client holds no secrets.** No key, seed phrase or token secret is in it.

### Still open

- **T5, the client simulates its own run.** The client decides what it walks to, what it survives and when it leaves. Phase 11 moves the simulation to the server. Contract farming (T10) rests on this.
- **The refresh token is kept in plain text** in `user://`. The OS keyring is the better place.
- **The load test cannot run as written.** It registers a device per player and cannot register more than five an hour from one address. It needs accounts made ahead of time, or a test-only way in.
- **Request logs carry network addresses,** which are personal data. They need a retention policy before production.

## Consequences

### Members of one household cannot trade with each other
Two people on one home network share an address, so the market cannot tell them from one player with two accounts. Allowing it is one constant (`CROWDED_ADDRESS`), or dropping the address and keeping only the install. That is the owner's call.

### Privacy, for the owner
Hashed addresses and install ids are still personal data under GDPR and similar laws, even pseudonymised. A privacy notice should say what is kept, why (fraud prevention), and for how long (180 days). Legal review is needed before mainnet, as it is for the market itself.

### New settings
- **`TRUST_PROXY`:** none by default.
- **`ACCOUNT_MARK_KEY`:** required on testnet.
- **`METRICS_TOKEN`:** without it, a testnet server does not serve `/metrics`.

All three are in `.env.example`, empty.

### Migrations
- **`0013_marks_and_prices.sql`:** marks, voided sales, and an index for price history.
- **`0014_organs_in_the_body.sql`:** the `body` location, with any fitted organ moved into it.
