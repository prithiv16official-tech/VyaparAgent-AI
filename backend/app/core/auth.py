from dataclasses import dataclass
from fastapi import Depends, HTTPException, Header, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from supabase import Client
from app.core.supabase import get_supabase_anon_client, get_supabase_user_client

security = HTTPBearer(auto_error=False)


@dataclass
class AuthUser:
    user_id: str
    email: str | None
    access_token: str
    db: Client


async def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(security),
) -> AuthUser:
    if not credentials or not credentials.credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing or invalid Authorization header",
        )
    token = credentials.credentials
    try:
        anon = get_supabase_anon_client()
        user_resp = anon.auth.get_user(token)
        if not user_resp or not user_resp.user:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid or expired token",
            )
        user = user_resp.user
        db = get_supabase_user_client(token)
        return AuthUser(
            user_id=str(user.id),
            email=user.email,
            access_token=token,
            db=db,
        )
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication failed",
        ) from exc


async def get_business_id(
    x_business_id: str | None = Header(default=None, alias="X-Business-ID"),
    user: AuthUser = Depends(get_current_user),
) -> tuple[AuthUser, str]:
    """Resolve and verify business ownership via RLS."""
    query = user.db.table("businesses").select("id")
    if x_business_id:
        query = query.eq("id", x_business_id)
    resp = query.limit(1).execute()
    if not resp.data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Business not found or access denied",
        )
    return user, str(resp.data[0]["id"])
