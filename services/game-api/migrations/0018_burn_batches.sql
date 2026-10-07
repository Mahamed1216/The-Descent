-- Burns settled on chain (decision 0050, the Phase 10 plan).
--
-- With a vault, what the sinks burn waits in `burn_pending`: the token is in the vault on chain,
-- and the ledger cannot destroy it alone. The signer gathers what is waiting into a batch and
-- burns it from the vault with `settleBurn(batchId, amount)`, which the vault does at most once
-- per batch. The indexer settles the batch when it sees the vault's `BurnSettled` event at a final
-- block: `burn_pending` to nothing, once. Every burn the game makes is then on chain, by batch,
-- for anyone to audit.
--
--   pending   gathered; the signer has not sent it, or gave up a send that could never be mined
--   sent      the settlement is on chain, or on its way; the indexer has not yet seen it final
--   settled   the indexer saw it final: burn_pending burnt, once

CREATE TABLE burn_batches (
    id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    -- What the batch burns: what waited in burn_pending when it was gathered, and no other batch
    -- had claimed, up to the vault's daily total.
    amount           token_amount NOT NULL CHECK (amount > 0),
    status           text NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'sent', 'settled')),
    -- What the signer did, as for a withdrawal: its transaction written down before it was
    -- broadcast, the nonce it spent and the signed bytes to broadcast again.
    tx_hash          text CHECK (tx_hash IS NULL OR tx_hash ~ '^0x[0-9a-f]{64}$'),
    tx_nonce         bigint CHECK (tx_nonce IS NULL OR tx_nonce >= 0),
    raw_tx           text CHECK (raw_tx IS NULL OR raw_tx ~ '^0x[0-9a-f]+$'),
    nonce_spent_block bigint,
    nonce_spent_hash  text CHECK (nonce_spent_hash IS NULL OR nonce_spent_hash ~ '^0x[0-9a-f]{64}$'),
    send_attempts    smallint NOT NULL DEFAULT 0 CHECK (send_attempts >= 0),
    last_error       text,
    last_attempt_at  timestamptz,
    -- What the indexer saw: the BurnSettled event at a final block.
    settle_block     bigint,
    created_at       timestamptz NOT NULL DEFAULT now(),
    sent_at          timestamptz,
    settled_at       timestamptz,

    CONSTRAINT burn_batches_settled CHECK (status <> 'settled' OR settle_block IS NOT NULL)
);

CREATE INDEX burn_batches_open_idx ON burn_batches (status, created_at)
    WHERE status IN ('pending', 'sent');

GRANT SELECT, INSERT, UPDATE ON burn_batches TO descent_app;
