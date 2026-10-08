-- The closed beta's door (milestone B3, decision 0064): invite codes, the terms a player accepted,
-- and suspensions that end.
--
-- An invite code is stored only as its SHA-256, like a refresh token: a leaked table lets nobody
-- in. Each code may be used a set number of times, until it expires. Which account used which code
-- is kept, so a code passed round can be found and withdrawn.

CREATE TABLE beta_invites (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    code_hash   text NOT NULL UNIQUE,
    uses_left   integer NOT NULL,
    expires_at  timestamptz,
    note        text,
    created_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT beta_invites_uses_sane CHECK (uses_left >= 0 AND uses_left <= 10000),
    CONSTRAINT beta_invites_note_size CHECK (char_length(note) <= 200)
);

CREATE TABLE beta_redemptions (
    invite_id    uuid NOT NULL REFERENCES beta_invites (id) ON DELETE CASCADE,
    account_id   uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    redeemed_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (invite_id, account_id)
);

ALTER TABLE accounts
    -- When the account came in with an invite; null until then, which a closed beta refuses.
    ADD COLUMN invited_at         timestamptz,
    -- The terms the player accepted, by version, and when; and that they said they were old enough.
    ADD COLUMN terms_version      text,
    ADD COLUMN terms_accepted_at  timestamptz,
    -- A suspension may end: null is until it is lifted by hand.
    ADD COLUMN suspended_until    timestamptz,
    ADD COLUMN suspension_reason  text,
    ADD CONSTRAINT accounts_terms_version_size CHECK (char_length(terms_version) <= 40),
    ADD CONSTRAINT accounts_suspension_reason_size CHECK (char_length(suspension_reason) <= 200);

GRANT SELECT, INSERT, UPDATE, DELETE ON beta_invites TO descent_app;
GRANT SELECT, INSERT ON beta_redemptions TO descent_app;
