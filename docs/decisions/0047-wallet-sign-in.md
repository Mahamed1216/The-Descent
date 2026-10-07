# 0047: Wallet sign-in

Date: 2026-10-07
Status: Accepted. Milestone 10c of the [Phase 10 plan](../PHASE_10_PLAN.md).
- **Built and tested** against a local server and a local Anvil chain.
- **Waiting on 10b:** the same flow against Robinhood Chain Testnet.

## Context

The owner chose browser wallets first, with WalletConnect later. The plan set four requirements:
- the game holds no wallet, key or signing library;
- a wallet proves itself with a Sign-In with Ethereum signature;
- a smart-contract wallet must work, on a chain that features ERC-4337 accounts;
- on testnet, an account without a wallet cannot start a run.

## Decision

### The flow

The flow is the device grant of RFC 8628, approved by an EIP-4361 signature.

1. **The game asks for a sign-in.** It calls `POST /v1/auth/wallet/start`, or `/link` when signed in and linking. It is given:
   - a device code, 32 random bytes, which it keeps to itself;
   - a short code, `ABCD-EFGH`, in twenty consonants;
   - the page's address.
2. **The game opens the browser** at `/connect?code=…`, and shows the short code large.
3. **The page finds the wallet.** It discovers browser wallets through EIP-6963, falling back to `window.ethereum`. It asks the server for the message the chosen wallet is to sign (`/challenge`).
4. **The server writes the whole message.** It names:
   - this server's own origin and chain;
   - the short code, as the request id;
   - a single-use nonce;
   - an expiry five minutes away.

   The page shows the message, then has the wallet sign it (`personal_sign`) and hands the signature back (`/verify`).
5. **The game sees which wallet signed.** It asks every three seconds (`/poll`), and the server tells it to slow down if it asks faster.
6. **The game asks its player to confirm.** It shows the wallet that signed, both short and in full.
7. **Only a yes finishes it** (`/finish`). Finishing does one of three things:
   - it links the wallet to the account that asked;
   - it signs the wallet in to the account it already has;
   - for a new wallet, it creates an account.
8. **A no ends the sign-in** (`/cancel`).

### Why the game confirms, with the whole address

The short code is the one thing the page and the game share.
- **The risk:** anyone holding a live code could approve it with their own wallet. In a link, that would put a stranger's wallet on someone's account, and later let that wallet withdraw the account's tokens.
- **The answer:** confirming in the game, which only its player sees, closes this.
- **Why the whole address:** the short form, the first six characters and the last four, is few enough that someone could generate a wallet matching it. The game shows the whole address too, and asks the player to check it against their wallet.

### What the server checks, and in what order

Each refusal has its own name, and the game and the page each have words for it.

1. **The sign-in:** it must exist, be live (ten minutes from start), and not be refused or finished.
2. **The message:**
   - not past its own five minutes (`expired`);
   - for this domain (`wrong_domain`) and this chain (`wrong_chain`);
   - carrying the nonce last issued (`wrong_nonce`), so a replayed signature fails;
   - issued to this wallet (`wrong_address`);
   - character for character the message issued (`not_the_message`).
3. **The signature** (`bad_signature`):
   - an ordinary wallet's is checked against its key;
   - with a chain connected, a smart-contract wallet's is checked by asking the wallet itself, through ERC-1271, or ERC-6492 before the wallet is deployed;
   - with no chain, a smart-contract wallet is refused rather than guessed at.
4. **Six tries:** messages issued and signatures refused count together. After six, the sign-in is refused for good.
5. **At finish:**
   - a linking account must have no wallet yet (`account_has_wallet`);
   - the wallet must not belong to another account (`wallet_taken`);
   - the account must be active (`account_suspended`).

### What is kept

`wallet_sign_ins` (migration 0015) keeps:
- a SHA-256 of the device code, never the code itself;
- the short code, the wallet, the issued message and its nonce;
- the number of tries and the timestamps.

Rows are swept after a day. A finished sign-in issues an ordinary device and session, the same machinery as device sign-in.

### The page

`services/game-api/public/connect/` holds three files: plain HTML, a script and a stylesheet. No library, nothing loaded from elsewhere.
- **Headers:**
  - a content security policy that lets it run only its own script and talk only to this server;
  - framing refused;
  - no referrer;
  - no caching.
- **Untrusted wallet data:** wallet names are written as text, and icons are drawn only from `data:image/` addresses.
- **Who it is for:** it warns that anyone sending a code to sign for is trying to take the account.

### Holdings and the entry rule

- **At sign-in:** finishing reads the wallet's token balance at the `safe` block, when a chain and the token are configured, and records it with `source: 'chain'`.
- **At run start:** a run reads the holding again if the last reading is within a minute of going stale. Without that, a testnet player would be turned away ten minutes after signing in, until the indexer (10d) keeps holdings fresh.
- **Who may play:** `allowAccountsWithoutWallet` now comes from the environment, true locally and in tests and false on testnet. The run start and the balance read use it.

### Settings

| Setting | Locally | On testnet |
|---|---|---|
| `PUBLIC_ORIGIN` | this server's own address | required, and https |
| `CHAIN_ID` | 31337 (Anvil) | must be 46630 |
| `CHAIN_RPC_URL` | optional | required |
| `TOKEN_CONTRACT_ADDRESS` | optional until 10b | set after 10b |

Chain 4663, mainnet, is refused whatever the environment.

### The game

- **The flow:** `WalletSignIn` holds the device code and the steps. Every answer's meaning is in methods that tests drive with answers of their own.
- **The panel:** `WalletPanel` is the menu's new WALLET entry.
  - Offline, it explains that wallets need the server.
  - Signed in on a device account with no wallet, it offers to link one or to sign in with one instead.
  - Then it shows the code, the wallet that signed, and the result.
- **The session:** `Online.adopt_session` takes a wallet sign-in's session as the game's, the same way a device's.
- **Tests and tools keep their own session file.** A smoke test that signs a wallet in would otherwise have signed the player's own game in as that wallet's account. `res://tools/` and test runs now keep `user://test_saves/session.cfg`.

## Tests

| Suite | What it covers |
|---|---|
| `test/wallet.test.ts` (25) | Every path above with ordinary wallet keys made fresh for each test: new and known wallets, linking and its refusals, confirmation, one session per sign-in, cancel, slow down, expiry, the device code never stored, the page's headers, and testnet turning away an account with no wallet |
| `npm run test:chain` (8, needs Anvil with one-slot epochs and the contracts built) | A smart-contract wallet (`OwnedSmartWallet`, a minimal ERC-1271 wallet) signing in through the real endpoints, accepted when its owner signs and refused otherwise; holdings counted only once their block is safe; a holding recorded at sign-in and judged at run start; a stale holding read again |
| Game (9 + 8) | The flow's steps and words; the panel's buttons at every step, that every label fits, and that the whole address fits |

**Breaking the code on purpose.** Four deliberate breaks to the sign-in were tried: accepting a changed message, skipping the signature check, finishing without a signature, and skipping the nonce check.
- **Caught:** three were caught at once.
- **Missed:** finishing a sign-in whose message had been issued but never signed. That would have let anyone claim any wallet's account. A test now covers it, and it fails with the break.
- **The re-read:** removing the stale-holding re-read fails the chain suite.

**Live, on this machine**:
- **The game smoke:** `tools/wallet_smoke.tscn` linked a wallet to its device account, then signed a fresh wallet in and played as its account. `npm run dev:wallet-sign` played the page's part.
- **The page in a real browser:** the page announced a stand-in wallet through EIP-6963, which passed signing to Anvil's unlocked account. The page signed, and the game's half collected a session for that wallet's account. A second finish was refused.

## Consequences

- **Phone wallets:** Robinhood Wallet and other phone wallets cannot sign in yet. They need WalletConnect, which the owner deferred.
- **Device codes are a known phishing route.** Someone can send a player their own code and ask them to sign it. In a plain sign-in that only signs the victim into the sender's account. The page's warning and the game's confirmation answer the link case.
- **Finishing twice is refused.** If a finish succeeds but its answer is lost, the game must start again. The server keeps no tokens to hand out twice.
- **Testnet:** the server must be served over https, at the origin `PUBLIC_ORIGIN` names. Until there is a host, a local server against the real testnet works, because browser wallets accept `http://127.0.0.1`.
- **Found in passing, and offered as separate tasks:**
  - the server's Docker image builds but would not boot, because the game content is not in it. The wallet page is now copied in;
  - `npm audit` flags the test tools: vitest, vite, esbuild, tinypool.
