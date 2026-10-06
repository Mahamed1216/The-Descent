-- 0014: a fitted organ is in its owner's body, not their stash. Decision 0044.
--
-- It stayed in the stash once, where the game showed it a second time, and anything that moves an
-- item out of the stash could carry it into a run or throw it away while it was still fitted, or
-- fit it again for a second fee. In the body nothing can reach it but its removal, which puts it
-- back in the stash.

ALTER TABLE items DROP CONSTRAINT items_location_check;
ALTER TABLE items ADD CONSTRAINT items_location_check
    CHECK (location IN ('stash', 'run', 'lost', 'sold', 'consumed', 'market', 'body'));

UPDATE items SET location = 'body', stash_x = NULL, stash_y = NULL, rotated = false
 WHERE id IN (SELECT installed_organ_item FROM accounts WHERE installed_organ_item IS NOT NULL);
