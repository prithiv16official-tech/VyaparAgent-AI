from datetime import date, datetime, timezone
from fastapi import APIRouter, Depends, Query, status
from app.core.auth import AuthUser, get_business_id
from app.schemas.models import SaleCreateRequest

router = APIRouter(prefix="/api/sales", tags=["Sales"])


@router.post("", status_code=status.HTTP_201_CREATED)
async def record_sale(payload: SaleCreateRequest, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    items_json = [{"product_id": i.product_id, "quantity": i.quantity} for i in payload.items]
    rpc_resp = user.db.rpc(
        "record_sale_atomic",
        {
            "p_business_id": business_id,
            "p_customer_id": payload.customer_id,
            "p_payment_method": payload.payment_method,
            "p_items": items_json,
        },
    ).execute()
    sale_id = rpc_resp.data
    sale = user.db.table("sales").select("*, sale_items(*)").eq("id", sale_id).single().execute().data
    return sale


@router.get("")
async def list_sales(
    limit: int = Query(default=50, ge=1, le=200),
    ctx: tuple[AuthUser, str] = Depends(get_business_id),
):
    user, business_id = ctx
    return (
        user.db.table("sales")
        .select("*, customers(name)")
        .eq("business_id", business_id)
        .order("created_at", desc=True)
        .limit(limit)
        .execute()
        .data
        or []
    )


@router.get("/stats")
async def get_sales_stats(ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    sales = user.db.table("sales").select("total_amount, gross_profit, payment_method, created_at").eq("business_id", business_id).execute().data or []

    today_str = date.today().isoformat()
    month_prefix = datetime.now(timezone.utc).strftime("%Y-%m")

    daily_rev = 0.0
    monthly_rev = 0.0
    total_profit = 0.0
    payment_breakdown: dict[str, float] = {"cash": 0.0, "upi": 0.0, "credit": 0.0}

    for s in sales:
        amt = float(s["total_amount"])
        prof = float(s["gross_profit"])
        created = str(s["created_at"])
        method = s["payment_method"]

        if created.startswith(today_str):
            daily_rev += amt
        if created.startswith(month_prefix):
            monthly_rev += amt
        total_profit += prof
        if method in payment_breakdown:
            payment_breakdown[method] += amt

    return {
        "daily_revenue": round(daily_rev, 2),
        "monthly_revenue": round(monthly_rev, 2),
        "total_gross_profit": round(total_profit, 2),
        "payment_methods": {k: round(v, 2) for k, v in payment_breakdown.items()},
    }
