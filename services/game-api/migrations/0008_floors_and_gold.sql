-- 0008: floors are declared, claims belong to a floor, and gold lives on the server.
--
-- Decision 0036. The server never sees the dungeon: the client builds a floor from the
-- layout seed the server issues, then says what is on it (so many of each container, these
-- creatures, so many piles of gold). The server checks that against the most a floor of the
-- biome can hold and keeps it as the floor's manifest. What each source holds is still rolled
-- only by the server, from the run's secret seed, so declaring a floor buys knowledge of
-- nothing.
--
-- Claims were keyed by (run, index) alone, so the first source on the second floor answered
-- with the first floor's items as a "duplicate". They are keyed by floor now.

ALTER TABLE runs ADD COLUMN layout_seed bigint NOT NULL DEFAULT 0;
-- Gold picked up on the run, at risk like the bag: banked through the gate, gone with a death.
ALTER TABLE runs ADD COLUMN gold integer NOT NULL DEFAULT 0 CHECK (gold >= 0);

CREATE TABLE run_floors (
    run_id          uuid NOT NULL REFERENCES runs (id) ON DELETE CASCADE,
    depth           smallint NOT NULL CHECK (depth BETWEEN 1 AND 100),
    biome           text NOT NULL,
    source_count    smallint NOT NULL CHECK (source_count >= 0),
    declared_at     timestamptz NOT NULL DEFAULT now(),

    PRIMARY KEY (run_id, depth)
);

CREATE TABLE run_floor_sources (
    run_id          uuid NOT NULL,
    depth           smallint NOT NULL,
    source_index    smallint NOT NULL CHECK (source_index >= 0),
    kind            text NOT NULL CHECK (kind IN ('container', 'creature', 'gold')),
    -- What a container or a body draws on; a pile of gold draws on the biome's own range.
    loot_table      text,
    creature        text,

    PRIMARY KEY (run_id, depth, source_index),
    FOREIGN KEY (run_id, depth) REFERENCES run_floors (run_id, depth) ON DELETE CASCADE,
    CONSTRAINT sources_say_what_they_draw_on CHECK ((kind = 'gold') = (loot_table IS NULL)),
    CONSTRAINT bodies_say_what_they_were CHECK ((kind = 'creature') = (creature IS NOT NULL))
);

ALTER TABLE run_loot_claims ADD COLUMN depth smallint NOT NULL DEFAULT 1;
-- The gold a claim yielded, so asking again answers with the same amount.
ALTER TABLE run_loot_claims ADD COLUMN gold integer NOT NULL DEFAULT 0 CHECK (gold >= 0);
ALTER TABLE run_loot_claims DROP CONSTRAINT run_loot_claims_pkey;
ALTER TABLE run_loot_claims ADD PRIMARY KEY (run_id, depth, claim_index);

-- A claim must name a source the floor declared, on an active run. Still a trigger: the
-- bound lives on another table, and a database that refuses the claim cannot be talked out
-- of it by a handler with a bug.
CREATE OR REPLACE FUNCTION enforce_manifest_bound() RETURNS trigger AS $$
DECLARE
    run_state text;
BEGIN
    SELECT state INTO run_state FROM runs WHERE id = NEW.run_id;
    IF run_state IS DISTINCT FROM 'active' THEN
        RAISE EXCEPTION 'run % is not active', NEW.run_id USING ERRCODE = 'check_violation';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM run_floor_sources
         WHERE run_id = NEW.run_id AND depth = NEW.depth AND source_index = NEW.claim_index
    ) THEN
        RAISE EXCEPTION 'claim % on floor % names no source the floor declared',
            NEW.claim_index, NEW.depth USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Gold: the game's own soft currency, decision 0019. Never the token, never traded, never
-- converted (decision 0035). A balance and an append-only record of every change to it.
CREATE TABLE gold_wallets (
    account_id      uuid PRIMARY KEY REFERENCES accounts (id) ON DELETE CASCADE,
    gold            bigint NOT NULL DEFAULT 0 CHECK (gold >= 0),
    updated_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE gold_entries (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    account_id      uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    delta           bigint NOT NULL CHECK (delta <> 0),
    -- 'run' (banked through the gate), 'buy', 'sell'.
    reason          text NOT NULL,
    -- Unique where present, which is what makes buying, selling and banking idempotent.
    idempotency_key text UNIQUE,
    detail          jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX gold_entries_account_idx ON gold_entries (account_id, created_at DESC);

-- Sold to the quartermaster: gone from the stash, not erased.
ALTER TABLE items DROP CONSTRAINT items_location_check;
ALTER TABLE items ADD CONSTRAINT items_location_check
    CHECK (location IN ('stash', 'run', 'lost', 'sold'));

GRANT SELECT, INSERT ON run_floors, run_floor_sources TO descent_app;
GRANT SELECT, INSERT, UPDATE ON gold_wallets TO descent_app;
GRANT SELECT, INSERT ON gold_entries TO descent_app;
REVOKE UPDATE, DELETE ON gold_entries FROM descent_app;
