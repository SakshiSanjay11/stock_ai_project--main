#!/usr/bin/env python3
import sys
import asyncio
import subprocess

async def init_db():
    from app.database import init_db as _init
    await _init()
    print("Database initialized.")

async def drop_db():
    from app.database import drop_db as _drop
    await _drop()
    print("Database dropped.")

def run_server():
    import uvicorn
    uvicorn.run("app.main:app", host="0.0.0.0", port=8000, reload=True)

def run_tests():
    subprocess.run(["python3", "-m", "pytest", "tests/", "-q"], check=False)

async def main():
    if len(sys.argv) < 2:
        print("Usage: manage.py [init-db|drop-db|run|test]")
        return

    cmd = sys.argv[1].lower()

    if cmd == "init-db":
        await init_db()
    elif cmd == "drop-db":
        await drop_db()
    elif cmd == "run":
        run_server()
    elif cmd == "test":
        run_tests()
    else:
        print("Unknown command:", cmd)

if __name__ == "__main__":
    asyncio.run(main())
