-- Looks (decision 0072, milestone 13d of the Phase 13 plan).
--
-- A character is worn in a look: its class body's cloth, leather, metal and skin, each a choice
-- from a fixed list the game ships (shared/schemas/classes.json "looks"), nought for the body's
-- own colour. The service keeps a look as those four small numbers and refuses any outside the
-- lists, so nobody can be drawn in a colour the game does not offer. characters.look (0026) holds
-- the look a character was made in.
--
-- An account keeps up to five looks by name, to wear again on the next character: a look outlives
-- every delver that wore it. A look is a preference and nothing more, worth nothing and never
-- traded, so forgetting one deletes its row.
--
--   name      as the player typed it, trimmed and single spaced, 1 to 24 letters, digits,
--             spaces, apostrophes and hyphens
--   look      {"cloth", "leather", "metal", "skin"}, each a whole number on its list
--   saved_at  when it was first saved, the order the camp lists them in

CREATE TABLE saved_looks (
    account_id  uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    name        text NOT NULL,
    look        jsonb NOT NULL,
    saved_at    timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (account_id, name),
    CONSTRAINT saved_looks_name_shape CHECK (name ~ '^[A-Za-z0-9''-]+( [A-Za-z0-9''-]+)*$'
                                             AND char_length(name) <= 24),
    CONSTRAINT saved_looks_look_is_object CHECK (jsonb_typeof(look) = 'object')
);

CREATE INDEX saved_looks_account_idx ON saved_looks (account_id, saved_at);

GRANT SELECT, INSERT, UPDATE, DELETE ON saved_looks TO descent_app;
