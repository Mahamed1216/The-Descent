-- Usernames (decision 0052, milestone 11a of the Phase 11 plan).
--
-- The name other players see: on nameplates, the party's health bars, invites and chat. Chosen
-- after a wallet signs in, and never taken from a client unchecked: the service decides whether
-- a name is allowed (src/accounts/usernames.ts).
--
--   username             3 to 16 letters, digits or underscores, starting with a letter; unique
--                        ignoring case
--   username_changed_at  when it was last chosen, for the limit on changes

ALTER TABLE accounts ADD COLUMN username text;
ALTER TABLE accounts ADD COLUMN username_changed_at timestamptz;
ALTER TABLE accounts ADD CONSTRAINT accounts_username_shape
    CHECK (username IS NULL OR username ~ '^[A-Za-z][A-Za-z0-9_]{2,15}$');
CREATE UNIQUE INDEX accounts_username_lower_idx ON accounts (lower(username))
    WHERE username IS NOT NULL;

-- Every name an account has had, and when it gave each up. A name given up stays held for a
-- while, so nobody can take a name the moment its owner changes it and pass for them.
CREATE TABLE username_history (
    id           bigserial PRIMARY KEY,
    account_id   uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    username     text NOT NULL,
    chosen_at    timestamptz NOT NULL DEFAULT now(),
    released_at  timestamptz
);

CREATE INDEX username_history_lower_idx ON username_history (lower(username), released_at);
CREATE INDEX username_history_account_idx ON username_history (account_id, chosen_at);

GRANT SELECT, INSERT, UPDATE ON username_history TO descent_app;
GRANT USAGE, SELECT ON SEQUENCE username_history_id_seq TO descent_app;
