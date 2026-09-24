-- Let two items swap places.
--
-- `items_one_per_stash_corner` was a partial unique index, checked row by row
-- as each UPDATE ran. That makes the ordinary act of dragging one item onto
-- another's square and that one onto the first's impossible: whichever row
-- moves first collides with the one that has not moved yet, and the whole
-- transaction fails with a constraint violation the player did nothing to
-- deserve. Doing it in a single statement does not help - PostgreSQL still
-- checks uniqueness per row.
--
-- A UNIQUE *constraint* can be deferred to commit time, and a partial index
-- cannot be a constraint at all. The partial predicate turns out to be
-- unnecessary: `stash_x` and `stash_y` are NULL for everything not in the
-- stash - `items_in_the_stash_have_a_place` guarantees it - and NULLs never
-- collide in a unique constraint. So the plain constraint covers exactly the
-- rows the partial index covered, and can be deferred.
--
-- What this is and is not: it is a backstop against two requests both placing
-- into an empty stash, where neither has an existing row to lock. The real
-- overlap rule spans a footprint the row does not name, so it lives in the
-- service, inside the same transaction and behind `SELECT ... FOR UPDATE`.
-- This constraint has never been able to express that rule and does not now.
DROP INDEX items_one_per_stash_corner;

ALTER TABLE items ADD CONSTRAINT items_one_per_stash_corner
    UNIQUE (account_id, stash_x, stash_y) DEFERRABLE INITIALLY DEFERRED;
