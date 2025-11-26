from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.future import select
from sqlalchemy.orm import selectinload
from sqlalchemy import desc
from typing import List, Optional
from datetime import datetime
import uuid

from backend.app.models import GroupMessage, Group, User

class MessageService:
    @staticmethod
    async def save_message(
        db: AsyncSession,
        group_id: str,
        sender_id: str,
        text: str,
        message_type: str = "text",
        mentions: Optional[List[str]] = None
    ) -> GroupMessage:
        """Save a message to the database."""
        mentions_str = ",".join(mentions) if mentions else None
        message = GroupMessage(
            id=uuid.uuid4(),
            group_id=group_id,
            sender_id=sender_id,
            text=text,
            message_type=message_type,
            mentions=mentions_str,
            created_at=datetime.utcnow()
        )
        db.add(message)
        await db.commit()
        await db.refresh(message)
        return message

    @staticmethod
    async def get_messages(
        db: AsyncSession,
        group_id: str,
        limit: int = 50,
        offset: int = 0
    ) -> List[GroupMessage]:
        """Get messages for a group, paginated."""
        stmt = (
            select(GroupMessage)
            .where(GroupMessage.group_id == group_id)
            .options(
                selectinload(GroupMessage.sender),
                selectinload(GroupMessage.group)
            )
            .order_by(desc(GroupMessage.created_at))
            .limit(limit)
            .offset(offset)
        )
        result = await db.execute(stmt)
        return result.scalars().all()

    @staticmethod
    async def get_message_by_id(db: AsyncSession, message_id: str) -> Optional[GroupMessage]:
        """Get a specific message by ID."""
        stmt = select(GroupMessage).where(GroupMessage.id == message_id)
        result = await db.execute(stmt)
        return result.scalars().first()

    @staticmethod
    async def delete_message(db: AsyncSession, message_id: str) -> bool:
        """Delete a message by ID."""
        message = await MessageService.get_message_by_id(db, message_id)
        if not message:
            return False
        await db.delete(message)
        await db.commit()
        return True

    @staticmethod
    async def search_messages(
        db: AsyncSession,
        group_id: str,
        search_text: str,
        limit: int = 50
    ) -> List[GroupMessage]:
        """Search messages in a group."""
        stmt = (
            select(GroupMessage)
            .where(
                (GroupMessage.group_id == group_id) &
                (GroupMessage.text.ilike(f"%{search_text}%"))
            )
            .order_by(desc(GroupMessage.created_at))
            .limit(limit)
        )
        result = await db.execute(stmt)
        return result.scalars().all()
