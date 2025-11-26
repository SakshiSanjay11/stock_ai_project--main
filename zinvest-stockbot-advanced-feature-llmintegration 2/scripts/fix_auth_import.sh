#!/usr/bin/env bash
set -euo pipefail

BRANCH="${1:-feature/fix-auth-import}"
REMOTE="${2:-origin}"

echo "Fixing FastAPI auth import typo..."

# Update backend/app/auth.py
cat > backend/app/auth.py <<'EOF'
import os
import jwt
from datetime import datetime, timedelta
from fastapi import HTTPException, WebSocket, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.future import select
from passlib.context import CryptContext

from backend.app.database import get_db
from backend.app.models import User

SECRET_KEY = os.getenv("SECRET_KEY", "your-secret-key-change-in-prod")
ALGORITHM = "HS256"
ACCESS_TOKEN_EXPIRE_MINUTES = int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", 60))

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")
security = HTTPBearer()

def hash_password(password: str) -> str:
    return pwd_context.hash(password)

def verify_password(plain_password: str, hashed_password: str) -> bool:
    return pwd_context.verify(plain_password, hashed_password)

def create_access_token(data: dict, expires_delta: timedelta = None):
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.utcnow() + expires_delta
    else:
        expire = datetime.utcnow() + timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def decode_token(token: str):
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        user_id: str = payload.get("sub")
        if user_id is None:
            return None
        return user_id
    except jwt.ExpiredSignatureError:
        return None
    except jwt.InvalidTokenError:
        return None

async def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security), db: AsyncSession = Depends(get_db)):
    token = credentials.credentials
    user_id = decode_token(token)
    if user_id is None:
        raise HTTPException(status_code=401, detail="Invalid token")
    
    stmt = select(User).where(User.id == user_id)
    result = await db.execute(stmt)
    user = result.scalars().first()
    if user is None:
        raise HTTPException(status_code=404, detail="User not found")
    return user

async def get_current_user_ws(websocket: WebSocket, db: AsyncSession):
    token = websocket.query_params.get("token")
    if not token:
        raise HTTPException(status_code=401, detail="Token required")
    
    user_id = decode_token(token)
    if user_id is None:
        raise HTTPException(status_code=401, detail="Invalid token")
    
    # Placeholder: in production, fetch from DB
    return {"id": user_id, "full_name": "User"}
EOF

# Git: create branch and commit
if git rev-parse --verify "$BRANCH" >/dev/null 2>&1; then
  git checkout "$BRANCH"
else
  git checkout -b "$BRANCH"
fi

git add backend/app/auth.py
git commit -m "fix: correct FastAPI auth import (HTTPAuthorizationCredentials)"
echo "Committed auth fix on branch $BRANCH."

read -p "Push branch to remote $REMOTE? (y/N): " PUSH_ANSWER
if [[ "${PUSH_ANSWER:-N}" =~ ^[Yy]$ ]]; then
  git push "$REMOTE" "$BRANCH"
  echo "Pushed to $REMOTE/$BRANCH"
else
  "Branch not pushed. Run: git push $REMOTE $BRANCH"
fi

echo "Done. Now run './scripts/run_local.sh' again. Backend should start."
EOF

