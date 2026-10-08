-- Parties and skulls (decision 0056, milestone 11e of the Phase 11 plan).
--
-- A party is up to three players who go down together. Formed in the menu by inviting a name,
-- it queues as one: its members are seated in the same instance and come in at the same entrance.
-- Parties formed in the dark are the instance server's, for that instance alone.
--
-- A skull marks a player for a number of games:
--   red     a player who killed another unprovoked: for their next three games;
--   purple  a player who killed one of their own party, or one whose party they had just left:
--           for their next ten.
-- A game counts once it ends after five minutes or more in the dungeon, so a skull cannot be shed
-- by going in and straight out again. A new skull sets its count again rather than adding to it,
-- and the game that earned it is not one of those it counts. The service keeps both, from the
-- kills instance servers report; a player's machine never decides one.

ALTER TABLE accounts ADD COLUMN red_skull_games smallint NOT NULL DEFAULT 0
    CHECK (red_skull_games BETWEEN 0 AND 3);
ALTER TABLE accounts ADD COLUMN purple_skull_games smallint NOT NULL DEFAULT 0
    CHECK (purple_skull_games BETWEEN 0 AND 10);
-- The run each was earned in, which does not count it down.
ALTER TABLE accounts ADD COLUMN red_skull_run uuid REFERENCES runs (id);
ALTER TABLE accounts ADD COLUMN purple_skull_run uuid REFERENCES runs (id);

CREATE TABLE parties (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    leader      uuid NOT NULL REFERENCES accounts (id),
    created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE party_members (
    party_id    uuid NOT NULL REFERENCES parties (id) ON DELETE CASCADE,
    account_id  uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    joined_at   timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (party_id, account_id)
);

-- One party an account.
CREATE UNIQUE INDEX party_members_one_party ON party_members (account_id);

CREATE TABLE party_invites (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    party_id      uuid NOT NULL REFERENCES parties (id) ON DELETE CASCADE,
    from_account  uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    to_account    uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    created_at    timestamptz NOT NULL DEFAULT now(),
    expires_at    timestamptz NOT NULL,
    answered_at   timestamptz,
    answer        text CHECK (answer IN ('accepted', 'declined', 'withdrawn')),
    CONSTRAINT party_invites_answered_together CHECK ((answered_at IS NULL) = (answer IS NULL))
);

-- One open invitation from a party to a player at a time.
CREATE UNIQUE INDEX party_invites_one_open ON party_invites (party_id, to_account)
    WHERE answered_at IS NULL;
CREATE INDEX party_invites_to_idx ON party_invites (to_account) WHERE answered_at IS NULL;

GRANT SELECT, INSERT, UPDATE, DELETE ON parties, party_members TO descent_app;
GRANT SELECT, INSERT, UPDATE ON party_invites TO descent_app;
