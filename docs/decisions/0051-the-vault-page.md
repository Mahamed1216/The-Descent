# 0051: The vault page

Date: 2026-10-07
Status: Accepted. Milestone 10g of the [Phase 10 plan](../PHASE_10_PLAN.md).
- **Built and tested** against a local server, indexer and signer on Anvil.
- **Waiting on 10b:** the same page against Robinhood Chain Testnet.

## Context

Decisions 0047 to 0050 built everything behind coin crossing the vault's edge:
- sign-in with a wallet;
- deposits credited once final;
- withdrawals signed by the linked wallet and paid by the signer;
- burns settled on chain;
- the books reconciled.

The game still had no way to show any of it. The plan's acceptance for 10g: a player signs in, deposits, sees the credit, withdraws and sees it arrive, with an explorer link at every step, and the captures are reviewed.

The page has to keep the rules every earlier decision kept:
- the game holds no wallet, no key and no signing library;
- it never decides a balance;
- it never sends tokens itself.

## Decision

### VAULT in the main menu

The menu gains a ninth entry, VAULT, after WALLET. The list moves up 28 pixels so its last entry clears the hint beneath it. The panel opens over the menu, like the wallet's, and the menu hands it the keys while it is open.

### What it shows

Everything comes from the server, read when the panel opens and again after each withdrawal:

| | From |
|---|---|
| The coin in the game | `GET /v1/economy/balance` |
| The linked wallet, and what it holds on chain | `GET /v1/account` and the balance's entry reading |
| The vault's address, in full, with COPY and SEE THE VAULT ON CHAIN | `GET /v1/chain` |
| The last five deposits and the last five withdrawals; a click on one opens it on chain | `GET /v1/wallet/deposits` and `GET /v1/wallet/withdrawals` |

**Under them, the warnings.** The plan asked for three, and the page works the numbers out:
- deposit only from the linked wallet, because tokens from any other address wait for a person;
- keep the entry's 50,000 in the wallet. It says how much may be deposited and still leave enough to go down, or that coin in the game does not count when the wallet holds less;
- deposits and withdrawals count once final, about a quarter of an hour.

**A deposit is made in the player's own wallet**, by sending to the address shown. The game only shows it arrive. No browser page is needed to deposit: a deposit is a plain token transfer, and the indexer credits it from the chain (decision 0048).

### A withdrawal, in two clicks

| Step | The player sees | Buttons |
|---|---|---|
| Choosing | the amount typed, large, and the most allowed now: what the account holds, within one withdrawal's limit and what is left of today's | WITHDRAW *n*, THE MOST I MAY, CANCEL |
| Confirming | the amount, and the whole linked wallet to check it against | YES, WITHDRAW, NO |
| Signing | the code, large; the browser opens at `/withdraw?code=` | OPEN THE PAGE AGAIN, STOP WATCHING |
| Following | what the server says: a person looks first, on its way, sent | SEE IT ON CHAIN, once sent; BACK TO THE VAULT |
| Arrived, or ended | arrived, turned down with the coin back, or never signed | SEE IT ON CHAIN; BACK TO THE VAULT |

**Checked before anything is asked.** An amount the account cannot withdraw is refused on the first click, with the reason. The server checks everything again (decision 0049).

**One key per withdrawal.** The second click carries a key made on the first, so asking again after a lost answer finds the same withdrawal rather than a second.

**When it cannot begin, it says why.** The page names the reason and asks nothing of the server:
- offline;
- no wallet linked;
- a newly linked wallet still on hold, until when;
- no vault on this server;
- withdrawals paused;
- nothing left today.

**Following.** The game asks after the withdrawal every three seconds while the page is open, and reads the vault again when it arrives.

### The code

- **`VaultBook`** (`src/domain/account/vault_book.gd`): what the page shows, as the server says it.
- **`VaultFlow`** (`vault_flow.gd`): one withdrawal.
- **`VaultMoney`** (`vault_money.gd`): amounts and times as a player reads them.
- **`VaultPanel`** (`src/scenes/ui/vault_panel.gd`): draws all three, in the painted font.

**Testable without a server.** As in the wallet's code (decision 0047), the steps that reach the server await `GameApi`. What each answer means lives in `take_` methods, which tests drive with answers of their own.

**Amounts stay strings.** The server sends every amount as a decimal string of base units. 50,000 tokens with 18 decimals is past what a 64-bit integer holds, so the game never turns one into a number. It cuts off the decimals and reads the whole tokens, which always fit, since the supply is capped at a billion.

## Tests

| Suite | What it covers |
|---|---|
| `vault_money_test.gd` (5) | Whole tokens from base units, grouped thousands, two decimals at most, times, and anything that is not digits reading as nothing |
| `vault_book_test.gd` (6) | The server's word taken as it is; an answer that is not an answer changes nothing; the most allowed held to today's limit; how much may be deposited and keep the entry; every reason a withdrawal cannot begin; every answer drawn |
| `vault_flow_test.gd` (8) | Typing an amount; the most allowed in one click; amounts past each limit refused before anything is asked; two clicks and one key; asking, signing and every status to arrival; refusals and endings said in words |
| `vault_panel_test.gd` (8) | The menu opens it and Escape closes it; offline it only explains; online it shows the vault, its lists and its warnings; typing and confirming through the menu's keys; Escape backing out of a withdrawal, not the vault; each step's buttons; every button's words, the lists, the address and the warnings fit the plate |

**The captures** are taken with `tools/capture_menu.tscn`, windowed, and were reviewed: offline, the vault, choosing, confirming, signing, sent and arrived (`13_vault_offline` to `19_vault_arrived`).

The first review found two faults:
- the vault showed nothing, because an answer taken did not redraw the panel. Each `take_` method now says so, with a test;
- the wallet panel was still open behind it in the capture.

**Live, on this machine:** `tools/vault_smoke.tscn` ran the game's own vault code, headless, against the API, the indexer and the signer on Anvil:
1. The wallet signed in through the game's sign-in.
2. The game read the vault and saw a 20,000 deposit credited once final, with its link on chain.
3. It withdrew 500 in two clicks. The wallet signed it, and a person approved it on the desk, the account being new.
4. The game followed it through review, sent and arrived, each with the transaction's link, and read the balance again: 19,500.
5. The books agreed with the chain throughout.

## Consequences

- **A deposit needs the player's own wallet app.** The game shows the address and warns, but cannot send tokens. That is the point of holding no key.
- **"About a quarter of an hour"** is the testnet's finality as measured (decision 0048). On a local chain it is two blocks.
- **The page reads what it is given.** If the server is wrong, the page is wrong. Reconciliation (decision 0050) is what watches the server.
- **Explorer links** need `CHAIN_EXPLORER_URL` on the server. Without it, the page shows no links rather than broken ones.
- **The testnet run** waits for 10b.
