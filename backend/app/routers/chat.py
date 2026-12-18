from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from app.core.auth import AuthUser, get_business_id
from app.services.agent.actions import confirm_action, reject_action
from app.services.agent.orchestrator import detect_language, run_agent_turn

router = APIRouter(prefix="/api/chat", tags=["AI Chat"])


class ChatRequest(BaseModel):
    message: str = Field(..., min_length=1, max_length=2000)
    conversation_id: str | None = None


class ConversationCreate(BaseModel):
    title: str = Field(default="New Conversation", min_length=1, max_length=120)
    language: str = Field(default="en")


@router.post("")
async def chat(payload: ChatRequest, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    conv_id = payload.conversation_id
    if not conv_id:
        lang = detect_language(payload.message)
        db_lang = "ta" if lang in ("ta", "tanglish") else "en"
        conv = (
            user.db.table("conversations")
            .insert({"business_id": business_id, "title": payload.message[:60], "language": db_lang})
            .execute()
            .data[0]
        )
        conv_id = conv["id"]
    else:
        existing = user.db.table("conversations").select("id").eq("id", conv_id).eq("business_id", business_id).limit(1).execute()
        if not existing.data:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Conversation not found")

    return await run_agent_turn(
        user_message=payload.message,
        conversation_id=conv_id,
        business_id=business_id,
        user_id=user.user_id,
        db=user.db,
    )


@router.get("/conversations")
async def list_conversations(ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    return user.db.table("conversations").select("*").eq("business_id", business_id).order("updated_at", desc=True).execute().data or []


@router.post("/conversations", status_code=status.HTTP_201_CREATED)
async def create_conversation(payload: ConversationCreate, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    lang = payload.language if payload.language in ("en", "hi", "ta") else "en"
    return user.db.table("conversations").insert({"business_id": business_id, "title": payload.title, "language": lang}).execute().data[0]


@router.get("/conversations/{conversation_id}/messages")
async def get_conversation_messages(conversation_id: str, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    return (
        user.db.table("messages")
        .select("*")
        .eq("conversation_id", conversation_id)
        .eq("business_id", business_id)
        .order("created_at")
        .execute()
        .data
        or []
    )


@router.delete("/conversations/{conversation_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_conversation(conversation_id: str, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    user.db.table("conversations").delete().eq("id", conversation_id).eq("business_id", business_id).execute()


@router.post("/actions/{action_id}/confirm")
async def confirm_agent_action(action_id: str, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    return confirm_action(action_id=action_id, user_id=user.user_id, business_id=business_id, db=user.db)


@router.post("/actions/{action_id}/reject")
async def reject_agent_action(action_id: str, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    return reject_action(action_id=action_id, user_id=user.user_id, business_id=business_id)


@router.get("/actions")
async def list_agent_actions(
    limit: int = Query(default=30, ge=1, le=100),
    ctx: tuple[AuthUser, str] = Depends(get_business_id),
):
    user, business_id = ctx
    return (
        user.db.table("agent_actions")
        .select("*")
        .eq("business_id", business_id)
        .order("created_at", desc=True)
        .limit(limit)
        .execute()
        .data
        or []
    )
