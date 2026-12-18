from datetime import date, timedelta
from fastapi import APIRouter, Depends, HTTPException, Query, status
from app.core.auth import AuthUser, get_business_id
from app.schemas.models import CategoryCreate, ProductCreate, ProductUpdate, StockAdjustmentRequest

router = APIRouter(prefix="/api", tags=["Inventory"])


@router.get("/categories")
async def list_categories(ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    return user.db.table("categories").select("*").eq("business_id", business_id).order("name").execute().data or []


@router.post("/categories", status_code=status.HTTP_201_CREATED)
async def create_category(payload: CategoryCreate, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    resp = user.db.table("categories").insert({"business_id": business_id, "name": payload.name}).execute()
    return resp.data[0]


@router.get("/products")
async def list_products(
    search: str | None = Query(default=None),
    category_id: str | None = Query(default=None),
    ctx: tuple[AuthUser, str] = Depends(get_business_id),
):
    user, business_id = ctx
    query = user.db.table("products").select("*, categories(name)").eq("business_id", business_id)
    if search:
        query = query.ilike("name", f"%{search}%")
    if category_id:
        query = query.eq("category_id", category_id)
    return query.order("name").execute().data or []


@router.post("/products", status_code=status.HTTP_201_CREATED)
async def add_product(payload: ProductCreate, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    data = payload.model_dump(exclude={"initial_quantity"})
    data["business_id"] = business_id
    if data.get("expiry_date"):
        data["expiry_date"] = data["expiry_date"].isoformat()

    resp = user.db.table("products").insert(data).execute()
    if not resp.data:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Failed to create product")
    product = resp.data[0]

    if payload.initial_quantity > 0:
        user.db.rpc(
            "adjust_stock_atomic",
            {
                "p_business_id": business_id,
                "p_product_id": product["id"],
                "p_quantity_delta": payload.initial_quantity,
                "p_change_type": "purchase",
                "p_notes": "Initial stock on product creation",
            },
        ).execute()
        product = user.db.table("products").select("*").eq("id", product["id"]).single().execute().data

    return product


@router.patch("/products/{product_id}")
async def update_product(
    product_id: str,
    payload: ProductUpdate,
    ctx: tuple[AuthUser, str] = Depends(get_business_id),
):
    user, business_id = ctx
    updates = payload.model_dump(exclude_unset=True)
    if not updates:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="No fields to update")
    if updates.get("expiry_date"):
        updates["expiry_date"] = updates["expiry_date"].isoformat()
    resp = user.db.table("products").update(updates).eq("id", product_id).eq("business_id", business_id).execute()
    if not resp.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Product not found")
    return resp.data[0]


@router.post("/products/adjust-stock")
async def adjust_stock(payload: StockAdjustmentRequest, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    resp = user.db.rpc(
        "adjust_stock_atomic",
        {
            "p_business_id": business_id,
            "p_product_id": payload.product_id,
            "p_quantity_delta": payload.quantity_delta,
            "p_change_type": payload.change_type,
            "p_notes": payload.notes,
        },
    ).execute()
    return {"product_id": payload.product_id, "new_quantity": resp.data}


@router.get("/products/low-stock")
async def get_low_stock_products(ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    products = user.db.table("products").select("*").eq("business_id", business_id).execute().data or []
    return [p for p in products if float(p["quantity"]) <= float(p["min_stock_threshold"])]


@router.get("/products/expiring")
async def get_expiring_products(
    days: int = Query(default=14, ge=1, le=365),
    ctx: tuple[AuthUser, str] = Depends(get_business_id),
):
    user, business_id = ctx
    cutoff = (date.today() + timedelta(days=days)).isoformat()
    return (
        user.db.table("products")
        .select("*")
        .eq("business_id", business_id)
        .not_.is_("expiry_date", "null")
        .lte("expiry_date", cutoff)
        .order("expiry_date")
        .execute()
        .data
        or []
    )


@router.get("/products/transactions")
async def get_inventory_transactions(
    limit: int = Query(default=50, ge=1, le=200),
    ctx: tuple[AuthUser, str] = Depends(get_business_id),
):
    user, business_id = ctx
    return (
        user.db.table("inventory_transactions")
        .select("*, products(name, unit)")
        .eq("business_id", business_id)
        .order("created_at", desc=True)
        .limit(limit)
        .execute()
        .data
        or []
    )
