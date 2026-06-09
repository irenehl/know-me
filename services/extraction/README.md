# know-me extraction service

Python service for lab report **OCR**, **LLM structured extraction**, and **biomarker normalization**. This package is intentionally minimal at scaffold time — only health checks and configuration hooks are implemented.

## Stack

- **FastAPI** — HTTP API (upload, status, review callbacks later)
- **Pydantic** — extraction schemas and validation
- **uv** — dependency management and virtualenv
- **pytest** — extraction fixture tests (to be added with sample images)

Workers (Celery/ARQ) and database models will live here as the pipeline is built.

## Setup

From the repository root:

```bash
cd services/extraction
uv sync --extra dev
```

Copy environment variables from the root `.env.example` (or symlink `.env`).

## Run API (development)

```bash
uv run know-me-extraction
# or
uv run uvicorn know_me_extraction.main:app --reload --host 0.0.0.0 --port 8000
```

Health check: `GET http://localhost:8000/health`

## Tests

```bash
uv run pytest
```

## Privacy note

Do not commit real lab report images, patient identifiers, or API keys. Use synthetic fixtures in `tests/fixtures/` when adding extraction tests.
