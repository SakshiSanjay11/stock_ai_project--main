import pytest
from fastapi.testclient import TestClient
from ..app.main import app
from ..app.database import init_db, drop_db, async_session

@pytest.fixture
async def setup_db():
    await init_db()
    yield
    await drop_db()

def test_health():
    client = TestClient(app)
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}

def test_websocket_connection():
    client = TestClient(app)
    # Note: TestClient doesn't support WebSocket directly in sync mode
    # Use pytest-asyncio for full async testing
    # This is a placeholder
    pass
