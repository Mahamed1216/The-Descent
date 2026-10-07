-- Withdrawals: coin leaving the game for the player's own wallet (decision 0049, the Phase 10 plan).
--
-- A withdrawal goes only to the account's linked wallet, and only once that wallet has signed it
-- (EIP-712, on the browser page). Signing reserves the coin: the player's purse moves to
-- `outbound`. The signer, the one process with the vault's operator key, then releases it from the
-- vault, and the indexer finishes it when it sees the vault's `Released` event at a final block.
--
--   awaiting_signature  asked for; nothing reserved; forgotten after ten minutes (expired)
--   review              signed and reserved; a person must approve it first
--   approved            signed and reserved; the signer will release it
--   sent                the release is on chain; the indexer has not yet seen it final
--   finished            the indexer saw it final: outbound moved to outside, once
--   cancelled           never released, and the reservation returned
--   expired             never signed

-- When a wallet was linked to an account it did not come with. Withdrawals wait 72 hours after
-- it, so a stolen session cannot link a thief's wallet and empty the account at once. An account a
-- wallet signed in to create came with its wallet, and this stays empty.
ALTER TABLE accounts ADD COLUMN wallet_linked_at timestamptz;

CREATE TABLE withdrawals (
    id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id       uuid NOT NULL REFERENCES accounts (id) ON DELETE RESTRICT,
    -- The linked wallet when it was asked for, which is the only place it can go.
    wallet           text NOT NULL CHECK (wallet ~ '^0x[0-9a-f]{40}$'),
    amount           token_amount NOT NULL CHECK (amount > 0),
    status           text NOT NULL DEFAULT 'awaiting_signature'
        CHECK (status IN ('awaiting_signature', 'review', 'approved', 'sent', 'finished',
                          'cancelled', 'expired')),
    -- The game's key, so a retried request finds the withdrawal it already made.
    idempotency_key  text NOT NULL,
    -- What the player reads off the game and checks on the page.
    user_code        text NOT NULL UNIQUE CHECK (user_code ~ '^[A-Z]{4}-[A-Z]{4}$'),
    -- The typed data's nonce and expiry: one signature, for this withdrawal, for ten minutes.
    nonce            text NOT NULL UNIQUE CHECK (nonce ~ '^0x[0-9a-f]{64}$'),
    expires_at       timestamptz NOT NULL,
    signature        text,
    -- Why a person must look first: large, a new account, or one tied to another that withdrew.
    review_reason    text,
    -- What the signer did: its transaction, written down before it is broadcast, with the
    -- operator's nonce it used and the signed bytes to broadcast again; its tries and its last
    -- refusal. A transaction is given up on only once its nonce is final and the vault says the
    -- withdrawal was not paid, so nothing is ever cancelled that could still be paid.
    tx_hash          text CHECK (tx_hash IS NULL OR tx_hash ~ '^0x[0-9a-f]{64}$'),
    tx_nonce         bigint CHECK (tx_nonce IS NULL OR tx_nonce >= 0),
    raw_tx           text CHECK (raw_tx IS NULL OR raw_tx ~ '^0x[0-9a-f]+$'),
    -- A block by which the transaction's nonce was spent without it, and that block's hash: once
    -- the block is final, on the same chain, the transaction can never be mined.
    nonce_spent_block bigint,
    nonce_spent_hash  text CHECK (nonce_spent_hash IS NULL OR nonce_spent_hash ~ '^0x[0-9a-f]{64}$'),
    send_attempts    smallint NOT NULL DEFAULT 0 CHECK (send_attempts >= 0),
    last_error       text,
    last_attempt_at  timestamptz,
    -- What the indexer saw: the Released event at a final block.
    release_block    bigint,
    created_at       timestamptz NOT NULL DEFAULT now(),
    signed_at        timestamptz,
    sent_at          timestamptz,
    finished_at      timestamptz,
    cancelled_at     timestamptz,

    UNIQUE (account_id, idempotency_key),
    -- Nothing is reserved, sent or returned without the wallet's signature.
    CONSTRAINT withdrawals_signed CHECK (status IN ('awaiting_signature', 'expired')
                                         OR signature IS NOT NULL),
    CONSTRAINT withdrawals_finished CHECK (status <> 'finished' OR release_block IS NOT NULL)
);

CREATE INDEX withdrawals_account_idx ON withdrawals (account_id, created_at DESC);
CREATE INDEX withdrawals_signer_idx ON withdrawals (status, signed_at)
    WHERE status IN ('approved', 'sent');
CREATE INDEX withdrawals_day_idx ON withdrawals (signed_at)
    WHERE status IN ('review', 'approved', 'sent', 'finished');

-- What the chain told the indexer about the vault's own events: a release matched to its
-- withdrawal, a release nobody asked for, a settled burn batch (10f), and a burn nobody asked for.
ALTER TABLE chain_events DROP CONSTRAINT chain_events_kind_check;
ALTER TABLE chain_events ADD CONSTRAINT chain_events_kind_check
    CHECK (kind IN ('deposit', 'unattributed', 'genesis', 'mint', 'burn', 'release', 'vault_burn',
                    'withdrawal', 'unknown_release', 'burn_settled', 'unknown_burn'));

-- Switches a person sets and clears: reconciliation (10f) pauses withdrawals on any difference
-- between the ledger and the chain, and only a person resumes them.
CREATE TABLE service_flags (
    name    text PRIMARY KEY CHECK (name IN ('withdrawals_paused')),
    reason  text NOT NULL,
    set_at  timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT, INSERT, UPDATE ON withdrawals TO descent_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON service_flags TO descent_app;
