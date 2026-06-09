# know-me

**know-me** turns lab report photos into a structured, longitudinal health record. Users capture or upload reports; a Python extraction service parses biomarkers; web and mobile clients surface timelines, trends, and review flows.

> **Medical data warning:** This software handles sensitive health information. Follow [docs/privacy.md](docs/privacy.md). Do not use production patient data in local development without proper safeguards.

## Architecture

| Layer                    | Technology           | Location               |
| ------------------------ | -------------------- | ---------------------- |
| Web dashboard            | Next.js (TypeScript) | `apps/web`             |
| Mobile app               | Expo (TypeScript)    | `apps/mobile`          |
| Extraction API & workers | FastAPI (Python)     | `services/extraction`  |
| Database                 | PostgreSQL           | Docker Compose locally |
| Job queue                | Redis                | Docker Compose locally |

See [docs/architecture.md](docs/architecture.md) for diagrams and build sequence.

## Prerequisites

- [Node.js](https://nodejs.org/) 20+
- [pnpm](https://pnpm.io/) 10+
- [uv](https://docs.astral.sh/uv/) (Python package manager)
- [Docker](https://www.docker.com/) (for local Postgres and Redis)

## Quick start

### 1. Clone and configure environment

```bash
cp .env.example .env
# Edit .env — use local-only passwords; never commit real secrets.
```

### 2. Start local infrastructure

```bash
docker compose up -d
```

### 3. TypeScript workspace

```bash
pnpm install
pnpm typecheck
```

### 4. Python extraction service

```bash
cd services/extraction
uv sync --extra dev
uv run pytest
uv run know-me-extraction   # http://localhost:8000/health
```

### 5. Client apps (placeholders)

`apps/web` and `apps/mobile` are package placeholders. Initialize Next.js and Expo when starting UI work:

```bash
pnpm --filter @know-me/web dev      # after Next.js scaffold
pnpm --filter @know-me/mobile dev   # after Expo scaffold
```

## Monorepo scripts

| Command                                   | Description                       |
| ----------------------------------------- | --------------------------------- |
| `pnpm install`                            | Install TS workspace dependencies |
| `pnpm typecheck`                          | Typecheck all TS packages         |
| `pnpm lint`                               | Lint all TS packages              |
| `pnpm format:check`                       | Check formatting with Prettier    |
| `docker compose up -d`                    | Start Postgres + Redis            |
| `cd services/extraction && uv run pytest` | Run Python tests                  |

## Project status

This repository is in **initial configuration** only:

- Docker Compose for Postgres and Redis
- pnpm workspace with web/mobile placeholders
- Minimal FastAPI health endpoint in the extraction service
- Privacy and architecture documentation

Feature work (biomarker catalog, OCR pipeline, auth, UI) follows the plan in `.cursor/plans/`.

## License

TBD.
