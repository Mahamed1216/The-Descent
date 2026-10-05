-- 0009: contracts and bounties, the token's only way into play.
--
-- Decision 0037. The board is the same for everyone and is chosen from the date, so it is
-- not stored: only each player's progress against it is. Progress moves only when the server
-- settles a run as extracted, inside the settlement's own transaction, so a run counts once
-- and a death counts for nothing.
--
-- Rewards are paid when the player collects them at the board. Gold goes through
-- gold_entries; the token goes from the treasury through ledger_entries with the reason
-- 'contract', which is what the daily caps are summed from.

CREATE TABLE contract_progress (
    account_id      uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    contract        text NOT NULL,
    -- '2026-10-04' for a daily board, '2026-W40' for a weekly one.
    period          text NOT NULL,
    progress        integer NOT NULL DEFAULT 0 CHECK (progress >= 0),
    target          integer NOT NULL CHECK (target > 0),
    completed_at    timestamptz,
    collected_at    timestamptz,
    updated_at      timestamptz NOT NULL DEFAULT now(),

    PRIMARY KEY (account_id, contract, period),
    CONSTRAINT contract_collected_only_when_complete
        CHECK (collected_at IS NULL OR completed_at IS NOT NULL),
    CONSTRAINT contract_complete_at_target
        CHECK ((completed_at IS NOT NULL) = (progress >= target))
);

-- What a player still has waiting at the board.
CREATE INDEX contract_progress_owed_idx ON contract_progress (account_id)
    WHERE completed_at IS NOT NULL AND collected_at IS NULL;

-- The daily caps are summed over today's contract payouts; this keeps that a range scan.
CREATE INDEX ledger_contract_day_idx ON ledger_entries (created_at)
    WHERE reason = 'contract';

GRANT SELECT, INSERT, UPDATE ON contract_progress TO descent_app;
