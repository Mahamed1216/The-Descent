-- Wallets, and the holding that buys entry.
--
-- The owner's rule: a player connects a wallet to play, and must hold at least
-- 5,000 tokens in it. The holding stays in their wallet and is never taken -
-- what they spend in game comes from a separate deposit. See decision 0014.
--
-- Nothing here reads a chain. Phase 10 puts an indexer behind `wallet_holdings`
-- and this schema does not change: a balance observed on chain and a balance
-- written by a test are the same row, which is what lets the entry rule be
-- fully tested now, with no RPC anywhere near the suite.

-- One wallet per account and one account per wallet. Nullable because Phase 9
-- issues device accounts for development and CI; Phase 10 makes the wallet the
-- only way in and this becomes NOT NULL for anything but a developer account.
ALTER TABLE accounts ADD COLUMN wallet_address text UNIQUE;

-- Lower case, 0x-prefixed, 40 hex characters. Checked here rather than only in
-- the service, because one address stored in mixed case is one address that
-- silently fails to match itself.
ALTER TABLE accounts ADD CONSTRAINT accounts_wallet_is_an_address
    CHECK (wallet_address IS NULL OR wallet_address ~ '^0x[0-9a-f]{40}$');

-- What a wallet was last seen to hold.
--
-- A cache of somebody else's truth, which is why it records when it was
-- observed and where the observation came from. A balance nobody has looked at
-- for an hour is not a fact about now, and the entry check says so.
CREATE TABLE wallet_holdings (
    wallet_address  text NOT NULL CHECK (wallet_address ~ '^0x[0-9a-f]{40}$'),
    asset           text NOT NULL REFERENCES assets (code),
    balance         token_amount NOT NULL CHECK (balance >= 0),
    observed_at     timestamptz NOT NULL DEFAULT now(),
    -- 'chain' once the indexer exists; 'recorded' for a value written directly,
    -- which is every value in Phase 9. Kept so a holding that was never
    -- confirmed on chain is distinguishable from one that was.
    source          text NOT NULL CHECK (source IN ('chain', 'recorded')),

    PRIMARY KEY (wallet_address, asset)
);

CREATE INDEX wallet_holdings_staleness_idx ON wallet_holdings (observed_at);

GRANT SELECT, INSERT, UPDATE ON wallet_holdings TO descent_app;
