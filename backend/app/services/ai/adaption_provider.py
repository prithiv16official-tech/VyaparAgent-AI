from typing import Any
from adaption import Adaption, APIError
from app.core.config import settings
from app.core.logging import logger
from app.services.ai.base import AIProvider


class AdaptionProvider(AIProvider):
    """Primary AI provider using the official Adaption Responses API."""

    def __init__(self) -> None:
        if not settings.adaption_api_key:
            raise RuntimeError("ADAPTION_API_KEY is not configured")
        kwargs: dict[str, Any] = {"api_key": settings.adaption_api_key}
        if settings.adaption_base_url:
            kwargs["base_url"] = settings.adaption_base_url
        self.client = Adaption(**kwargs)
        self.model = settings.adaption_model or "qwen3.5-397b"

    async def generate_with_tools(
        self,
        messages: list[dict[str, Any]],
        tools: list[dict[str, Any]],
        system_prompt: str,
    ) -> dict[str, Any]:
        try:
            resp = self.client.responses.create(
                model=self.model,
                instructions=system_prompt,
                input=messages,
                tools=tools if tools else None,
                max_output_tokens=800,
                timeout=30.0,
            )
            return self._parse_response(resp)
        except APIError as exc:
            logger.error("Adaption APIError: status=%s", getattr(exc, "status_code", "unknown"))
            raise RuntimeError("AI provider request failed") from exc

    @staticmethod
    def _parse_response(resp: Any) -> dict[str, Any]:
        text_parts: list[str] = []
        tool_calls: list[dict[str, Any]] = []

        for item in getattr(resp, "output", []) or []:
            item_type = getattr(item, "type", None)
            if item_type == "function_call":
                tool_calls.append(
                    {
                        "id": getattr(item, "call_id", None) or getattr(item, "id", ""),
                        "name": getattr(item, "name", ""),
                        "arguments": getattr(item, "arguments", "{}"),
                    }
                )
            elif item_type == "message":
                for content in getattr(item, "content", []) or []:
                    if getattr(content, "text", None):
                        text_parts.append(content.text)

        text = getattr(resp, "output_text", None) or "\n".join(text_parts)
        return {"text": text, "tool_calls": tool_calls}
