from datetime import datetime, timedelta, timezone
from typing import Any
from fastapi import HTTPException, status
from supabase import Client
from app.core.supabase import get_supabase_service_client
from app.services.agent.tools import WRITE_TOOLS, execute_write_tool

ACTION_TTL_MINUTES = 10


def create_pending_action(
    business_id: str,
    user_id: str,
    conversation_id: str | None,
    tool_name: str,
    arguments: dict[str, Any],
) -> dict[str, Any]:
    if tool_name not in WRITE_TOOLS:
        raise ValueError(f"Tool '{tool_name}' is not a write tool")

    svc = get_supabase_service_client()
    expires_at = (datetime.now(timezone.utc) + timedelta(minutes=ACTION_TTL_MINUTES)).isoformat()
    stored_args = {
        **arguments,
        "_meta": {"user_id": user_id, "expires_at": expires_at},
    }
    resp = (
        svc.table("agent_actions")
        .insert(
            {
                "business_id": business_id,
                "conversation_id": conversation_id,
                "tool_name": tool_name,
                "arguments": stored_args,
                "status": "pending_confirmation",
            }
        )
        .execute()
    )
    return resp.data[0]


def confirm_action(action_id: str, user_id: str, business_id: str, db: Client) -> dict[str, Any]:
    svc = get_supabase_service_client()
    resp = svc.table("agent_actions").select("*").eq("id", action_id).eq("business_id", business_id).limit(1).execute()
    if not resp.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Action not found")

    action = resp.data[0]
    meta = (action.get("arguments") or {}).get("_meta") or {}
    if meta.get("user_id") != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Action does not belong to user")

    if action["status"] != "pending_confirmation":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Action already {action['status']}",
        )

    expires_at_str = meta.get("expires_at")
    if expires_at_str and datetime.fromisoformat(expires_at_str) < datetime.now(timezone.utc):
        svc.table("agent_actions").update({"status": "cancelled", "result": {"error": "Expired"}}).eq("id", action_id).execute()
        raise HTTPException(status_code=status.HTTP_410_GONE, detail="Action confirmation expired")

    clean_args = {k: v for k, v in (action.get("arguments") or {}).items() if k != "_meta"}
    try:
        result = execute_write_tool(action["tool_name"], clean_args, db, business_id)
        updated = (
            svc.table("agent_actions")
            .update({"status": "executed", "result": result})
            .eq("id", action_id)
            .execute()
            .data[0]
        )
        return updated
    except Exception as exc:
        svc.table("agent_actions").update({"status": "failed", "result": {"error": str(exc)}}).eq("id", action_id).execute()
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc


def reject_action(action_id: str, user_id: str, business_id: str) -> dict[str, Any]:
    svc = get_supabase_service_client()
    resp = svc.table("agent_actions").select("*").eq("id", action_id).eq("business_id", business_id).limit(1).execute()
    if not resp.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Action not found")

    action = resp.data[0]
    meta = (action.get("arguments") or {}).get("_meta") or {}
    if meta.get("user_id") != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Action does not belong to user")

    if action["status"] != "pending_confirmation":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Action already {action['status']}",
        )

    return (
        svc.table("agent_actions")
        .update({"status": "cancelled", "result": {"rejected_by_user": True}})
        .eq("id", action_id)
        .execute()
        .data[0]
    )
