from datetime import date
from typing import Literal
from pydantic import BaseModel, Field


class BusinessCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=120)
    business_type: Literal["kirana", "grocery", "bakery", "stationery", "retail"] = "kirana"
    address: str | None = None
    gstin: str | None = None
    currency: str = "INR"


class BusinessUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=120)
    business_type: Literal["kirana", "grocery", "bakery", "stationery", "retail"] | None = None
    address: str | None = None
    gstin: str | None = None


class CategoryCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=80)


class ProductCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=150)
    category_id: str | None = None
    sku: str | None = None
    unit: str = Field(default="pcs", max_length=20)
    purchase_price: float = Field(..., ge=0)
    selling_price: float = Field(..., ge=0)
    initial_quantity: float = Field(default=0, ge=0)
    min_stock_threshold: float = Field(default=5, ge=0)
    expiry_date: date | None = None


class ProductUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=150)
    category_id: str | None = None
    sku: str | None = None
    unit: str | None = Field(default=None, max_length=20)
    purchase_price: float | None = Field(default=None, ge=0)
    selling_price: float | None = Field(default=None, ge=0)
    min_stock_threshold: float | None = Field(default=None, ge=0)
    expiry_date: date | None = None


class StockAdjustmentRequest(BaseModel):
    product_id: str
    quantity_delta: float = Field(..., ne=0)
    change_type: Literal["purchase", "adjustment", "invoice_import"] = "adjustment"
    notes: str | None = None


class SaleItemInput(BaseModel):
    product_id: str
    quantity: float = Field(..., gt=0)


class SaleCreateRequest(BaseModel):
    customer_id: str | None = None
    payment_method: Literal["cash", "upi", "credit"] = "cash"
    items: list[SaleItemInput] = Field(..., min_length=1)


class CustomerCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=120)
    phone: str | None = Field(default=None, max_length=20)


class CreditPaymentRequest(BaseModel):
    customer_id: str
    amount: float = Field(..., gt=0)
    transaction_type: Literal["credit_given", "payment_received"]
    notes: str | None = None
