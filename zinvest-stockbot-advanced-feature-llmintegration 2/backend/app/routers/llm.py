from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from pydantic import BaseModel
from backend.app.database import get_db
from backend.app.llm_orchestrator import LLMOrchestrator, LLMContext
from backend.app.auth import get_current_user
from typing import Optional

router = APIRouter(prefix="/api/llm", tags=["llm"])

class InvokeLLMRequest(BaseModel):
    message: str
    context: str
    # Remove user_id and group_id if not needed, or keep for context
    group_id: Optional[str] = None

@router.post("/invoke")
async def invoke_llm(req: InvokeLLMRequest, db: AsyncSession = Depends(get_db), current_user = Depends(get_current_user)):
    print(f"current_user.id: {current_user.id}")  # Debug
    # Remove the user_id check

    context = LLMContext.ONE_TO_ONE if req.context == '1to1_ai_chat' else LLMContext.GROUP_MENTION
    result = await LLMOrchestrator().invoke_gemini(req.message, context, str(current_user.id), req.group_id)  # Use current_user.id

    if result['status'] == 'success':
        raw_text = result.get('raw_text')
        # Prefer the raw Gemini text, otherwise fall back to any parsed response field
        response_text = raw_text or result.get('function_call', {}).get('response')
        return {"response": response_text or 'No response from AI'}
    else:
        return {"response": "Error: " + result.get('error', 'Unknown error')}
