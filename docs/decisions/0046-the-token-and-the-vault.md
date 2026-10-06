# 0046: The token and the vault

Date: 2026-10-06
Status: Accepted. Milestone 10a of the [Phase 10 plan](../PHASE_10_PLAN.md). Built and tested on a local chain only: nothing is deployed to the testnet, and nothing to mainnet, which is not authorised. Every limit is a testnet placeholder.

## Context

The Phase 10 plan needs two contracts:
- **the token:** decision [0013](0013-one-hard-capped-currency-and-a-closed-loop.md)'s one currency;
- **the vault:** holds everything the game holds.

The owner chose the minting model on 6 October 2026:
- a cap of a billion;
- the 100 million treasury minted into the vault;
- a capped mint role kept by the testnet admin.

The token requirements ask for three things:
- a reviewed OpenZeppelin base;
- Foundry tests for access control, supply invariants, transfers, burns, pausing and adversarial cases;
- no unrestricted mint left as an accident.

## Decision

### `DescentToken`

An OpenZeppelin 5.6.1 ERC-20 with three extensions:

| Extension | What it adds |
|---|---|
| `ERC20Capped` | the cap |
| `ERC20Burnable` | anyone may burn what they hold, or what they are allowed |
| `AccessControl` | the roles |

- **The cap is a constant**, `CAP`, a billion with 18 decimals, rather than a constructor argument, so no deployment can get it wrong.
- **Minting:** only `MINTER_ROLE` may mint, and never past the cap. The admin holds the role on testnet.
  - Revoking the role, or renouncing it and the admin role, fixes the supply for good. A test shows it.
- **Name and symbol** are constructor arguments: "Descent Test Token" and `tDESCENT` until the owner names the token.
- **Deliberately missing:** a pause, a freeze or blocklist, and an upgrade path. A power to stop or seize a token everyone holds is one nobody should have to trust. A test calls each of those powers and finds none there.

### `DescentVault`

| Role | Can |
|---|---|
| Admin | grant roles, set limits, unpause, rescue other tokens |
| Operator | `release` and `settleBurn` |
| Guardian | `pause` |

**`release(id, to, amount)`** pays a withdrawal.
- **Paid at most once:** each `id` pays once, ever. The server can therefore resend a release it never heard back about.
- **Refused:**
  - a zero id;
  - a zero amount;
  - a zero recipient, or the vault itself;
  - more than `maxPerRelease`;
  - anything that takes the UTC day's releases past `dailyReleaseCap`.

**`settleBurn(batchId, amount)`** destroys what the sinks burnt.
- **Once per batch:** each batch is settled once.
- **A daily total:** never past `dailyBurnCap` a UTC day.
  - The plan had no burn limit. Without one, a stolen operator key could burn the entire vault, every player's balance, in one call.
  - With it, the worst a thief can do before the guardian pauses is one day's releases and one day's burns.

**Pausing:**
- `pause()` stops releases and burns.
- `unpause()` is the admin's alone, so a guardian that paused by mistake, or was stolen, cannot undo a pause someone needed.
- Deposits still arrive while paused, because a transfer in is the token's business.

**Mistakes:**
- The vault refuses ETH.
- `rescue` returns any other token sent by mistake, but never the game's own.

**Limits:**
- **Days:** the day is a UTC day, kept as buckets. Across midnight two days' worth can move within minutes. A true sliding window would need storage for every release, so the limits are set with this in mind.
- **Sanity:** each limit must be above zero, and one release cannot exceed a day.

**Not upgradeable.** A flaw means a new vault and a move.

### The deployment script

`script/Deploy.s.sol` deploys the token, then the vault, then mints the treasury into the vault through the mint role.
- **No wallet in between:** the treasury never passes through a wallet.
- **Public settings only:** it reads addresses and limits from the environment, nothing more.
- **The signing key** comes from the command line: an encrypted Foundry keystore on testnet, or Anvil's unlocked accounts locally. It never comes from a file in the repository.
- **The output:** it writes `deployments/<chain id>.json`, with the addresses, the roles, the limits and the block for the indexer to start from.
- **It refuses every chain but Anvil (31337) and Robinhood Chain Testnet (46630).** A script that cannot deploy to mainnet is a better guard than a note saying not to.

### The toolchain

| Piece | Version | Why |
|---|---|---|
| Foundry | 1.8.5, in `tools/foundry` (ignored by Git, like Godot) and pinned in CI | the tool the token requirements name |
| Solidity | 0.8.30, pinned rather than detected | every build is the same build |
| EVM target | Shanghai | every Arbitrum chain since 2023 runs it, and the contracts need nothing newer |
| Warnings | fail the build (`deny = "warnings"`) | a contract that compiles with a warning is one nobody read twice |
| OpenZeppelin Contracts | 5.6.1 from npm, pinned by the lockfile's hash | the reviewed base the requirements ask for |
| forge-std | 1.17.0, from its GitHub tag (commit `f3dae6e`) through npm | Foundry's own test library. The npm package of that name belongs to someone else, so it is not used |

**npm rather than git submodules.** The repository already uses npm, and the lockfile pins both dependencies exactly. `npm ci` in `contracts/` is the only setup step.

## Tests

`forge test` runs 54 tests:

| Suite | Tests |
|---|---|
| Deployment | 6 |
| Token | 13, one of them fuzzed over 1,000 runs |
| Vault | 33, two of them fuzzed |
| Invariants | 7 invariants, over 256 runs of 100 random calls each, plus a check that their handler really moves tokens |

**The invariants:**
1. the supply never passes the cap;
2. no withdrawal is paid twice;
3. no batch is burnt twice;
4. no day pays or burns past its total;
5. a paused vault moves nothing;
6. the vault holds what an independent count says;
7. the supply is what was minted less what was burnt.

**Proving the tests bite.** Five deliberate breaks to the vault were each caught by both the unit tests and the invariants:
- an id paid twice;
- releases ignoring the pause;
- no daily release total;
- no daily burn total;
- a batch burnt twice.

Catching the missing release total needed changes to the invariant run: smaller daily totals than the placeholders, shorter time steps, larger releases and fewer pauses. Before them, random runs never reached a day's total.

**Holding the chain to the ledger.** A service test, `test/chain_numbers.test.ts`, reads the token's cap, the script's treasury and the genesis migration, and fails if any of them moves alone. Reconciliation depends on those numbers being the same.

**On Anvil**, the script deployed both contracts. Then:
- 100M was in the vault and nothing anywhere else, with the roles and limits as given;
- a release and a burn worked;
- a repeated release, a release by the admin, a release while paused, and an unpause by the guardian were all refused with their own errors.

## Consequences

- **The operator key is the soft spot, and now it is bounded on chain.** The daily totals are the most a stolen key can move, so they must be set low enough to lose. The owner's placeholders are 100,000 per release, 1,000,000 of releases a day and 1,000,000 of burns a day.
- **Shanghai is assumed, not yet proven, on Robinhood Chain.** 10b exercises every function on the testnet before anything relies on it.
- **Mainnet would need more:** an audit, an admin that is a multisig behind a timelock, and the owner's decision on who, if anyone, keeps the mint role. None of it is authorised.
- **CI** gains a contracts job: format check, build and the full suite on the pinned Foundry.
