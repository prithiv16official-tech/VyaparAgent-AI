from functools import lru_cache
from supabase import Client, create_client
from app.core.config import settings


@lru_cache(maxsize=1)
def get_supabase_anon_client() -> Client:
    """Reuse a single anon Supabase client (and its HTTP connection pool)."""
    if not settings.supabase_url or not settings.supabase_anon_key:
        raise RuntimeError("SUPABASE_URL and SUPABASE_ANON_KEY must be configured")
    return create_client(settings.supabase_url, settings.supabase_anon_key)


def get_supabase_user_client(access_token: str) -> Client:
    """Create a Supabase client scoped to the authenticated user's JWT (respects RLS)."""
    client = create_client(settings.supabase_url, settings.supabase_anon_key)
    client.postgrest.auth(access_token)
    return client


@lru_cache(maxsize=1)
def get_supabase_service_client() -> Client:
    """Backend-only service_role client for trusted audit logging (never expose to frontend)."""
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise RuntimeError("SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be configured")
    return create_client(settings.supabase_url, settings.supabase_service_role_key)
