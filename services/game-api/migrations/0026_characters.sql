-- Characters (decision 0069, milestone 13a of the Phase 13 plan).
--
-- An account plays one living character at a time: a class, chosen when it is made, and a look.
-- A character dies when its delver dies in a run (or abandons one, which counts as dying), and the
-- next is made in the camp. Everything else is the account's and stays: the stash, gold, coin, the
-- skulls, the name and the fitted organ, which passes to the next character.
--
-- A character's first kit is put in the stash when it is made, each piece marked with it
-- (items.kit_of). A kit piece is used and repaired and nothing more: the service refuses it at the
-- market, the store, insurance, binding, re-rolls, dyes, light upgrades and drops for others. When
-- its character dies, what is left of the kit is lost (location 'lost'), the way everything leaves
-- a player: nothing here is ever deleted.
--
--   class_id     the class, by the game's id (shared/schemas/classes.json)
--   look         the class body's colours (milestone 13d); empty is the class's own
--   died_at      null while it lives
--   died_in_run  the run it died in, when it died in one

CREATE TABLE characters (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id   uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    class_id     text NOT NULL,
    look         jsonb NOT NULL DEFAULT '{}'::jsonb,
    made_at      timestamptz NOT NULL DEFAULT now(),
    died_at      timestamptz,
    died_in_run  uuid REFERENCES runs (id),
    CONSTRAINT characters_class_id_shape CHECK (class_id ~ '^[a-z][a-z0-9_]{0,31}$'),
    CONSTRAINT characters_look_is_object CHECK (jsonb_typeof(look) = 'object')
);

-- One living character to an account.
CREATE UNIQUE INDEX characters_one_living_idx ON characters (account_id) WHERE died_at IS NULL;
CREATE INDEX characters_account_idx ON characters (account_id, made_at);

ALTER TABLE items ADD COLUMN kit_of uuid REFERENCES characters (id);
CREATE INDEX items_kit_of_idx ON items (kit_of) WHERE kit_of IS NOT NULL;

GRANT SELECT, INSERT, UPDATE ON characters TO descent_app;
