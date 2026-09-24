-- Cover bought before a run, and spent when one ends badly.
--
-- A policy is the one thing a player buys that pays out later, which makes it
-- the one sink where "did I already buy this?" has to be answered by something
-- other than the interface. It was not: `PlayerProfile.policy_for()` matched on
-- object identity while only the definition id reached the save file, so after
-- any restart no policy matched anything. Cover silently failed, the "already
-- insured" guard in the hub fell open, and a player could buy the same policy
-- over and over while never being able to claim on it.
--
-- Here it is a row keyed to the item's own id, and the partial unique index
-- below makes buying a second live policy on one item something the database
-- refuses rather than something the interface is trusted to prevent.
CREATE TABLE insurance_policies (
    id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id          uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    item_id             uuid NOT NULL REFERENCES items (id),
    -- What was paid, in base units. Kept for the interface and for a later
    -- refund rule, and never recomputed: the price of a thing is what it cost
    -- on the day, not what the current rules would charge for it now.
    premium             numeric(78, 0) NOT NULL CHECK (premium >= 0),

    -- Set when a rival actually carried this item out of the dungeon. Always
    -- false until Phase 11 gives anybody the chance, and the whole reason this
    -- is a policy rather than a refund.
    looted_by_another   boolean NOT NULL DEFAULT false,

    bought_at           timestamptz NOT NULL DEFAULT now(),
    -- Which run used it up. A policy covers one bad run, whether or not it paid
    -- out, so this is set on settlement and never cleared.
    consumed_by_run     uuid REFERENCES runs (id),
    consumed_at         timestamptz,

    CONSTRAINT insurance_consumed_together
        CHECK ((consumed_at IS NULL) = (consumed_by_run IS NULL))
);

-- One live policy per item.
--
-- The database half of the bug above. An item can be insured again after a run
-- has spent the last policy, and never twice at once.
CREATE UNIQUE INDEX insurance_one_live_per_item ON insurance_policies (item_id)
    WHERE consumed_at IS NULL;

CREATE INDEX insurance_account_idx ON insurance_policies (account_id)
    WHERE consumed_at IS NULL;

GRANT SELECT, INSERT, UPDATE ON insurance_policies TO descent_app;


-- What a player has had installed.
--
-- One organ at a time, which is the surgery rule. Kept as a column on the
-- account rather than a table, because "which organ" is a single value and a
-- history of them is not something anything reads.
ALTER TABLE accounts ADD COLUMN installed_organ_item uuid REFERENCES items (id);


-- Whether a carried item is in the safe box.
--
-- The one thing a run can bank without reaching the gate, and therefore the one
-- flag that decides whether an item survives a death. It cannot be derived from
-- anything else on the row - a carried item has no stash position by
-- construction - so it is recorded when the player puts it there.
--
-- The box is two by two. The bound is checked in the service against each
-- item's real footprint from the catalogue, because a footprint spans cells a
-- single row does not name; this column only records the decision.
ALTER TABLE items ADD COLUMN in_safe_box boolean NOT NULL DEFAULT false;

-- Nothing in the stash is in a safe box. The box belongs to a run.
ALTER TABLE items ADD CONSTRAINT items_safe_box_is_for_runs
    CHECK (NOT in_safe_box OR location = 'run');


-- How many times this item has been changed.
--
-- What makes a sink's idempotency key name the *act* rather than the item. A
-- key of account + sink + item looks right and is not: it makes the second
-- legitimate repair of a sword indistinguishable from a retry of the first, so
-- the sink would refuse it for ever. With the version in the key, a retry
-- carries the version the act was priced against and is recognised, while a
-- later repair carries a new one and goes through.
--
-- A counter rather than `updated_at`, because two writes inside one transaction
-- share a `now()` and would collide.
ALTER TABLE items ADD COLUMN version integer NOT NULL DEFAULT 0;
