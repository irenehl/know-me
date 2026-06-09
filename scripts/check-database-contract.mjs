import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const migration = readFileSync(
  resolve(root, "database/migrations/0001_initial_schema.sql"),
  "utf8",
);
const seed = readFileSync(resolve(root, "database/seeds/0001_common_biomarkers.sql"), "utf8");

const tenantTables = [
  "profiles",
  "lab_reports",
  "lab_report_files",
  "extraction_artifacts",
  "biomarker_results",
];

function assertIncludes(source, expected, message) {
  if (!source.includes(expected)) {
    throw new Error(message);
  }
}

assertIncludes(
  migration,
  "CREATE OR REPLACE FUNCTION app.current_user_id()",
  "migration must define app.current_user_id() for tenant-scoped RLS",
);

for (const table of tenantTables) {
  const tableStart = migration.indexOf(`CREATE TABLE ${table}`);
  const tableEnd = migration.indexOf("\n);", tableStart);
  const tableDefinition = migration.slice(tableStart, tableEnd);

  assertIncludes(migration, `CREATE TABLE ${table}`, `${table} table is missing`);
  assertIncludes(
    tableDefinition,
    "owner_user_id uuid NOT NULL",
    `${table} must include a non-null owner_user_id`,
  );
  assertIncludes(
    migration,
    `ALTER TABLE ${table} ENABLE ROW LEVEL SECURITY`,
    `${table} must enable row-level security`,
  );
  assertIncludes(
    migration,
    `ALTER TABLE ${table} FORCE ROW LEVEL SECURITY`,
    `${table} must force row-level security for table owners`,
  );
  assertIncludes(
    migration,
    `${table}_owner_access`,
    `${table} must have an owner access policy`,
  );
}

for (const catalogTable of ["biomarkers", "biomarker_aliases", "reference_ranges"]) {
  assertIncludes(migration, `CREATE TABLE ${catalogTable}`, `${catalogTable} table is missing`);
}

const biomarkerInsert = seed.split("ON CONFLICT (slug)")[0];
const biomarkerSlugs = new Set(
  [...biomarkerInsert.matchAll(/\('([a-z0-9-]+)',\s*'[^']+',\s*'[^']+',/g)].map(
    (match) => match[1],
  ),
);

if (biomarkerSlugs.size < 40) {
  throw new Error(`expected at least 40 seeded biomarkers, found ${biomarkerSlugs.size}`);
}

assertIncludes(seed, "ON CONFLICT (slug) DO UPDATE", "biomarker seed must be idempotent");
assertIncludes(
  seed,
  "ON CONFLICT (locale, normalized_alias) DO NOTHING",
  "alias seed must be idempotent",
);

if (seed.includes("INSERT INTO reference_ranges")) {
  throw new Error("initial seed should not add generic reference ranges");
}

console.log(`Database contract check passed (${biomarkerSlugs.size} biomarkers).`);
