ALTER TABLE ledger.accounts     ENABLE ROW LEVEL SECURITY;
ALTER TABLE ledger.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE ledger.entries      ENABLE ROW LEVEL SECURITY;

ALTER TABLE ledger.accounts     FORCE ROW LEVEL SECURITY;
ALTER TABLE ledger.transactions FORCE ROW LEVEL SECURITY;
ALTER TABLE ledger.entries      FORCE ROW LEVEL SECURITY;

/* A missing or empty setting matches no rows. */
CREATE POLICY tenant_only ON ledger.accounts
  USING (tenant_id = current_setting('app.tenant_id', true))
  WITH CHECK (tenant_id = current_setting('app.tenant_id', true));

CREATE POLICY tenant_only ON ledger.transactions
  USING (tenant_id = current_setting('app.tenant_id', true))
  WITH CHECK (tenant_id = current_setting('app.tenant_id', true));

CREATE POLICY tenant_only ON ledger.entries
  USING (tenant_id = current_setting('app.tenant_id', true))
  WITH CHECK (tenant_id = current_setting('app.tenant_id', true));

GRANT USAGE ON SCHEMA ledger TO app_user;
GRANT SELECT, INSERT ON ledger.accounts, ledger.entries TO app_user;
GRANT SELECT ON ledger.transactions TO app_user;
/* created_xid is left out so the application cannot forge it. */
GRANT INSERT (tenant_id, memo) ON ledger.transactions TO app_user;
