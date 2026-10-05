-- 0010: the crucible. Reagents, numbered copies, supply caps, and every attempt.
--
-- Decision 0039. Reagents are counted rather than minted as items, like gold: a run carries
-- them at risk, extraction banks them into the wallet at home, a death takes them, and the
-- crucible spends them. The rarer recipe books, their torn pages, and the rarest things the
-- crucible makes exist in a fixed number, and the database is what holds the count, so no
-- handler can mint past it. Every attempt is recorded, with what it cost and what it made.

-- Reagents at home, and an append-only record of every change to them.
CREATE TABLE reagent_wallets (
    account_id      uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    reagent         text NOT NULL,
    count           integer NOT NULL CHECK (count >= 0),
    updated_at      timestamptz NOT NULL DEFAULT now(),

    PRIMARY KEY (account_id, reagent)
);

CREATE TABLE reagent_entries (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    account_id      uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    reagent         text NOT NULL,
    delta           integer NOT NULL CHECK (delta <> 0),
    -- 'run' (banked through the gate), 'craft' (put into the crucible).
    reason          text NOT NULL,
    -- One act can move several reagents, so the key is unique with the reagent it moved.
    idempotency_key text,
    detail          jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at      timestamptz NOT NULL DEFAULT now(),

    UNIQUE (idempotency_key, reagent)
);

CREATE INDEX reagent_entries_account_idx ON reagent_entries (account_id, created_at DESC);

-- Reagents picked up on a run: at risk until the gate.
CREATE TABLE run_reagents (
    run_id          uuid NOT NULL REFERENCES runs (id) ON DELETE CASCADE,
    reagent         text NOT NULL,
    count           integer NOT NULL CHECK (count > 0),

    PRIMARY KEY (run_id, reagent)
);

-- What reagents a claim yielded, so asking again answers with the same.
ALTER TABLE run_loot_claims ADD COLUMN reagents jsonb NOT NULL DEFAULT '{}'::jsonb;

-- Which copy an item is, for a thing that exists in a fixed number, and the recipe a thing was
-- made from at the crucible.
ALTER TABLE items ADD COLUMN serial integer CHECK (serial IS NULL OR serial > 0);
ALTER TABLE items ADD COLUMN crafted_from text;

-- Put into the crucible: gone from the stash, not erased.
ALTER TABLE items DROP CONSTRAINT items_location_check;
ALTER TABLE items ADD CONSTRAINT items_location_check
    CHECK (location IN ('stash', 'run', 'lost', 'sold', 'consumed'));

-- How many of a capped thing have ever been made: a recipe's book ('book:<id>'), each of its
-- pages ('page:<id>:<n>'), and what a capped recipe makes ('craft:<id>'). The check is the
-- cap: there is no update that takes a count past it.
CREATE TABLE item_supply (
    key             text PRIMARY KEY,
    cap             integer NOT NULL CHECK (cap > 0),
    minted          integer NOT NULL DEFAULT 0,
    updated_at      timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT supply_within_cap CHECK (minted >= 0 AND minted <= cap)
);

-- Every attempt at the crucible: what went in, what it cost, and what came of it.
CREATE TABLE crafts (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id      uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    idempotency_key text NOT NULL,
    mixture         jsonb NOT NULL,
    fee             numeric(78, 0) NOT NULL CHECK (fee >= 0),
    -- The recipe the mixture was, or null when it was none.
    recipe          text,
    knowledge       text NOT NULL CHECK (knowledge IN ('book', 'pages', 'none')),
    chance          double precision NOT NULL CHECK (chance >= 0 AND chance <= 1),
    result          text NOT NULL
                    CHECK (result IN ('crafted', 'method_failed', 'wrong_measure', 'nothing_stirs')),
    items           uuid[] NOT NULL DEFAULT '{}',
    created_at      timestamptz NOT NULL DEFAULT now(),

    UNIQUE (account_id, idempotency_key)
);

GRANT SELECT, INSERT, UPDATE ON reagent_wallets TO descent_app;
GRANT SELECT, INSERT ON reagent_entries TO descent_app;
REVOKE UPDATE, DELETE ON reagent_entries FROM descent_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON run_reagents TO descent_app;
GRANT SELECT, INSERT, UPDATE ON item_supply TO descent_app;
GRANT SELECT, INSERT ON crafts TO descent_app;
