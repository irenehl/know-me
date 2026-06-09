# Privacy and medical data handling

know-me processes **protected health information (PHI)** and personally identifiable health data. Treat every environment as sensitive, even during development.

## Principles

- **Minimum necessary** — collect and retain only what the product needs.
- **Human review** — do not auto-commit extracted lab values without user confirmation (especially in v1).
- **Encryption** — TLS in transit; encrypted storage at rest in production.
- **Tenant isolation** — users must only access their own profiles and lab data (row-level security in PostgreSQL).
- **No training on user data** without explicit, informed opt-in.
- **Deletion** — support user-requested deletion of reports, extracted values, and stored images.

## Development guidelines

- Never commit real lab report photos, patient names, or API keys.
- Use synthetic or redacted fixtures in tests.
- Keep `.env` local; reference `.env.example` for variable names only.
- Do not log raw OCR text or biomarker values in shared logging systems during early development.
- Set tenant context (`app.current_user_id`) before database reads/writes to PHI-bearing tables; RLS policies depend on it.

## Compliance context (not legal advice)

Depending on audience and hosting:

| Concern           | Considerations                                                             |
| ----------------- | -------------------------------------------------------------------------- |
| **HIPAA (US)**    | Business Associate Agreements with vendors; audit logging; access controls |
| **GDPR (EU)**     | Lawful basis, DPA, data residency, right to erasure                        |
| **General trust** | Clear privacy policy, retention limits, transparent AI extraction          |

Choose **data residency** (region) early if serving EU and US users from one product.

## Infrastructure choices

For production, prefer HIPAA-eligible or GDPR-ready providers (e.g. Supabase with BAA, AWS with BAA) even before formal certification — retrofitting is costly.

## Retention

Define and document:

- How long raw images are kept after user deletion
- Whether intermediate OCR blobs are purged after confirmation
- Backup and disaster-recovery retention windows

See `RAW_IMAGE_RETENTION_DAYS` in `.env.example` as a starting placeholder.
