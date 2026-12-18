from datetime import date, datetime, timedelta, timezone
from typing import Any
from supabase import Client

READ_ONLY_TOOLS = {
    "get_business_profile",
    "get_inventory",
    "search_products",
    "get_product_details",
    "get_low_stock_products",
    "get_expiring_products",
    "get_inventory_transactions",
    "get_sales_history",
    "get_sales_statistics",
    "get_daily_revenue",
    "get_monthly_revenue",
    "get_profit_summary",
    "get_expenses",
    "get_customers",
    "get_customer_credit",
    "get_dashboard_summary",
}

WRITE_TOOLS = {
    "add_product",
    "update_product",
    "adjust_stock",
    "record_sale",
    "add_customer",
    "record_credit_payment",
    "add_expense",
}

ALL_ALLOWED_TOOLS = READ_ONLY_TOOLS | WRITE_TOOLS


def _fn(name: str, description: str, properties: dict[str, Any], required: list[str] | None = None) -> dict[str, Any]:
    return {
        "type": "function",
        "name": name,
        "description": description,
        "parameters": {
            "type": "object",
            "properties": properties,
            "required": required or [],
        },
    }


TOOL_DEFINITIONS: list[dict[str, Any]] = [
    _fn("get_business_profile", "Get the shop's business profile.", {}),
    _fn("get_inventory", "List all products in the shop inventory.", {}),
    _fn("search_products", "Search products by name.", {"query": {"type": "string"}}, ["query"]),
    _fn("get_product_details", "Get details of a specific product by ID or name.", {"product_id": {"type": "string"}, "name": {"type": "string"}}),
    _fn("get_low_stock_products", "Get products at or below their minimum stock threshold.", {}),
    _fn("get_expiring_products", "Get products expiring within N days.", {"days": {"type": "integer", "default": 14}}),
    _fn("get_inventory_transactions", "Get recent stock movement history.", {"limit": {"type": "integer", "default": 20}}),
    _fn("get_sales_history", "Get recent sales transactions.", {"limit": {"type": "integer", "default": 20}}),
    _fn("get_sales_statistics", "Get daily/monthly revenue, gross profit, and payment method breakdown.", {}),
    _fn("get_daily_revenue", "Get today's total sales revenue.", {}),
    _fn("get_monthly_revenue", "Get current month's total sales revenue.", {}),
    _fn("get_profit_summary", "Get total gross profit and expenses summary.", {}),
    _fn("get_expenses", "List recorded business expenses.", {"limit": {"type": "integer", "default": 20}}),
    _fn("get_customers", "List all customers and their credit balances.", {}),
    _fn("get_customer_credit", "Get credit balance for a customer by name or ID.", {"customer_id": {"type": "string"}, "name": {"type": "string"}}),
    _fn("get_dashboard_summary", "Get full business dashboard summary.", {}),
    # Write tools (require confirmation)
    _fn(
        "add_product",
        "Add a new product to inventory (requires confirmation).",
        {
            "name": {"type": "string"},
            "purchase_price": {"type": "number"},
            "selling_price": {"type": "number"},
            "unit": {"type": "string"},
            "initial_quantity": {"type": "number"},
            "min_stock_threshold": {"type": "number"},
        },
        ["name", "purchase_price", "selling_price"],
    ),
    _fn(
        "update_product",
        "Update an existing product's price, unit, or threshold (requires confirmation).",
        {
            "product_id": {"type": "string"},
            "purchase_price": {"type": "number"},
            "selling_price": {"type": "number"},
            "min_stock_threshold": {"type": "number"},
        },
        ["product_id"],
    ),
    _fn(
        "adjust_stock",
        "Add or remove stock for a product (requires confirmation).",
        {
            "product_id": {"type": "string"},
            "quantity_delta": {"type": "number"},
            "change_type": {"type": "string", "enum": ["purchase", "adjustment", "invoice_import"]},
            "notes": {"type": "string"},
        },
        ["product_id", "quantity_delta"],
    ),
    _fn(
        "record_sale",
        "Record a sale and deduct inventory atomically (requires confirmation).",
        {
            "payment_method": {"type": "string", "enum": ["cash", "upi", "credit"]},
            "customer_id": {"type": "string"},
            "items": {
                "type": "array",
                "items": {
                    "type": "object",
                    "properties": {
                        "product_id": {"type": "string"},
                        "quantity": {"type": "number"},
                    },
                    "required": ["product_id", "quantity"],
                },
            },
        },
        ["items"],
    ),
    _fn(
        "add_customer",
        "Add a new customer (requires confirmation).",
        {"name": {"type": "string"}, "phone": {"type": "string"}},
        ["name"],
    ),
    _fn(
        "record_credit_payment",
        "Record customer credit given or payment received (requires confirmation).",
        {
            "customer_id": {"type": "string"},
            "amount": {"type": "number"},
            "transaction_type": {"type": "string", "enum": ["credit_given", "payment_received"]},
            "notes": {"type": "string"},
        },
        ["customer_id", "amount", "transaction_type"],
    ),
    _fn(
        "add_expense",
        "Record a business expense (requires confirmation).",
        {"category": {"type": "string"}, "amount": {"type": "number"}, "description": {"type": "string"}},
        ["category", "amount"],
    ),
]


def execute_read_tool(name: str, args: dict[str, Any], db: Client, business_id: str) -> Any:
    if name not in READ_ONLY_TOOLS:
        raise ValueError(f"Tool '{name}' is not a read-only tool")

    if name == "get_business_profile":
        return db.table("businesses").select("*").eq("id", business_id).single().execute().data

    if name == "get_inventory":
        return db.table("products").select("id, name, unit, purchase_price, selling_price, quantity, min_stock_threshold, expiry_date").eq("business_id", business_id).order("name").execute().data or []

    if name == "search_products":
        q = str(args.get("query", "")).strip()
        return db.table("products").select("id, name, unit, selling_price, quantity, min_stock_threshold").eq("business_id", business_id).ilike("name", f"%{q}%").execute().data or []

    if name == "get_product_details":
        if args.get("product_id"):
            return db.table("products").select("*").eq("business_id", business_id).eq("id", args["product_id"]).execute().data
        q = str(args.get("name", "")).strip()
        return db.table("products").select("*").eq("business_id", business_id).ilike("name", f"%{q}%").limit(5).execute().data or []

    if name == "get_low_stock_products":
        prods = db.table("products").select("id, name, unit, quantity, min_stock_threshold").eq("business_id", business_id).execute().data or []
        return [p for p in prods if float(p["quantity"]) <= float(p["min_stock_threshold"])]

    if name == "get_expiring_products":
        days = int(args.get("days", 14))
        cutoff = (date.today() + timedelta(days=days)).isoformat()
        return db.table("products").select("id, name, quantity, unit, expiry_date").eq("business_id", business_id).not_.is_("expiry_date", "null").lte("expiry_date", cutoff).order("expiry_date").execute().data or []

    if name == "get_inventory_transactions":
        limit = min(int(args.get("limit", 20)), 100)
        return db.table("inventory_transactions").select("*, products(name, unit)").eq("business_id", business_id).order("created_at", desc=True).limit(limit).execute().data or []

    if name == "get_sales_history":
        limit = min(int(args.get("limit", 20)), 100)
        return db.table("sales").select("id, total_amount, gross_profit, payment_method, created_at").eq("business_id", business_id).order("created_at", desc=True).limit(limit).execute().data or []

    if name in ("get_sales_statistics", "get_daily_revenue", "get_monthly_revenue", "get_profit_summary"):
        sales = db.table("sales").select("total_amount, gross_profit, payment_method, created_at").eq("business_id", business_id).execute().data or []
        today_str = date.today().isoformat()
        month_prefix = datetime.now(timezone.utc).strftime("%Y-%m")
        daily = sum(float(s["total_amount"]) for s in sales if str(s["created_at"]).startswith(today_str))
        monthly = sum(float(s["total_amount"]) for s in sales if str(s["created_at"]).startswith(month_prefix))
        profit = sum(float(s["gross_profit"]) for s in sales)
        if name == "get_daily_revenue":
            return {"date": today_str, "daily_revenue": round(daily, 2)}
        if name == "get_monthly_revenue":
            return {"month": month_prefix, "monthly_revenue": round(monthly, 2)}
        if name == "get_profit_summary":
            expenses = db.table("expenses").select("amount").eq("business_id", business_id).execute().data or []
            total_exp = sum(float(e["amount"]) for e in expenses)
            return {"gross_profit": round(profit, 2), "total_expenses": round(total_exp, 2), "net_estimate": round(profit - total_exp, 2)}
        return {"daily_revenue": round(daily, 2), "monthly_revenue": round(monthly, 2), "gross_profit": round(profit, 2), "sales_count": len(sales)}

    if name == "get_expenses":
        limit = min(int(args.get("limit", 20)), 100)
        return db.table("expenses").select("*").eq("business_id", business_id).order("expense_date", desc=True).limit(limit).execute().data or []

    if name == "get_customers":
        return db.table("customers").select("*").eq("business_id", business_id).order("name").execute().data or []

    if name == "get_customer_credit":
        if args.get("customer_id"):
            return db.table("customers").select("*").eq("business_id", business_id).eq("id", args["customer_id"]).execute().data
        q = str(args.get("name", "")).strip()
        return db.table("customers").select("*").eq("business_id", business_id).ilike("name", f"%{q}%").execute().data or []

    if name == "get_dashboard_summary":
        prods = db.table("products").select("id, quantity, purchase_price, min_stock_threshold").eq("business_id", business_id).execute().data or []
        alerts = db.table("alerts").select("alert_type, message").eq("business_id", business_id).eq("is_resolved", False).execute().data or []
        sales = db.table("sales").select("total_amount, gross_profit").eq("business_id", business_id).execute().data or []
        return {
            "total_products": len(prods),
            "inventory_value": round(sum(float(p["quantity"]) * float(p["purchase_price"]) for p in prods), 2),
            "total_revenue": round(sum(float(s["total_amount"]) for s in sales), 2),
            "gross_profit": round(sum(float(s["gross_profit"]) for s in sales), 2),
            "active_alerts_count": len(alerts),
            "active_alerts": alerts[:5],
        }

    raise ValueError(f"Unhandled read tool: {name}")


def execute_write_tool(name: str, args: dict[str, Any], db: Client, business_id: str) -> Any:
    if name not in WRITE_TOOLS:
        raise ValueError(f"Tool '{name}' is not a write tool")

    if name == "add_product":
        initial_qty = float(args.get("initial_quantity", 0))
        payload = {
            "business_id": business_id,
            "name": str(args["name"]),
            "purchase_price": float(args["purchase_price"]),
            "selling_price": float(args["selling_price"]),
            "unit": str(args.get("unit", "pcs")),
            "min_stock_threshold": float(args.get("min_stock_threshold", 5)),
        }
        prod = db.table("products").insert(payload).execute().data[0]
        if initial_qty > 0:
            db.rpc("adjust_stock_atomic", {
                "p_business_id": business_id,
                "p_product_id": prod["id"],
                "p_quantity_delta": initial_qty,
                "p_change_type": "purchase",
                "p_notes": "Initial stock via AI agent",
            }).execute()
        return {"product_id": prod["id"], "name": prod["name"], "initial_quantity": initial_qty}

    if name == "update_product":
        updates = {k: v for k, v in args.items() if k in ("purchase_price", "selling_price", "min_stock_threshold") and v is not None}
        if not updates:
            raise ValueError("No valid fields to update")
        resp = db.table("products").update(updates).eq("id", args["product_id"]).eq("business_id", business_id).execute()
        if not resp.data:
            raise ValueError("Product not found")
        return resp.data[0]

    if name == "adjust_stock":
        resp = db.rpc("adjust_stock_atomic", {
            "p_business_id": business_id,
            "p_product_id": args["product_id"],
            "p_quantity_delta": float(args["quantity_delta"]),
            "p_change_type": args.get("change_type", "adjustment"),
            "p_notes": args.get("notes") or "Adjusted via AI agent",
        }).execute()
        return {"product_id": args["product_id"], "new_quantity": resp.data}

    if name == "record_sale":
        resp = db.rpc("record_sale_atomic", {
            "p_business_id": business_id,
            "p_customer_id": args.get("customer_id"),
            "p_payment_method": args.get("payment_method", "cash"),
            "p_items": args["items"],
        }).execute()
        return {"sale_id": resp.data}

    if name == "add_customer":
        resp = db.table("customers").insert({
            "business_id": business_id,
            "name": str(args["name"]),
            "phone": args.get("phone"),
        }).execute()
        return resp.data[0]

    if name == "record_credit_payment":
        resp = db.rpc("record_credit_payment_atomic", {
            "p_business_id": business_id,
            "p_customer_id": args["customer_id"],
            "p_amount": float(args["amount"]),
            "p_transaction_type": args["transaction_type"],
            "p_notes": args.get("notes"),
        }).execute()
        return {"customer_id": args["customer_id"], "new_outstanding_balance": resp.data}

    if name == "add_expense":
        resp = db.table("expenses").insert({
            "business_id": business_id,
            "category": str(args["category"]),
            "amount": float(args["amount"]),
            "description": args.get("description"),
        }).execute()
        return resp.data[0]

    raise ValueError(f"Unhandled write tool: {name}")
