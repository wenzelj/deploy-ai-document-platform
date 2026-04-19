#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

echo "==> Validating Docker installation"
if ! command -v docker >/dev/null 2>&1; then
  echo "Error: Docker is not installed or not available in PATH." >&2
  exit 1
fi

if docker compose version >/dev/null 2>&1; then
  COMPOSE_CMD=(docker compose)
elif command -v docker-compose >/dev/null 2>&1; then
  COMPOSE_CMD=(docker-compose)
else
  echo "Error: Docker Compose is not installed. Install the Docker Compose plugin or docker-compose." >&2
  exit 1
fi

if [[ ! -d frontend || ! -f frontend/Dockerfile ]]; then
  echo "Error: frontend build context is missing from ${SCRIPT_DIR}." >&2
  echo "Extract the full install bundle and try again." >&2
  exit 1
fi

if [[ ! -d backend || ! -f backend/Dockerfile ]]; then
  echo "Error: backend build context is missing from ${SCRIPT_DIR}." >&2
  echo "Extract the full install bundle and try again." >&2
  exit 1
fi

if [[ ! -f .env ]]; then
  echo "==> Creating .env from .env.example"
  cp .env.example .env
else
  echo "==> Reusing existing .env"
fi

echo "==> Building application images locally"
"${COMPOSE_CMD[@]}" build frontend backend worker

echo "==> Starting the Docker Compose stack"
"${COMPOSE_CMD[@]}" up -d

echo "==> Current service status"
"${COMPOSE_CMD[@]}" ps
