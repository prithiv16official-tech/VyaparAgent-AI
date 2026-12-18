from fastapi import APIRouter, Depends, status
from app.core.auth import AuthUser, get_business_id
from app.schemas.models import CreditPaymentRequest, CustomerCreate

router = APIRouter(prefix="/api/customers", tags=["Customers"])


@router.get("")
async def list_customers(ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    return user.db.table("customers").select("*").eq("business_id", business_id).order("name").execute().data or []


@router.post("", status_code=status.HTTP_201_CREATED)
async def add_customer(payload: CustomerCreate, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    data = payload.model_dump()
    data["business_id"] = business_id
    resp = user.db.table("customers").insert(data).execute()
    return resp.data[0]


@router.post("/credit-payment")
async def record_credit_payment(payload: CreditPaymentRequest, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    resp = user.db.rpc(
        "record_credit_payment_atomic",
        {
            "p_business_id": business_id,
            "p_customer_id": payload.customer_id,
            "p_amount": payload.amount,
            "p_transaction_type": payload.transaction_type,
            "p_notes": payload.notes,
        },
    ).execute()
    return {"customer_id": payload.customer_id, "new_outstanding_balance": resp.data}


@router.get("/{customer_id}/transactions")
async def get_customer_transactions(customer_id: str, ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx
    return (
        user.db.table("credit_transactions")
        .select("*")
        .eq("business_id", business_id)
        .eq("customer_id", customer_id)
        .order("created_at", desc=True)
        .execute()
        .data
        or []
    )
