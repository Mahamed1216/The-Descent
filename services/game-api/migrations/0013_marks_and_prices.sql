-- 0013: what ties accounts to one player, and the market's prices. Decision 0044.
--
-- Players may not trade with their own other accounts. The service cannot know a person, but it
-- can notice two accounts that sign in from one install of the game, or play from one home
-- network, and refuse a trade between them. What it notices is kept as marks: keyed hashes, so the
-- table holds no address and no install id anyone could read back, and forgotten after 180 days.

CREATE TABLE account_marks (
    account_id  uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    -- 'install': the random id one install of the game keeps and sends.
    -- 'address': the network address a request came from.
    kind        text NOT NULL CHECK (kind IN ('install', 'address')),
    -- HMAC-SHA-256 of the value under the server's mark key, in hex. The value is never kept.
    mark        text NOT NULL CHECK (mark ~ '^[0-9a-f]{64}$'),
    first_seen  timestamptz NOT NULL DEFAULT now(),
    last_seen   timestamptz NOT NULL DEFAULT now(),
    seen        integer NOT NULL DEFAULT 1 CHECK (seen > 0),
    PRIMARY KEY (account_id, kind, mark)
);

-- Who else carries a mark, and since when: the question every trade asks.
CREATE INDEX account_marks_mark_idx ON account_marks (kind, mark, last_seen);
-- What the sweep forgets.
CREATE INDEX account_marks_seen_idx ON account_marks (last_seen);

-- An auction won by an account its seller turns out to share a machine or a network with is
-- voided rather than sold: the bid goes back and the item waits for its seller.
ALTER TABLE market_listings ADD COLUMN voided text;
ALTER TABLE market_listings ADD CONSTRAINT listing_voided_why
    CHECK (voided IS NULL OR voided IN ('install', 'address'));
ALTER TABLE market_listings ADD CONSTRAINT listing_voided_expired
    CHECK (voided IS NULL OR status = 'expired');

ALTER TABLE item_events DROP CONSTRAINT item_events_kind_check;
ALTER TABLE item_events ADD CONSTRAINT item_events_kind_check
    CHECK (kind IN ('listed', 'sold', 'withdrawn', 'expired', 'collected', 'voided'));

-- A kind of item's recent sales, newest first: its price history.
CREATE INDEX market_sales_idx ON market_listings (definition, rarity, closed_at DESC)
    WHERE status = 'sold';

GRANT SELECT, INSERT, UPDATE, DELETE ON account_marks TO descent_app;
