-- The ledger: one hard-capped currency, double entry, append only.
--
-- See decision 0013. Every movement names where it came from and where it went,
-- so the properties that matter are arithmetic rather than convention:
--
--     minted - burned = the sum of every balance
--     minted <= max supply
--
-- and "how much has been burned" is a query rather than an estimate.

-- Amounts are base units, matching an ERC-20 uint256. A billion tokens with 18
-- decimals is 10^27, which is far past a bigint and far past what a JavaScript
-- number holds exactly, so this is numeric(78,0) everywhere and a decimal
-- string across the API. Storing a token balance in a bigint is the classic
-- unrecoverable bug in this kind of system.
CREATE DOMAIN token_amount AS numeric(78, 0);

CREATE TABLE assets (
    code        text PRIMARY KEY,
    -- Decided with the contract in Phase 10, stored as data so the code never
    -- assumes them.
    decimals    smallint NOT NULL CHECK (decimals BETWEEN 0 AND 36),
    -- NULL would mean uncapped. Ours is capped, and the cap is the point.
    max_supply  token_amount CHECK (max_supply IS NULL OR max_supply > 0),
    created_at  timestamptz NOT NULL DEFAULT now()
);

-- Where currency can sit. A player's purse is one of these; so are the treasury
-- and the fee account. Mint and burn are deliberately *not* here: minting has
-- no source and burning has no destination, and giving them accounts would let
-- the sum of balances stop meaning circulating supply.
CREATE TABLE purses (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    asset       text NOT NULL REFERENCES assets (code),
    kind        text NOT NULL CHECK (kind IN ('player', 'treasury', 'fee')),
    -- Set for a player's purse and null for a system one.
    account_id  uuid REFERENCES accounts (id) ON DELETE RESTRICT,
    balance     token_amount NOT NULL DEFAULT 0 CHECK (balance >= 0),
    created_at  timestamptz NOT NULL DEFAULT now(),

    -- A player has exactly one purse per asset, and a system purse has no
    -- owner. Both halves matter: the first stops a second purse being created
    -- and quietly holding a parallel balance, the second stops a treasury being
    -- mistaken for somebody's.
    CONSTRAINT purses_player_has_owner
        CHECK ((kind = 'player') = (account_id IS NOT NULL))
);

CREATE UNIQUE INDEX purses_one_per_account ON purses (asset, account_id)
    WHERE account_id IS NOT NULL;
CREATE UNIQUE INDEX purses_one_system_each ON purses (asset, kind)
    WHERE account_id IS NULL;

-- Every movement of currency there has ever been.
--
-- A null source is a mint and a null destination is a burn; everything else has
-- both. Nothing in this table is ever updated or deleted - see the grants at
-- the bottom, which make that a privilege the application does not hold rather
-- than a rule it is trusted to follow.
CREATE TABLE ledger_entries (
    id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    asset            text NOT NULL REFERENCES assets (code),
    source_purse     uuid REFERENCES purses (id),
    destination_purse uuid REFERENCES purses (id),
    amount           token_amount NOT NULL CHECK (amount > 0),
    -- What it was for: 'mint', 'bounty', 'repair', 'reroll', 'marketplace',
    -- 'burn'. Free text rather than an enum so a new sink does not need a
    -- migration; the set is asserted in the service's tests.
    reason           text NOT NULL,
    -- The request this settled. Unique where present, which is what makes every
    -- economy operation idempotent: asking twice settles once.
    idempotency_key  text,
    -- Anything worth keeping that is not money: which item was repaired, which
    -- listing was bought. Never read to make a decision.
    detail           jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at       timestamptz NOT NULL DEFAULT now(),

    -- Money does not come from nowhere and go nowhere in the same breath.
    CONSTRAINT ledger_has_a_side
        CHECK (source_purse IS NOT NULL OR destination_purse IS NOT NULL),
    -- A transfer to itself is a no-op that would still move a balance if some
    -- handler got its arguments the wrong way round.
    CONSTRAINT ledger_two_different_sides
        CHECK (source_purse IS DISTINCT FROM destination_purse)
);

CREATE UNIQUE INDEX ledger_idempotency ON ledger_entries (idempotency_key)
    WHERE idempotency_key IS NOT NULL;
CREATE INDEX ledger_source_idx ON ledger_entries (source_purse, id DESC)
    WHERE source_purse IS NOT NULL;
CREATE INDEX ledger_destination_idx ON ledger_entries (destination_purse, id DESC)
    WHERE destination_purse IS NOT NULL;
CREATE INDEX ledger_reason_idx ON ledger_entries (reason, id DESC);

-- Supply, derived rather than stored, so it cannot drift from the entries that
-- produced it. Circulating is what is in purses; burned is gone for good.
CREATE VIEW asset_supply AS
SELECT
    a.code,
    a.max_supply,
    COALESCE(SUM(e.amount) FILTER (WHERE e.source_purse IS NULL), 0)      AS minted,
    COALESCE(SUM(e.amount) FILTER (WHERE e.destination_purse IS NULL), 0) AS burned,
    COALESCE(SUM(e.amount) FILTER (WHERE e.source_purse IS NULL), 0)
        - COALESCE(SUM(e.amount) FILTER (WHERE e.destination_purse IS NULL), 0)
                                                                          AS circulating
FROM assets a
LEFT JOIN ledger_entries e ON e.asset = a.code
GROUP BY a.code, a.max_supply;

-- The cap, enforced where it cannot be forgotten.
--
-- A trigger rather than a check in the service, because a check in the service
-- is a check somebody can route around by writing a second insert somewhere
-- else. There is no path to minting past the cap that does not go through this.
CREATE FUNCTION enforce_supply_cap() RETURNS trigger AS $$
DECLARE
    cap token_amount;
    already token_amount;
BEGIN
    IF NEW.source_purse IS NOT NULL THEN
        RETURN NEW;  -- not a mint
    END IF;

    SELECT max_supply INTO cap FROM assets WHERE code = NEW.asset;
    IF cap IS NULL THEN
        RETURN NEW;  -- uncapped asset
    END IF;

    SELECT COALESCE(SUM(amount), 0) INTO already
      FROM ledger_entries
     WHERE asset = NEW.asset AND source_purse IS NULL;

    IF already + NEW.amount > cap THEN
        RAISE EXCEPTION 'minting % would put % past its cap of %', NEW.amount, NEW.asset, cap
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER ledger_entries_respect_the_cap
    BEFORE INSERT ON ledger_entries
    FOR EACH ROW EXECUTE FUNCTION enforce_supply_cap();

-- Append only, at the privilege level.
--
-- The application connects as a role that has no UPDATE and no DELETE on this
-- table, so rewriting history is not something it is capable of doing wrong -
-- not a rule it is trusted to keep. A migration that genuinely needs to change
-- the shape of the table runs as the owner.
CREATE ROLE descent_app NOLOGIN;
-- Granted explicitly rather than inherited from the default PUBLIC grant on the
-- public schema. Any deployment that has tightened that default - and a
-- hardened one will have - would otherwise leave the service unable to see a
-- single table, and the failure reads as "relation does not exist" rather than
-- as a permissions problem.
GRANT USAGE ON SCHEMA public TO descent_app;
GRANT SELECT, INSERT ON ledger_entries TO descent_app;
REVOKE UPDATE, DELETE ON ledger_entries FROM descent_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON accounts, devices, purses TO descent_app;
GRANT SELECT ON assets, asset_supply TO descent_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO descent_app;

-- So the owner can assume the role to check what it can and cannot do. In a
-- deployment the service logs in as descent_app directly and never as the
-- owner; this grant exists so the restriction above is testable rather than
-- taken on trust.
GRANT descent_app TO CURRENT_USER;
