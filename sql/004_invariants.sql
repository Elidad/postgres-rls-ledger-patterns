/* Runs at commit. It fails closed: rows hidden by a changed tenant count as zero. */
CREATE FUNCTION ledger.check_balanced() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE
  tx bigint;
  line_count bigint;
  total numeric;
BEGIN
  IF TG_TABLE_NAME = 'entries' THEN
    tx := NEW.transaction_id;
  ELSE
    tx := NEW.id;
  END IF;

  SELECT count(*), coalesce(sum(amount_minor), 0)
    INTO line_count, total
    FROM ledger.entries
   WHERE tenant_id = NEW.tenant_id AND transaction_id = tx;

  IF line_count < 2 OR total <> 0 THEN
    RAISE EXCEPTION 'transaction is not balanced';
  END IF;
  RETURN NULL;
END
$$;

CREATE CONSTRAINT TRIGGER entries_balanced
  AFTER INSERT ON ledger.entries
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION ledger.check_balanced();

CREATE CONSTRAINT TRIGGER transactions_balanced
  AFTER INSERT ON ledger.transactions
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION ledger.check_balanced();

/* Lines can only be added by the database transaction that created the parent. */
CREATE FUNCTION ledger.check_open() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM ledger.transactions
     WHERE tenant_id = NEW.tenant_id AND id = NEW.transaction_id
       AND created_xid = pg_current_xact_id()
  ) THEN
    RAISE EXCEPTION 'transaction is closed or not visible';
  END IF;
  RETURN NEW;
END
$$;

CREATE TRIGGER entries_only_while_open
  BEFORE INSERT ON ledger.entries
  FOR EACH ROW EXECUTE FUNCTION ledger.check_open();

CREATE FUNCTION ledger.forbid_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'posted records are immutable';
END
$$;

CREATE TRIGGER entries_immutable
  BEFORE UPDATE OR DELETE OR TRUNCATE ON ledger.entries
  FOR EACH STATEMENT EXECUTE FUNCTION ledger.forbid_change();

CREATE TRIGGER transactions_immutable
  BEFORE UPDATE OR DELETE OR TRUNCATE ON ledger.transactions
  FOR EACH STATEMENT EXECUTE FUNCTION ledger.forbid_change();
