-- 0011: the premium acts. Binding, and dyes.
--
-- Decision 0040. A bound item is never forfeit to a death: settlement sends it home broken, and
-- it can never be traded. A dye is cosmetic only: an id on the item that changes how it looks
-- and nothing else. Both are written by the sinks that charge for them, inside the same
-- transaction as the charge.

ALTER TABLE items ADD COLUMN bound boolean NOT NULL DEFAULT false;
ALTER TABLE items ADD COLUMN dye text;
