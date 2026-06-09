# Architecture

know-me is a **polyglot monorepo**: TypeScript for product surfaces (web + mobile) and Python for the extraction brain.

## High-level diagram

```mermaid
flowchart TB
  subgraph clients [Clients — TypeScript]
    mobile[Expo mobile]
    web[Next.js web]
  end

  subgraph extraction [services/extraction — Python]
    api[FastAPI API]
    worker[Async workers]
    pipeline[OCR + LLM + matcher]
  end

  subgraph data [Data layer]
    pg[(PostgreSQL)]
    redis[(Redis)]
    storage[(Object storage)]
  end

  mobile --> api
  web --> api
  api --> pg
  api --> redis
  api --> storage
  redis --> worker
  worker --> pipeline
  pipeline --> pg
```

## Repository layout

| Path                  | Role                                                    |
| --------------------- | ------------------------------------------------------- |
| `apps/web`            | Next.js dashboard — timeline, charts, extraction review |
| `apps/mobile`         | Expo app — camera capture and upload                    |
| `services/extraction` | FastAPI + workers — OCR, parsing, normalization         |
| `database`            | Postgres migrations, seed data, tenant contract         |
| `docs/`               | Architecture, privacy, and operational notes            |

A dedicated API package may be added later (`services/api`) if the HTTP surface grows beyond extraction concerns.

## API boundary

- Frontends call the Python service over **HTTPS REST**.
- OpenAPI from FastAPI can generate typed TypeScript clients (`openapi-typescript`, `orval`) when endpoints stabilize.
- **No shared runtime types** between Python and TypeScript — contracts live at the HTTP/OpenAPI layer.

## Core processing loop

1. Client uploads a lab report image (or PDF later).
2. API stores metadata and enqueues a background job.
3. Worker runs OCR → structured LLM extraction (Pydantic-validated JSON) → biomarker matching.
4. Results enter **pending review** until the user confirms (human-in-the-loop).
5. Confirmed values feed the timeline and metrics engine.

## Local infrastructure

`docker-compose.yml` provides PostgreSQL and Redis for development. `database/` contains the initial schema and biomarker seed data. Object storage (S3-compatible) is configured via environment variables when needed.

## Tenant and privacy foundation

Auth, profile ownership, storage paths, worker jobs, and database access must be designed as tenant-aware from the first data-model implementation. Even before a public beta, tests should prove that one user cannot read or mutate another user's reports, extraction artifacts, or biomarker results.

Prefer database-enforced isolation where practical, but do not rely on a vague "RLS later" milestone. The initial schema uses `app.current_user_id()` in RLS policies; API and worker transactions must set that value from the authenticated user before touching PHI-bearing rows. The API and worker layers should pass tenant context explicitly and avoid shared logs that include raw OCR text, lab values, patient names, or storage URLs.

## Build sequence (from product plan)

1. Auth/tenant model and storage boundaries (foundation for all PHI)
2. Manual entry + timeline on web (validate data model)
3. Extraction pipeline with pytest fixtures
4. Review UI
5. Metrics endpoints
6. Mobile capture
