import os
from pathlib import Path
from dotenv import load_dotenv
from adaption import Adaption, APIError

# Load backend/.env securely
env_path = Path(__file__).resolve().parent / ".env"
load_dotenv(dotenv_path=env_path)

api_key = os.getenv("ADAPTION_API_KEY")
base_url = os.getenv("ADAPTION_BASE_URL") or None
model = os.getenv("ADAPTION_MODEL") or "qwen3.5-397b"

if not api_key:
    raise RuntimeError("ADAPTION_API_KEY is not set in backend/.env")

client_kwargs = {"api_key": api_key}
if base_url:
    client_kwargs["base_url"] = base_url

client = Adaption(**client_kwargs)


def extract_text(response) -> str:
    if hasattr(response, "output_text") and response.output_text:
        return response.output_text
    if hasattr(response, "output") and response.output:
        parts = []
        for item in response.output:
            if getattr(item, "type", None) == "message":
                for content in getattr(item, "content", []) or []:
                    if getattr(content, "text", None):
                        parts.append(content.text)
        if parts:
            return "\n".join(parts)
    return str(response)


def test_english_generation() -> None:
    print("\n--- 1. Testing English Text Generation ---")
    resp = client.responses.create(
        model=model,
        instructions="You are VyaparAgent AI, a concise assistant for Indian kirana shops.",
        input="Give one practical tip to reduce stockouts in a small grocery store.",
        max_output_tokens=2048,
    )
    print("Response:", extract_text(resp))


def test_tamil_generation() -> None:
    print("\n--- 2. Testing Tamil Text Generation ---")
    resp = client.responses.create(
        model=model,
        instructions="You are VyaparAgent AI. Reply in natural Tamil.",
        input="ஒரு மளிகை கடையில் சரக்கு தீர்ந்து போவதை தடுக்க ஒரு சிறிய ஆலோசனை சொல்லுங்கள்.",
        max_output_tokens=2048,
    )
    print("Response:", extract_text(resp))


def test_function_calling() -> None:
    print("\n--- 3. Testing Function Calling ---")
    tools = [
        {
            "type": "function",
            "name": "get_inventory",
            "description": "Get current stock levels for products in the shop.",
            "parameters": {
                "type": "object",
                "properties": {
                    "product_name": {
                        "type": "string",
                        "description": "Name of the product to check, e.g. 'Toor Dal'",
                    }
                },
                "required": ["product_name"],
            },
        }
    ]
    resp = client.responses.create(
        model=model,
        instructions="Use the get_inventory tool when asked about stock levels.",
        input="Check how much Toor Dal is left in stock.",
        tools=tools,
        max_output_tokens=200,
    )
    output_items = getattr(resp, "output", []) or []
    tool_calls = [item for item in output_items if getattr(item, "type", None) == "function_call"]
    if tool_calls:
        for call in tool_calls:
            print(f"Tool called: {call.name} | Arguments: {call.arguments}")
    else:
        print("No tool call returned. Output:", extract_text(resp))


if __name__ == "__main__":
    print(f"Running Adaption Responses API tests with model: {model}")
    try:
        test_english_generation()
        test_tamil_generation()
        test_function_calling()
        print("\nAll Adaption API tests completed.")
    except APIError as err:
        print(f"Adaption APIError: status={getattr(err, 'status_code', 'unknown')} message={err}")
    except Exception as exc:
        print(f"Unexpected error: {type(exc).__name__}: {exc}")
