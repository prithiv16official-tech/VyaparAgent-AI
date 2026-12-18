-- VyaparAgent AI — Supabase PostgreSQL Schema (Hardened & Idempotent)
-- Phase 1: Multi-tenant, RLS-enforced schema for Indian small businesses

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================================
-- Helper: updated_at trigger
-- ============================================================================
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;

-- ============================================================================
-- 1. profiles (linked to auth.users)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name TEXT NOT NULL DEFAULT '',
    phone TEXT,
    preferred_language TEXT NOT NULL DEFAULT 'en' CHECK (preferred_language IN ('en', 'hi', 'ta')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DROP TRIGGER IF EXISTS trg_profiles_updated_at ON public.profiles;
CREATE TRIGGER trg_profiles_updated_at
BEFORE UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- Auto-create profile on Supabase Auth signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    INSERT INTO public.profiles (id, full_name)
    VALUES (NEW.id, COALESCE(NEW.raw_user_meta_data->>'full_name', ''))
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================================================
-- 2. businesses
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.businesses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    business_type TEXT NOT NULL DEFAULT 'kirana' CHECK (business_type IN ('kirana', 'grocery', 'bakery', 'stationery', 'retail')),
    address TEXT,
    gstin TEXT,
    currency TEXT NOT NULL DEFAULT 'INR',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_businesses_owner_id ON public.businesses(owner_id);

DROP TRIGGER IF EXISTS trg_businesses_updated_at ON public.businesses;
CREATE TRIGGER trg_businesses_updated_at
BEFORE UPDATE ON public.businesses
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- Helper function for RLS ownership checks
CREATE OR REPLACE FUNCTION public.is_business_owner(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.businesses b
        WHERE b.id = p_business_id AND b.owner_id = auth.uid()
    );
$$;

REVOKE ALL ON FUNCTION public.is_business_owner(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_business_owner(UUID) TO authenticated;

-- ============================================================================
-- 3. categories
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.categories (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (business_id, name),
    UNIQUE (business_id, id)
);

CREATE INDEX IF NOT EXISTS idx_categories_business_id ON public.categories(business_id);

DROP TRIGGER IF EXISTS trg_categories_updated_at ON public.categories;
CREATE TRIGGER trg_categories_updated_at
BEFORE UPDATE ON public.categories
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 4. products
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.products (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    category_id UUID,
    name TEXT NOT NULL,
    sku TEXT,
    unit TEXT NOT NULL DEFAULT 'pcs',
    purchase_price NUMERIC(12, 2) NOT NULL CHECK (purchase_price >= 0),
    selling_price NUMERIC(12, 2) NOT NULL CHECK (selling_price >= 0),
    quantity NUMERIC(12, 3) NOT NULL DEFAULT 0 CHECK (quantity >= 0),
    min_stock_threshold NUMERIC(12, 3) NOT NULL DEFAULT 5 CHECK (min_stock_threshold >= 0),
    expiry_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (business_id, id),
    CONSTRAINT fk_products_category_same_business
        FOREIGN KEY (business_id, category_id)
        REFERENCES public.categories(business_id, id)
        ON DELETE SET NULL (category_id)
);

CREATE INDEX IF NOT EXISTS idx_products_business_id ON public.products(business_id);
CREATE INDEX IF NOT EXISTS idx_products_category_id ON public.products(category_id);
CREATE INDEX IF NOT EXISTS idx_products_expiry_date ON public.products(business_id, expiry_date);

DROP TRIGGER IF EXISTS trg_products_updated_at ON public.products;
CREATE TRIGGER trg_products_updated_at
BEFORE UPDATE ON public.products
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 5. inventory_transactions
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.inventory_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    product_id UUID NOT NULL,
    change_type TEXT NOT NULL CHECK (change_type IN ('purchase', 'sale', 'adjustment', 'invoice_import')),
    quantity_delta NUMERIC(12, 3) NOT NULL,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_inv_tx_product_same_business
        FOREIGN KEY (business_id, product_id)
        REFERENCES public.products(business_id, id)
        ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_inv_tx_business_id ON public.inventory_transactions(business_id);
CREATE INDEX IF NOT EXISTS idx_inv_tx_product_id ON public.inventory_transactions(product_id);

DROP TRIGGER IF EXISTS trg_inventory_transactions_updated_at ON public.inventory_transactions;
CREATE TRIGGER trg_inventory_transactions_updated_at
BEFORE UPDATE ON public.inventory_transactions
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 6. customers
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.customers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    phone TEXT,
    outstanding_balance NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (outstanding_balance >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (business_id, id)
);

CREATE INDEX IF NOT EXISTS idx_customers_business_id ON public.customers(business_id);

DROP TRIGGER IF EXISTS trg_customers_updated_at ON public.customers;
CREATE TRIGGER trg_customers_updated_at
BEFORE UPDATE ON public.customers
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 7. sales
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.sales (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    customer_id UUID,
    total_amount NUMERIC(12, 2) NOT NULL CHECK (total_amount >= 0),
    total_cost NUMERIC(12, 2) NOT NULL CHECK (total_cost >= 0),
    gross_profit NUMERIC(12, 2) NOT NULL,
    payment_method TEXT NOT NULL DEFAULT 'cash' CHECK (payment_method IN ('cash', 'upi', 'credit')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (business_id, id),
    CONSTRAINT fk_sales_customer_same_business
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers(business_id, id)
        ON DELETE SET NULL (customer_id)
);

CREATE INDEX IF NOT EXISTS idx_sales_business_id ON public.sales(business_id);
CREATE INDEX IF NOT EXISTS idx_sales_created_at ON public.sales(business_id, created_at DESC);

DROP TRIGGER IF EXISTS trg_sales_updated_at ON public.sales;
CREATE TRIGGER trg_sales_updated_at
BEFORE UPDATE ON public.sales
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 8. sale_items
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.sale_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    sale_id UUID NOT NULL,
    product_id UUID NOT NULL,
    quantity NUMERIC(12, 3) NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price >= 0),
    unit_cost NUMERIC(12, 2) NOT NULL CHECK (unit_cost >= 0),
    line_total NUMERIC(12, 2) NOT NULL CHECK (line_total >= 0),
    line_profit NUMERIC(12, 2) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_sale_items_sale_same_business
        FOREIGN KEY (business_id, sale_id)
        REFERENCES public.sales(business_id, id)
        ON DELETE CASCADE,
    CONSTRAINT fk_sale_items_product_same_business
        FOREIGN KEY (business_id, product_id)
        REFERENCES public.products(business_id, id)
        ON DELETE RESTRICT
);

CREATE INDEX IF NOT EXISTS idx_sale_items_sale_id ON public.sale_items(sale_id);
CREATE INDEX IF NOT EXISTS idx_sale_items_business_id ON public.sale_items(business_id);

DROP TRIGGER IF EXISTS trg_sale_items_updated_at ON public.sale_items;
CREATE TRIGGER trg_sale_items_updated_at
BEFORE UPDATE ON public.sale_items
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 9. expenses
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.expenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    category TEXT NOT NULL,
    amount NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    description TEXT,
    expense_date DATE NOT NULL DEFAULT CURRENT_DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_expenses_business_id ON public.expenses(business_id);

DROP TRIGGER IF EXISTS trg_expenses_updated_at ON public.expenses;
CREATE TRIGGER trg_expenses_updated_at
BEFORE UPDATE ON public.expenses
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 10. credit_transactions
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.credit_transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    customer_id UUID NOT NULL,
    sale_id UUID,
    amount NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    transaction_type TEXT NOT NULL CHECK (transaction_type IN ('credit_given', 'payment_received')),
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_credit_tx_customer_same_business
        FOREIGN KEY (business_id, customer_id)
        REFERENCES public.customers(business_id, id)
        ON DELETE CASCADE,
    CONSTRAINT fk_credit_tx_sale_same_business
        FOREIGN KEY (business_id, sale_id)
        REFERENCES public.sales(business_id, id)
        ON DELETE SET NULL (sale_id)
);

CREATE INDEX IF NOT EXISTS idx_credit_tx_business_id ON public.credit_transactions(business_id);
CREATE INDEX IF NOT EXISTS idx_credit_tx_customer_id ON public.credit_transactions(customer_id);

DROP TRIGGER IF EXISTS trg_credit_transactions_updated_at ON public.credit_transactions;
CREATE TRIGGER trg_credit_transactions_updated_at
BEFORE UPDATE ON public.credit_transactions
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 11. invoices
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.invoices (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    supplier_name TEXT,
    invoice_number TEXT,
    invoice_date DATE,
    total_amount NUMERIC(12, 2) CHECK (total_amount >= 0),
    status TEXT NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_review', 'confirmed', 'rejected')),
    extracted_data JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_invoices_business_id ON public.invoices(business_id);

DROP TRIGGER IF EXISTS trg_invoices_updated_at ON public.invoices;
CREATE TRIGGER trg_invoices_updated_at
BEFORE UPDATE ON public.invoices
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 12. alerts
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.alerts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    product_id UUID,
    alert_type TEXT NOT NULL CHECK (alert_type IN ('low_stock', 'out_of_stock', 'near_expiry', 'pending_payment')),
    message TEXT NOT NULL,
    is_resolved BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_alerts_product_same_business
        FOREIGN KEY (business_id, product_id)
        REFERENCES public.products(business_id, id)
        ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_alerts_business_id ON public.alerts(business_id, is_resolved);

-- Prevent duplicate unresolved alerts for the same product & alert_type
CREATE UNIQUE INDEX IF NOT EXISTS uq_alerts_unresolved_product_type
    ON public.alerts(business_id, product_id, alert_type)
    WHERE is_resolved = FALSE AND product_id IS NOT NULL;

DROP TRIGGER IF EXISTS trg_alerts_updated_at ON public.alerts;
CREATE TRIGGER trg_alerts_updated_at
BEFORE UPDATE ON public.alerts
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 13. conversations
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.conversations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    title TEXT NOT NULL DEFAULT 'New Conversation',
    language TEXT NOT NULL DEFAULT 'en' CHECK (language IN ('en', 'hi', 'ta')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (business_id, id)
);

CREATE INDEX IF NOT EXISTS idx_conversations_business_id ON public.conversations(business_id);

DROP TRIGGER IF EXISTS trg_conversations_updated_at ON public.conversations;
CREATE TRIGGER trg_conversations_updated_at
BEFORE UPDATE ON public.conversations
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 14. messages
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    conversation_id UUID NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('user', 'assistant', 'tool')),
    content TEXT NOT NULL DEFAULT '',
    tool_calls JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_messages_conversation_same_business
        FOREIGN KEY (business_id, conversation_id)
        REFERENCES public.conversations(business_id, id)
        ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_messages_conversation_id ON public.messages(conversation_id, created_at);

DROP TRIGGER IF EXISTS trg_messages_updated_at ON public.messages;
CREATE TRIGGER trg_messages_updated_at
BEFORE UPDATE ON public.messages
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 15. agent_actions (Immutable Audit Log)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.agent_actions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    conversation_id UUID,
    tool_name TEXT NOT NULL,
    arguments JSONB NOT NULL DEFAULT '{}'::jsonb,
    status TEXT NOT NULL CHECK (status IN ('pending_confirmation', 'executed', 'cancelled', 'failed')),
    result JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_agent_actions_conversation_same_business
        FOREIGN KEY (business_id, conversation_id)
        REFERENCES public.conversations(business_id, id)
        ON DELETE SET NULL (conversation_id)
);

CREATE INDEX IF NOT EXISTS idx_agent_actions_business_id ON public.agent_actions(business_id, created_at DESC);

DROP TRIGGER IF EXISTS trg_agent_actions_updated_at ON public.agent_actions;
CREATE TRIGGER trg_agent_actions_updated_at
BEFORE UPDATE ON public.agent_actions
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- 16. business_memory
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.business_memory (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
    memory_key TEXT NOT NULL,
    memory_value TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (business_id, memory_key)
);

CREATE INDEX IF NOT EXISTS idx_business_memory_business_id ON public.business_memory(business_id);

DROP TRIGGER IF EXISTS trg_business_memory_updated_at ON public.business_memory;
CREATE TRIGGER trg_business_memory_updated_at
BEFORE UPDATE ON public.business_memory
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================================
-- Row Level Security (RLS) Policies
-- ============================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.businesses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.credit_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.alerts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.agent_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_memory ENABLE ROW LEVEL SECURITY;

-- Profiles
DROP POLICY IF EXISTS "profiles_select_own" ON public.profiles;
CREATE POLICY "profiles_select_own" ON public.profiles FOR SELECT USING (id = auth.uid());
DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE USING (id = auth.uid());

-- Businesses
DROP POLICY IF EXISTS "businesses_all_own" ON public.businesses;
CREATE POLICY "businesses_all_own" ON public.businesses
    FOR ALL USING (owner_id = auth.uid()) WITH CHECK (owner_id = auth.uid());

-- Standard owner-managed tables
DROP POLICY IF EXISTS "categories_owner" ON public.categories;
CREATE POLICY "categories_owner" ON public.categories FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "products_owner" ON public.products;
CREATE POLICY "products_owner" ON public.products FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "customers_owner" ON public.customers;
CREATE POLICY "customers_owner" ON public.customers FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "expenses_owner" ON public.expenses;
CREATE POLICY "expenses_owner" ON public.expenses FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "invoices_owner" ON public.invoices;
CREATE POLICY "invoices_owner" ON public.invoices FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "alerts_owner" ON public.alerts;
CREATE POLICY "alerts_owner" ON public.alerts FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "conversations_owner" ON public.conversations;
CREATE POLICY "conversations_owner" ON public.conversations FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "messages_owner" ON public.messages;
CREATE POLICY "messages_owner" ON public.messages FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "business_memory_owner" ON public.business_memory;
CREATE POLICY "business_memory_owner" ON public.business_memory FOR ALL USING (public.is_business_owner(business_id)) WITH CHECK (public.is_business_owner(business_id));

-- Ledger / Transaction tables: SELECT-only for clients; mutations MUST go through atomic RPCs
DROP POLICY IF EXISTS "inv_tx_owner" ON public.inventory_transactions;
DROP POLICY IF EXISTS "inv_tx_select_owner" ON public.inventory_transactions;
CREATE POLICY "inv_tx_select_owner" ON public.inventory_transactions FOR SELECT USING (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "sales_owner" ON public.sales;
DROP POLICY IF EXISTS "sales_select_owner" ON public.sales;
CREATE POLICY "sales_select_owner" ON public.sales FOR SELECT USING (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "sale_items_owner" ON public.sale_items;
DROP POLICY IF EXISTS "sale_items_select_owner" ON public.sale_items;
CREATE POLICY "sale_items_select_owner" ON public.sale_items FOR SELECT USING (public.is_business_owner(business_id));

DROP POLICY IF EXISTS "credit_tx_owner" ON public.credit_transactions;
DROP POLICY IF EXISTS "credit_tx_select_owner" ON public.credit_transactions;
CREATE POLICY "credit_tx_select_owner" ON public.credit_transactions FOR SELECT USING (public.is_business_owner(business_id));

-- Agent audit logs: SELECT-only for clients (backend service_role writes audit logs)
DROP POLICY IF EXISTS "agent_actions_owner" ON public.agent_actions;
DROP POLICY IF EXISTS "agent_actions_select_owner" ON public.agent_actions;
CREATE POLICY "agent_actions_select_owner" ON public.agent_actions FOR SELECT USING (public.is_business_owner(business_id));
DROP POLICY IF EXISTS "agent_actions_insert_owner" ON public.agent_actions;

-- Column-level privileges: prevent direct client writes to products.quantity and customers.outstanding_balance
REVOKE INSERT, UPDATE ON public.products FROM authenticated;
GRANT SELECT, DELETE ON public.products TO authenticated;
GRANT INSERT (id, business_id, category_id, name, sku, unit, purchase_price, selling_price, min_stock_threshold, expiry_date) ON public.products TO authenticated;
GRANT UPDATE (category_id, name, sku, unit, purchase_price, selling_price, min_stock_threshold, expiry_date) ON public.products TO authenticated;

REVOKE INSERT, UPDATE ON public.customers FROM authenticated;
GRANT SELECT, DELETE ON public.customers TO authenticated;
GRANT INSERT (id, business_id, name, phone) ON public.customers TO authenticated;
GRANT UPDATE (name, phone) ON public.customers TO authenticated;

-- ============================================================================
-- Atomic RPC 1: record_sale_atomic
-- ============================================================================
CREATE OR REPLACE FUNCTION public.record_sale_atomic(
    p_business_id UUID,
    p_customer_id UUID,
    p_payment_method TEXT,
    p_items JSONB
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_sale_id UUID;
    v_total_amount NUMERIC(12, 2) := 0;
    v_total_cost NUMERIC(12, 2) := 0;
    v_item JSONB;
    v_product RECORD;
    v_qty NUMERIC(12, 3);
    v_line_total NUMERIC(12, 2);
    v_line_cost NUMERIC(12, 2);
    v_new_qty NUMERIC(12, 3);
BEGIN
    IF p_business_id IS NULL OR NOT public.is_business_owner(p_business_id) THEN
        RAISE EXCEPTION 'Unauthorized: user does not own this business';
    END IF;

    IF p_payment_method IS NULL OR p_payment_method NOT IN ('cash', 'upi', 'credit') THEN
        RAISE EXCEPTION 'Invalid payment method: %', COALESCE(p_payment_method, 'NULL');
    END IF;

    IF p_customer_id IS NOT NULL THEN
        IF NOT EXISTS (
            SELECT 1 FROM public.customers c
            WHERE c.id = p_customer_id AND c.business_id = p_business_id
        ) THEN
            RAISE EXCEPTION 'Customer does not belong to this business';
        END IF;
    ELSIF p_payment_method = 'credit' THEN
        RAISE EXCEPTION 'Customer is required for credit sales';
    END IF;

    IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Sale must contain a non-empty JSON array of items';
    END IF;

    INSERT INTO public.sales (business_id, customer_id, total_amount, total_cost, gross_profit, payment_method)
    VALUES (p_business_id, p_customer_id, 0, 0, 0, p_payment_method)
    RETURNING id INTO v_sale_id;

    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
    LOOP
        IF (v_item->>'product_id') IS NULL OR (v_item->>'quantity') IS NULL THEN
            RAISE EXCEPTION 'Each sale item must include product_id and quantity';
        END IF;

        v_qty := (v_item->>'quantity')::NUMERIC(12, 3);
        IF v_qty = 'NaN'::NUMERIC OR v_qty <= 0 THEN
            RAISE EXCEPTION 'Item quantity must be a positive finite number';
        END IF;

        SELECT * INTO v_product
        FROM public.products
        WHERE id = (v_item->>'product_id')::UUID AND business_id = p_business_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Product not found in business';
        END IF;

        IF v_product.quantity < v_qty THEN
            RAISE EXCEPTION 'Insufficient stock for product % (available: %, requested: %)', v_product.name, v_product.quantity, v_qty;
        END IF;

        v_new_qty := v_product.quantity - v_qty;
        v_line_total := ROUND(v_product.selling_price * v_qty, 2);
        v_line_cost := ROUND(v_product.purchase_price * v_qty, 2);

        UPDATE public.products
        SET quantity = v_new_qty
        WHERE id = v_product.id;

        INSERT INTO public.sale_items (business_id, sale_id, product_id, quantity, unit_price, unit_cost, line_total, line_profit)
        VALUES (p_business_id, v_sale_id, v_product.id, v_qty, v_product.selling_price, v_product.purchase_price, v_line_total, v_line_total - v_line_cost);

        INSERT INTO public.inventory_transactions (business_id, product_id, change_type, quantity_delta, notes)
        VALUES (p_business_id, v_product.id, 'sale', -v_qty, 'Sale #' || v_sale_id::TEXT);

        IF v_new_qty = 0 THEN
            INSERT INTO public.alerts (business_id, product_id, alert_type, message)
            VALUES (p_business_id, v_product.id, 'out_of_stock', v_product.name || ' is now out of stock.')
            ON CONFLICT (business_id, product_id, alert_type) WHERE is_resolved = FALSE AND product_id IS NOT NULL
            DO UPDATE SET message = EXCLUDED.message, updated_at = NOW();
        ELSIF v_new_qty <= v_product.min_stock_threshold THEN
            INSERT INTO public.alerts (business_id, product_id, alert_type, message)
            VALUES (p_business_id, v_product.id, 'low_stock', v_product.name || ' is running low (' || v_new_qty || ' ' || v_product.unit || ' left).')
            ON CONFLICT (business_id, product_id, alert_type) WHERE is_resolved = FALSE AND product_id IS NOT NULL
            DO UPDATE SET message = EXCLUDED.message, updated_at = NOW();
        END IF;

        v_total_amount := v_total_amount + v_line_total;
        v_total_cost := v_total_cost + v_line_cost;
    END LOOP;

    UPDATE public.sales
    SET total_amount = v_total_amount,
        total_cost = v_total_cost,
        gross_profit = v_total_amount - v_total_cost
    WHERE id = v_sale_id;

    IF p_payment_method = 'credit' THEN
        UPDATE public.customers
        SET outstanding_balance = outstanding_balance + v_total_amount
        WHERE id = p_customer_id AND business_id = p_business_id;

        INSERT INTO public.credit_transactions (business_id, customer_id, sale_id, amount, transaction_type, notes)
        VALUES (p_business_id, p_customer_id, v_sale_id, v_total_amount, 'credit_given', 'Credit sale #' || v_sale_id::TEXT);
    END IF;

    RETURN v_sale_id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_sale_atomic(UUID, UUID, TEXT, JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.record_sale_atomic(UUID, UUID, TEXT, JSONB) TO authenticated;

-- ============================================================================
-- Atomic RPC 2: adjust_stock_atomic
-- ============================================================================
CREATE OR REPLACE FUNCTION public.adjust_stock_atomic(
    p_business_id UUID,
    p_product_id UUID,
    p_quantity_delta NUMERIC,
    p_change_type TEXT,
    p_notes TEXT DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_product RECORD;
    v_new_qty NUMERIC(12, 3);
BEGIN
    IF p_business_id IS NULL OR NOT public.is_business_owner(p_business_id) THEN
        RAISE EXCEPTION 'Unauthorized: user does not own this business';
    END IF;

    IF p_change_type IS NULL OR p_change_type NOT IN ('purchase', 'adjustment', 'invoice_import') THEN
        RAISE EXCEPTION 'Invalid stock change_type: %', COALESCE(p_change_type, 'NULL');
    END IF;

    IF p_quantity_delta IS NULL OR p_quantity_delta = 'NaN'::NUMERIC OR p_quantity_delta = 0 THEN
        RAISE EXCEPTION 'quantity_delta must be a non-zero finite number';
    END IF;

    SELECT * INTO v_product
    FROM public.products
    WHERE id = p_product_id AND business_id = p_business_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product not found in business';
    END IF;

    v_new_qty := v_product.quantity + p_quantity_delta;
    IF v_new_qty < 0 THEN
        RAISE EXCEPTION 'Insufficient stock for adjustment (available: %, delta: %)', v_product.quantity, p_quantity_delta;
    END IF;

    UPDATE public.products
    SET quantity = v_new_qty
    WHERE id = v_product.id;

    INSERT INTO public.inventory_transactions (business_id, product_id, change_type, quantity_delta, notes)
    VALUES (p_business_id, v_product.id, p_change_type, p_quantity_delta, p_notes);

    IF v_new_qty = 0 THEN
        INSERT INTO public.alerts (business_id, product_id, alert_type, message)
        VALUES (p_business_id, v_product.id, 'out_of_stock', v_product.name || ' is now out of stock.')
        ON CONFLICT (business_id, product_id, alert_type) WHERE is_resolved = FALSE AND product_id IS NOT NULL
        DO UPDATE SET message = EXCLUDED.message, updated_at = NOW();
    ELSE
        UPDATE public.alerts
        SET is_resolved = TRUE, updated_at = NOW()
        WHERE business_id = p_business_id AND product_id = v_product.id AND alert_type = 'out_of_stock' AND is_resolved = FALSE;

        IF v_new_qty <= v_product.min_stock_threshold THEN
            INSERT INTO public.alerts (business_id, product_id, alert_type, message)
            VALUES (p_business_id, v_product.id, 'low_stock', v_product.name || ' is running low (' || v_new_qty || ' ' || v_product.unit || ' left).')
            ON CONFLICT (business_id, product_id, alert_type) WHERE is_resolved = FALSE AND product_id IS NOT NULL
            DO UPDATE SET message = EXCLUDED.message, updated_at = NOW();
        ELSE
            UPDATE public.alerts
            SET is_resolved = TRUE, updated_at = NOW()
            WHERE business_id = p_business_id AND product_id = v_product.id AND alert_type = 'low_stock' AND is_resolved = FALSE;
        END IF;
    END IF;

    RETURN v_new_qty;
END;
$$;

REVOKE ALL ON FUNCTION public.adjust_stock_atomic(UUID, UUID, NUMERIC, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.adjust_stock_atomic(UUID, UUID, NUMERIC, TEXT, TEXT) TO authenticated;

-- ============================================================================
-- Atomic RPC 3: record_credit_payment_atomic
-- ============================================================================
CREATE OR REPLACE FUNCTION public.record_credit_payment_atomic(
    p_business_id UUID,
    p_customer_id UUID,
    p_amount NUMERIC,
    p_transaction_type TEXT,
    p_notes TEXT DEFAULT NULL
)
RETURNS NUMERIC
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_customer RECORD;
    v_new_balance NUMERIC(12, 2);
BEGIN
    IF p_business_id IS NULL OR NOT public.is_business_owner(p_business_id) THEN
        RAISE EXCEPTION 'Unauthorized: user does not own this business';
    END IF;

    IF p_amount IS NULL OR p_amount = 'NaN'::NUMERIC OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Amount must be a positive finite number';
    END IF;

    IF p_transaction_type IS NULL OR p_transaction_type NOT IN ('credit_given', 'payment_received') THEN
        RAISE EXCEPTION 'Invalid transaction_type: %', COALESCE(p_transaction_type, 'NULL');
    END IF;

    SELECT * INTO v_customer
    FROM public.customers
    WHERE id = p_customer_id AND business_id = p_business_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Customer not found in business';
    END IF;

    IF p_transaction_type = 'credit_given' THEN
        v_new_balance := v_customer.outstanding_balance + p_amount;
    ELSE
        v_new_balance := v_customer.outstanding_balance - p_amount;
        IF v_new_balance < 0 THEN
            RAISE EXCEPTION 'Payment exceeds outstanding balance (balance: %, payment: %)', v_customer.outstanding_balance, p_amount;
        END IF;
    END IF;

    UPDATE public.customers
    SET outstanding_balance = v_new_balance
    WHERE id = v_customer.id;

    INSERT INTO public.credit_transactions (business_id, customer_id, amount, transaction_type, notes)
    VALUES (p_business_id, v_customer.id, p_amount, p_transaction_type, p_notes);

    RETURN v_new_balance;
END;
$$;

REVOKE ALL ON FUNCTION public.record_credit_payment_atomic(UUID, UUID, NUMERIC, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.record_credit_payment_atomic(UUID, UUID, NUMERIC, TEXT, TEXT) TO authenticated;
