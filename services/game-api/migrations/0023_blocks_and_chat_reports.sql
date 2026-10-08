-- Blocks and chat reports (decision 0057, milestone 11f of the Phase 11 plan).
--
-- Strangers talk to each other in the dark, which brings the duties the plan lists from the first
-- day: muting, blocking and reporting. Muting is a player's own, for a session, and is never sent
-- anywhere. Blocking is kept here: a player never hears or reads anything from somebody they have
-- blocked again, nor are they asked to join their party. A report keeps the lines the reporter was
-- actually shown, as the instance server delivered them, for a person to review; reports are
-- deleted after thirty days. Voice is never recorded, so reports cover text alone.

CREATE TABLE account_blocks (
    blocker     uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    blocked     uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    created_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (blocker, blocked),
    CONSTRAINT account_blocks_not_yourself CHECK (blocker <> blocked)
);

CREATE TABLE chat_reports (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    reporter     uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    reported     uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    instance_id  uuid REFERENCES instances (id) ON DELETE SET NULL,
    -- The lines the reporter was shown from the reported player: text, when, and how it reached
    -- them (near, or the party's), as the instance server delivered them.
    lines        jsonb NOT NULL DEFAULT '[]'::jsonb,
    reason       text,
    created_at   timestamptz NOT NULL DEFAULT now(),
    reviewed_at  timestamptz
);

CREATE INDEX chat_reports_age_idx ON chat_reports (created_at);

GRANT SELECT, INSERT, DELETE ON account_blocks, chat_reports TO descent_app;
