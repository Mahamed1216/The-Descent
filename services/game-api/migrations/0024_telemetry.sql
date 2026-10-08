-- Telemetry and crash reports (milestone 12c, decision 0063).
--
-- Sent only by a game whose player said yes, under a random id that game made for this alone: not
-- the account, and not the install id the marks are made from (decision 0044), so nothing here
-- says who a player is, and nothing ties it to what they own. Kept ninety days (the owner's
-- choice, 2026-10-08), then forgotten by the hourly sweep; deleted at once when the game that
-- sent it asks.

CREATE TABLE telemetry_events (
    id           bigserial PRIMARY KEY,
    install      text NOT NULL,
    build        text NOT NULL,
    kind         text NOT NULL,
    happened_at  timestamptz NOT NULL,
    data         jsonb NOT NULL,
    received_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT telemetry_events_install_shape CHECK (install ~ '^[0-9a-f]{32}$'),
    CONSTRAINT telemetry_events_build_shape CHECK (build ~ '^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$'),
    CONSTRAINT telemetry_events_kind_known
        CHECK (kind IN ('session', 'run', 'performance', 'error'))
);

CREATE INDEX telemetry_events_install_idx ON telemetry_events (install);
CREATE INDEX telemetry_events_age_idx ON telemetry_events (received_at);

CREATE TABLE crash_reports (
    id           bigserial PRIMARY KEY,
    install      text NOT NULL,
    build        text NOT NULL,
    platform     text NOT NULL,
    happened_at  timestamptz NOT NULL,
    -- What the game saw: the last error it logged, or that it never closed cleanly.
    summary      text NOT NULL,
    -- The end of the game's own log, with paths, addresses and anything key-shaped taken out on
    -- the player's machine before it was sent.
    log_tail     text NOT NULL,
    received_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT crash_reports_install_shape CHECK (install ~ '^[0-9a-f]{32}$'),
    CONSTRAINT crash_reports_build_shape CHECK (build ~ '^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$'),
    CONSTRAINT crash_reports_platform_known CHECK (platform IN ('windows', 'linux', 'macos', 'other')),
    CONSTRAINT crash_reports_summary_size CHECK (char_length(summary) <= 500),
    CONSTRAINT crash_reports_log_size CHECK (char_length(log_tail) <= 20000)
);

CREATE INDEX crash_reports_install_idx ON crash_reports (install);
CREATE INDEX crash_reports_age_idx ON crash_reports (received_at);

GRANT SELECT, INSERT, DELETE ON telemetry_events, crash_reports TO descent_app;
GRANT USAGE, SELECT ON SEQUENCE telemetry_events_id_seq, crash_reports_id_seq TO descent_app;
