-- know-me initial Postgres schema.
--
-- Tenant isolation contract:
--   Application code must set app.current_user_id for each transaction, for example:
--   SELECT set_config('app.current_user_id', '<auth-user-uuid>', true);
--
-- RLS policies use that value to restrict PHI-bearing rows. Catalog tables are
-- intentionally global/read-only data and do not contain user health records.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE SCHEMA IF NOT EXISTS app;

CREATE OR REPLACE FUNCTION app.current_user_id()
RETURNS uuid
LANGUAGE sql
STABLE
AS $$
  SELECT NULLIF(current_setting('app.current_user_id', true), '')::uuid;
$$;

CREATE OR REPLACE FUNCTION app.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

CREATE TYPE profile_sex AS ENUM ('female', 'male', 'intersex', 'unknown');
CREATE TYPE lab_report_status AS ENUM (
  'draft',
  'uploaded',
  'processing',
  'pending_review',
  'confirmed',
  'failed',
  'archived'
);
CREATE TYPE lab_report_file_kind AS ENUM ('image', 'pdf');
CREATE TYPE extraction_artifact_status AS ENUM ('queued', 'processing', 'succeeded', 'failed');
CREATE TYPE biomarker_result_status AS ENUM ('pending_review', 'confirmed', 'rejected');
CREATE TYPE biomarker_result_flag AS ENUM ('low', 'normal', 'high', 'critical', 'unknown');
CREATE TYPE biomarker_result_source AS ENUM ('manual', 'ocr', 'llm', 'user_correction', 'import');

CREATE TABLE profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id uuid NOT NULL,
  display_name text NOT NULL,
  birth_date date,
  sex profile_sex NOT NULL DEFAULT 'unknown',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT profiles_owner_pair UNIQUE (id, owner_user_id)
);

CREATE INDEX profiles_owner_user_id_idx ON profiles (owner_user_id);

CREATE TRIGGER profiles_set_updated_at
BEFORE UPDATE ON profiles
FOR EACH ROW
EXECUTE FUNCTION app.set_updated_at();

CREATE TABLE biomarkers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  canonical_name text NOT NULL,
  category text NOT NULL,
  default_unit text,
  loinc_code text,
  description text,
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT biomarkers_slug_format CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$')
);

CREATE INDEX biomarkers_category_idx ON biomarkers (category);
CREATE INDEX biomarkers_active_idx ON biomarkers (active) WHERE active;

CREATE TRIGGER biomarkers_set_updated_at
BEFORE UPDATE ON biomarkers
FOR EACH ROW
EXECUTE FUNCTION app.set_updated_at();

CREATE TABLE biomarker_aliases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  biomarker_id uuid NOT NULL REFERENCES biomarkers (id) ON DELETE CASCADE,
  locale text NOT NULL DEFAULT 'en',
  alias text NOT NULL,
  normalized_alias text GENERATED ALWAYS AS (
    lower(btrim(regexp_replace(alias, '\s+', ' ', 'g')))
  ) STORED,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT biomarker_aliases_unique_alias UNIQUE (locale, normalized_alias)
);

CREATE INDEX biomarker_aliases_lookup_idx ON biomarker_aliases (locale, normalized_alias);

CREATE TABLE reference_ranges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  biomarker_id uuid NOT NULL REFERENCES biomarkers (id) ON DELETE CASCADE,
  sex profile_sex,
  min_age_years numeric(5, 2),
  max_age_years numeric(5, 2),
  lower_bound numeric,
  upper_bound numeric,
  unit text NOT NULL,
  source_label text NOT NULL,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT reference_ranges_bounds_order CHECK (
    lower_bound IS NULL OR upper_bound IS NULL OR lower_bound <= upper_bound
  ),
  CONSTRAINT reference_ranges_age_order CHECK (
    min_age_years IS NULL OR max_age_years IS NULL OR min_age_years <= max_age_years
  )
);

CREATE INDEX reference_ranges_biomarker_id_idx ON reference_ranges (biomarker_id);

CREATE TRIGGER reference_ranges_set_updated_at
BEFORE UPDATE ON reference_ranges
FOR EACH ROW
EXECUTE FUNCTION app.set_updated_at();

CREATE TABLE lab_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id uuid NOT NULL,
  profile_id uuid NOT NULL,
  report_date date NOT NULL,
  lab_provider text,
  status lab_report_status NOT NULL DEFAULT 'draft',
  source biomarker_result_source NOT NULL DEFAULT 'manual',
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT lab_reports_profile_owner_fk
    FOREIGN KEY (profile_id, owner_user_id)
    REFERENCES profiles (id, owner_user_id)
    ON DELETE CASCADE,
  CONSTRAINT lab_reports_owner_pair UNIQUE (id, owner_user_id)
);

CREATE INDEX lab_reports_owner_user_id_idx ON lab_reports (owner_user_id);
CREATE INDEX lab_reports_profile_date_idx ON lab_reports (profile_id, report_date DESC);
CREATE INDEX lab_reports_status_idx ON lab_reports (status);

CREATE TRIGGER lab_reports_set_updated_at
BEFORE UPDATE ON lab_reports
FOR EACH ROW
EXECUTE FUNCTION app.set_updated_at();

CREATE TABLE lab_report_files (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id uuid NOT NULL,
  lab_report_id uuid NOT NULL,
  kind lab_report_file_kind NOT NULL,
  page_number integer,
  storage_url text NOT NULL,
  mime_type text NOT NULL,
  size_bytes bigint,
  sha256_hash text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT lab_report_files_report_owner_fk
    FOREIGN KEY (lab_report_id, owner_user_id)
    REFERENCES lab_reports (id, owner_user_id)
    ON DELETE CASCADE,
  CONSTRAINT lab_report_files_page_positive CHECK (page_number IS NULL OR page_number > 0),
  CONSTRAINT lab_report_files_size_positive CHECK (size_bytes IS NULL OR size_bytes > 0),
  CONSTRAINT lab_report_files_hash_format CHECK (
    sha256_hash IS NULL OR sha256_hash ~ '^[a-f0-9]{64}$'
  ),
  CONSTRAINT lab_report_files_owner_pair UNIQUE (id, owner_user_id)
);

CREATE INDEX lab_report_files_owner_user_id_idx ON lab_report_files (owner_user_id);
CREATE INDEX lab_report_files_lab_report_id_idx ON lab_report_files (lab_report_id);
CREATE UNIQUE INDEX lab_report_files_report_page_idx
  ON lab_report_files (lab_report_id, page_number)
  WHERE page_number IS NOT NULL;
CREATE UNIQUE INDEX lab_report_files_hash_idx
  ON lab_report_files (owner_user_id, sha256_hash)
  WHERE sha256_hash IS NOT NULL;

CREATE TABLE extraction_artifacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id uuid NOT NULL,
  lab_report_id uuid NOT NULL,
  lab_report_file_id uuid,
  status extraction_artifact_status NOT NULL DEFAULT 'queued',
  provider text,
  model text,
  artifact_storage_url text,
  error_message text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT extraction_artifacts_report_owner_fk
    FOREIGN KEY (lab_report_id, owner_user_id)
    REFERENCES lab_reports (id, owner_user_id)
    ON DELETE CASCADE,
  CONSTRAINT extraction_artifacts_file_owner_fk
    FOREIGN KEY (lab_report_file_id, owner_user_id)
    REFERENCES lab_report_files (id, owner_user_id)
    ON DELETE SET NULL (lab_report_file_id)
);

CREATE INDEX extraction_artifacts_owner_user_id_idx ON extraction_artifacts (owner_user_id);
CREATE INDEX extraction_artifacts_lab_report_id_idx ON extraction_artifacts (lab_report_id);
CREATE INDEX extraction_artifacts_status_idx ON extraction_artifacts (status);

CREATE TRIGGER extraction_artifacts_set_updated_at
BEFORE UPDATE ON extraction_artifacts
FOR EACH ROW
EXECUTE FUNCTION app.set_updated_at();

CREATE TABLE biomarker_results (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id uuid NOT NULL,
  lab_report_id uuid NOT NULL,
  biomarker_id uuid REFERENCES biomarkers (id) ON DELETE SET NULL,
  source_file_id uuid,
  raw_name text NOT NULL,
  raw_value text,
  raw_unit text,
  value_numeric numeric,
  value_text text,
  normalized_value numeric,
  normalized_unit text,
  reference_lower numeric,
  reference_upper numeric,
  reference_unit text,
  flag biomarker_result_flag NOT NULL DEFAULT 'unknown',
  status biomarker_result_status NOT NULL DEFAULT 'pending_review',
  source biomarker_result_source NOT NULL DEFAULT 'manual',
  confidence numeric(5, 4),
  source_page integer,
  source_bbox jsonb,
  reviewed_by_user_id uuid,
  reviewed_at timestamptz,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT biomarker_results_report_owner_fk
    FOREIGN KEY (lab_report_id, owner_user_id)
    REFERENCES lab_reports (id, owner_user_id)
    ON DELETE CASCADE,
  CONSTRAINT biomarker_results_file_owner_fk
    FOREIGN KEY (source_file_id, owner_user_id)
    REFERENCES lab_report_files (id, owner_user_id)
    ON DELETE SET NULL (source_file_id),
  CONSTRAINT biomarker_results_value_present CHECK (
    value_numeric IS NOT NULL OR value_text IS NOT NULL OR raw_value IS NOT NULL
  ),
  CONSTRAINT biomarker_results_confidence_range CHECK (
    confidence IS NULL OR (confidence >= 0 AND confidence <= 1)
  ),
  CONSTRAINT biomarker_results_reference_bounds_order CHECK (
    reference_lower IS NULL OR reference_upper IS NULL OR reference_lower <= reference_upper
  ),
  CONSTRAINT biomarker_results_source_page_positive CHECK (
    source_page IS NULL OR source_page > 0
  )
);

CREATE INDEX biomarker_results_owner_user_id_idx ON biomarker_results (owner_user_id);
CREATE INDEX biomarker_results_lab_report_id_idx ON biomarker_results (lab_report_id);
CREATE INDEX biomarker_results_biomarker_id_idx ON biomarker_results (biomarker_id);
CREATE INDEX biomarker_results_status_idx ON biomarker_results (status);
CREATE INDEX biomarker_results_trend_idx
  ON biomarker_results (owner_user_id, biomarker_id, created_at)
  WHERE status = 'confirmed' AND biomarker_id IS NOT NULL;

CREATE TRIGGER biomarker_results_set_updated_at
BEFORE UPDATE ON biomarker_results
FOR EACH ROW
EXECUTE FUNCTION app.set_updated_at();

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE profiles FORCE ROW LEVEL SECURITY;

ALTER TABLE lab_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE lab_reports FORCE ROW LEVEL SECURITY;

ALTER TABLE lab_report_files ENABLE ROW LEVEL SECURITY;
ALTER TABLE lab_report_files FORCE ROW LEVEL SECURITY;

ALTER TABLE extraction_artifacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE extraction_artifacts FORCE ROW LEVEL SECURITY;

ALTER TABLE biomarker_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE biomarker_results FORCE ROW LEVEL SECURITY;

CREATE POLICY profiles_owner_access ON profiles
  FOR ALL
  USING (owner_user_id = app.current_user_id())
  WITH CHECK (owner_user_id = app.current_user_id());

CREATE POLICY lab_reports_owner_access ON lab_reports
  FOR ALL
  USING (owner_user_id = app.current_user_id())
  WITH CHECK (owner_user_id = app.current_user_id());

CREATE POLICY lab_report_files_owner_access ON lab_report_files
  FOR ALL
  USING (owner_user_id = app.current_user_id())
  WITH CHECK (owner_user_id = app.current_user_id());

CREATE POLICY extraction_artifacts_owner_access ON extraction_artifacts
  FOR ALL
  USING (owner_user_id = app.current_user_id())
  WITH CHECK (owner_user_id = app.current_user_id());

CREATE POLICY biomarker_results_owner_access ON biomarker_results
  FOR ALL
  USING (owner_user_id = app.current_user_id())
  WITH CHECK (owner_user_id = app.current_user_id());
