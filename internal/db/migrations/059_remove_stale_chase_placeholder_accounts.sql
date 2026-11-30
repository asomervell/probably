-- +goose Up
-- Version 58 previously had two different files. Keep the provider-identity
-- migration at 58 and reconcile its idempotent index change here for checkouts
-- that had recorded the alternative cleanup file as version 58.
DROP INDEX IF EXISTS idx_accounts_ledger_name_type_unique;
CREATE UNIQUE INDEX IF NOT EXISTS idx_accounts_ledger_provider_external_unique
ON accounts (ledger_id, provider, external_account_id)
WHERE provider IS NOT NULL
  AND external_account_id IS NOT NULL
  AND external_account_id != '';

-- After Plaid reconnect, generic Chase account names (no •••• disambiguation) can remain as empty
-- shells while new rows hold the real link. Remove only when there is no ledger history and no
-- active Plaid credentials on the row, scoped to Chase / JPMorgan institution names.
DELETE FROM accounts a
WHERE TRIM(a.name) IN ('TOTAL CHECKING', 'CREDIT CARD')
  AND (
    a.institution_name ILIKE '%chase%'
    OR a.institution_name ILIKE '%jpmorgan%'
  )
  AND NOT EXISTS (SELECT 1 FROM entries e WHERE e.account_id = a.id)
  AND COALESCE(a.external_account_id, '') = ''
  AND COALESCE(a.connection_id, '') = ''
  AND COALESCE(a.access_token, '') = '';

-- +goose Down
SELECT 1;
