from fastapi import APIRouter, WebSocket, WebSocketDisconnect, Depends, HTTPException
import json
from backend.app.websocket_manager import manager
from backend.app.schemas.ws import WSMessage
from backend.app.services.message_service import MessageService
from backend.app.auth import get_current_user_ws
from backend.app.database import get_db_context
import logging

router = APIRouter()
logger = logging.getLogger(__name__)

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
            
            # Save message to DB
            async with get_db_context() as db:
                await MessageService.save_message(
                    db,
                    group_id=group_id,
                    sender_id=user["id"],
                    text=payload.get("text", ""),
                    mentions=payload.get("mentions", [])
                )
            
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
