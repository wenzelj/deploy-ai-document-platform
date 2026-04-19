#!/usr/bin/env bash
set -euo pipefail

APP_VERSION="${APP_VERSION:-1.0.0}"
SOURCE_REPO_DIR="${SOURCE_REPO_DIR:-/Users/wenzel/Documents/GitHub/ai-documant-platform}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIST_DIR="${SCRIPT_DIR}/dist"
STAGE_DIR="${DIST_DIR}/ai-docs-install"
BUILD_ROOT="${DIST_DIR}/build"
TEMP_CONTEXT_DIR="${BUILD_ROOT}/tmp-context"
BACKEND_CONTEXT_DIR="${TEMP_CONTEXT_DIR}/backend"
FRONTEND_CONTEXT_DIR="${TEMP_CONTEXT_DIR}/frontend"
BUNDLE_ARCHIVE="${DIST_DIR}/ai-docs-install-bundle.tar.gz"
DEFAULT_VITE_API_BASE="http://localhost:8000"

echo "==> Preparing bundle directories"
rm -rf "${STAGE_DIR}" "${TEMP_CONTEXT_DIR}"
mkdir -p "${STAGE_DIR}" "${BACKEND_CONTEXT_DIR}/app" "${FRONTEND_CONTEXT_DIR}/src"

if [[ ! -d "${SOURCE_REPO_DIR}" ]]; then
  echo "Error: source repo directory not found: ${SOURCE_REPO_DIR}" >&2
  exit 1
fi

if [[ -f "${SOURCE_REPO_DIR}/.env" ]]; then
  VITE_API_BASE="$(grep -E '^VITE_API_BASE=' "${SOURCE_REPO_DIR}/.env" | tail -n 1 | cut -d= -f2- || true)"
else
  VITE_API_BASE=""
fi

if [[ -z "${VITE_API_BASE}" ]]; then
  VITE_API_BASE="${DEFAULT_VITE_API_BASE}"
fi

cleanup() {
  rm -rf "${TEMP_CONTEXT_DIR}"
}

trap cleanup EXIT

stage_backend_context() {
  echo "==> Preparing clean backend runtime context"

  cp "${SOURCE_REPO_DIR}/backend/alembic.ini" "${BACKEND_CONTEXT_DIR}/alembic.ini"
  cp "${SOURCE_REPO_DIR}/backend/entrypoint.sh" "${BACKEND_CONTEXT_DIR}/entrypoint.sh"
  cp -R "${SOURCE_REPO_DIR}/backend/alembic" "${BACKEND_CONTEXT_DIR}/alembic"

  find "${BACKEND_CONTEXT_DIR}/alembic" -type d -name "__pycache__" -prune -exec rm -rf {} +
  find "${BACKEND_CONTEXT_DIR}/alembic" -type f -name ".DS_Store" -delete

  find "${SOURCE_REPO_DIR}/backend/app" \
    \( -type d \( -name "__pycache__" -o -name ".pytest_cache" \) -prune \) -o \
    \( -type f \
      ! -name 'test_*.py' \
      ! -path '*/test_*.py' \
      ! -name '.DS_Store' \
      -print \) | while IFS= read -r src_path; do
      rel_path="${src_path#${SOURCE_REPO_DIR}/backend/}"
      dest_path="${BACKEND_CONTEXT_DIR}/${rel_path}"
      mkdir -p "$(dirname "${dest_path}")"
      cp "${src_path}" "${dest_path}"
    done

  grep -Ev '^(pytest|httpx|layoutparser)$' "${SOURCE_REPO_DIR}/backend/requirements.txt" > "${BACKEND_CONTEXT_DIR}/requirements.txt"

  cat > "${BACKEND_CONTEXT_DIR}/Dockerfile" <<'EOF'
FROM python:3.11

WORKDIR /app

COPY requirements.txt .

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        tesseract-ocr \
        tesseract-ocr-eng \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir -r requirements.txt

COPY alembic.ini .
COPY ./alembic ./alembic
COPY entrypoint.sh ./entrypoint.sh
COPY ./app ./app

ENTRYPOINT ["sh", "./entrypoint.sh"]
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
EOF

  cat > "${BACKEND_CONTEXT_DIR}/.dockerignore" <<'EOF'
__pycache__/
.pytest_cache/
*.pyc
.DS_Store
EOF
}

stage_frontend_context() {
  echo "==> Preparing clean frontend production context"

  for file in index.html nginx.conf package.json package-lock.json vite.config.js; do
    cp "${SOURCE_REPO_DIR}/frontend/${file}" "${FRONTEND_CONTEXT_DIR}/${file}"
  done

  find "${SOURCE_REPO_DIR}/frontend/src" \
    \( -type d \( -name "__pycache__" -o -name "node_modules" \) -prune \) -o \
    \( -type f ! -name '.DS_Store' -print \) | while IFS= read -r src_path; do
      rel_path="${src_path#${SOURCE_REPO_DIR}/frontend/}"
      dest_path="${FRONTEND_CONTEXT_DIR}/${rel_path}"
      mkdir -p "$(dirname "${dest_path}")"
      cp "${src_path}" "${dest_path}"
    done

  if [[ -d "${SOURCE_REPO_DIR}/frontend/public" ]]; then
    cp -R "${SOURCE_REPO_DIR}/frontend/public" "${FRONTEND_CONTEXT_DIR}/public"
    find "${FRONTEND_CONTEXT_DIR}/public" -type f -name '.DS_Store' -delete
  fi

  cat > "${FRONTEND_CONTEXT_DIR}/Dockerfile" <<'EOF'
FROM node:20-alpine AS build

WORKDIR /app

ARG VITE_API_BASE=http://localhost:8000
ENV VITE_API_BASE=$VITE_API_BASE

COPY package*.json ./

RUN npm ci

COPY . .

RUN npm run build

FROM nginx:1.27-alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
EOF

  cat > "${FRONTEND_CONTEXT_DIR}/.dockerignore" <<'EOF'
node_modules/
dist/
.DS_Store
EOF
}

stage_bundle_files() {
  echo "==> Staging distributable files"

  cp "${SCRIPT_DIR}/docker-compose.yml" "${STAGE_DIR}/docker-compose.yml"
  cp "${SCRIPT_DIR}/install.sh" "${STAGE_DIR}/install.sh"
  cp "${SCRIPT_DIR}/README.md" "${STAGE_DIR}/README.md"
  cp "${SCRIPT_DIR}/.gitignore" "${STAGE_DIR}/.gitignore"
  chmod +x "${STAGE_DIR}/install.sh"
  sed \
    -e "s/^APP_VERSION=.*/APP_VERSION=${APP_VERSION}/" \
    -e "s|^VITE_API_BASE=.*|VITE_API_BASE=${VITE_API_BASE}|" \
    "${SCRIPT_DIR}/.env.example" > "${STAGE_DIR}/.env.example"

  cp -R "${BACKEND_CONTEXT_DIR}" "${STAGE_DIR}/backend"
  cp -R "${FRONTEND_CONTEXT_DIR}" "${STAGE_DIR}/frontend"
  find "${STAGE_DIR}" -type f -name '.DS_Store' -delete
}

stage_backend_context
stage_frontend_context
stage_bundle_files

echo "==> Creating final bundle archive"
rm -f "${BUNDLE_ARCHIVE}"
tar -C "${DIST_DIR}" -czf "${BUNDLE_ARCHIVE}" "ai-docs-install"

echo "Bundle created:"
echo "  ${BUNDLE_ARCHIVE}"
echo
echo "The bundle includes staged app build contexts:"
echo "  ${STAGE_DIR}/frontend"
echo "  ${STAGE_DIR}/backend"
echo
echo "The installer will build app images locally and download third-party dependencies during docker compose build."
