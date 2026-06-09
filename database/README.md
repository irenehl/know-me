# Database

This directory contains the initial Postgres contract for know-me.

## Files

- `migrations/0001_initial_schema.sql` — core schema, tenant-owned PHI tables, catalog tables, and row-level security policies.
- `seeds/0001_common_biomarkers.sql` — initial canonical biomarker catalog and aliases.

## Tenant isolation contract

Tenant-owned tables include `owner_user_id` and have row-level security enabled:

- `profiles`
- `lab_reports`
- `lab_report_files`
- `extraction_artifacts`
- `biomarker_results`

Application code must set the authenticated user id in each transaction before reading or writing PHI-bearing rows:

```sql
SELECT set_config('app.current_user_id', '<auth-user-uuid>', true);
```

The helper function `app.current_user_id()` reads that transaction-local value. Policies then restrict rows to `owner_user_id = app.current_user_id()`.

## Local setup

After starting Postgres with Docker Compose:

```bash
docker compose up -d postgres
psql "$DATABASE_URL" -f database/migrations/0001_initial_schema.sql
psql "$DATABASE_URL" -f database/seeds/0001_common_biomarkers.sql
```

Run the static database contract check without Docker/Postgres:

```bash
pnpm db:check
```

## Reference ranges

The seed intentionally does not include generic reference ranges. Ranges vary by lab, assay method, age, sex, and unit. The MVP should first store the ranges printed on each report and add curated catalog defaults only after product and clinical review.
