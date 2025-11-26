#!/usr/bin/env bash
set -euo pipefail

BRANCH_NAME="${1:-feature/infra-scaffold}"
REMOTE="${2:-origin}"

echo "Creating scaffold files and committing on branch: $BRANCH_NAME"

# Create directories
mkdir -p infra backend/database backend/app backend/app/schemas backend/app/routers scripts

# infra/main.tf
cat > infra/main.tf <<'EOF'
terraform {
  required_providers {
    google = { source = "hashicorp/google" }
  }
  required_version = ">= 1.0"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "enable" {
  for_each = toset([
    "compute.googleapis.com",
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "redis.googleapis.com",
    "secretmanager.googleapis.com",
    "cloudkms.googleapis.com",
    "cloudbuild.googleapis.com",
    "iam.googleapis.com"
  ])
  service = each.key
  disable_on_destroy = false
}

resource "google_service_account" "app" {
  account_id   = "zinvest-app-sa"
  display_name = "Zinvest App Service Account"
}

resource "google_kms_key_ring" "kr" {
  name     = var.kms_key_ring
  location = var.region
}

resource "google_kms_crypto_key" "ck" {
  name            = var.kms_key_name
  key_ring        = google_kms_key_ring.kr.id
  rotation_period = "2592000s"
}

resource "google_sql_database_instance" "postgres" {
  name             = var.sql_instance_name
  database_version = "POSTGRES_15"
  region           = var.region

  settings {
    tier = var.sql_tier
    ip_configuration { ipv4_enabled = false }
  }
}

resource "google_sql_database" "db" {
  name     = var.sql_database_name
  instance = google_sql_database_instance.postgres.name
}

resource "google_redis_instance" "redis" {
  name           = var.redis_instance_name
  tier           = "BASIC"
  memory_size_gb = var.redis_memory_gb
  region         = var.region
  authorized_network = var.authorized_network
}

output "sql_instance_connection_name" {
  value = google_sql_database_instance.postgres.connection_name
}

output "kms_key_name" {
  value = google_kms_crypto_key.ck.id
}

output "redis_host" {
  value = google_redis_instance.redis.host
}
EOF

# infra/variables.tf
cat > infra/variables.tf <<'EOF'
variable "project_id" { type = string }
variable "region" { type = string, default = "asia-south1" }
variable "kms_key_ring" { type = string, default = "zinvest-keyring" }
variable "kms_key_name" { type = string, default = "zinvest-key" }
variable "sql_instance_name" { type = string, default = "zinvest-postgres" }
variable "sql_database_name" { type = string, default = "zinvest_db" }
variable "sql_tier" { type = string, default = "db-f1-micro" }
variable "redis_instance_name" { type = string, default = "zinvest-redis" }
variable "redis_memory_gb" { type = number, default = 1 }
variable "authorized_network" { type = string, default = null }
EOF

# infra/outputs.tf
cat > infra/outputs.tf <<'EOF'
output "project_id" { value = var.project_id }
output "region" { value = var.region }
EOF

# backend/requirements.txt
cat > backend/requirements.txt <<'EOF'
fastapi
uvicorn[standard]
sqlalchemy
asyncpg
alembic
psycopg2-binary
google-cloud-kms
redis
python-dotenv
httpx
cryptography
PyCryptodome
EOF

# backend/Dockerfile
cat > backend/Dockerfile <<'EOF'
FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
ENV PYTHONUNBUFFERED=1
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
EOF

# backend/.env.example
cat > backend/.env.example <<'EOF'
# Copy to .env and fill values. DO NOT commit secrets.

DATABASE_URL=postgresql+asyncpg://USER:PASSWORD@/DBNAME?host=/cloudsql/CONNECTION_NAME
GCP_PROJECT=your-gcp-project
KMS_KEY_RING=zinvest-keyring
KMS_KEY_NAME=zinvest-key
REDIS_HOST=localhost
REDIS_PORT=6379
GEMINI_API_KEY=
YAHOO_API_KEY=
EOF

# backend/database/schema.sql
cat > backend/database/schema.sql <<'EOF'
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email VARCHAR(255) UNIQUE NOT NULL,
  phone VARCHAR(20),
  password_hash VARCHAR(255),
  full_name VARCHAR(255),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE broker_accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  broker VARCHAR(50) NOT NULL,
  encrypted_dek BYTEA NOT NULL,
  encrypted_credentials BYTEA NOT NULL,
  token_expiry TIMESTAMP,
  status VARCHAR(50) DEFAULT 'active',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE groups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(255) NOT NULL,
  created_by UUID NOT NULL REFERENCES users(id),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE group_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES users(id),
  text TEXT NOT NULL,
  message_type VARCHAR(50) DEFAULT 'text',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
EOF

# backend/app/__init__.py
cat > backend/app/__init__.py <<'EOF'
# package marker for backend.app
EOF

# backend/app/main.py
cat > backend/app/main.py <<'EOF'
from fastapi import FastAPI
from . import kms_utils
from backend.app.routers import chat
from backend.app.websocket_manager import manager

app = FastAPI(title="Zinvest StockBot Backend")

app.include_router(chat.router)

@app.on_event("startup")
async def startup_event():
    try:
        await manager.start_redis_listener()
    except Exception:
        pass

@app.get("/health")
async def health():
    return {"status": "ok"}
EOF

# backend/app/kms_utils.py
cat > backend/app/kms_utils.py <<'EOF'
import os
from google.cloud import kms_v1
from Crypto.Cipher import AES
from Crypto.Random import get_random_bytes
import base64
import json

KMS_PROJECT = os.getenv("GCP_PROJECT")
KMS_LOCATION = os.getenv("KMS_LOCATION", "global")
KMS_KEY_RING = os.getenv("KMS_KEY_RING", "zinvest-keyring")
KMS_KEY_NAME = os.getenv("KMS_KEY_NAME", "zinvest-key")

_client = kms_v1.KeyManagementServiceClient()
_key_name = _client.crypto_key_path(KMS_PROJECT, KMS_LOCATION, KMS_KEY_RING, KMS_KEY_NAME)

def generate_dek_and_encrypt():
    dek = get_random_bytes(32)
    resp = _client.encrypt(request={"name": _key_name, "plaintext": dek})
    encrypted_dek = resp.ciphertext
    return dek, encrypted_dek

def decrypt_dek(encrypted_dek: bytes) -> bytes:
    resp = _client.decrypt(request={"name": _key_name, "ciphertext": encrypted_dek})
    return resp.plaintext

def encrypt_payload_with_dek(dek: bytes, payload: dict) -> bytes:
    iv = get_random_bytes(12)
    cipher = AES.new(dek, AES.MODE_GCM, nonce=iv)
    plaintext = json.dumps(payload).encode("utf-8")
    ciphertext, tag = cipher.encrypt_and_digest(plaintext)
    blob = iv + tag + ciphertext
    return base64.b64encode(blob)

def decrypt_payload_with_dek(dek: bytes, encrypted_blob: bytes) -> dict:
    raw = base64.b64decode(encrypted_blob)
    iv = raw[:12]; tag = raw[12:28]; ciphertext = raw[28:]
    cipher = AES.new(dek, AES.MODE_GCM, nonce=iv)
    plaintext = cipher.decrypt_and_verify(ciphertext, tag)
    return json.loads(plaintext)
EOF

# backend/app/llm_orchestrator.py
cat > backend/app/llm_orchestrator.py <<'EOF'
import os
import re
import json
import logging
from enum import Enum
from typing import Optional, List, Dict
import httpx
import datetime
import redis.asyncio as aioredis

logger = logging.getLogger(__name__)

REDIS_URL = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", 6379))
redis_client = aioredis.Redis(host=REDIS_URL, port=REDIS_PORT, decode_responses=True)

class LLMContext(Enum):
    ONE_TO_ONE = "1to1_ai_chat"
    GROUP_MENTION = "group_@mention"
    GROUP_COMMAND = "group_command"
    CHART_REQUEST = "chart_request"

class LocalIntentClassifier:
    @staticmethod
    def classify(text: str):
        if re.search(r"^(?:show|display|chart)\s+([A-Z0-9:.]+)", text, re.I):
            return "chart", {}
        if re.search(r"^(?:price|quote)\s+([A-Z0-9:.]+)", text, re.I):
            return "price", {}
        if re.search(r"^compare\s+", text, re.I):
            syms = re.findall(r"[A-Z0-9:.]{1,20}", text.upper())
            return "compare", {"symbols": syms}
        if re.search(r"^(?:buy|sell|place order)", text, re.I):
            m = re.search(r"(buy|sell)\s+(\d+)\s+([A-Z0-9:.]+)", text, re.I)
            if m:
                return "order", {"side": m.group(1).lower(), "quantity": int(m.group(2)), "symbol": m.group(3)}
        if re.search(r"^(?:forecast|predict)\s+", text, re.I):
            return "forecast", {}
        return "unknown", {}

class LLMOrchestrator:
    def __init__(self):
        self.gemini_api_key = os.getenv("GEMINI_API_KEY")
        self.gemini_model = os.getenv("GEMINI_MODEL", "gemini-1.5-pro")
        self.max_context_tokens = int(os.getenv("LLM_MAX_TOKENS", 2048))
        self.rate_limit_per_user_per_hour = int(os.getenv("LLM_RATE_LIMIT_PER_HOUR", 30))

    async def check_rate_limit(self, user_id: str) -> bool:
        key = f"llm_calls:{user_id}:{datetime.datetime.utcnow().strftime('%Y%m%d%H')}"
        calls = await redis_client.incr(key)
        if calls == 1:
            await redis_client.expire(key, 3600)
        if calls > self.rate_limit_per_user_per_hour:
            logger.warning("LLM rate limit exceeded for user %s", user_id)
            return False
        return True

    async def should_invoke_llm(self, context: LLMContext, message: str, user_id: str) -> bool:
        if context == LLMContext.ONE_TO_ONE:
            return await self.check_rate_limit(user_id)
        if context == LLMContext.GROUP_MENTION:
            if "@zinvest" not in message:
                return False
            return await self.check_rate_limit(user_id)
        if context == LLMContext.GROUP_COMMAND:
            if re.match(r"^/(forecast|suggest|analyze|predict)", message):
                return await self.check_rate_limit(user_id)
            return False
        if context == LLMContext.CHART_REQUEST:
            return False
        return False

    async def invoke_gemini(self, message: str, context: LLMContext, user_id: str, group_id: Optional[str] = None) -> Dict:
        if not await self.check_rate_limit(user_id):
            return {"status":"rate_limited", "error":"rate limit reached"}

        intent, _ = LocalIntentClassifier.classify(message)
        if intent in ["chart", "price", "compare"]:
            return {"status":"local", "intent": intent}

        system_prompt = (
            "You are @zinvest, an AI assistant. Respond only with JSON function-calls when asked to place orders "
            "or return structured objects for forecast/compare/suggest. Always include risk disclaimers."
        )

        payload = {
            "model": self.gemini_model,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": message}
            ],
            "max_tokens": self.max_context_tokens,
            "temperature": 0.7
        }

        headers = {"x-goog-api-key": self.gemini_api_key} if self.gemini_api_key else {}

        try:
            async with httpx.AsyncClient(timeout=10.0) as client:
                url = f"https://generativelanguage.googleapis.com/v1beta/models/{self.gemini_model}:generateContent"
                r = await client.post(url, json=payload, headers=headers)
                r.raise_for_status()
                data = r.json()
        except Exception as e:
            logger.error("Gemini call failed: %s", e)
            return {"status":"error", "error": str(e)}

        try:
            parts = data.get("candidates", [])[0].get("content", [])[0].get("text")
            if not parts:
                return {"status":"error","error":"empty_response"}
            function_call = json.loads(parts)
        except Exception as e:
            logger.error("LLM response parse error: %s", e)
            return {"status":"error","error":"invalid_json"}

        if not self.validate_function_schema(function_call):
            return {"status":"error","error":"invalid_schema"}

        await self.log_llm_call(user_id, message, function_call, data.get("usageMetadata",{}).get("totalTokenCount",0))
        return {"status":"success", "function_call": function_call, "tokens_used": data.get("usageMetadata",{}).get("totalTokenCount",0)}

    def validate_function_schema(self, function_call: Dict) -> bool:
        if not isinstance(function_call, dict) or "action" not in function_call:
            return False
        action = function_call.get("action")
        if action == "place_order":
            return all(k in function_call for k in ("broker","symbol","side","quantity","type"))
        if action == "forecast":
            return "symbol" in function_call and "days" in function_call
        if action == "compare":
            return "symbols" in function_call and isinstance(function_call["symbols"], list)
        if action == "suggest_goal":
            return all(k in function_call for k in ("goal_text","target_amount","timeline_months"))
        return False

    async def log_llm_call(self, user_id: str, message: str, llm_response: Dict, tokens_used: int):
        logger.info("LLM CALL user=%s tokens=%d action=%s", user_id, tokens_used, llm_response.get("action"))
EOF

# backend/app/websocket_manager.py
cat > backend/app/websocket_manager.py <<'EOF'
import asyncio
import os
import json
import logging
from typing import Dict, List
from fastapi import WebSocket
import redis.asyncio as aioredis

logger = logging.getLogger(__name__)

REDIS_HOST = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", 6379))
redis_client = aioredis.Redis(host=REDIS_HOST, port=REDIS_PORT, decode_responses=True)

class ConnectionManager:
    def __init__(self):
        self.active_connections: Dict[str, List[Dict]] = {}
        self._redis_listening_task = None

    async def connect(self, websocket: WebSocket, group_id: str, user_id: str):
        await websocket.accept()
        self.active_connections.setdefault(group_id, []).append({"websocket": websocket, "user_id": user_id})
        await redis_client.hset(f"group_presence:{group_id}", user_id, "online")
        await redis_client.expire(f"group_presence:{group_id}", 3600)
        logger.info("User %s connected to group %s", user_id, group_id)

    async def disconnect(self, group_id: str, user_id: str):
        conns = self.active_connections.get(group_id, [])
        self.active_connections[group_id] = [c for c in conns if c["user_id"] != user_id]
        await redis_client.hdel(f"group_presence:{group_id}", user_id)
        logger.info("User %s disconnected from group %s", user_id, group_id)

    async def broadcast_to_group(self, group_id: str, message: Dict):
        conns = self.active_connections.get(group_id, [])
        payload = json.dumps(message, default=str)
        for conn in conns:
            try:
                await conn["websocket"].send_text(payload)
            except Exception as e:
                logger.warning("Failed sending to %s: %s", conn.get("user_id"), e)

    async def publish(self, group_id: str, message: Dict):
        channel = f"group:{group_id}"
        await redis_client.publish(channel, json.dumps(message, default=str))

    async def start_redis_listener(self):
        if self._redis_listening_task:
            return
        self._redis_listening_task = asyncio.create_task(self._redis_subscriber_loop())

    async def _redis_subscriber_loop(self):
        pubsub = redis_client.pubsub()
        await pubsub.psubscribe("group:*")
        logger.info("Subscribed to redis group:* channels")
        async for item in pubsub.listen():
            if item is None:
                continue
            if item.get("type") in ("message", "pmessage"):
                data = item.get("data")
                try:
                    msg = json.loads(data)
                except Exception:
                    continue
                channel = item.get("channel") or item.get("pattern")
                if isinstance(channel, bytes):
                    channel = channel.decode()
                if channel and ":" in channel:
                    _, group_id = channel.split(":", 1)
                    await self.broadcast_to_group(group_id, msg)

manager = ConnectionManager()
EOF

# backend/app/schemas/ws.py
cat > backend/app/schemas/ws.py <<'EOF'
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime

class WSMessage(BaseModel):
    type: str
    message_id: Optional[str]
    group_id: str
    sender_id: str
    sender_name: Optional[str]
    text: Optional[str]
    mentions: Optional[List[str]] = []
    commands: Optional[List[str]] = []
    timestamp: Optional[datetime]

class WSOrderNotification(BaseModel):
    type: str = "order_placed"
    group_id: str
    user_id: str
    user_name: str
    order_id: str
    broker_order_id: Optional[str]
    symbol: str
    side: str
    quantity: int
    status: str
    timestamp: Optional[datetime]
EOF

# backend/app/routers/chat.py
cat > backend/app/routers/chat.py <<'EOF'
from fastapi import APIRouter, WebSocket, WebSocketDisconnect, Depends, HTTPException
import json
from backend.app.websocket_manager import manager
from backend.app.schemas.ws import WSMessage
import logging

router = APIRouter()
logger = logging.getLogger(__name__)

from backend.app.auth import get_current_user_ws  # placeholder; implement later

@router.websocket("/ws/group/{group_id}")
async def websocket_endpoint(websocket: WebSocket, group_id: str):
    db = None
    try:
        user = await get_current_user_ws(websocket, db)
    except Exception:
        await websocket.close(code=1008)
        return

    await manager.connect(websocket, group_id, user["id"])

    try:
        while True:
            data = await websocket.receive_text()
            try:
                payload = json.loads(data)
            except Exception:
                payload = {"text": data}
            ws_msg = WSMessage(
                type="message",
                message_id=None,
                group_id=group_id,
                sender_id=user["id"],
                sender_name=user.get("full_name"),
                text=payload.get("text"),
                mentions=payload.get("mentions", []),
                commands=payload.get("commands", []),
                timestamp=None
            )
            await manager.broadcast_to_group(group_id, ws_msg.dict())
            await manager.publish(group_id, ws_msg.dict())

    except WebSocketDisconnect:
        await manager.disconnect(group_id, user["id"])
    except Exception as e:
        logger.exception("WebSocket error: %s", e)
        await manager.disconnect(group_id, user["id"])
EOF

# README.md
cat > README.md <<'EOF'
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
EOF

# .gitignore
cat > .gitignore <<'EOF'
__pycache__/
*.pyc
.env
.env.local
*.sqlite3
.vscode/
.terraform/
*.tfstate
*.tfstate.backup
.envrc
.DS_Store
EOF

# Make script executable
chmod +x scripts/bootstrap_scaffold.sh

# Git operations
if git rev-parse --verify "$BRANCH_NAME" >/dev/null 2>&1; then
  echo "Branch $BRANCH_NAME already exists locally."
else
  git checkout -b "$BRANCH_NAME"
fi

git add infra backend README.md .gitignore scripts/bootstrap_scaffold.sh
git commit -m "chore: infra + backend scaffold + kms helpers + db schema" || echo "Nothing to commit"

echo "Files created and committed on branch $BRANCH_NAME."

read -p "Push branch to remote $REMOTE? (y/N): " PUSH_ANSWER
if [[ "${PUSH_ANSWER:-N}" =~ ^[Yy]$ ]]; then
  git push "$REMOTE" "$BRANCH_NAME"
  echo "Pushed to $REMOTE/$BRANCH_NAME"
else
  echo "Branch not pushed. Run: git push $REMOTE $BRANCH_NAME"
fi

echo "Done. Next: review files, populate .env, run backend locally."
EOF

Short, actionable.// filepath: scripts/bootstrap_scaffold.sh
#!/usr/bin/env bash
set -euo pipefail

BRANCH_NAME="${1:-feature/infra-scaffold}"
REMOTE="${2:-origin}"

echo "Creating scaffold files and committing on branch: $BRANCH_NAME"

# Create directories
mkdir -p infra backend/database backend/app backend/app/schemas backend/app/routers scripts

# infra/main.tf
cat > infra/main.tf <<'EOF'
terraform {
  required_providers {
    google = { source = "hashicorp/google" }
  }
  required_version = ">= 1.0"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "enable" {
  for_each = toset([
    "compute.googleapis.com",
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "redis.googleapis.com",
    "secretmanager.googleapis.com",
    "cloudkms.googleapis.com",
    "cloudbuild.googleapis.com",
    "iam.googleapis.com"
  ])
  service = each.key
  disable_on_destroy = false
}

resource "google_service_account" "app" {
  account_id   = "zinvest-app-sa"
  display_name = "Zinvest App Service Account"
}

resource "google_kms_key_ring" "kr" {
  name     = var.kms_key_ring
  location = var.region
}

resource "google_kms_crypto_key" "ck" {
  name            = var.kms_key_name
  key_ring        = google_kms_key_ring.kr.id
  rotation_period = "2592000s"
}

resource "google_sql_database_instance" "postgres" {
  name             = var.sql_instance_name
  database_version = "POSTGRES_15"
  region           = var.region

  settings {
    tier = var.sql_tier
    ip_configuration { ipv4_enabled = false }
  }
}

resource "google_sql_database" "db" {
  name     = var.sql_database_name
  instance = google_sql_database_instance.postgres.name
}

resource "google_redis_instance" "redis" {
  name           = var.redis_instance_name
  tier           = "BASIC"
  memory_size_gb = var.redis_memory_gb
  region         = var.region
  authorized_network = var.authorized_network
}

output "sql_instance_connection_name" {
  value = google_sql_database_instance.postgres.connection_name
}

output "kms_key_name" {
  value = google_kms_crypto_key.ck.id
}

output "redis_host" {
  value = google_redis_instance.redis.host
}
EOF

# infra/variables.tf
cat > infra/variables.tf <<'EOF'
variable "project_id" { type = string }
variable "region" { type = string, default = "asia-south1" }
variable "kms_key_ring" { type = string, default = "zinvest-keyring" }
variable "kms_key_name" { type = string, default = "zinvest-key" }
variable "sql_instance_name" { type = string, default = "zinvest-postgres" }
variable "sql_database_name" { type = string, default = "zinvest_db" }
variable "sql_tier" { type = string, default = "db-f1-micro" }
variable "redis_instance_name" { type = string, default = "zinvest-redis" }
variable "redis_memory_gb" { type = number, default = 1 }
variable "authorized_network" { type = string, default = null }
EOF

# infra/outputs.tf
cat > infra/outputs.tf <<'EOF'
output "project_id" { value = var.project_id }
output "region" { value = var.region }
EOF

# backend/requirements.txt
cat > backend/requirements.txt <<'EOF'
fastapi
uvicorn[standard]
sqlalchemy
asyncpg
alembic
psycopg2-binary
google-cloud-kms
redis
python-dotenv
httpx
cryptography
PyCryptodome
EOF

# backend/Dockerfile
cat > backend/Dockerfile <<'EOF'
FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .
ENV PYTHONUNBUFFERED=1
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
EOF

# backend/.env.example
cat > backend/.env.example <<'EOF'
# Copy to .env and fill values. DO NOT commit secrets.

DATABASE_URL=postgresql+asyncpg://USER:PASSWORD@/DBNAME?host=/cloudsql/CONNECTION_NAME
GCP_PROJECT=your-gcp-project
KMS_KEY_RING=zinvest-keyring
KMS_KEY_NAME=zinvest-key
REDIS_HOST=localhost
REDIS_PORT=6379
GEMINI_API_KEY=
YAHOO_API_KEY=
EOF

# backend/database/schema.sql
cat > backend/database/schema.sql <<'EOF'
CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email VARCHAR(255) UNIQUE NOT NULL,
  phone VARCHAR(20),
  password_hash VARCHAR(255),
  full_name VARCHAR(255),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE broker_accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  broker VARCHAR(50) NOT NULL,
  encrypted_dek BYTEA NOT NULL,
  encrypted_credentials BYTEA NOT NULL,
  token_expiry TIMESTAMP,
  status VARCHAR(50) DEFAULT 'active',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE groups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(255) NOT NULL,
  created_by UUID NOT NULL REFERENCES users(id),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE group_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES users(id),
  text TEXT NOT NULL,
  message_type VARCHAR(50) DEFAULT 'text',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
EOF

# backend/app/__init__.py
cat > backend/app/__init__.py <<'EOF'
# package marker for backend.app
EOF

# backend/app/main.py
cat > backend/app/main.py <<'EOF'
from fastapi import FastAPI
from . import kms_utils
from backend.app.routers import chat
from backend.app.websocket_manager import manager

app = FastAPI(title="Zinvest StockBot Backend")

app.include_router(chat.router)

@app.on_event("startup")
async def startup_event():
    try:
        await manager.start_redis_listener()
    except Exception:
        pass

@app.get("/health")
async def health():
    return {"status": "ok"}
EOF

# backend/app/kms_utils.py
cat > backend/app/kms_utils.py <<'EOF'
import os
from google.cloud import kms_v1
from Crypto.Cipher import AES
from Crypto.Random import get_random_bytes
import base64
import json

KMS_PROJECT = os.getenv("GCP_PROJECT")
KMS_LOCATION = os.getenv("KMS_LOCATION", "global")
KMS_KEY_RING = os.getenv("KMS_KEY_RING", "zinvest-keyring")
KMS_KEY_NAME = os.getenv("KMS_KEY_NAME", "zinvest-key")

_client = kms_v1.KeyManagementServiceClient()
_key_name = _client.crypto_key_path(KMS_PROJECT, KMS_LOCATION, KMS_KEY_RING, KMS_KEY_NAME)

def generate_dek_and_encrypt():
    dek = get_random_bytes(32)
    resp = _client.encrypt(request={"name": _key_name, "plaintext": dek})
    encrypted_dek = resp.ciphertext
    return dek, encrypted_dek

def decrypt_dek(encrypted_dek: bytes) -> bytes:
    resp = _client.decrypt(request={"name": _key_name, "ciphertext": encrypted_dek})
    return resp.plaintext

def encrypt_payload_with_dek(dek: bytes, payload: dict) -> bytes:
    iv = get_random_bytes(12)
    cipher = AES.new(dek, AES.MODE_GCM, nonce=iv)
    plaintext = json.dumps(payload).encode("utf-8")
    ciphertext, tag = cipher.encrypt_and_digest(plaintext)
    blob = iv + tag + ciphertext
    return base64.b64encode(blob)

def decrypt_payload_with_dek(dek: bytes, encrypted_blob: bytes) -> dict:
    raw = base64.b64decode(encrypted_blob)
    iv = raw[:12]; tag = raw[12:28]; ciphertext = raw[28:]
    cipher = AES.new(dek, AES.MODE_GCM, nonce=iv)
    plaintext = cipher.decrypt_and_verify(ciphertext, tag)
    return json.loads(plaintext)
EOF

# backend/app/llm_orchestrator.py
cat > backend/app/llm_orchestrator.py <<'EOF'
import os
import re
import json
import logging
from enum import Enum
from typing import Optional, List, Dict
import httpx
import datetime
import redis.asyncio as aioredis

logger = logging.getLogger(__name__)

REDIS_URL = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", 6379))
redis_client = aioredis.Redis(host=REDIS_URL, port=REDIS_PORT, decode_responses=True)

class LLMContext(Enum):
    ONE_TO_ONE = "1to1_ai_chat"
    GROUP_MENTION = "group_@mention"
    GROUP_COMMAND = "group_command"
    CHART_REQUEST = "chart_request"

class LocalIntentClassifier:
    @staticmethod
    def classify(text: str):
        if re.search(r"^(?:show|display|chart)\s+([A-Z0-9:.]+)", text, re.I):
            return "chart", {}
        if re.search(r"^(?:price|quote)\s+([A-Z0-9:.]+)", text, re.I):
            return "price", {}
        if re.search(r"^compare\s+", text, re.I):
            syms = re.findall(r"[A-Z0-9:.]{1,20}", text.upper())
            return "compare", {"symbols": syms}
        if re.search(r"^(?:buy|sell|place order)", text, re.I):
            m = re.search(r"(buy|sell)\s+(\d+)\s+([A-Z0-9:.]+)", text, re.I)
            if m:
                return "order", {"side": m.group(1).lower(), "quantity": int(m.group(2)), "symbol": m.group(3)}
        if re.search(r"^(?:forecast|predict)\s+", text, re.I):
            return "forecast", {}
        return "unknown", {}

class LLMOrchestrator:
    def __init__(self):
        self.gemini_api_key = os.getenv("GEMINI_API_KEY")
        self.gemini_model = os.getenv("GEMINI_MODEL", "gemini-1.5-pro")
        self.max_context_tokens = int(os.getenv("LLM_MAX_TOKENS", 2048))
        self.rate_limit_per_user_per_hour = int(os.getenv("LLM_RATE_LIMIT_PER_HOUR", 30))

    async def check_rate_limit(self, user_id: str) -> bool:
        key = f"llm_calls:{user_id}:{datetime.datetime.utcnow().strftime('%Y%m%d%H')}"
        calls = await redis_client.incr(key)
        if calls == 1:
            await redis_client.expire(key, 3600)
        if calls > self.rate_limit_per_user_per_hour:
            logger.warning("LLM rate limit exceeded for user %s", user_id)
            return False
        return True

    async def should_invoke_llm(self, context: LLMContext, message: str, user_id: str) -> bool:
        if context == LLMContext.ONE_TO_ONE:
            return await self.check_rate_limit(user_id)
        if context == LLMContext.GROUP_MENTION:
            if "@zinvest" not in message:
                return False
            return await self.check_rate_limit(user_id)
        if context == LLMContext.GROUP_COMMAND:
            if re.match(r"^/(forecast|suggest|analyze|predict)", message):
                return await self.check_rate_limit(user_id)
            return False
        if context == LLMContext.CHART_REQUEST:
            return False
        return False

    async def invoke_gemini(self, message: str, context: LLMContext, user_id: str, group_id: Optional[str] = None) -> Dict:
        if not await self.check_rate_limit(user_id):
            return {"status":"rate_limited", "error":"rate limit reached"}

        intent, _ = LocalIntentClassifier.classify(message)
        if intent in ["chart", "price", "compare"]:
            return {"status":"local", "intent": intent}

        system_prompt = (
            "You are @zinvest, an AI assistant. Respond only with JSON function-calls when asked to place orders "
            "or return structured objects for forecast/compare/suggest. Always include risk disclaimers."
        )

        payload = {
            "model": self.gemini_model,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": message}
            ],
            "max_tokens": self.max_context_tokens,
            "temperature": 0.7
        }

        headers = {"x-goog-api-key": self.gemini_api_key} if self.gemini_api_key else {}

        try:
            async with httpx.AsyncClient(timeout=10.0) as client:
                url = f"https://generativelanguage.googleapis.com/v1beta/models/{self.gemini_model}:generateContent"
                r = await client.post(url, json=payload, headers=headers)
                r.raise_for_status()
                data = r.json()
        except Exception as e:
            logger.error("Gemini call failed: %s", e)
            return {"status":"error", "error": str(e)}

        try:
            parts = data.get("candidates", [])[0].get("content", [])[0].get("text")
            if not parts:
                return {"status":"error","error":"empty_response"}
            function_call = json.loads(parts)
        except Exception as e:
            logger.error("LLM response parse error: %s", e)
            return {"status":"error","error":"invalid_json"}

        if not self.validate_function_schema(function_call):
            return {"status":"error","error":"invalid_schema"}

        await self.log_llm_call(user_id, message, function_call, data.get("usageMetadata",{}).get("totalTokenCount",0))
        return {"status":"success", "function_call": function_call, "tokens_used": data.get("usageMetadata",{}).get("totalTokenCount",0)}

    def validate_function_schema(self, function_call: Dict) -> bool:
        if not isinstance(function_call, dict) or "action" not in function_call:
            return False
        action = function_call.get("action")
        if action == "place_order":
            return all(k in function_call for k in ("broker","symbol","side","quantity","type"))
        if action == "forecast":
            return "symbol" in function_call and "days" in function_call
        if action == "compare":
            return "symbols" in function_call and isinstance(function_call["symbols"], list)
        if action == "suggest_goal":
            return all(k in function_call for k in ("goal_text","target_amount","timeline_months"))
        return False

    async def log_llm_call(self, user_id: str, message: str, llm_response: Dict, tokens_used: int):
        logger.info("LLM CALL user=%s tokens=%d action=%s", user_id, tokens_used, llm_response.get("action"))
EOF

# backend/app/websocket_manager.py
cat > backend/app/websocket_manager.py <<'EOF'
import asyncio
import os
import json
import logging
from typing import Dict, List
from fastapi import WebSocket
import redis.asyncio as aioredis

logger = logging.getLogger(__name__)

REDIS_HOST = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", 6379))
redis_client = aioredis.Redis(host=REDIS_HOST, port=REDIS_PORT, decode_responses=True)

class ConnectionManager:
    def __init__(self):
        self.active_connections: Dict[str, List[Dict]] = {}
        self._redis_listening_task = None

    async def connect(self, websocket: WebSocket, group_id: str, user_id: str):
        await websocket.accept()
        self.active_connections.setdefault(group_id, []).append({"websocket": websocket, "user_id": user_id})
        await redis_client.hset(f"group_presence:{group_id}", user_id, "online")
        await redis_client.expire(f"group_presence:{group_id}", 3600)
        logger.info("User %s connected to group %s", user_id, group_id)

    async def disconnect(self, group_id: str, user_id: str):
        conns = self.active_connections.get(group_id, [])
        self.active_connections[group_id] = [c for c in conns if c["user_id"] != user_id]
        await redis_client.hdel(f"group_presence:{group_id}", user_id)
        logger.info("User %s disconnected from group %s", user_id, group_id)

    async def broadcast_to_group(self, group_id: str, message: Dict):
        conns = self.active_connections.get(group_id, [])
        payload = json.dumps(message, default=str)
        for conn in conns:
            try:
                await conn["websocket"].send_text(payload)
            except Exception as e:
                logger.warning("Failed sending to %s: %s", conn.get("user_id"), e)

    async def publish(self, group_id: str, message: Dict):
        channel = f"group:{group_id}"
        await redis_client.publish(channel, json.dumps(message, default=str))

    async def start_redis_listener(self):
        if self._redis_listening_task:
            return
        self._redis_listening_task = asyncio.create_task(self._redis_subscriber_loop())

    async def _redis_subscriber_loop(self):
        pubsub = redis_client.pubsub()
        await pubsub.psubscribe("group:*")
        logger.info("Subscribed to redis group:* channels")
        async for item in pubsub.listen():
            if item is None:
                continue
            if item.get("type") in ("message", "pmessage"):
                data = item.get("data")
                try:
                    msg = json.loads(data)
                except Exception:
                    continue
                channel = item.get("channel") or item.get("pattern")
                if isinstance(channel, bytes):
                    channel = channel.decode()
                if channel and ":" in channel:
                    _, group_id = channel.split(":", 1)
                    await self.broadcast_to_group(group_id, msg)

manager = ConnectionManager()
EOF

# backend/app/schemas/ws.py
cat > backend/app/schemas/ws.py <<'EOF'
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime

class WSMessage(BaseModel):
    type: str
    message_id: Optional[str]
    group_id: str
    sender_id: str
    sender_name: Optional[str]
    text: Optional[str]
    mentions: Optional[List[str]] = []
    commands: Optional[List[str]] = []
    timestamp: Optional[datetime]

class WSOrderNotification(BaseModel):
    type: str = "order_placed"
    group_id: str
    user_id: str
    user_name: str
    order_id: str
    broker_order_id: Optional[str]
    symbol: str
    side: str
    quantity: int
    status: str
    timestamp: Optional[datetime]
EOF

# backend/app/routers/chat.py
cat > backend/app/routers/chat.py <<'EOF'
from fastapi import APIRouter, WebSocket, WebSocketDisconnect, Depends, HTTPException
import json
from backend.app.websocket_manager import manager
from backend.app.schemas.ws import WSMessage
import logging

router = APIRouter()
logger = logging.getLogger(__name__)

from backend.app.auth import get_current_user_ws  # placeholder; implement later

@router.websocket("/ws/group/{group_id}")
async def websocket_endpoint(websocket: WebSocket, group_id: str):
    db = None
    try:
        user = await get_current_user_ws(websocket, db)
    except Exception:
        await websocket.close(code=1008)
        return

    await manager.connect(websocket, group_id, user["id"])

    try:
        while True:
            data = await websocket.receive_text()
            try:
                payload = json.loads(data)
            except Exception:
                payload = {"text": data}
            ws_msg = WSMessage(
                type="message",
                message_id=None,
                group_id=group_id,
                sender_id=user["id"],
                sender_name=user.get("full_name"),
                text=payload.get("text"),
                mentions=payload.get("mentions", []),
                commands=payload.get("commands", []),
                timestamp=None
            )
            await manager.broadcast_to_group(group_id, ws_msg.dict())
            await manager.publish(group_id, ws_msg.dict())

    except WebSocketDisconnect:
        await manager.disconnect(group_id, user["id"])
    except Exception as e:
        logger.exception("WebSocket error: %s", e)
        await manager.disconnect(group_id, user["id"])
EOF

# README.md
cat > README.md <<'EOF'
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
EOF

# .gitignore
cat > .gitignore <<'EOF'
__pycache__/
*.pyc
.env
.env.local
*.sqlite3
.vscode/
.terraform/
*.tfstate
*.tfstate.backup
.envrc
.DS_Store
EOF

# Make script executable
chmod +x scripts/bootstrap_scaffold.sh

# Git operations
if git rev-parse --verify "$BRANCH_NAME" >/dev/null 2>&1; then
  echo "Branch $BRANCH_NAME already exists locally."
else
  git checkout -b "$BRANCH_NAME"
fi

git add infra backend README.md .gitignore scripts/bootstrap_scaffold.sh
git commit -m "chore: infra + backend scaffold + kms helpers + db schema" || echo "Nothing to commit"

echo "Files created and committed on branch $BRANCH_NAME."

read -p "Push branch to remote $REMOTE? (y/N): " PUSH_ANSWER
if [[ "${PUSH_ANSWER:-N}" =~ ^[Yy]$ ]]; then
  git push "$REMOTE" "$BRANCH_NAME"
  echo "Pushed to $REMOTE/$BRANCH_NAME"
else
  echo "Branch not pushed. Run: git push $REMOTE $BRANCH_NAME"
fi

echo "Done. Next: review files, populate .env, run backend locally."
EOF

Short, actionable.
