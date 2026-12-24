CREATE SCHEMA ledger;

CREATE TABLE ledger.accounts (
  tenant_id text NOT NULL CHECK (tenant_id <> ''),
  id        text NOT NULL,
  PRIMARY KEY (tenant_id, id)
);

CREATE TABLE ledger.transactions (
  tenant_id   text NOT NULL CHECK (tenant_id <> ''),
  id          bigint GENERATED ALWAYS AS IDENTITY,
  memo        text NOT NULL,
  created_xid xid8 NOT NULL DEFAULT pg_current_xact_id(),
  PRIMARY KEY (tenant_id, id)
);

/* Composite keys stop an entry from pointing at another tenant's rows. */
CREATE TABLE ledger.entries (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tenant_id      text NOT NULL,
  transaction_id bigint NOT NULL,
  account_id     text NOT NULL,
  amount_minor   bigint NOT NULL CHECK (amount_minor <> 0),
  FOREIGN KEY (tenant_id, transaction_id) REFERENCES ledger.transactions (tenant_id, id),
  FOREIGN KEY (tenant_id, account_id) REFERENCES ledger.accounts (tenant_id, id)
);

CREATE INDEX entries_by_transaction ON ledger.entries (tenant_id, transaction_id);
