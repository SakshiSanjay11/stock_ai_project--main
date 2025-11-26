from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware  # Add this
from backend.app.routers import chat, auth, llm
from backend.app.websocket_manager import manager
from backend.app.database import init_db
from pathlib import Path
from dotenv import load_dotenv
load_dotenv(dotenv_path=Path(__file__).resolve().parent.parent / ".env")
app = FastAPI(title="Zinvest StockBot Backend")

# Add CORS
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Or specify your Flutter web origin
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(chat.router)
app.include_router(auth.router)
app.include_router(llm.router)

@app.on_event("startup")
async def startup_event():
    try:
        await init_db()
        await manager.start_redis_listener()
    except Exception as e:
        print(f"Startup error: {e}")

@app.get("/")
async def root():
    return {"message": "Welcome to Zinvest StockBot Backend"}

@app.get("/health")
async def health():
    return {"status": "ok"}
