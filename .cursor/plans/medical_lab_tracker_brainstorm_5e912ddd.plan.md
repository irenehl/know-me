---
name: Medical Lab Tracker Brainstorm
overview: "A greenfield architecture brainstorm for know-me: a mobile-first + web SaaS that captures lab report photos, extracts structured biomarker data, normalizes it against a canonical catalog, and surfaces trends and insights over time."
todos:
  - id: decide-locale
    content: Pick initial lab report locales/formats (e.g. US Quest/LabCorp, LATAM formats) to seed alias catalog
    status: pending
  - id: scaffold-monorepo
    content: "Scaffold repo: FastAPI backend (Python) + Expo mobile + Next.js web"
    status: pending
  - id: biomarker-catalog
    content: Define biomarker schema and seed ~50 common markers with aliases and unit conversions
    status: pending
  - id: manual-entry-mvp
    content: Build web manual entry + timeline view to validate data model before OCR
    status: pending
  - id: extraction-pipeline
    content: Implement async OCR + LLM extraction worker with review UI
    status: pending
  - id: mobile-capture
    content: Build Expo camera capture, crop, and upload flow
    status: pending
  - id: metrics-charts
    content: Add biomarker detail page with trend charts and out-of-range flags
    status: pending
  - id: auth-multitenancy
    content: Add auth, RLS, and profile model for SaaS multi-tenancy
    status: pending
isProject: false
---

# know-me: Medical Lab Tracker — Technology & Flow Brainstorm

## Product vision

**know-me** turns lab report photos into a structured, longitudinal health record. The core loop:

```mermaid
flowchart LR
  capture[Capture photo] --> extract[Extract biomarkers]
  extract --> review[User review]
  review --> normalize[Normalize units]
  normalize --> store[Store in timeline]
  store --> match[Match to catalog]
  match --> metrics[Metrics and trends]
  metrics --> insights[Alerts and insights]
```



Unlike a generic notes app, the hard problems are **parsing messy PDFs/photos**, **normalizing units and reference ranges**, and **matching free-text lab names** ("Glucosa", "GLU", "Fasting glucose") to one canonical biomarker.

---

## Why Python (recommended backend language)

Python is an excellent choice for know-me — arguably **better than Node/TypeScript for the core backend**, because the hardest parts of this product (OCR, parsing, matching, metrics) sit squarely in Python's strengths.

**Where Python shines for this project:**


| Concern                  | Python tooling                                                                                                                                                                                     |
| ------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| API                      | [FastAPI](https://fastapi.tiangolo.com) — async, auto OpenAPI docs, Pydantic-native                                                                                                                |
| Structured extraction    | [Pydantic](https://docs.pydantic.dev) — validate LLM JSON, retry on schema errors                                                                                                                  |
| OCR / documents          | [pdfplumber](https://github.com/jsvine/pdfplumber), [pytesseract](https://github.com/madmaze/pytesseract), [EasyOCR](https://github.com/JaidedAI/EasyOCR), [Pillow](https://pillow.readthedocs.io) |
| LLM integration          | Official [OpenAI](https://github.com/openai/openai-python) / [Anthropic](https://github.com/anthropics/anthropic-sdk-python) SDKs                                                                  |
| Fuzzy biomarker matching | [RapidFuzz](https://github.com/maxbachmann/RapidFuzz) + [pg_trgm](https://www.postgresql.org/docs/current/pgtrgm.html)                                                                             |
| Embedding search         | [pgvector](https://github.com/pgvector/pgvector) + [sentence-transformers](https://www.sbert.net)                                                                                                  |
| Metrics / trends         | [pandas](https://pandas.pydata.org) for rollups, deltas, correlations                                                                                                                              |
| Async workers            | [Celery](https://docs.celeryq.dev) + Redis, or lighter [ARQ](https://arq-docs.helpmanual.io)                                                                                                       |
| ORM / migrations         | [SQLAlchemy 2](https://docs.sqlalchemy.org) + [Alembic](https://alembic.sqlalchemy.org)                                                                                                            |
| Testing extraction       | [pytest](https://docs.pytest.org) with fixture images — easy to snapshot expected JSON                                                                                                             |


**What stays non-Python:**

- **Mobile:** Expo (React Native) — camera UX has no good Python equivalent
- **Web dashboard:** Next.js — rich charts, fast iteration on UI
- Frontends talk to FastAPI via REST; FastAPI's OpenAPI spec can generate a typed TS client for both apps

**Tradeoffs to accept:**

- **Polyglot repo** — Python backend + TypeScript frontends (manageable with a clear API boundary)
- **No shared runtime types** — mitigate with OpenAPI codegen (`openapi-typescript`, `orval`) or hand-maintained API contracts
- **Deployment** — two runtimes (Python container + static/Node for Next.js); use Docker Compose locally, separate services in prod

**Not recommended:** trying to do the whole product in Python (e.g. Reflex, Django templates only) — you lose mobile camera quality and modern SaaS dashboard UX. The sweet spot is **Python for brain + TypeScript for face**.

---

## Recommended architecture (SaaS, mobile + web, Python backend)

```mermaid
flowchart TB
  subgraph clients [Clients TypeScript]
    mobile[Expo mobile]
    web[Next.js web]
  end

  subgraph backend [Python backend]
    api[FastAPI REST API]
    worker[Celery or ARQ workers]
    ocr[OCR and vision]
    parser[Pydantic extraction]
    matcher[Biomarker matcher]
    metrics[Metrics engine]
  end

  subgraph data [Data layer]
    pg[(Postgres)]
    s3[(Object storage)]
    redis[(Redis queue)]
  end

  mobile --> api
  web --> api
  api --> pg
  api --> s3
  api --> redis
  redis --> worker
  worker --> ocr
  ocr --> parser
  parser --> matcher
  matcher --> pg
  api --> metrics
  metrics --> pg
```



### Stack summary


| Layer               | Recommendation                                    | Rationale                                                         |
| ------------------- | ------------------------------------------------- | ----------------------------------------------------------------- |
| **Backend API**     | [FastAPI](https://fastapi.tiangolo.com)           | Python-native; async uploads; Pydantic models shared with workers |
| **Workers**         | Celery + Redis (or ARQ for simpler MVP)           | OCR/LLM jobs are long-running; keep off request thread            |
| **ORM**             | SQLAlchemy 2 + Alembic                            | Mature Postgres support; JSONB for raw OCR blobs                  |
| **Mobile**          | [Expo](https://expo.dev)                          | Camera, offline queue, push notifications                         |
| **Web**             | [Next.js](https://nextjs.org)                     | Charts, review UI, admin; consumes FastAPI OpenAPI                |
| **Database**        | PostgreSQL (Supabase or Neon)                     | RLS for multi-tenancy; pgvector for biomarker matching            |
| **Storage**         | S3-compatible (R2, Supabase Storage)              | Original images/PDFs for re-processing                            |
| **Auth**            | Supabase Auth or Clerk → JWT validated in FastAPI | Decouple auth from API; standard for SaaS                         |
| **Package manager** | [uv](https://docs.astral.sh/uv/)                  | Fast Python deps + lockfile; replaces pip/poetry friction         |


**Repo layout** (polyglot monorepo):

```
know-me/
├── backend/                 # Python — the core
│   ├── app/
│   │   ├── api/             # FastAPI routers (labs, upload, metrics)
│   │   ├── models/          # SQLAlchemy models
│   │   ├── schemas/         # Pydantic request/response + extraction schemas
│   │   ├── services/
│   │   │   ├── ocr/         # pdfplumber, tesseract, vision API clients
│   │   │   ├── extraction/  # LLM prompts + structured parse
│   │   │   ├── matching/    # aliases, rapidfuzz, pgvector
│   │   │   └── metrics/     # trends, rollups (pandas)
│   │   └── workers/         # Celery/ARQ tasks
│   ├── alembic/             # DB migrations
│   ├── tests/               # pytest + fixture lab report images
│   └── pyproject.toml
├── apps/
│   ├── mobile/              # Expo (TypeScript)
│   └── web/                 # Next.js (TypeScript)
└── openapi/                 # Generated spec → TS client for frontends
```

---

## Core user flows

### Flow 1: Capture and upload

1. User opens camera (mobile) or uploads file (web).
2. App compresses image, shows crop/rotate UI (lab reports are often skewed).
3. Upload to storage; create a `LabReport` record with status `processing`.
4. Push notification or in-app poll when done.

**UX details that matter:**

- Support **multi-page reports** (one photo per page or PDF upload).
- **Offline queue** on mobile — upload when back on Wi‑Fi.
- Show a **processing skeleton** with step progress: "Reading text → Extracting values → Matching biomarkers".

### Flow 2: Extraction pipeline (the brain)

Three-stage pipeline, each stage storable for debugging:

```mermaid
sequenceDiagram
  participant App
  participant API
  participant Worker
  participant Vision as VisionOCR
  participant LLM as StructuredLLM
  participant DB

  App->>API: Upload image
  API->>DB: LabReport status=processing
  API->>Worker: Enqueue job
  Worker->>Vision: OCR + layout
  Vision-->>Worker: Raw text + bounding boxes
  Worker->>LLM: Text + schema prompt
  LLM-->>Worker: JSON biomarkers
  Worker->>DB: Parsed results pending_review
  Worker->>App: Push notification
```



**Stage A — OCR / vision**

- **Primary:** GPT-4o / Claude vision or [Google Document AI](https://cloud.google.com/document-ai) for layout-aware extraction (tables are common on lab reports).
- **Fallback:** [Tesseract](https://github.com/tesseract-ocr/tesseract) or [AWS Textract](https://aws.amazon.com/textract/) for cost control on simple reports.
- Store raw OCR output — you will re-run extraction when models improve.

**Stage B — Structured extraction (LLM)**

- Prompt LLM with OCR text + a strict JSON schema:

```json
{
  "lab_name": "string",
  "report_date": "ISO date",
  "patient_name": "string?",
  "biomarkers": [
    {
      "raw_name": "Glucosa en ayunas",
      "value": 95,
      "unit": "mg/dL",
      "reference_range": "70-100",
      "flag": "normal|high|low|null"
    }
  ]
}
```

- Use **structured output** with **Pydantic models** — validate LLM JSON, retry on schema failure, log raw response for debugging.

**Stage C — Normalization and matching**

- Map `raw_name` → canonical biomarker ID via:
  1. **Alias table** (curated synonyms per locale, seeded as Python constants or DB rows)
  2. **Fuzzy match** ([RapidFuzz](https://github.com/maxbachmann/RapidFuzz) + pg_trgm)
  3. **Embedding similarity** ([sentence-transformers](https://www.sbert.net) + pgvector) for unknown names
- Convert units (custom Python conversion module — e.g. glucose mmol/L ↔ mg/dL; consider [pint](https://github.com/hgrecco/pint) for general unit math).
- Attach **reference ranges** from the report or from a default catalog (age/sex-aware later).

### Flow 3: Human-in-the-loop review

**Never auto-commit medical data without review** (especially v1).

1. Show side-by-side: original image crop + extracted table.
2. User can edit value, unit, biomarker mapping, date.
3. Confirm → status `confirmed` → enters timeline.

This step also generates **training signal**: corrected mappings improve alias table and matcher.

### Flow 4: Timeline, matching, and metrics

**Timeline view:** all lab reports chronologically; drill into one report.

**Biomarker-centric view:** pick "HbA1c" → sparkline over 2 years across different labs.

**Metrics engine (v1):**

- Trend lines (value over time)
- Delta since last test (% change)
- Out-of-range flags vs reference range
- Rolling averages (3/6/12 month)

**Metrics engine (v2+):**

- Correlation hints ("when LDL dropped, HDL rose")
- Goal tracking (user sets targets)
- Export for doctor visits (PDF summary)

**Matching existing data:**

- Dedupe by `(user, report_date, lab_provider)` + fuzzy biomarker overlap
- If re-upload of same report: prompt "Looks like you already have results from 2024-03-15 — merge or keep both?"

---

## Data model (conceptual)

```mermaid
erDiagram
  User ||--o{ Profile : has
  Profile ||--o{ LabReport : owns
  LabReport ||--o{ BiomarkerResult : contains
  BiomarkerResult }o--|| Biomarker : maps_to
  Biomarker ||--o{ BiomarkerAlias : has
  Biomarker ||--o{ ReferenceRange : has

  User {
    uuid id
    string email
  }
  Profile {
    uuid id
    string name
    date birthdate
    string sex
  }
  LabReport {
    uuid id
    date report_date
    string lab_provider
    string status
    string image_url
    jsonb raw_extraction
  }
  BiomarkerResult {
    uuid id
    float value
    string unit
    string raw_name
    string flag
  }
  Biomarker {
    uuid id
    string canonical_name
    string loinc_code
    string category
  }
```



**Key tables:**

- `biomarkers` — canonical catalog (~100–200 common ones for MVP; expand over time)
- `biomarker_aliases` — "GLU", "Glucosa", "Fasting Glucose" → same ID
- `unit_conversions` — deterministic conversion rules
- `lab_reports` — metadata + processing state + raw OCR
- `biomarker_results` — normalized values linked to report + biomarker

Consider **[LOINC](https://loinc.org)** codes for interoperability — not required for MVP but valuable for SaaS credibility and future EHR export.

---

## OCR / AI strategy and cost control


| Approach                                 | Pros                                      | Cons                           |
| ---------------------------------------- | ----------------------------------------- | ------------------------------ |
| **LLM vision end-to-end** (photo → JSON) | Simplest pipeline, handles varied layouts | Cost per image; less auditable |
| **OCR + LLM text** (recommended)         | Cheaper retries; store intermediate text  | Two steps to maintain          |
| **Document AI / Textract**               | Strong on tables                          | Vendor lock-in; per-page cost  |
| **On-device OCR**                        | Privacy, offline                          | Weaker on complex layouts      |


**Recommended for MVP:** OCR + LLM structured extraction, with LLM vision as fallback when OCR confidence is low.

**Cost levers:**

- Cache by image hash (don't re-process duplicates)
- Tier models: fast/cheap for easy reports, premium for messy ones
- Batch re-processing when you upgrade models

---

## Privacy, compliance, and trust (critical for SaaS)

Medical data requires deliberate design:

- **Encryption:** at rest (storage + DB) and in transit (TLS)
- **Row-level security:** users only see their profiles' data ([Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) pattern)
- **Data residency:** pick region upfront (EU vs US) if targeting globally
- **HIPAA / GDPR:** if US healthcare providers or EU users → BAA with vendors, DPA, consent flows, data deletion, audit logs
- **No training on user data** without explicit opt-in
- **Original images:** let users delete; define retention policy

For early MVP as a product, use HIPAA-eligible infrastructure (Supabase Pro + BAA, AWS with BAA) even before you need formal certification — migration is painful later.

---

## MVP scope vs later phases

### Phase 1 — MVP (prove the loop)

- **FastAPI backend:** upload endpoint, lab CRUD, metrics endpoint, Celery/ARQ worker
- Expo mobile: camera capture + upload
- Next.js web: timeline + one biomarker chart + extraction review screen
- Auth (email + Google via Supabase/Clerk; JWT in FastAPI)
- Single profile per user
- Python OCR + LLM extraction pipeline with Pydantic validation
- ~50 common biomarkers with aliases (English + Spanish if relevant to you)
- Basic trend chart on web (Recharts); metrics computed in Python API

### Phase 2 — Product polish

- Multi-profile (family)
- PDF upload
- Reference range alerts + notifications
- Biomarker search and categories (lipid panel, CBC, thyroid, etc.)
- Export PDF for doctor
- Improved matcher with embedding search + admin alias editor

### Phase 3 — SaaS growth

- Subscription (Stripe)
- Lab provider templates (pre-built parsers for major chains)
- FHIR / LOINC export
- API for integrations (Apple Health read-only is tricky for labs — usually manual)
- Optional clinician sharing link (time-limited, read-only)

---

## Tech alternatives worth knowing


| Decision          | Option A (recommended) | Option B                                                                 |
| ----------------- | ---------------------- | ------------------------------------------------------------------------ |
| Backend           | FastAPI (Python)       | Django + DRF (more batteries, heavier)                                   |
| Workers           | Celery + Redis         | ARQ (lighter), or Temporal for complex workflows                         |
| Mobile            | Expo                   | Flutter                                                                  |
| Web               | Next.js                | Vite + React SPA (simpler if no SSR needed)                              |
| ORM               | SQLAlchemy 2           | SQLModel (Pydantic + SQLAlchemy hybrid)                                  |
| Python packaging  | uv                     | Poetry                                                                   |
| Vector search     | pgvector               | Pinecone                                                                 |
| Full-stack Python | —                      | Only if skipping mobile: FastAPI + HTMX (not recommended for your goals) |


**Django note:** viable if you want admin UI for biomarker catalog out of the box, but FastAPI is leaner for an API-first SaaS with separate mobile/web clients.

---

## Risks and mitigations


| Risk                              | Mitigation                                                     |
| --------------------------------- | -------------------------------------------------------------- |
| OCR errors on bad photos          | Crop/rotate UI; confidence scores; mandatory review step       |
| Inconsistent lab formats globally | Start with 2–3 report formats you use; expand via templates    |
| Unit mismatch corrupts trends     | Strict unit normalization; block chart if unit unknown         |
| SaaS compliance burden            | HIPAA-ready infra from start; legal review before launch       |
| LLM hallucinating values          | Schema validation; cross-check numeric patterns; show raw text |
| User trust                        | Transparent extraction; always show source image               |


---

## Suggested first build sequence

1. **FastAPI skeleton + Postgres schema** — SQLAlchemy models, Alembic migrations, biomarker catalog seed script in `[backend/](backend/)`
2. **Manual entry API + web form** — validate data model before OCR complexity
3. **Python extraction pipeline** — Celery task: image → OCR → Pydantic parse → match; pytest with sample lab images
4. **Review UI on web** — side-by-side image + editable extracted table
5. **Metrics endpoint** — Python computes trends; web renders chart
6. **Expo mobile** — camera capture, calls same upload API
7. **Auth + multi-tenant RLS** — before any public beta

Starting in Python lets you iterate fastest on the hardest problem (extraction accuracy) with pytest fixtures before building mobile UI.