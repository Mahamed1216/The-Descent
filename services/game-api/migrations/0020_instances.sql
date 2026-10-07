-- Instances and who is in them (decision 0054, milestone 11c of the Phase 11 plan).
--
-- An instance is one instance server running one floor for up to six parties. The owner chose
-- rolling instances: a player who presses PLAY joins an instance still taking parties (within its
-- first minutes, with fewer than six inside), or a new one starts at once with them in it. Nobody
-- waits for anybody.
--
--   starting  its server is being started; players matched to it wait the moment that takes
--   running   its server is listening
--   ended     its server has stopped, or never started
--
-- A seat is one account in one instance:
--
--   assigned  given a ticket, not yet arrived
--   in        arrived
--   dropped   connection lost; the delver stands where it was for 90 seconds
--   gone      left for good: extracted, died, gave up, or never came
--
-- An account holds at most one seat that is not gone, so PLAY after a dropped connection finds
-- the instance its delver is still standing in.

CREATE TABLE instances (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    floor       integer NOT NULL CHECK (floor >= 1),
    -- The floor's seed. Never sent to a player; only the instance server builds the floor from it.
    seed        bigint NOT NULL,
    -- Where players reach it.
    host        text NOT NULL,
    port        integer NOT NULL CHECK (port BETWEEN 1024 AND 65535),
    -- The instance server's own credential, as SHA-256: what it reports to the service with.
    token_hash  bytea NOT NULL,
    status      text NOT NULL DEFAULT 'starting' CHECK (status IN ('starting', 'running', 'ended')),
    -- Until when it takes new parties.
    open_until  timestamptz NOT NULL,
    parties     integer NOT NULL DEFAULT 0 CHECK (parties >= 0),
    created_at  timestamptz NOT NULL DEFAULT now(),
    ended_at    timestamptz
);

CREATE INDEX instances_open_idx ON instances (status, open_until);

CREATE TABLE instance_seats (
    instance_id  uuid NOT NULL REFERENCES instances (id) ON DELETE CASCADE,
    account_id   uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    -- Which party it came in with: its own account id when it came alone.
    party_key    text NOT NULL,
    state        text NOT NULL DEFAULT 'assigned' CHECK (state IN ('assigned', 'in', 'dropped', 'gone')),
    assigned_at  timestamptz NOT NULL DEFAULT now(),
    updated_at   timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (instance_id, account_id)
);

-- One live seat an account: it is in one instance at a time.
CREATE UNIQUE INDEX instance_seats_live_idx ON instance_seats (account_id) WHERE state <> 'gone';

GRANT SELECT, INSERT, UPDATE ON instances, instance_seats TO descent_app;
