-- Arrows (decision 0070, milestone 13b of the Phase 13 plan).
--
-- A bundle of arrows is one item whose charges_remaining is how many arrows it holds, up to its
-- stack (twenty). The instance server tells the service, a second at a time and as the run ends,
-- how many each bundle a player shot from holds now; the service only ever lowers the count, and
-- a bundle spent to nothing is consumed.
--
-- About a third of the arrows loosed fall whole. The instance server asks for them to be laid on
-- its floor, as a bundle of their own or added to one lying close by, and the service lays no
-- more than the run has loosed:
--
--   runs.ammo_spent   arrows the run's player has loosed, as told
--   runs.ammo_fallen  how many of those have been laid on the floor again
--
-- A bundle picked up into one carried with room for all of it is merged into it: it is consumed,
-- and says which bundle took its arrows (items.merged_into). Nothing is ever deleted.

ALTER TABLE runs
    ADD COLUMN ammo_spent  integer NOT NULL DEFAULT 0,
    ADD COLUMN ammo_fallen integer NOT NULL DEFAULT 0,
    ADD CONSTRAINT runs_ammo_counted CHECK (ammo_spent >= 0 AND ammo_fallen >= 0),
    ADD CONSTRAINT runs_ammo_fallen_within_spent CHECK (ammo_fallen <= ammo_spent);

ALTER TABLE items ADD COLUMN merged_into uuid REFERENCES items (id);
