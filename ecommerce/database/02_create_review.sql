-- =====================================================================
-- ST0525 DBS CA1 - create_review
-- Creates a review for a product the member has bought.
-- Usage (pgAdmin or the Node app):
--   CALL create_review(member_id, product_id, rating, review_text);
--   e.g. CALL create_review(2, 1, 5, 'Awesome');
--
-- Why a stored procedure: it changes the database (INSERT) and does
-- not need to return a value, so it is invoked with CALL.
--
-- Why RAISE EXCEPTION and not RAISE NOTICE:
--   RAISE NOTICE only prints a message and the procedure carries on.
--   RAISE EXCEPTION stops the procedure, cancels anything it has done,
--   and sends the message back to Node as an error (err.message), so
--   the app can show it to the user. All validation stays here in the
--   database, as the brief requires.
-- =====================================================================

CREATE OR REPLACE PROCEDURE public.create_review(
    IN p_member_id   INT,
    IN p_product_id  INT,
    IN p_rating      INT,
    IN p_review_text TEXT
)
AS $$
DECLARE
    v_id INT;   -- only used to test whether a row exists (FOUND)
BEGIN
    -- 1. Member must exist
    SELECT id INTO v_id FROM public.member WHERE id = p_member_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Member not found.';
    END IF;

    -- 2. Product must exist
    SELECT id INTO v_id FROM public.product WHERE id = p_product_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product not found.';
    END IF;

    -- 3. Rating must be a whole number from 1 to 5
    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be between 1 and 5.';
    END IF;

    -- 4. Review text must not be empty or only spaces
    IF p_review_text IS NULL OR TRIM(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    -- 5. Member must have this product in at least one COMPLETED order
    --    (PACKING or CANCELLED orders do not count). If the product is
    --    in several completed orders, SELECT INTO keeps the first row,
    --    which is all we need to know.
    SELECT so.id INTO v_id
    FROM public.sale_order so
    JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
    WHERE so.member_id   = p_member_id
      AND soi.product_id = p_product_id
      AND so.status      = 'COMPLETED';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'You can only review products from your completed orders.';
    END IF;

    -- 6. Only one review per member per product
    SELECT id INTO v_id
    FROM public.review
    WHERE member_id = p_member_id AND product_id = p_product_id;
    IF FOUND THEN
        RAISE EXCEPTION 'You have already reviewed this product. Please update your existing review instead.';
    END IF;

    INSERT INTO public.review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, TRIM(p_review_text));
END;
$$
LANGUAGE plpgsql;



