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
