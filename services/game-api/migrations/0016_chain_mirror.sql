-- The ledger mirrors the chain: the deposit indexer (decision 0048, the Phase 10 plan).
--
-- The vault holds every token the game holds, and the ledger keeps the books inside it. The
-- chain sees only what crosses the vault's edge, and this migration gives the ledger the purses
-- and the records to follow it.
--
-- Four system purses, each opened on first use like the market's escrow:
--   outside       the ledger's picture of every token on chain that is not in the vault. A mint
--                 to a wallet lands here, a deposit leaves it, and a withdrawal (10e) returns to it.
--   outbound      withdrawals reserved and not yet confirmed on chain (10e).
--   burn_pending  what the sinks burnt that the vault has not burnt yet (10f).
--   suspense      tokens that reached the vault from an address no account owns, and anything
--                 else a person must decide about.
--
-- Two invariants follow, which reconciliation (10f) checks at a block the chain cannot change:
--   the vault's balance  = every purse except outside
--   the token's supply   = every purse, outside included

ALTER TABLE purses DROP CONSTRAINT purses_kind_check;
ALTER TABLE purses ADD CONSTRAINT purses_kind_check
    CHECK (kind IN ('player', 'treasury', 'fee', 'escrow',
                    'outside', 'outbound', 'burn_pending', 'suspense'));

-- Every token log the indexer has acted on, once. The primary key is the log itself, so no log
-- is ever acted on twice: not after a restart, not on a rescan, not by a second indexer.
CREATE TABLE chain_events (
    chain_id      integer NOT NULL CHECK (chain_id > 0),
    tx_hash       text NOT NULL CHECK (tx_hash ~ '^0x[0-9a-f]{64}$'),
    log_index     integer NOT NULL CHECK (log_index >= 0),
    block_number  bigint NOT NULL CHECK (block_number >= 0),
    block_hash    text NOT NULL CHECK (block_hash ~ '^0x[0-9a-f]{64}$'),
    -- What the transfer was to the game:
    --   deposit       into the vault from a linked wallet, credited to its account
    --   unattributed  into the vault from an address no account owns, held in suspense
    --   genesis       the treasury minted into the vault, already on the ledger since genesis
    --   mint          minted anywhere else: to a wallet (outside), or more into the vault (suspense)
    --   burn          burnt from outside the vault
    --   release       out of the vault to a wallet: a withdrawal, matched in 10e
    --   vault_burn    burnt from the vault: a settled batch, matched in 10f
    kind          text NOT NULL CHECK (kind IN ('deposit', 'unattributed', 'genesis', 'mint',
                                               'burn', 'release', 'vault_burn')),
    from_address  text NOT NULL CHECK (from_address ~ '^0x[0-9a-f]{40}$'),
    to_address    text NOT NULL CHECK (to_address ~ '^0x[0-9a-f]{40}$'),
    amount        token_amount NOT NULL CHECK (amount > 0),
    -- The account a deposit was credited to.
    account_id    uuid REFERENCES accounts (id) ON DELETE RESTRICT,
    -- The ledger entry it wrote, when it wrote one; a release or a vault burn waits for 10e or
    -- 10f to be matched, and genesis was written long ago.
    ledger_entry  bigint REFERENCES ledger_entries (id),
    observed_at   timestamptz NOT NULL DEFAULT now(),

    PRIMARY KEY (chain_id, tx_hash, log_index),
    CONSTRAINT chain_events_deposit_has_account CHECK ((kind = 'deposit') = (account_id IS NOT NULL))
);

CREATE INDEX chain_events_account_idx ON chain_events (account_id, block_number DESC)
    WHERE account_id IS NOT NULL;
CREATE INDEX chain_events_waiting_idx ON chain_events (kind)
    WHERE kind IN ('unattributed', 'release', 'vault_burn');

-- How far the indexer has read, per chain and contract, and the hash of that block: if the chain
-- ever answers a different hash for it, the indexer stops rather than build on a history that
-- changed under it.
CREATE TABLE chain_cursors (
    chain_id      integer NOT NULL CHECK (chain_id > 0),
    contract      text NOT NULL CHECK (contract ~ '^0x[0-9a-f]{40}$'),
    block_number  bigint NOT NULL CHECK (block_number >= 0),
    block_hash    text NOT NULL CHECK (block_hash ~ '^0x[0-9a-f]{64}$'),
    updated_at    timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (chain_id, contract)
);

GRANT SELECT, INSERT ON chain_events TO descent_app;
GRANT SELECT, INSERT, UPDATE ON chain_cursors TO descent_app;
