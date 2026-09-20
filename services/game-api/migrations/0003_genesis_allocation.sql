-- The asset, its purses, and the genesis mint.
--
-- Its own migration, deliberately, and written so it can be run again from
-- scratch: putting currency into circulation is the most consequential write
-- this system will ever do, and it should be one reviewable file with the
-- numbers in it rather than lines buried in the middle of a schema. The test
-- rig replays exactly this file between tests, so the state every test starts
-- from is the state a fresh deployment starts from.
--
-- A tenth of the cap goes to the treasury, for burns, in-game events and
-- contracts, as the owner set out. The other nine tenths are NOT minted:
-- supply that does not exist cannot be lost, stolen or spent by mistake, and
-- there is no reason to create it before there is a contract for it to live in.
-- Phase 10 decides whether the rest is ever minted; the cap in 0002 holds
-- either way.
--
-- No mainnet deployment is authorised. This is the local authoritative ledger
-- for a token that is not on any chain yet. Ticker and decimals are
-- placeholders until the contract is decided; 18 decimals is the ERC-20 norm.

INSERT INTO assets (code, decimals, max_supply)
VALUES ('DESCENT', 18, 1000000000 * (10::numeric ^ 18))
ON CONFLICT (code) DO NOTHING;

INSERT INTO purses (asset, kind)
VALUES ('DESCENT', 'treasury'), ('DESCENT', 'fee')
ON CONFLICT DO NOTHING;

-- The idempotency key is what makes this safe to replay: a second run finds the
-- entry already there and inserts nothing.
INSERT INTO ledger_entries
    (asset, source_purse, destination_purse, amount, reason, idempotency_key, detail)
SELECT
    'DESCENT',
    NULL,                                   -- minted, so it has no source
    p.id,
    100000000 * (10::numeric ^ 18),         -- one hundred million, in base units
    'mint',
    'genesis:DESCENT:treasury',
    '{"note": "Treasury allocation, decision 0013."}'::jsonb
FROM purses p
WHERE p.asset = 'DESCENT' AND p.kind = 'treasury'
ON CONFLICT (idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING;

-- Set rather than incremented, so replaying this file lands on the same number
-- instead of adding another hundred million each time.
UPDATE purses
   SET balance = 100000000 * (10::numeric ^ 18)
 WHERE asset = 'DESCENT' AND kind = 'treasury';
