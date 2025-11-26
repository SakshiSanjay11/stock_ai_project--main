#!/usr/bin/env bash
# filepath: scripts/run_tests.sh
set -euo pipefail
if [ -d "venv" ]; then
  source venv/bin/activate
fi
echo "Running pytest from backend/..."
cd backend
python3 manage.py test
