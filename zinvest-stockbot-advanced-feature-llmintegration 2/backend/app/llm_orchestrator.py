import os
import re
import json
import logging
from enum import Enum
from typing import Optional, List, Dict
import httpx
import datetime
import redis.asyncio as aioredis

logger = logging.getLogger(__name__)

REDIS_URL = os.getenv("REDIS_HOST", "localhost")
REDIS_PORT = int(os.getenv("REDIS_PORT", 6379))
redis_client = aioredis.Redis(host=REDIS_URL, port=REDIS_PORT, decode_responses=True)


class LLMContext(Enum):
    ONE_TO_ONE = "1to1_ai_chat"
    GROUP_MENTION = "group_@mention"
    GROUP_COMMAND = "group_command"
    CHART_REQUEST = "chart_request"


class LocalIntentClassifier:
    @staticmethod
    def classify(text: str):
        if re.search(r"^(?:show|display|chart)\s+([A-Z0-9:.]+)", text, re.I):
            return "chart", {}
        if re.search(r"^(?:price|quote)\s+([A-Z0-9:.]+)", text, re.I):
            return "price", {}
        if re.search(r"^compare\s+", text, re.I):
            syms = re.findall(r"[A-Z0-9:.]{1,20}", text.upper())
            return "compare", {"symbols": syms}
        if re.search(r"^(?:buy|sell|place order)", text, re.I):
            m = re.search(r"(buy|sell)\s+(\d+)\s+([A-Z0-9:.]+)", text, re.I)
            if m:
                return "order", {
                    "side": m.group(1).lower(),
                    "quantity": int(m.group(2)),
                    "symbol": m.group(3),
                }
        if re.search(r"^(?:forecast|predict)\s+", text, re.I):
            return "forecast", {}
        return "unknown", {}


class LLMOrchestrator:
    def __init__(self):
        self.gemini_api_key = os.getenv("GEMINI_API_KEY")
        self.gemini_model = os.getenv("GEMINI_MODEL", "gemini-2.5-flash")
        self.max_context_tokens = int(os.getenv("LLM_MAX_TOKENS", 2048))
        self.rate_limit_per_user_per_hour = int(
            os.getenv("LLM_RATE_LIMIT_PER_HOUR", 30)
        )

    async def check_rate_limit(self, user_id: str) -> bool:
        try:
            key = f"llm_calls:{user_id}"
            calls = await redis_client.incr(key)
            if calls == 1:
                await redis_client.expire(key, 3600)  # 1 hour
            return calls <= self.rate_limit_per_user_per_hour
        except Exception as e:
            print(f"Redis not available, skipping rate limit: {e}")
            return True  # Allow if Redis fails

    async def should_invoke_llm(
        self, context: LLMContext, message: str, user_id: str
    ) -> bool:
        if context == LLMContext.ONE_TO_ONE:
            return await self.check_rate_limit(user_id)

        if context == LLMContext.GROUP_MENTION:
            if "@zinvest" not in message:
                return False
            return await self.check_rate_limit(user_id)

        if context == LLMContext.GROUP_COMMAND:
            if re.match(r"^/(forecast|suggest|analyze|predict)", message):
                return await self.check_rate_limit(user_id)
            return False

        if context == LLMContext.CHART_REQUEST:
            # handled locally
            return False

        return False

    async def invoke_gemini(
        self,
        message: str,
        context: LLMContext,
        user_id: str,
        group_id: Optional[str] = None,
    ) -> Dict:
        # 1) Rate limit
        if not await self.check_rate_limit(user_id):
            return {"status": "rate_limited", "error": "rate limit reached"}

        # 2) Local intent short-circuit (chart, price, compare)
        intent, _ = LocalIntentClassifier.classify(message)
        if intent in ["chart", "price", "compare"]:
            return {"status": "local", "intent": intent}

        if not self.gemini_api_key:
            logger.error("GEMINI_API_KEY is not set")
            return {"status": "error", "error": "missing_api_key"}

        # 3) Build prompt for Gemini
        system_prompt = (
            "You are @zinvest, an AI assistant for investing and trading.\n"
            "You are a world-class financial analyst and communicator. Provide concise, high-value insights on stocks, mutual funds, and investments. Be polite, friendly, and engaging.\n"
            "Respond only with a JSON object (no markdown, no ``` fences). Include an 'action' describing the intent and a 'response' field with a short, friendly, plain-text reply. When relevant, include symbols/tickers and key numbers.\n"
            "Always append a brief disclaimer that you are an AI platform, not a registered investment advisor, and users should do their own research.\n"
            "Structure examples:\n"
            "{ \"action\": \"get_quote\", \"symbol\": \"RELIANCE.NS\", \"response\": \"Reliance looks steady today; watching INR 2,500 as support.\" }\\n"
            "{ \"action\": \"get_weather\", \"location\": \"Mumbai\", \"response\": \"I focus on markets; weather isn't my domain. Here is a market note instead...\" }\\n"
            "Do not include natural language outside this JSON object."
        )

        # For REST generateContent, we use `contents/parts/text`.
        # We'll combine system + user into a single text prompt.
        combined_prompt = f"{system_prompt}\n\nUser ({user_id}): {message}"

        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{self.gemini_model}:generateContent"
            f"?key={self.gemini_api_key}"
        )

        payload = {
            "contents": [
                {
                    "parts": [
                        {"text": combined_prompt},
                    ]
                }
            ],
            "generationConfig": {
                "temperature": 0.7,
                "maxOutputTokens": self.max_context_tokens,
            },
        }

        headers = {
            "Content-Type": "application/json",
        }

        # 4) Call Gemini
        raw_text = None
        try:
            async with httpx.AsyncClient(timeout=15.0) as client:
                r = await client.post(url, json=payload, headers=headers)
                try:
                    r.raise_for_status()
                except httpx.HTTPStatusError as e:
                    logger.error(
                        "Gemini HTTP error %s: %s",
                        r.status_code,
                        r.text,
                    )
                    return {
                        "status": "error",
                        "error": f"http_{r.status_code}",
                        "body": r.text,
                    }

                data = r.json()
                tokens_used = data.get("usageMetadata", {}).get("totalTokenCount", 0)
        except Exception as e:
            logger.error("Gemini call failed: %s", e)
            return {"status": "error", "error": str(e)}

        # 5) Parse response: candidates[0].content.parts[0]
        try:
            candidates = data.get("candidates", [])
            if not candidates:
                return {"status": "error", "error": "no_candidates"}

            content = candidates[0].get("content", {})
            parts = content.get("parts", [])
            raw_text = None
            function_call = None

            if not parts:
                return {"status": "error", "error": "no_text_in_parts"}

            part = parts[0]
            raw_text = part.get("text")
            function_call_part = part.get("functionCall")

            # Newer Gemini function calling format
            if function_call_part:
                function_call = {
                    "action": function_call_part.get("name"),
                    "arguments": function_call_part.get("args", {}),
                    "response": function_call_part.get("args", {}).get("response"),
                }
            elif raw_text:
                try:
                    function_call = json.loads(raw_text)
                except Exception:
                    # Not JSON; surface the raw text as the response
                    return {
                        "status": "success",
                        "function_call": {"response": raw_text},
                        "tokens_used": tokens_used,
                        "raw_text": raw_text,
                    }
            else:
                return {"status": "error", "error": "no_text_in_parts"}
        except Exception as e:
            logger.error("LLM response parse error: %s", e)
            return {"status": "error", "error": "invalid_json", "raw_text": raw_text}

        # 6) Validate JSON schema
        if not function_call:
            return {"status": "error", "error": "no_function_call", "raw_text": raw_text}

        if not self.validate_function_schema(function_call):
            # Accept any payload that at least contains text, even if not matching schema
            fallback_response = function_call.get("response") if isinstance(function_call, dict) else None
            if fallback_response:
                return {
                    "status": "success",
                    "function_call": {"response": fallback_response},
                    "tokens_used": tokens_used,
                    "raw_text": raw_text,
                }
            if raw_text:
                return {
                    "status": "success",
                    "function_call": {"response": raw_text},
                    "tokens_used": tokens_used,
                    "raw_text": raw_text,
                }
            return {"status": "error", "error": "invalid_schema", "raw_text": raw_text}

        # 7) Log usage
        await self.log_llm_call(user_id, message, function_call, tokens_used)

        return {
            "status": "success",
            "function_call": function_call,
            "tokens_used": tokens_used,
            "raw_text": raw_text,
        }

    def validate_function_schema(self, function_call: Dict) -> bool:
        if not isinstance(function_call, dict) or "action" not in function_call:
            return False

        action = function_call.get("action")

        if action == "place_order":
            return all(
                k in function_call
                for k in ("broker", "symbol", "side", "quantity", "type")
            )

        if action == "forecast":
            return "symbol" in function_call and "days" in function_call

        if action == "compare":
            return "symbols" in function_call and isinstance(
                function_call["symbols"], list
            )

        if action == "suggest_goal":
            return all(
                k in function_call
                for k in ("goal_text", "target_amount", "timeline_months")
            )

        # Allow lightweight actions without extra fields (e.g., greet, identify)
        if action in ["greet", "identify", "unknown", "reply"]:
            return True

        return False

    async def log_llm_call(
        self, user_id: str, message: str, llm_response: Dict, tokens_used: int
    ):
        logger.info(
            "LLM CALL user=%s tokens=%d action=%s",
            user_id,
            tokens_used,
            llm_response.get("action"),
        )
