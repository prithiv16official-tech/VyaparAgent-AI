from fastapi import APIRouter, Depends, HTTPException, status
from app.core.auth import AuthUser, get_business_id, get_current_user
from app.schemas.models import BusinessCreate, BusinessUpdate

router = APIRouter(prefix="/api/business", tags=["Business"])


@router.get("")
async def get_business(user: AuthUser = Depends(get_current_user)):
    resp = user.db.table("businesses").select("*").limit(1).execute()
    if not resp.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No business found for user")
    return resp.data[0]


@router.post("", status_code=status.HTTP_201_CREATED)
async def create_business(payload: BusinessCreate, user: AuthUser = Depends(get_current_user)):
    data = payload.model_dump()
    data["owner_id"] = user.user_id
    resp = user.db.table("businesses").insert(data).execute()
    if not resp.data:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Failed to create business")
    return resp.data[0]


@router.patch("")
async def update_business(
    payload: BusinessUpdate,
    ctx: tuple[AuthUser, str] = Depends(get_business_id),
):
    user, business_id = ctx
    updates = payload.model_dump(exclude_unset=True)
    if not updates:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="No fields to update")
    resp = user.db.table("businesses").update(updates).eq("id", business_id).execute()
    return resp.data[0]


@router.get("/stats")
async def get_business_stats(ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    products = user.db.table("products").select("id, quantity, purchase_price").eq("business_id", business_id).execute().data or []
    sales = user.db.table("sales").select("total_amount, gross_profit").eq("business_id", business_id).execute().data or []
    customers = user.db.table("customers").select("outstanding_balance").eq("business_id", business_id).execute().data or []

    return {
        "total_products": len(products),
        "inventory_value": round(sum(float(p["quantity"]) * float(p["purchase_price"]) for p in products), 2),
        "total_sales_count": len(sales),
        "total_revenue": round(sum(float(s["total_amount"]) for s in sales), 2),
        "total_gross_profit": round(sum(float(s["gross_profit"]) for s in sales), 2),
        "total_outstanding_credit": round(sum(float(c["outstanding_balance"]) for c in customers), 2),
    }
