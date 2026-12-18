-- ============================================================================
-- VyaparAgent AI — DEMO SEED DATA (Fictional Grocery Store)
-- Clearly labelled demo data for "Sri Lakshmi Kirana & Grocery (DEMO)"
-- Run this AFTER signing up at least one user in Supabase Auth.
-- ============================================================================

DO $$
DECLARE
    -- Explicitly set the demo user's UUID from Supabase Authentication -> Users
   v_owner_id UUID := '212f26d1-0e60-4ebc-9a11-1b303fad3110';
    v_business_id UUID;
    v_cat_staples UUID;
    v_cat_dairy UUID;
    v_cat_snacks UUID;
    v_prod_dal UUID;
    v_prod_rice UUID;
    v_prod_milk UUID;
BEGIN
    IF v_owner_id IS NULL OR NOT EXISTS (SELECT 1 FROM auth.users WHERE id = v_owner_id) THEN
        RAISE EXCEPTION 'Set v_owner_id to a valid auth.users UUID before running seed.sql.';
    END IF;

    -- Ensure profile exists
    INSERT INTO public.profiles (id, full_name)
    VALUES (v_owner_id, 'Demo Shop Owner')
    ON CONFLICT (id) DO NOTHING;

    -- Idempotency check: skip if demo business already exists for this owner
    SELECT id INTO v_business_id
    FROM public.businesses
    WHERE owner_id = v_owner_id AND name = 'Sri Lakshmi Kirana & Grocery (DEMO)'
    LIMIT 1;

    IF v_business_id IS NOT NULL THEN
        RAISE NOTICE 'Demo business already exists (business_id: %). Skipping seed.', v_business_id;
        RETURN;
    END IF;

    INSERT INTO public.businesses (owner_id, name, business_type, address, currency)
    VALUES (v_owner_id, 'Sri Lakshmi Kirana & Grocery (DEMO)', 'kirana', '14 Gandhi Bazaar, Chennai', 'INR')
    RETURNING id INTO v_business_id;

    INSERT INTO public.categories (business_id, name) VALUES (v_business_id, 'Staples & Grains') RETURNING id INTO v_cat_staples;
    INSERT INTO public.categories (business_id, name) VALUES (v_business_id, 'Dairy & Beverages') RETURNING id INTO v_cat_dairy;
    INSERT INTO public.categories (business_id, name) VALUES (v_business_id, 'Snacks & Biscuits') RETURNING id INTO v_cat_snacks;

    INSERT INTO public.products (business_id, category_id, name, sku, unit, purchase_price, selling_price, quantity, min_stock_threshold, expiry_date)
    VALUES
        (v_business_id, v_cat_staples, 'Toor Dal (1kg)', 'DEMO-DAL-01', 'kg', 120.00, 145.00, 4.0, 10.0, CURRENT_DATE + INTERVAL '180 days')
        RETURNING id INTO v_prod_dal;

    INSERT INTO public.products (business_id, category_id, name, sku, unit, purchase_price, selling_price, quantity, min_stock_threshold, expiry_date)
    VALUES
        (v_business_id, v_cat_staples, 'Ponni Raw Rice (5kg)', 'DEMO-RICE-05', 'bag', 260.00, 310.00, 25.0, 5.0, CURRENT_DATE + INTERVAL '240 days')
        RETURNING id INTO v_prod_rice;

    INSERT INTO public.products (business_id, category_id, name, sku, unit, purchase_price, selling_price, quantity, min_stock_threshold, expiry_date)
    VALUES
        (v_business_id, v_cat_dairy, 'Aavin Full Cream Milk (500ml)', 'DEMO-MILK-01', 'pkt', 22.00, 25.00, 18.0, 10.0, CURRENT_DATE + INTERVAL '2 days')
        RETURNING id INTO v_prod_milk;

    INSERT INTO public.products (business_id, category_id, name, sku, unit, purchase_price, selling_price, quantity, min_stock_threshold, expiry_date)
    VALUES
        (v_business_id, v_cat_snacks, 'Parle-G Gold (100g)', 'DEMO-BISC-01', 'pkt', 8.50, 10.00, 40.0, 15.0, CURRENT_DATE + INTERVAL '120 days');

    -- Demo low-stock alert for Toor Dal (idempotent)
    INSERT INTO public.alerts (business_id, product_id, alert_type, message)
    VALUES (v_business_id, v_prod_dal, 'low_stock', 'Toor Dal (1kg) is running low (4.0 kg left, minimum threshold 10.0 kg).')
    ON CONFLICT (business_id, product_id, alert_type) WHERE is_resolved = FALSE AND product_id IS NOT NULL
    DO UPDATE SET message = EXCLUDED.message, updated_at = NOW();

    -- Demo expense
    INSERT INTO public.expenses (business_id, category, amount, description)
    VALUES (v_business_id, 'Electricity', 1250.00, 'DEMO: Monthly shop electricity bill');

    RAISE NOTICE 'Demo data seeded for business_id: %', v_business_id;
END $$;
