Zinvest StockBot - initial scaffold

Quick start (local):
1. Create a branch:
   git checkout -b feature/infra-scaffold

2. Add files, commit, push:
   git add .
   git commit -m "chore: infra + backend scaffold"
   git push origin feature/infra-scaffold

3. Terraform (infra/):
   cd infra
   terraform init
   terraform plan -var="project_id=YOUR_GCP_PROJECT" -var="region=asia-south1"
   terraform apply -var="project_id=YOUR_GCP_PROJECT" -var="region=asia-south1"

4. Backend (local):
   cd backend
   cp .env.example .env
   # fill DATABASE_URL, GCP_PROJECT, KMS_* envs
   pip install -r requirements.txt
   uvicorn backend.app.main:app --reload --port 8000

Security:
- Do NOT commit secrets. Use GCP Secret Manager or a secure vault.
- Store per-user Zerodha credentials encrypted with envelope encryption via Cloud KMS.

Local dev helpers:
- Initialize DB: python3 backend/manage.py init-db
- Drop DB (dev): python3 backend/manage.py drop-db
- Run server: ./scripts/run_local.sh
- Run tests: ./scripts/run_tests.sh

Remember to edit backend/.env before starting.
