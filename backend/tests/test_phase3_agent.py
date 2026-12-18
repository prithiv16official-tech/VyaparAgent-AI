import asyncio
from fastapi.testclient import TestClient
from app.main import app
from app.services.agent.orchestrator import detect_language
from app.services.agent.tools import ALL_ALLOWED_TOOLS, READ_ONLY_TOOLS, WRITE_TOOLS, execute_read_tool
from app.services.ai.adaption_provider import AdaptionProvider

client = TestClient(app)


def test_language_detection():
    assert detect_language("How much Toor Dal is available?") == "en"
    assert detect_language("துவரம் பருப்பு எவ்வளவு இருக்கு?") == "ta"
    assert detect_language("Toor dal stock evlo iruku?") == "tanglish"
    print("PASS: Language detection (en, ta, tanglish)")


def test_tool_allowlist():
    assert len(READ_ONLY_TOOLS) == 16
    assert len(WRITE_TOOLS) == 7
    assert len(ALL_ALLOWED_TOOLS) == 23
    try:
        execute_read_tool("drop_table", {}, None, "biz-1")  # type: ignore
        assert False, "Should have raised ValueError"
    except ValueError:
        pass
    print("PASS: Tool allowlist & read-only enforcement")


def test_unauthorized_chat_endpoints():
    assert client.post("/api/chat", json={"message": "hi"}).status_code == 401
    assert client.get("/api/chat/conversations").status_code == 401
    assert client.get("/api/chat/actions").status_code == 401
    assert client.post("/api/chat/actions/fake-id/confirm").status_code == 401
    assert client.post("/api/chat/actions/fake-id/reject").status_code == 401
    print("PASS: Unauthorized requests rejected (401)")


def test_openapi_chat_routes():
    spec = client.get("/openapi.json").json()
    paths = spec.get("paths", {})
    expected = [
        "/api/chat",
        "/api/chat/conversations",
        "/api/chat/conversations/{conversation_id}/messages",
        "/api/chat/conversations/{conversation_id}",
        "/api/chat/actions/{action_id}/confirm",
        "/api/chat/actions/{action_id}/reject",
        "/api/chat/actions",
    ]
    for p in expected:
        assert p in paths, f"Missing OpenAPI path: {p}"
    print("PASS: All Chat API routes registered in Swagger/OpenAPI")


async def test_adaption_provider_live():
    provider = AdaptionProvider()
    res = await provider.generate_with_tools(
        messages=[{"role": "user", "content": "How much Toor Dal is available?"}],
        tools=[{
            "type": "function",
            "name": "search_products",
            "description": "Search products by name.",
            "parameters": {"type": "object", "properties": {"query": {"type": "string"}}, "required": ["query"]},
        }],
        system_prompt="Always call search_products when asked about product stock.",
    )
    assert res.get("tool_calls"), f"Expected tool call, got: {res}"
    print("PASS: Live AdaptionProvider tool calling:", res["tool_calls"][0]["name"])


if __name__ == "__main__":
    test_language_detection()
    test_tool_allowlist()
    test_unauthorized_chat_endpoints()
    test_openapi_chat_routes()
    asyncio.run(test_adaption_provider_live())
    print("\nALL PHASE 3 TESTS PASSED.")
