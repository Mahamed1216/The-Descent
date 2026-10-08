-- Runs in instances, decided by the instance server (decision 0055, milestone 11d of the Phase 11
-- plan).
--
-- Until now a run online was simulated by the player's own machine, which told the service what
-- its floor held, what it opened and how the run ended. In an instance the game's rules run on
-- the instance server, under a credential of its own, and the service takes its word instead: the
-- floor as it was built, the sources a player opened, what they picked up and how their run
-- ended. The player's machine declares nothing. That is what closes T5 and T5a.
--
-- What each source holds is still rolled here, never by the instance server, from a secret of the
-- instance's own: the instance server can open each source once and mint nothing.
--
-- Loot lies on the floor until somebody picks it up, as it does offline, and a death leaves what
-- was carried lying where it fell for anyone to take. So an item can now be on a floor:
--
--   floor   lying in an instance, owned by whoever last held it or opened what it came out of,
--           until somebody picks it up, or the instance ends and it is lost
--
-- An insured item that fell with its owner and that nobody took is sent home when the instance
-- ends; one that somebody took is theirs, and the policy records that another looted it.

-- Which instance a run is in, when it is one.
ALTER TABLE runs ADD COLUMN instance_id uuid REFERENCES instances (id);
CREATE INDEX runs_instance_idx ON runs (instance_id) WHERE instance_id IS NOT NULL;

-- A run that never began: its instance never started, or its player never came in before their
-- ticket ran out. Everything it carried goes home, as if it had never been packed. Without this,
-- the only way to close such a run was to abandon it, and abandoning takes what was carried.
ALTER TABLE runs DROP CONSTRAINT runs_state_check;
ALTER TABLE runs ADD CONSTRAINT runs_state_check
    CHECK (state IN ('active', 'extracted', 'died', 'abandoned', 'cancelled'));

-- When a seat's player first came in, which is what tells a run that began from one that did not.
ALTER TABLE instance_seats ADD COLUMN joined_at timestamptz;

-- The instance's own loot seed: what its sources hold is rolled from it. Never sent anywhere, the
-- instance server included, which builds its floor from `seed` and knows nothing of this.
ALTER TABLE instances ADD COLUMN loot_seed bigint;
UPDATE instances SET loot_seed = (floor(random() * 9.0e18) - 4.5e18)::bigint WHERE loot_seed IS NULL;
ALTER TABLE instances ALTER COLUMN loot_seed SET NOT NULL;

ALTER TABLE items DROP CONSTRAINT items_location_check;
ALTER TABLE items ADD CONSTRAINT items_location_check
    CHECK (location IN ('stash', 'run', 'lost', 'sold', 'consumed', 'market', 'body', 'floor'));
-- The instance an item lies in, while it lies in one.
ALTER TABLE items ADD COLUMN dropped_in uuid REFERENCES instances (id);
-- The run it fell from, when it fell with a death: which policy, if any, covered it.
ALTER TABLE items ADD COLUMN dropped_from_run uuid REFERENCES runs (id);
ALTER TABLE items ADD CONSTRAINT items_on_a_floor_say_which
    CHECK ((location = 'floor') = (dropped_in IS NOT NULL));
CREATE INDEX items_dropped_idx ON items (dropped_in) WHERE dropped_in IS NOT NULL;

-- Each floor of an instance, as its instance server built it, and the sources on it.
CREATE TABLE instance_floors (
    instance_id   uuid NOT NULL REFERENCES instances (id) ON DELETE CASCADE,
    depth         smallint NOT NULL CHECK (depth BETWEEN 1 AND 100),
    biome         text NOT NULL,
    source_count  smallint NOT NULL CHECK (source_count >= 0),
    declared_at   timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (instance_id, depth)
);

CREATE TABLE instance_floor_sources (
    instance_id   uuid NOT NULL,
    depth         smallint NOT NULL,
    source_index  smallint NOT NULL CHECK (source_index >= 0),
    kind          text NOT NULL CHECK (kind IN ('container', 'creature', 'gold')),
    loot_table    text,
    creature      text,
    PRIMARY KEY (instance_id, depth, source_index),
    FOREIGN KEY (instance_id, depth) REFERENCES instance_floors (instance_id, depth) ON DELETE CASCADE,
    CONSTRAINT instance_sources_say_what_they_draw_on CHECK ((kind = 'gold') = (loot_table IS NULL)),
    CONSTRAINT instance_bodies_say_what_they_were CHECK ((kind = 'creature') = (creature IS NOT NULL))
);

-- Who opened each source: first come. Opening it again answers with what it gave the first time.
CREATE TABLE instance_claims (
    instance_id   uuid NOT NULL,
    depth         smallint NOT NULL,
    source_index  smallint NOT NULL,
    account_id    uuid NOT NULL REFERENCES accounts (id),
    run_id        uuid NOT NULL REFERENCES runs (id),
    gold          integer NOT NULL DEFAULT 0 CHECK (gold >= 0),
    reagents      jsonb NOT NULL DEFAULT '{}'::jsonb,
    claimed_at    timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (instance_id, depth, source_index),
    FOREIGN KEY (instance_id, depth, source_index)
        REFERENCES instance_floor_sources (instance_id, depth, source_index) ON DELETE CASCADE
);

-- Gold a source tipped onto the floor, until somebody picks it up: once.
CREATE TABLE instance_gold (
    instance_id   uuid NOT NULL REFERENCES instances (id) ON DELETE CASCADE,
    pile          text NOT NULL,
    amount        integer NOT NULL CHECK (amount > 0),
    picked_by     uuid REFERENCES accounts (id),
    picked_at     timestamptz,
    PRIMARY KEY (instance_id, pile),
    CONSTRAINT instance_gold_picked_together CHECK ((picked_by IS NULL) = (picked_at IS NULL))
);

-- Every death in an instance, and who or what caused it. A player's death is always attributed:
-- to the player who struck the last blow, to a creature, to a trap, or to nothing for one who
-- walked away. Skulls (milestone 11e) are counted from these.
CREATE TABLE instance_kills (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    instance_id   uuid NOT NULL REFERENCES instances (id) ON DELETE CASCADE,
    victim        uuid NOT NULL REFERENCES accounts (id),
    victim_run    uuid NOT NULL REFERENCES runs (id),
    outcome       text NOT NULL CHECK (outcome IN ('died', 'abandoned')),
    killer        uuid REFERENCES accounts (id),
    creature      text,
    cause         text NOT NULL CHECK (cause IN ('player', 'creature', 'trap', 'abandoned', 'other')),
    -- A player killed without having been struck by their victim first, nor the victim skulled.
    unprovoked    boolean NOT NULL DEFAULT false,
    -- A player killed by a member of their own party, or by one who had just left it.
    betrayal      boolean NOT NULL DEFAULT false,
    depth         smallint NOT NULL DEFAULT 1,
    created_at    timestamptz NOT NULL DEFAULT now(),
    -- One death a run.
    CONSTRAINT instance_kills_one_a_run UNIQUE (victim_run),
    CONSTRAINT instance_kills_say_who CHECK (
        (cause = 'player') = (killer IS NOT NULL)
        AND (cause = 'creature') = (creature IS NOT NULL)
    )
);

CREATE INDEX instance_kills_killer_idx ON instance_kills (killer, created_at DESC) WHERE killer IS NOT NULL;
CREATE INDEX instance_kills_victim_idx ON instance_kills (victim, created_at DESC);

GRANT SELECT, INSERT ON instance_floors, instance_floor_sources, instance_claims, instance_kills
    TO descent_app;
GRANT SELECT, INSERT, UPDATE ON instance_gold TO descent_app;
GRANT USAGE, SELECT ON SEQUENCE instance_kills_id_seq TO descent_app;
