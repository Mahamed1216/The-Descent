-- Identity: an account, and the devices allowed to act as it.
--
-- There is no email address, no password and no name here. Phase 9's identity
-- is a device that was issued a token, which is enough to own a stash and is
-- the least personal data that can do the job. Phase 10 links a wallet to the
-- same account row; nothing about this table has to change for that.

CREATE TABLE accounts (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    created_at  timestamptz NOT NULL DEFAULT now(),
    -- 'active' or 'suspended'. A suspended account authenticates and then
    -- refuses to do anything, which is easier to reason about than one that
    -- cannot log in at all and has to be told why.
    status      text NOT NULL DEFAULT 'active',
    CONSTRAINT accounts_status_known CHECK (status IN ('active', 'suspended'))
);

-- One row per signed-in device. The refresh token is stored only as a hash, so
-- the table is worthless to anyone who reads it: a leaked dump cannot be used
-- to sign in as anybody.
CREATE TABLE devices (
    id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id          uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    -- SHA-256 of the refresh token, hex. Not a password hash: the token is 256
    -- bits of real entropy, so there is nothing to brute force and a slow KDF
    -- would only make every refresh slower.
    refresh_token_hash  text NOT NULL UNIQUE,
    created_at          timestamptz NOT NULL DEFAULT now(),
    last_seen_at        timestamptz NOT NULL DEFAULT now(),
    expires_at          timestamptz NOT NULL,
    revoked_at          timestamptz,
    -- Free-form, for support and for noticing a token being used from two
    -- places at once. Never trusted for anything.
    user_agent          text
);

CREATE INDEX devices_account_idx ON devices (account_id);
-- Expired and revoked rows are swept by the worker; this is the index it uses.
CREATE INDEX devices_expiry_idx ON devices (expires_at) WHERE revoked_at IS NULL;
