-- ============================================================================
-- VyaparAgent AI — Database Security & Integrity Verification Tests
-- Run inside a transaction that rolls back at the end so no test data persists.
-- ============================================================================

BEGIN;

DO $$
DECLARE
    v_user_a UUID := gen_random_uuid();
    v_user_b UUID := gen_random_uuid();
    v_biz_a UUID;
    v_biz_b UUID;
    v_cat_b UUID;
    v_prod_a UUID;
    v_cust_a UUID;
    v_sale_id UUID;
    v_new_qty NUMERIC;
    v_new_bal NUMERIC;
    v_count INT;
    v_threw BOOLEAN;
BEGIN
    -- Setup two isolated test users in auth.users
    INSERT INTO auth.users (id, email) VALUES (v_user_a, 'test_a@example.com');
    INSERT INTO auth.users (id, email) VALUES (v_user_b, 'test_b@example.com');

    INSERT INTO public.businesses (owner_id, name, business_type)
    VALUES (v_user_a, 'Shop A', 'kirana') RETURNING id INTO v_biz_a;

    INSERT INTO public.businesses (owner_id, name, business_type)
    VALUES (v_user_b, 'Shop B', 'grocery') RETURNING id INTO v_biz_b;

    INSERT INTO public.categories (business_id, name)
    VALUES (v_biz_b, 'Shop B Category') RETURNING id INTO v_cat_b;

    INSERT INTO public.products (business_id, name, purchase_price, selling_price, quantity, min_stock_threshold)
    VALUES (v_biz_a, 'Test Sugar', 40.00, 50.00, 0, 2.0) RETURNING id INTO v_prod_a;

    INSERT INTO public.customers (business_id, name, phone)
    VALUES (v_biz_a, 'Ramesh', '9876543210') RETURNING id INTO v_cust_a;

    -- ------------------------------------------------------------------------
    -- POSITIVE TESTS (as User A)
    -- ------------------------------------------------------------------------
    PERFORM set_config('request.jwt.claim.sub', v_user_a::TEXT, TRUE);
    PERFORM set_config('role', 'authenticated', TRUE);

    -- 1. Stock adjustment adds 10 units
    v_new_qty := public.adjust_stock_atomic(v_biz_a, v_prod_a, 10, 'purchase', 'Initial stock');
    IF v_new_qty <> 10 THEN
        RAISE EXCEPTION 'FAIL: Expected quantity 10, got %', v_new_qty;
    END IF;

    -- 2. Successful sale of 3 units
    v_sale_id := public.record_sale_atomic(
        v_biz_a, v_cust_a, 'credit',
        jsonb_build_array(jsonb_build_object('product_id', v_prod_a, 'quantity', 3))
    );
    SELECT quantity INTO v_new_qty FROM public.products WHERE id = v_prod_a;
    SELECT outstanding_balance INTO v_new_bal FROM public.customers WHERE id = v_cust_a;
    IF v_new_qty <> 7 OR v_new_bal <> 150.00 THEN
        RAISE EXCEPTION 'FAIL: Expected qty=7 and bal=150.00, got qty=%, bal=%', v_new_qty, v_new_bal;
    END IF;

    -- 3. Credit payment of 50.00
    v_new_bal := public.record_credit_payment_atomic(v_biz_a, v_cust_a, 50.00, 'payment_received', 'Partial payment');
    IF v_new_bal <> 100.00 THEN
        RAISE EXCEPTION 'FAIL: Expected bal=100.00, got %', v_new_bal;
    END IF;
    RAISE NOTICE 'PASS: Positive tests (stock adjustment, sale, credit payment) verified.';

    -- ------------------------------------------------------------------------
    -- NEGATIVE TESTS
    -- ------------------------------------------------------------------------
    -- 4. Direct UPDATE on products.quantity blocked
    v_threw := FALSE;
    BEGIN
        UPDATE public.products SET quantity = 999 WHERE id = v_prod_a;
    EXCEPTION WHEN OTHERS THEN
        v_threw := TRUE;
    END;
    IF NOT v_threw THEN
        RAISE EXCEPTION 'FAIL: Direct UPDATE on products.quantity was allowed!';
    END IF;

    -- 5. Direct UPDATE on customers.outstanding_balance blocked
    v_threw := FALSE;
    BEGIN
        UPDATE public.customers SET outstanding_balance = 0 WHERE id = v_cust_a;
    EXCEPTION WHEN OTHERS THEN
        v_threw := TRUE;
    END;
    IF NOT v_threw THEN
        RAISE EXCEPTION 'FAIL: Direct UPDATE on customers.outstanding_balance was allowed!';
    END IF;

    -- 6. Cross-business FK reference blocked
    v_threw := FALSE;
    BEGIN
        INSERT INTO public.products (business_id, category_id, name, purchase_price, selling_price)
        VALUES (v_biz_a, v_cat_b, 'Cross Biz Item', 10, 15);
    EXCEPTION WHEN OTHERS THEN
        v_threw := TRUE;
    END;
    IF NOT v_threw THEN
        RAISE EXCEPTION 'FAIL: Cross-business category FK was allowed!';
    END IF;

    -- 7. Insufficient stock rejected & rolled back
    v_threw := FALSE;
    BEGIN
        PERFORM public.record_sale_atomic(
            v_biz_a, NULL, 'cash',
            jsonb_build_array(jsonb_build_object('product_id', v_prod_a, 'quantity', 999))
        );
    EXCEPTION WHEN OTHERS THEN
        v_threw := TRUE;
    END;
    IF NOT v_threw THEN
        RAISE EXCEPTION 'FAIL: Insufficient stock sale succeeded!';
    END IF;
    SELECT COUNT(*) INTO v_count FROM public.sales WHERE business_id = v_biz_a;
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'FAIL: Expected 1 sale after rollback, got %', v_count;
    END IF;

    -- 8. Tenant isolation (User B)
    PERFORM set_config('request.jwt.claim.sub', v_user_b::TEXT, TRUE);
    SELECT COUNT(*) INTO v_count FROM public.products WHERE id = v_prod_a;
    IF v_count <> 0 THEN
        RAISE EXCEPTION 'FAIL: Tenant isolation breached!';
    END IF;

    v_threw := FALSE;
    BEGIN
        PERFORM public.record_sale_atomic(
            v_biz_a, NULL, 'cash',
            jsonb_build_array(jsonb_build_object('product_id', v_prod_a, 'quantity', 1))
        );
    EXCEPTION WHEN OTHERS THEN
        v_threw := TRUE;
    END;
    IF NOT v_threw THEN
        RAISE EXCEPTION 'FAIL: User B executed record_sale_atomic on Shop A!';
    END IF;

    RAISE NOTICE 'PASS: All negative tests verified.';
    RESET role;
END $$;

ROLLBACK;
