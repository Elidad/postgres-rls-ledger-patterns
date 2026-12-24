#!/usr/bin/env bash
# Rebuilds a throwaway database named ledger_lab_test, then checks each rule.
set -euo pipefail
cd "$(dirname "$0")/.."

DB=ledger_lab_test
psql -X -q -v ON_ERROR_STOP=1 -d postgres -c "DROP DATABASE IF EXISTS $DB" -c "CREATE DATABASE $DB"
for file in sql/*.sql; do
  psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -f "$file"
done

# Every check runs as the ordinary application role.
as_tenant() {
  { printf "SET ROLE app_user;\nSET app.tenant_id = '%s';\n" "$1"; cat; } |
    psql -X -q -t -A -v ON_ERROR_STOP=1 -d "$DB" 2>&1
}

passed=0
pass() { passed=$((passed + 1)); echo "ok $passed $1"; }
fail() { echo "FAILED: $1"; echo "$2"; exit 1; }

expect_error() {
  local name=$1 tenant=$2 message=$3 output
  if output=$(as_tenant "$tenant"); then fail "$name" "statement succeeded"; fi
  [[ $output == *"$message"* ]] || fail "$name" "$output"
  pass "$name"
}

expect_value() {
  local name=$1 tenant=$2 wanted=$3 output
  output=$(as_tenant "$tenant") || fail "$name" "$output"
  [[ $output == "$wanted" ]] || fail "$name" "wanted $wanted, got $output"
  pass "$name"
}

for tenant in tenant_a tenant_b; do
  as_tenant "$tenant" <<SQL
INSERT INTO ledger.accounts VALUES ('$tenant', 'cash'), ('$tenant', 'sales');
SQL
done

as_tenant tenant_a <<'SQL'
BEGIN;
INSERT INTO ledger.transactions (tenant_id, memo) VALUES ('tenant_a', 'sample sale') RETURNING id AS tx \gset
INSERT INTO ledger.entries (tenant_id, transaction_id, account_id, amount_minor)
VALUES ('tenant_a', :tx, 'cash', 500), ('tenant_a', :tx, 'sales', -500);
COMMIT;
SQL
pass "a balanced transaction commits"

expect_value "tenant_a sees its own entries" tenant_a 2 <<'SQL'
SELECT count(*) FROM ledger.entries;
SQL

expect_value "tenant_b cannot read them" tenant_b 0 <<'SQL'
SELECT count(*) FROM ledger.entries;
SQL

expect_value "no tenant means no rows" "" 0 <<'SQL'
SELECT count(*) FROM ledger.accounts;
SQL

expect_error "tenant_b cannot write as tenant_a" tenant_b "row-level security" <<'SQL'
INSERT INTO ledger.accounts VALUES ('tenant_a', 'intruder');
SQL

expect_error "unbalanced lines are rejected" tenant_a "not balanced" <<'SQL'
BEGIN;
INSERT INTO ledger.transactions (tenant_id, memo) VALUES ('tenant_a', 'bad') RETURNING id AS tx \gset
INSERT INTO ledger.entries (tenant_id, transaction_id, account_id, amount_minor)
VALUES ('tenant_a', :tx, 'cash', 500), ('tenant_a', :tx, 'sales', -400);
COMMIT;
SQL

expect_error "an empty transaction is rejected" tenant_a "not balanced" <<'SQL'
INSERT INTO ledger.transactions (tenant_id, memo) VALUES ('tenant_a', 'empty');
SQL

expect_error "switching tenant before commit does not skip the check" tenant_a "not balanced" <<'SQL'
BEGIN;
INSERT INTO ledger.transactions (tenant_id, memo) VALUES ('tenant_a', 'sneaky') RETURNING id AS tx \gset
INSERT INTO ledger.entries (tenant_id, transaction_id, account_id, amount_minor)
VALUES ('tenant_a', :tx, 'cash', 500);
SET LOCAL app.tenant_id = 'tenant_b';
COMMIT;
SQL

expect_error "lines cannot be added after posting" tenant_a "closed or not visible" <<'SQL'
INSERT INTO ledger.entries (tenant_id, transaction_id, account_id, amount_minor)
VALUES ('tenant_a', 1, 'cash', 1), ('tenant_a', 1, 'sales', -1);
SQL

expect_error "the application role cannot edit entries" tenant_a "permission denied" <<'SQL'
UPDATE ledger.entries SET amount_minor = 1;
SQL

if output=$(psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -c "DELETE FROM ledger.entries" 2>&1); then
  fail "even an administrator delete is blocked" "statement succeeded"
fi
[[ $output == *immutable* ]] || fail "even an administrator delete is blocked" "$output"
pass "even an administrator delete is blocked"

echo "All $passed checks passed"
