#!/usr/bin/env bash
set -e

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

echo "Ensure backend/.env exists and is populated (cp backend/.env.example backend/.env)"
if [ ! -f backend/.env ]; then
  if [ -f backend/.env.example ]; then
    cp backend/.env.example backend/.env
    echo "Created backend/.env from example."
  else
    echo "backend/.env.example missing — create backend/.env manually"
  fi
fi

echo "Activating venv..."
source venv/bin/activate

echo "Adding repo root to PYTHONPATH"
export PYTHONPATH="$REPO_ROOT:$PYTHONPATH"

echo "Starting uvicorn from repo root"
python -m uvicorn backend.app.main:app \
  --host 0.0.0.0 \
  --port 8000 \
  --reload \
  --reload-dir backend

