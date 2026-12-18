from abc import ABC, abstractmethod
from typing import Any


class AIProvider(ABC):
    """Modular interface for AI providers (Adaption AI, Gemini)."""

    @abstractmethod
    async def generate_with_tools(
        self,
        messages: list[dict[str, Any]],
        tools: list[dict[str, Any]],
        system_prompt: str,
    ) -> dict[str, Any]:
        """Generate a response or tool call from the model."""
        raise NotImplementedError
