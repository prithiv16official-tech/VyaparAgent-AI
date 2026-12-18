import asyncio
from collections import defaultdict
from datetime import date, datetime, timezone
from fastapi import APIRouter, Depends
from app.core.auth import AuthUser, get_business_id

router = APIRouter(prefix="/api/dashboard", tags=["Dashboard"])


@router.get("/summary")
async def get_dashboard_summary(ctx: tuple[AuthUser, str] = Depends(get_business_id)):
    user, business_id = ctx

    def _q_products():
        return user.db.table("products").select("id, quantity, purchase_price").eq("business_id", business_id).execute().data or []

    def _q_sales():
        return user.db.table("sales").select("id, total_amount, gross_profit, payment_method, created_at").eq("business_id", business_id).order("created_at", desc=True).limit(200).execute().data or []

    def _q_expenses():
        return user.db.table("expenses").select("amount").eq("business_id", business_id).execute().data or []

    def _q_customers():
        return user.db.table("customers").select("outstanding_balance").eq("business_id", business_id).execute().data or []

    def _q_alerts():
        return user.db.table("alerts").select("id, alert_type, message").eq("business_id", business_id).eq("is_resolved", False).order("created_at", desc=True).limit(20).execute().data or []

    products, sales, expenses, customers, alerts = await asyncio.gather(
        asyncio.to_thread(_q_products),
        asyncio.to_thread(_q_sales),
        asyncio.to_thread(_q_expenses),
        asyncio.to_thread(_q_customers),
        asyncio.to_thread(_q_alerts),
    )

    today_str = date.today().isoformat()
    month_prefix = datetime.now(timezone.utc).strftime("%Y-%m")

    today_revenue = 0.0
    monthly_revenue = 0.0
    gross_profit = 0.0
    chart_map: dict[str, dict[str, float]] = defaultdict(lambda: {"revenue": 0.0, "profit": 0.0})

    for s in sales:
        amt = float(s["total_amount"])
        prof = float(s["gross_profit"])
        day_key = str(s["created_at"])[:10]
        if day_key == today_str:
            today_revenue += amt
        if day_key.startswith(month_prefix):
            monthly_revenue += amt
        gross_profit += prof
        chart_map[day_key]["revenue"] += amt
        chart_map[day_key]["profit"] += prof

    sales_chart = [
        {"date": k, "revenue": round(v["revenue"], 2), "profit": round(v["profit"], 2)}
        for k, v in sorted(chart_map.items())
    ][-14:]

    return {
        "total_products": len(products),
        "inventory_value": round(sum(float(p["quantity"]) * float(p["purchase_price"]) for p in products), 2),
        "today_revenue": round(today_revenue, 2),
        "monthly_revenue": round(monthly_revenue, 2),
        "gross_profit": round(gross_profit, 2),
        "total_expenses": round(sum(float(e["amount"]) for e in expenses), 2),
        "outstanding_credit": round(sum(float(c["outstanding_balance"]) for c in customers), 2),
        "low_stock_alerts": alerts,
        "recent_transactions": sales[:10],
        "sales_chart": sales_chart,
    }
