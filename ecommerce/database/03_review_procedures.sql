-- =====================================================================
-- ST0525 DBS CA1 - update_review, delete_review, get_reviews
-- Run in pgAdmin (Query Tool) on "ecommerce", after files 01 and 02.
--
-- Access control: every routine takes p_member_id = the member who is
-- logged in. The Node app takes this id from the login token (JWT),
-- never from the form, so a member cannot pretend to be someone else.
-- The routines then check that the member owns the review.
--
-- Procedure or function?
--   update_review / delete_review change data and return nothing
--     -> PROCEDURE, run with CALL
--   get_reviews returns rows
--     -> FUNCTION with RETURNS TABLE + RETURN QUERY (Lecture 7),
--        run with SELECT * FROM get_reviews(...)
-- =====================================================================


-- ---------------------------------------------------------------------
-- update_review: change the rating and text of one of MY reviews
--   CALL update_review(member_id, review_id, rating, review_text);
--   e.g. CALL update_review(2, 1, 4, 'Still good after a month');
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.update_review(
    IN p_member_id   INT,
    IN p_review_id   INT,
    IN p_rating      INT,
    IN p_review_text TEXT
)
AS $$
DECLARE
    v_owner_id INT;   -- member who wrote the review
BEGIN
    -- 1. Review must exist
    SELECT member_id INTO v_owner_id FROM public.review WHERE id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review not found.';
    END IF;

    -- 2. Only the author can update it
    IF v_owner_id <> p_member_id THEN
        RAISE EXCEPTION 'You can only update your own reviews.';
    END IF;

    -- 3. Same input rules as create_review
    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be between 1 and 5.';
    END IF;

    IF p_review_text IS NULL OR TRIM(p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    -- 4. Save the change; updated_at becomes "Last Updated" on the page
    UPDATE public.review
    SET rating      = p_rating,
        review_text = TRIM(p_review_text),
        updated_at  = CURRENT_TIMESTAMP
    WHERE id = p_review_id;
END;
$$
LANGUAGE plpgsql;


-- ---------------------------------------------------------------------
-- delete_review: delete one of MY reviews and all of its comments
--   CALL delete_review(member_id, review_id);
--   e.g. CALL delete_review(2, 1);
--
-- The comments are removed by ON DELETE CASCADE on comment.review_id
-- (file 01), so the rule is enforced by the database itself. The
-- procedure counts them first and reports the number in a NOTICE,
-- so you can see the cascade happen in pgAdmin's Messages tab.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.delete_review(
    IN p_member_id INT,
    IN p_review_id INT
)
AS $$
DECLARE
    v_owner_id      INT;
    v_comment_count INT;
BEGIN
    -- 1. Review must exist
    SELECT member_id INTO v_owner_id FROM public.review WHERE id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review not found.';
    END IF;

    -- 2. Only the author can delete it
    IF v_owner_id <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own reviews.';
    END IF;

    -- 3. Count the comments that will be removed with it
    SELECT COUNT(*) INTO v_comment_count
    FROM public.comment
    WHERE review_id = p_review_id;

    -- 4. Delete the review (its comments go with it by CASCADE)
    DELETE FROM public.review WHERE id = p_review_id;

    RAISE NOTICE 'Review % deleted, together with % comment(s).', p_review_id, v_comment_count;
END;
$$
LANGUAGE plpgsql;


-- ---------------------------------------------------------------------
-- get_reviews: all reviews written by a member, newest change first
--   SELECT * FROM get_reviews(member_id);
--   e.g. SELECT * FROM get_reviews(2);
--
-- Returns the fields the "Retrieve All My Reviews" page shows
-- (Review ID, Product Name, Rating, Review Text, Last Updated), plus the
-- product id and how many comments each review has.
-- A member with no reviews gets 0 rows (not an error).
-- ---------------------------------------------------------------------

-- RETURNS TABLE columns cannot be changed by CREATE OR REPLACE,
-- so drop the old version first when re-running this file.
DROP FUNCTION IF EXISTS public.get_reviews(INT);

CREATE OR REPLACE FUNCTION public.get_reviews(
    IN p_member_id INT
)
RETURNS TABLE (
    review_id     INT,
    product_id    INT,
    product_name  VARCHAR,
    rating        INT,
    review_text   TEXT,
    comment_count BIGINT,
    created_at    TIMESTAMP,
    updated_at    TIMESTAMP
)
AS $$
DECLARE
    v_id INT;
BEGIN
    -- Member must exist
    SELECT id INTO v_id FROM public.member WHERE id = p_member_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Member not found.';
    END IF;

    -- Columns are prefixed with r. / p. / c. because the output column
    -- names above (rating, review_text, ...) are also variable names.
    RETURN QUERY
    SELECT r.id,
           r.product_id,
           p.name,
           r.rating,
           r.review_text,
           (SELECT COUNT(*) FROM public.comment c WHERE c.review_id = r.id),
           r.created_at,
           r.updated_at
    FROM public.review r
    JOIN public.product p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.updated_at DESC;
END;
$$
LANGUAGE plpgsql;
