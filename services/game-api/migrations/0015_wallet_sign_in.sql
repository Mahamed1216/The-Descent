-- Wallet sign-in: the device grant of RFC 8628, approved by a Sign-In with Ethereum signature.
--
-- Decision 0047 and the Phase 10 plan. The game holds no wallet and no key: it asks for a sign-in,
-- shows a short code, and opens a page in the player's browser where their wallet signs. The page
-- and the game share only the short code; only the game holds the device code that collects the
-- session, and only a hash of it is kept here.
--
-- A sign-in moves through:
--   pending     the game has asked; nobody has opened the page yet
--   challenged  the page has been given a message for one wallet to sign
--   approved    that wallet signed it; the game has not yet confirmed the wallet it shows
--   finished    the game confirmed it and was given its session, once
--   refused     too many failed tries, or the game said the wallet is not its player's
-- and is forgotten ten minutes after it began, whatever it reached.

CREATE TABLE wallet_sign_ins (
    id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    -- SHA-256 of the device code the game keeps. The code itself is never stored.
    device_code_hash    text NOT NULL UNIQUE CHECK (device_code_hash ~ '^[0-9a-f]{64}$'),
    -- What the player reads off the game and checks on the page.
    user_code           text NOT NULL UNIQUE CHECK (user_code ~ '^[A-Z]{4}-[A-Z]{4}$'),
    -- Set when a signed-in game asked to link a wallet to its account rather than sign in.
    link_account_id     uuid REFERENCES accounts (id) ON DELETE CASCADE,
    status              text NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'challenged', 'approved', 'finished', 'refused')),
    -- The wallet a message was issued to, the message itself, and its single-use nonce.
    address             text CHECK (address IS NULL OR address ~ '^0x[0-9a-f]{40}$'),
    message             text,
    nonce               text UNIQUE,
    message_expires_at  timestamptz,
    -- Messages issued and signatures refused, together; past the limit the sign-in is refused.
    attempts            smallint NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    polled_at           timestamptz,
    created_at          timestamptz NOT NULL DEFAULT now(),
    expires_at          timestamptz NOT NULL,
    approved_at         timestamptz,
    finished_at         timestamptz,
    -- The account the finished sign-in was for.
    account_id          uuid REFERENCES accounts (id) ON DELETE CASCADE,

    -- A message is only ever issued to a wallet, and a sign-in is only approved with one.
    CONSTRAINT wallet_sign_ins_message_has_wallet
        CHECK (message IS NULL OR (address IS NOT NULL AND nonce IS NOT NULL
                                   AND message_expires_at IS NOT NULL)),
    CONSTRAINT wallet_sign_ins_approval_has_wallet
        CHECK (status NOT IN ('approved', 'finished') OR (address IS NOT NULL AND approved_at IS NOT NULL)),
    CONSTRAINT wallet_sign_ins_finish_has_account
        CHECK (status <> 'finished' OR (account_id IS NOT NULL AND finished_at IS NOT NULL))
);

-- Sign-ins are swept once they are a day old; this finds them.
CREATE INDEX wallet_sign_ins_created_idx ON wallet_sign_ins (created_at);

GRANT SELECT, INSERT, UPDATE, DELETE ON wallet_sign_ins TO descent_app;
