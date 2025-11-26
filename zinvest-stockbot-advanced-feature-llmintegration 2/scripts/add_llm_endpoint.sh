#!/usr/bin/env bash
set -euo pipefail

BRANCH="${1:-feature/add-llm-endpoint}"
REMOTE="${2:-origin}"

echo "Adding backend LLM endpoint and fixing Flutter response parsing..."

# Add backend/app/routers/llm.py
cat > backend/app/routers/llm.py <<'EOF'
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from pydantic import BaseModel
from backend.app.database import get_db
from backend.app.llm_orchestrator import LLMOrchestrator, LLMContext
from backend.app.auth import get_current_user

router = APIRouter(prefix="/api/llm", tags=["llm"])

class InvokeLLMRequest(BaseModel):
    message: str
    context: str  # e.g., '1to1_ai_chat', 'group_@mention'
    user_id: str
    group_id: str = None

@router.post("/invoke")
async def invoke_llm(req: InvokeLLMRequest, db: AsyncSession = Depends(get_db), current_user = Depends(get_current_user)):
    if req.user_id != current_user.id:
        raise HTTPException(status_code=403, detail="User mismatch")
    
    context = LLMContext.ONE_TO_ONE if req.context == '1to1_ai_chat' else LLMContext.GROUP_MENTION
    result = await LLMOrchestrator().invoke_gemini(req.message, context, req.user_id, req.group_id)
    
    if result['status'] == 'success':
        # Return the actual LLM response text
        return {"response": result['function_call'].get('response', 'No response from AI')}
    else:
        return {"response": "Error: " + result.get('error', 'Unknown error')}
EOF

# Update backend/app/main.py to include LLM router
cat > backend/app/main.py <<'EOF'
from fastapi import FastAPI
from . import kms_utils
from backend.app.routers import chat, auth, llm
from backend.app.websocket_manager import manager
from backend.app.database import init_db

app = FastAPI(title="Zinvest StockBot Backend")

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

@app.get("/health")
async def health():
    return {"status": "ok"}
EOF

# Update mobile/lib/providers/chat_provider.dart to parse response correctly
cat > mobile/lib/providers/chat_provider.dart <<'DART'
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/message.dart';
import '../services/websocket_service.dart';
import '../services/api_service.dart';

class ChatState {
  final List<Message> messages;
  final bool isTyping;

  ChatState({this.messages = const [], this.isTyping = false});

  ChatState copyWith({List<Message>? messages, bool? isTyping}) {
    return ChatState(
      messages: messages ?? this.messages,
      isTyping: isTyping ?? this.isTyping,
    );
  }
}

class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier() : super(ChatState()) {
    WebSocketService.connect('group1'); // Example group
  }

  void sendMessage(String text, {bool is1to1 = false, String? groupId}) async {
    final message = Message(
      id: DateTime.now().toString(),
      senderId: 'user1',
      text: text,
      timestamp: DateTime.now(),
    );
    state = state.copyWith(messages: [...state.messages, message]);
    WebSocketService.sendMessage(message);

    // For 1:1 or @mention, invoke LLM
    if (is1to1 || text.contains('@zinvest')) {
      state = state.copyWith(isTyping: true);
      final llmResponse = await ApiService.invokeLLM(text, is1to1 ? '1to1_ai_chat' : 'group_@mention', 'user1', groupId: groupId);
      final aiText = llmResponse['response'] ?? 'AI response';
      final aiMessage = Message(
        id: DateTime.now().toString(),
        senderId: 'zinvest',
        text: aiText,
        timestamp: DateTime.now(),
      );
      state = state.copyWith(messages: [...state.messages, aiMessage], isTyping: false);
    }
  }

  void receiveMessage(Message message) {
    state = state.copyWith(messages: [...state.messages, message]);
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>((ref) {
  return ChatNotifier();
});
DART

# Git: create branch and commit
if git rev-parse --verify "$BRANCH" >/dev/null 2>&1; then
  git checkout "$BRANCH"
else
  git checkout -b "$BRANCH"
fi

git add backend/app/routers/llm.py backend/app/main.py mobile/lib/providers/chat_provider.dart
git commit -m "feat: add backend LLM endpoint and fix Flutter response parsing"
echo "Committed LLM endpoint and fixes on branch $BRANCH."

read -p "Push branch to remote $REMOTE? (y/N): " PUSH_ANSWER
if [[ "${PUSH_ANSWER:-N}" =~ ^[Yy]$ ]]; then
  git push "$REMOTE" "$BRANCH"
  echo "Pushed to $REMOTE/$BRANCH"
else
  echo "Branch not pushed. Run: git push $REMOTE $BRANCH"
fi

echo "Done. Restart backend and Flutter app. Test '@zinvest hi' again — should get real AI response. Next: Integrate TradingView charts in stock analysis screen."
EOF

