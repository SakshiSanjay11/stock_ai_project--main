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
