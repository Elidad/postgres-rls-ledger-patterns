# Postgres RLS and Ledger Invariants

Tenant isolation with Row Level Security and balanced ledger rules in PostgreSQL 16, using made up data.

## Run it

You need Docker.

```bash
docker compose up -d --wait
docker compose exec db bash /repo/tests/run.sh
docker compose down
```

## What it shows

* One tenant cannot read or write another tenant's rows
* Tests run as an ordinary role, since superusers bypass policies
* Each transaction has at least two entries that sum to zero, checked at commit
* Posted records cannot be edited, deleted or extended; corrections are new transactions

## Limits

This is a teaching example. The application must set `app.tenant_id` from a verified server side session, never from user input, and must not let users run their own SQL. A database owner can still disable triggers or policies.
