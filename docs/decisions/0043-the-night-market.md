# 0043: The Night Market

Date: 2026-10-05
Status: Accepted. The owner chose fixed prices and auctions, a 5% fee paid by the seller (half burnt, half to the treasury), kept the other sinks' burn split as it is, and named the market. Milestone E7.

## Context

Decision [0035](0035-the-economy-plan.md) planned a marketplace where players trade items for the token, with gold never traded. The owner wants the rarer recipe books and what the crucible makes to "be able to be auctioned off on the public market for tokens". The threat model held the marketplace back until there was an economy simulation and an owner's approval. The simulation came with decision [0041](0041-the-economy-simulation.md), and contracts are now funded (decision [0042](0042-treasure-by-the-floor.md)), so tokens reach players. Until now the only things to spend them on were the game's own sinks.

The owner's choices:
- **How items sell:** at a fixed price and at auction.
- **The fee:** 5% of a sale, half burnt and half to the treasury.
- **The other sinks' burn split:** keep it as it is.
- **The name:** the Night Market.

## Decision

### What can be sold

Anything in the stash, except:
- **a bound item**, which never leaves its owner (decision [0040](0040-binding-dyes-and-the-repair-split.md));
- **an organ in its owner's body**, which is not loose;
- **what the quartermaster sold for gold**. He never runs out, so reselling his draughts, keys and rope for tokens would turn gold into tokens at whatever the market paid, and gold is never traded (decision 0035). The same things found in the dungeon are loot like any other, and sell.

Reagents are counted in the satchel rather than kept as items, so they are not listed. Gold cannot be listed, bid or paid.

A listed item leaves the stash for the market and stays its seller's until it sells. It cannot be carried, crafted with or sold to the quartermaster while it is listed. Listing it ends its insurance, so a buyer can insure it afresh.

### How it sells

- **At a fixed price.** Anyone else may buy it at once, into their stash. A buyer with no room is refused, and nothing moves.
- **At auction.** The seller sets an opening bid and may set a buy-now price above it.
  - **Bids:** each bid beats the last by at least 5%, rounded up, and by at least one token.
  - **Escrow:** a bid's tokens leave the bidder's purse for the market's escrow purse as it is placed. A beaten bid is returned in the same transaction that beats it. A bidder raising their own winning bid has the old bid returned first, so the raise needs only the new amount.
  - **Anti-sniping:** a bid in the last five minutes moves the end to five minutes after the bid.
  - **Buy-now:** buying at the buy-now price ends the auction at once and returns the highest bid.
- **How long:** a listing lasts 24, 48 or 72 hours.
- **Prices:** whole tokens, from 1 to 10,000,000.
- **Limit:** one account may have at most 20 listings open at once.
- **Taking it down:** a fixed listing may be withdrawn at any time, and an auction only until someone bids.
- **When it ends:**
  - An auction with a bid is sold to its highest bidder, paid from escrow. The item waits at the market for the winner to collect.
  - Anything else that runs out did not sell, and the item waits for its seller.
  - A listing that ends is settled by whoever looks at it first, or by the server's sweep, once a minute.
- **Nobody can trade with themselves:** a seller cannot buy or bid on their own listing. Both the service and the database refuse it.

### The fee

The seller pays 5% of the sale price, out of the price.

| A sale at 1,000 tokens | |
|---|---|
| To the seller | 950 |
| Burnt | 25 |
| To the treasury | 25 |

It is worked in the token's least units, so a sale at any whole price splits exactly. Every movement goes through the ledger's one door inside the transaction that moves the item. Each carries an idempotency key, so a retried purchase or bid is told what happened the first time and charged nothing more.

### The burn split stays

The owner kept the split the other sinks already use:
- repair, insurance, binding and dyes burn half and send half to the treasury;
- the crucible burns all of its fee;
- the market's fee is half and half.

This settles the burn-split question decision 0035 left open, and the runway question decision 0042 raised.

### What the market shows

**Nobody is named.** A listing says only:
- whether it is the viewer's own;
- whether the viewer's bid leads;
- whether the viewer bought it.

No account, wallet or name is ever returned. The market is for trading items, not for finding people.

**Every item has a history.** It says where the item came from:
- found on a given floor, with its copy number for a numbered thing;
- made at the crucible from a recipe;
- bought from the quartermaster.

It then lists every time the item was listed, sold, taken down or did not sell, with prices and dates. The history is kept in `item_events`, which is append-only. It records the accounts on each side for audit, but the API never returns them.

**Browsing.** Filters by kind, by fixed price or auction, and by least rarity. Sorts by ending soonest, newest, cheapest and dearest. Words in a name can be searched. A page holds 40 listings.

### The game

**Where it is.** THE NIGHT MARKET is its own section of the main menu, beside the crucible. It has three pages:
- **For sale:** the filters, the listings, and the chosen listing with its history.
- **Sell:** the stash with the rarest first, and a form. The form shows what a sale would pay and what others like the item ask now.
- **Mine:** what waits to be collected, what the player is selling, and what they are bidding on.

**Two clicks to spend.** A purchase or a bid takes two clicks. The first says what it will cost, and any other click disarms it.

**Online only.** A trade is between two players, and only the server can stand between them. Offline, the screen says the market trades only through the vault.

**The game decides nothing.** It never sets a price, a fee or a balance. The sell form checks the terms first, so a seller is told at once what the server would refuse. The server checks every term again.

### Where it lives

- **Server:**
  - `migrations/0012_market.sql`;
  - `src/market/rules.ts`, which holds the fee, the limits and the bid step;
  - `src/market/market.ts`, `views.ts` and `routes.ts`;
  - the sweep in `src/index.ts`.
- **Game:**
  - `src/domain/market/` (`MarketListing`, `MarketFilters`, `MarketSellForm`);
  - `src/autoload/market_api.gd`;
  - `src/scenes/ui/night_market_screen.gd`, `market_sell_page.gd` and `market_painter.gd`;
  - `tools/capture_market.tscn`.

## Consequences

### Tokens move between players, and every sale sinks some
A sale moves tokens from buyer to seller. It burns 2.5% of the price for good and returns 2.5% to the treasury. The market creates no tokens; contracts remain the only faucet.

The simulation does not model trading yet. How much changes hands, and so how much the fee sinks, is unknown until players trade. Adding buyers and sellers to `npm run sim` is the way to find out before mainnet.

### Gold stays out of it
Gold is never listed, bid or paid, and the quartermaster's goods are not resold. Tokens can become gold one way only: an item bought for tokens can be sold to the quartermaster for gold. Gold never becomes tokens, except through what it helps a player find or mend.

### Trade brings its own attacks
Wash trading, shill bidding with a second account, an item's history inflated by sales between friends, and cornering a capped book are priced by the fee, not prevented. Threat model T13 covers them.

### Still the owner's to decide
- **Whether trading needs the entry holding.** The market asks for a session, not the 50,000-token holding. That holding is checked only when a run starts, so an account that may not descend can still buy and sell. Requiring it to trade is one check on the routes.
- **Legal review before mainnet.** Players buying and selling items from each other for a token that may have money value is a secondary market. It raises gambling, securities, money-transmission, consumer-protection, tax and anti-money-laundering questions that differ by jurisdiction. None of this is engineering's to settle.
- **The numbers.** The fee, the limit of 20 listings, the durations, the price bounds and the 5% bid step are constants in `src/market/rules.ts`, chosen as starting points.
- **Prices across items.** Each item shows its own history. No page shows what a kind of item has recently sold for.

### Off chain, like the rest of play
Sales, bids and browsing are server ledger entries, not chain transactions. CLAUDE.md keeps marketplace searches and high-frequency play off chain. Tokens cross the chain only on deposit and withdrawal, which is Phase 10. Settling sales or proving ownership on chain is not built.

### Nothing migrates
The market adds tables, one purse and one item location. Existing items and balances are unchanged, and insurance policies gain a column recording a listing that ended them.
