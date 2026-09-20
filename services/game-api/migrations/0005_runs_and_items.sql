-- What a player owns, and what a run produced.
--
-- The other half of the acceptance criterion: "the client cannot manufacture
-- loot". It cannot, because an item only exists as a row here, rows are only
-- written by the server, and the server writes one only in answer to a claim
-- against a run it issued.

-- A descent.
--
-- The seed, the depth and the id are all the server's. Every one of them was a
-- client value before this: the seed came off the wall clock, which made
-- seed-shopping for a floor-one Legendary trivial; the depth was incremented by
-- the client and is the single highest-value integer to inflate, because it
-- raises both loot quality and what the floor yields; and the run id was the
-- only thing standing between a settlement and being applied twice.
CREATE TABLE runs (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id      uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    -- Key into floors.json. Snapshotted rather than looked up later, so a
    -- content change cannot reshape a run that is already underway.
    biome           text NOT NULL,
    seed            bigint NOT NULL,
    depth           smallint NOT NULL DEFAULT 1 CHECK (depth BETWEEN 1 AND 100),
    state           text NOT NULL DEFAULT 'active'
                    CHECK (state IN ('active', 'extracted', 'died', 'abandoned')),
    -- How many loot sources this floor can ever yield: one per container and
    -- one per creature, taken from the biome at the moment the run started.
    -- A claim past this is refused, so a client that claims as fast as it can
    -- gets exactly what playing properly would have got, only sooner.
    manifest_size   smallint NOT NULL CHECK (manifest_size >= 0),
    started_at      timestamptz NOT NULL DEFAULT now(),
    -- A run nobody finished. The client has no "I quit" and never had one:
    -- RunOutcome.ABANDONED exists in the game and no production code has ever
    -- passed it, so quitting mid-run settled nothing at all. The sweeper closes
    -- these, which is also what stops one abandoned run blocking every future
    -- one through the single-active-run rule below.
    expires_at      timestamptz NOT NULL,
    ended_at        timestamptz,

    -- A finished run has an end, and a live one does not.
    CONSTRAINT runs_ended_iff_over
        CHECK ((state = 'active') = (ended_at IS NULL))
);

-- One live run per account.
--
-- Without this a client starts twenty runs and claims from all of them, which
-- multiplies the floor's loot budget by twenty. The budget is the whole
-- protection, so the thing that counts budgets has to be unique.
CREATE UNIQUE INDEX runs_one_active_per_account ON runs (account_id)
    WHERE state = 'active';

CREATE INDEX runs_account_idx ON runs (account_id, started_at DESC);
CREATE INDEX runs_expiry_idx ON runs (expires_at) WHERE state = 'active';


-- One item, owned by one account.
--
-- There is no path to inserting a row here that does not go through the server
-- rolling it. The client never sends a rarity, a quality, a condition or an
-- affix: it is told them.
CREATE TABLE items (
    id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id          uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    -- Key into items.json. Text rather than a foreign key, because the
    -- catalogue lives in a file the game exports rather than in a table.
    definition          text NOT NULL,
    rarity              smallint NOT NULL CHECK (rarity BETWEEN 0 AND 9),
    quality             double precision NOT NULL CHECK (quality BETWEEN 0 AND 1),
    condition           double precision NOT NULL CHECK (condition BETWEEN 0 AND 1),
    affixes             jsonb NOT NULL DEFAULT '[]'::jsonb,
    -- Negative means "not a relic". Matches ItemInstance, so a sword is never
    -- mistaken for a spent relic.
    charges_remaining   smallint NOT NULL DEFAULT -1,
    -- Two per item, ever. Decision 0014: with a currency that is bought rather
    -- than earned, an uncapped re-roll is the short path from spending money to
    -- owning the best item in the game. Enforced here as well as in the service,
    -- because the rule is the anti pay-to-win rule and one guard is not enough.
    reroll_count        smallint NOT NULL DEFAULT 0 CHECK (reroll_count BETWEEN 0 AND 2),

    -- Where it is. 'lost' is kept rather than deleted: an item forfeited on
    -- death is part of what happened, and a player asking where their sword
    -- went deserves an answer.
    location            text NOT NULL CHECK (location IN ('stash', 'run', 'lost')),
    run_id              uuid REFERENCES runs (id),
    stash_x             smallint,
    stash_y             smallint,
    rotated             boolean NOT NULL DEFAULT false,

    -- How it came to exist: 'loot', 'upgrade', 'starting'. For support, and for
    -- noticing a source that is producing more than it should.
    minted_from         text NOT NULL,
    minted_at           timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now(),

    -- An item in a run belongs to that run, and one in the stash has a place in
    -- it. Neither is optional: an item with no location is an item that cannot
    -- be found, and both halves have been the cause of a lost stash before.
    CONSTRAINT items_in_a_run_have_one
        CHECK ((location = 'run') = (run_id IS NOT NULL)),
    CONSTRAINT items_in_the_stash_have_a_place
        CHECK ((location = 'stash') = (stash_x IS NOT NULL AND stash_y IS NOT NULL))
);

CREATE INDEX items_account_idx ON items (account_id, location);
CREATE INDEX items_run_idx ON items (run_id) WHERE run_id IS NOT NULL;

-- The cheap half of "two items cannot overlap".
--
-- An item occupies a footprint rather than a cell, so full overlap is checked
-- in the service against the grid size from items.json. This catches the
-- simplest case - two items claiming the same corner - at the one place that
-- cannot be bypassed, and is not a substitute for the other check.
CREATE UNIQUE INDEX items_one_per_stash_corner ON items (account_id, stash_x, stash_y)
    WHERE location = 'stash';


-- Which of a run's loot sources have been opened.
--
-- The manifest is not stored. What a source holds is derived from the run's
-- seed, so index four of run X is the same items whenever it is asked for, and
-- a claim is therefore safe to repeat: the primary key makes asking twice
-- settle once, and asking again returns what it returned the first time.
--
-- The client chooses the order it claims in and gains nothing by it, because it
-- cannot see what any index holds until it has claimed it.
CREATE TABLE run_loot_claims (
    run_id      uuid NOT NULL REFERENCES runs (id) ON DELETE CASCADE,
    claim_index smallint NOT NULL CHECK (claim_index >= 0),
    claimed_at  timestamptz NOT NULL DEFAULT now(),

    PRIMARY KEY (run_id, claim_index)
);

-- A claim past the floor's budget.
--
-- A trigger rather than a check, because the bound lives on another table. This
-- is what makes claiming fast worth only time rather than value: a client can
-- open every source on the floor the instant it starts, and it still cannot
-- open more than the floor had.
CREATE FUNCTION enforce_manifest_bound() RETURNS trigger AS $$
DECLARE
    bound smallint;
    run_state text;
BEGIN
    SELECT manifest_size, state INTO bound, run_state FROM runs WHERE id = NEW.run_id;
    IF run_state IS DISTINCT FROM 'active' THEN
        RAISE EXCEPTION 'run % is not active', NEW.run_id USING ERRCODE = 'check_violation';
    END IF;
    IF NEW.claim_index >= bound THEN
        RAISE EXCEPTION 'claim % is past this run''s % sources', NEW.claim_index, bound
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER run_loot_claims_respect_the_manifest
    BEFORE INSERT ON run_loot_claims
    FOR EACH ROW EXECUTE FUNCTION enforce_manifest_bound();

GRANT SELECT, INSERT, UPDATE ON runs, items TO descent_app;
GRANT SELECT, INSERT ON run_loot_claims TO descent_app;
-- No DELETE anywhere here. An item is moved to 'lost' and a run is moved to
-- 'died'; neither is erased. What happened to somebody's stash is not something
-- this service should be able to make disappear.
