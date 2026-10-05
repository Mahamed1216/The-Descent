# 0038: The owner's numbers: entry, contract caps, and crafting in tokens

Date: 2026-10-05
Status: Accepted by the owner in chat.

## Context

E2 ([0037](0037-contracts-and-bounties.md)) left the contract caps unset, and asked the owner for them. In reply the owner set three numbers and one rule:

> "in order to play the game, a player needs to hold 50k tokens, and they can earn a max of 9999 tokens per day from contracts and bounties. No cap on gold, but will need to make the missions difficult enough where its not a super easy farm. Leave the contracts unfunded for now."

The owner also set the cost of crafting, when starting E3:

> "to craft, tokens will be used and burnt"

## Decision

### Entry: hold 50,000 tokens

The entry holding rises from 5,000 ([0014](0014-a-wallet-holding-buys-entry-and-two-re-rolls-an-item.md)) to 50,000 tokens (`ENTRY_MINIMUM_TOKENS`). Everything else in 0014 is unchanged:

- It is a holding, never a payment.
- It is checked when a session is issued.

### Contracts: at most 9,999 tokens per account per day, and unfunded for now

- **Per account:** the per-account daily cap is 9,999 tokens. It is the default for `CONTRACT_TOKEN_CAP_PER_ACCOUNT`.
- **Total:** the owner has not chosen a cap for every account together, and chose to leave contracts unfunded. So `CONTRACT_TOKEN_CAP_TOTAL` has no default, and while it is unset no contract pays the token, in any environment.
  - This replaces E2's local placeholder.
  - Hard contracts can still be finished, and are collectable within their grace days once a total is set.
- **Gold:** gold contracts have no cap.

### Missions hard enough not to farm

Two conditions can be added to any contract goal:

- `single_run`: the whole count must be met in one descent, and progress shows the best run so far.
- `min_depth`: only runs that reached at least that floor count.

The contract pool was retuned around them. Routine contracts now ask for:

- fifteen skeletons in one descent;
- twenty-five containers on the third floor or deeper;
- three extractions from the third floor or deeper.

Hard bounties ask for two of a biome's rarest creature in one descent, or the twelfth and twentieth floors.

Token rewards were raised to sit sensibly under the per-account cap, since 10 to 75 tokens meant nothing beside a 50,000 holding:

| Bounty | Tokens each |
|---|---|
| Daily hard | 250 to 400 |
| Weekly hard | 1,200 to 2,500 |

The most a player can draw from the board in one day is well under 9,999. Every reward is still a placeholder for E5.

### Crafting costs tokens, and burns them

This replaces 0035's line that gold pays for crafting. Crafting is now a token sink.

- **What it costs:** the fee is set by what goes into the crucible.
- **Where it goes:** the whole fee is burnt, as the owner said, rather than split with the treasury like the other sinks (half and half today). The share is one number in the crafting rules, if the owner later wants part of it to refill the treasury.

Decision 0039 sets out the crafting mechanics.

## Consequences

- **Raising the barrier to play:** 50,000 tokens to play is ten times the old barrier. This is a holding requirement with the same securities and gambling questions as before, now larger (threat model T7). It needs legal review before mainnet.
- **Earning back the holding:** at 9,999 tokens a day, a player could earn back the holding in about a week from contracts alone, if they were funded and paid that much. The rewards on the board today pay far less. E5 must model the treasury's daily drain before the total cap is chosen.
- **Pricing:** crafting fees in tokens are economic parameters like every other price, set by E5 and the owner's approval before mainnet.
