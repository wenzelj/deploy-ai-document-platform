# AI Document Platform Install Bundle

This repository builds a thin Docker Compose install bundle for the AI document platform without shipping the full source repository or prebuilt application images. The bundle contains staged backend and frontend build contexts, and the recipient machine builds the application images locally during installation.

## What Is Included

- `docker-compose.yml`
- `.env.example`
- `install.sh`
- `build_bundle.sh`
- `frontend/` staged production build context after you generate a bundle
- `backend/` staged runtime build context after you generate a bundle
- `dist/ai-docs-install-bundle.tar.gz` after you generate a bundle

The runtime stack preserves parity with the current project deployment shape:

- frontend
- backend API
- Celery worker
- Postgres
- pgAdmin
- MinIO
- OpenSearch
- Redis
- RedisInsight
- Ollama
- Ollama model init sidecar

Only the application build contexts are bundled. The installer builds the app images locally and downloads third-party dependencies during `docker compose build`:

- Python packages are installed with `pip` inside the backend and worker image builds
- frontend npm packages are installed with `npm ci` inside the frontend image build
- third-party service images are pulled by Docker Compose from their registries during `docker compose up -d`

The backend staging step keeps the runtime artifact lean by excluding tests, docs, benchmarks, caches, and other non-runtime repo content.

## Recipient Prerequisites

- Docker Engine or Docker Desktop
- Docker Compose plugin (`docker compose`) or legacy `docker-compose`
- Internet access on the recipient machine for:
  - Docker image pulls for third-party services
  - Python package downloads from public package indexes during backend and worker builds
  - npm package downloads from public package indexes during frontend build
- Enough memory for OpenSearch and Ollama to start cleanly

OpenSearch remains pinned to `linux/amd64` because that is how the source project is currently configured.

## Install On The Recipient Machine

1. Download or extract the bundle contents.
2. Review `.env.example` and adjust values as needed.
3. Run:

```bash
cp .env.example .env
./install.sh
```

`install.sh` will:

- verify Docker and Docker Compose are installed
- create `.env` from `.env.example` if needed
- build the frontend, backend, and worker images locally
- start the stack with Docker Compose
- print `docker compose ps`

## Default Service URLs

- Frontend: `http://localhost:5173`
- Backend API: `http://localhost:8000`
- pgAdmin: `http://localhost:5050`
- MinIO API: `http://localhost:9000`
- MinIO Console: `http://localhost:9001`
- OpenSearch: `http://localhost:9200`
- RedisInsight: `http://localhost:5540`
- Ollama API: `http://localhost:11434`

## Stop, Restart, And Status

Start or restart:

```bash
docker compose up -d
```

Stop:

```bash
docker compose down
```

Show status:

```bash
docker compose ps
```

Show logs:

```bash
docker compose logs -f
```

## Regenerate The Bundle On The Source Machine

From this deploy repository:

```bash
./build_bundle.sh
```

This script will:

- stage a clean backend runtime build context from `/Users/wenzel/Documents/GitHub/ai-documant-platform`
- stage a clean frontend production build context from `/Users/wenzel/Documents/GitHub/ai-documant-platform`
- copy the deploy files into `dist/ai-docs-install/`
- create `dist/ai-docs-install-bundle.tar.gz`

You can override the defaults if needed:

```bash
APP_VERSION=1.0.1 SOURCE_REPO_DIR=/path/to/source/repo ./build_bundle.sh
```

## Important Notes And Assumptions

- The recipient does not need the full source repository to run the bundle.
- The bundle no longer ships `images.tar.gz` or any prebuilt application image archive.
- The installer uses Docker build isolation rather than a host Python virtual environment.
- Python dependencies are downloaded with `pip` inside the backend and worker container builds.
- Frontend dependencies are downloaded with `npm ci` inside the frontend container build.
- The staged app artifact is smaller than the full source repository, but it is still inspectable on the target machine.
- `VITE_API_BASE` is passed into the frontend Docker build. By default the bundle build copies the value from the source repo `.env`, or falls back to `http://localhost:8000`.
- The backend and worker services build from the same staged backend context; Compose differentiates their runtime behavior with the service `command`.
