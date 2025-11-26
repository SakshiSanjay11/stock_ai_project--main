from sqlalchemy import Column, String, DateTime, ForeignKey, Text, Integer, Boolean, LargeBinary, Enum as SQLEnum
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship
from datetime import datetime
import uuid
import enum

from backend.app.database import Base

class User(Base):
    __tablename__ = "users"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    email = Column(String(255), unique=True, nullable=False, index=True)
    phone = Column(String(20), nullable=True)
    password_hash = Column(String(255), nullable=True)
    full_name = Column(String(255), nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow)

    broker_accounts = relationship("BrokerAccount", back_populates="user", cascade="all, delete-orphan")
    groups_created = relationship("Group", back_populates="creator", cascade="all, delete-orphan")
    messages = relationship("GroupMessage", back_populates="sender", cascade="all, delete-orphan")

    def __repr__(self):
        return f"<User {self.email}>"

class BrokerAccount(Base):
    __tablename__ = "broker_accounts"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    broker = Column(String(50), nullable=False)
    encrypted_dek = Column(LargeBinary, nullable=False)
    encrypted_credentials = Column(LargeBinary, nullable=False)
    token_expiry = Column(DateTime, nullable=True)
    status = Column(String(50), default="active")
    created_at = Column(DateTime, default=datetime.utcnow)

    user = relationship("User", back_populates="broker_accounts")

    def __repr__(self):
        return f"<BrokerAccount {self.broker} for user {self.user_id}>"

class Group(Base):
    __tablename__ = "groups"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    name = Column(String(255), nullable=False)
    created_by = Column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    created_at = Column(DateTime, default=datetime.utcnow)

    creator = relationship("User", back_populates="groups_created")
    messages = relationship("GroupMessage", back_populates="group", cascade="all, delete-orphan")

    def __repr__(self):
        return f"<Group {self.name}>"

class GroupMessage(Base):
    __tablename__ = "group_messages"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    group_id = Column(UUID(as_uuid=True), ForeignKey("groups.id", ondelete="CASCADE"), nullable=False)
    sender_id = Column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    text = Column(Text, nullable=False)
    message_type = Column(String(50), default="text")
    mentions = Column(String(255), nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow, index=True)

    group = relationship("Group", back_populates="messages")
    sender = relationship("User", back_populates="messages")

    def __repr__(self):
        return f"<GroupMessage {self.id} from {self.sender_id} in {self.group_id}>"
