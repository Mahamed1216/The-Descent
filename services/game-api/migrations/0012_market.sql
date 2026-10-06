-- 0012: the Night Market. Listings, bids held in escrow, and what has happened to an item.
--
-- Decision 0043. Players sell items to each other for the token, never for gold: at a fixed
-- price, or at auction. A listed item leaves its owner's stash for the market and stays there,
-- still theirs, until it is sold, withdrawn or its time runs out. A bid's tokens leave the
-- bidder's purse for the market's escrow purse and stay there until the bid is beaten, which
-- returns them, or wins, which pays them to the seller. Every sale pays a fee, half burnt and half
-- to the treasury, and every listing shows the item's history.

-- Tokens held against bids belong to no one until the auction is decided: not the bidder, who
-- cannot spend them twice, and not the seller, who has not sold yet. The service opens the purse
-- on first use as well, because the tests truncate every table.
ALTER TABLE purses DROP CONSTRAINT purses_kind_check;
ALTER TABLE purses ADD CONSTRAINT purses_kind_check
    CHECK (kind IN ('player', 'treasury', 'fee', 'escrow'));
INSERT INTO purses (asset, kind) SELECT code, 'escrow' FROM assets ON CONFLICT DO NOTHING;

-- An item at the market: listed, or sold or returned and waiting to be collected. It has no
-- place in a stash while it is there.
ALTER TABLE items DROP CONSTRAINT items_location_check;
ALTER TABLE items ADD CONSTRAINT items_location_check
    CHECK (location IN ('stash', 'run', 'lost', 'sold', 'consumed', 'market'));

CREATE TABLE market_listings (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    item_id         uuid NOT NULL REFERENCES items (id),
    seller_id       uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    idempotency_key text NOT NULL,
    format          text NOT NULL CHECK (format IN ('fixed', 'auction')),
    -- Whole tokens. A fixed listing's price, or an auction's buy-now price (null for none).
    price           bigint CHECK (price IS NULL OR price > 0),
    -- Whole tokens: the least first bid of an auction, and the highest bid so far.
    start_bid       bigint CHECK (start_bid IS NULL OR start_bid > 0),
    high_bid        bigint CHECK (high_bid IS NULL OR high_bid > 0),
    high_bidder     uuid REFERENCES accounts (id),
    bid_count       integer NOT NULL DEFAULT 0 CHECK (bid_count >= 0),
    status          text NOT NULL DEFAULT 'open'
                    CHECK (status IN ('open', 'sold', 'expired', 'withdrawn')),
    -- What the item is, kept on the listing so browsing needs no join.
    definition      text NOT NULL,
    rarity          smallint NOT NULL,
    item_kind       text NOT NULL,
    slot            smallint NOT NULL,
    created_at      timestamptz NOT NULL DEFAULT now(),
    ends_at         timestamptz NOT NULL,
    closed_at       timestamptz,
    buyer_id        uuid REFERENCES accounts (id),
    -- The request that bought it, so a retried purchase is answered rather than refused.
    buy_key         text,
    -- Whole tokens paid, and the fee in base units with how it divided.
    sale_price      bigint,
    fee             numeric(78, 0),
    burnt           numeric(78, 0),
    to_treasury     numeric(78, 0),

    UNIQUE (seller_id, idempotency_key),
    CONSTRAINT listing_shape CHECK (
        (format = 'fixed' AND price IS NOT NULL AND start_bid IS NULL)
        OR (format = 'auction' AND start_bid IS NOT NULL AND (price IS NULL OR price > start_bid))
    ),
    CONSTRAINT listing_bids_are_auctions CHECK (format = 'auction' OR high_bid IS NULL),
    CONSTRAINT listing_high_bid_has_bidder CHECK ((high_bid IS NULL) = (high_bidder IS NULL)),
    CONSTRAINT listing_closed_together CHECK ((status = 'open') = (closed_at IS NULL)),
    CONSTRAINT listing_sold_has_buyer
        CHECK ((status = 'sold') = (buyer_id IS NOT NULL AND sale_price IS NOT NULL)),
    -- Nobody bids on, or buys, their own listing.
    CONSTRAINT listing_no_self_bid CHECK (high_bidder IS NULL OR high_bidder <> seller_id),
    CONSTRAINT listing_no_self_sale CHECK (buyer_id IS NULL OR buyer_id <> seller_id)
);

-- An item is on the market once at a time.
CREATE UNIQUE INDEX market_one_open_listing_per_item ON market_listings (item_id)
    WHERE status = 'open';
CREATE INDEX market_open_ending_idx ON market_listings (ends_at) WHERE status = 'open';
CREATE INDEX market_open_kind_idx ON market_listings (item_kind, rarity) WHERE status = 'open';
CREATE INDEX market_seller_idx ON market_listings (seller_id, created_at DESC);
CREATE INDEX market_buyer_idx ON market_listings (buyer_id, closed_at DESC);

-- Every bid, kept after it is beaten: what was offered, and when its tokens went back.
CREATE TABLE market_bids (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    listing_id      uuid NOT NULL REFERENCES market_listings (id),
    bidder_id       uuid NOT NULL REFERENCES accounts (id) ON DELETE CASCADE,
    idempotency_key text NOT NULL,
    amount          bigint NOT NULL CHECK (amount > 0),
    placed_at       timestamptz NOT NULL DEFAULT now(),
    -- Set when the bid's tokens went back to its bidder: beaten, or bought out from under it.
    refunded_at     timestamptz,

    UNIQUE (bidder_id, idempotency_key)
);

CREATE INDEX market_bids_listing_idx ON market_bids (listing_id, amount DESC);
CREATE INDEX market_bids_bidder_idx ON market_bids (bidder_id, placed_at DESC);

-- What has happened to an item at the market, appended and never changed. Where the item came
-- from is read from the item itself; this holds what came after. The accounts are kept for
-- support and never shown to another player.
CREATE TABLE item_events (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    item_id         uuid NOT NULL REFERENCES items (id),
    at              timestamptz NOT NULL DEFAULT now(),
    kind            text NOT NULL
                    CHECK (kind IN ('listed', 'sold', 'withdrawn', 'expired', 'collected')),
    listing_id      uuid REFERENCES market_listings (id),
    -- Whole tokens, for an event that had a price.
    price           bigint,
    from_account    uuid REFERENCES accounts (id) ON DELETE SET NULL,
    to_account      uuid REFERENCES accounts (id) ON DELETE SET NULL
);

CREATE INDEX item_events_item_idx ON item_events (item_id, at);

-- Listing an item ends its insurance: the policy was for an item carried by its owner, and a
-- live policy left on a sold item would stop its buyer insuring it.
ALTER TABLE insurance_policies ADD COLUMN ended_by_listing uuid REFERENCES market_listings (id);
ALTER TABLE insurance_policies DROP CONSTRAINT insurance_consumed_together;
ALTER TABLE insurance_policies ADD CONSTRAINT insurance_consumed_together CHECK (
    (consumed_at IS NULL AND consumed_by_run IS NULL AND ended_by_listing IS NULL)
    OR (consumed_at IS NOT NULL AND ((consumed_by_run IS NULL) <> (ended_by_listing IS NULL)))
);

GRANT SELECT, INSERT, UPDATE ON market_listings TO descent_app;
GRANT SELECT, INSERT, UPDATE ON market_bids TO descent_app;
GRANT SELECT, INSERT ON item_events TO descent_app;
REVOKE UPDATE, DELETE ON item_events FROM descent_app;
