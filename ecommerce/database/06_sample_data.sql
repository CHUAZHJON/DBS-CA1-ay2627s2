-- =====================================================================
-- ST0525 DBS CA1 - Sample reviews and comments (optional)
-- Run in pgAdmin (Query Tool) on "ecommerce" AFTER files 01 to 05.
--
-- WARNING: starts by deleting ALL existing reviews and comments, then
-- loads a fresh set of sample data. Use it to see the review and
-- comment features with realistic data.
--
-- Everything is created through the stored procedures (create_review,
-- create_comment, delete_comment), so the sample data follows exactly
-- the same rules as data created in the app.
-- =====================================================================

DELETE FROM review;   -- comments are removed too (ON DELETE CASCADE)

DO $$
DECLARE
    v_r_john  INT;   -- johnsmith's review of HydroMax Classic 500ml
    v_r_kevin INT;   -- kevinoh's review of HydroMax Classic 500ml
    v_r_jane  INT;   -- janetaylor's review of HydroMax Insulated 750ml
    v_r_nancy INT;   -- nancylim's review of HydroMax Sport 600ml
    v_c1 INT; v_c2 INT; v_c3 INT; v_c4 INT;
BEGIN
    -- ---------------- reviews (only products from COMPLETED orders) ----------------
    CALL create_review(2,  1, 5, 'Keeps my water cold all day. Love it!');
    CALL create_review(12, 1, 4, 'Good bottle, but a bit heavy for running.');
    CALL create_review(9,  1, 3, 'Average. The cap is hard to open.');
    CALL create_review(3,  2, 5, 'Perfect for long hikes, still cold after 12 hours.');
    CALL create_review(10, 2, 4, 'Solid and well made. Slightly pricey.');
    CALL create_review(2,  3, 4, 'Big enough for the whole work day.');
    CALL create_review(4, 11, 5, 'The matte finish looks great and does not slip.');
    CALL create_review(11, 5, 2, 'It leaked after I dropped it once.');
    CALL create_review(5,  6, 5, 'My coffee stays hot through my whole commute.');

    SELECT id INTO v_r_john  FROM review WHERE member_id = 2  AND product_id = 1;
    SELECT id INTO v_r_kevin FROM review WHERE member_id = 12 AND product_id = 1;
    SELECT id INTO v_r_jane  FROM review WHERE member_id = 3  AND product_id = 2;
    SELECT id INTO v_r_nancy FROM review WHERE member_id = 11 AND product_id = 5;

    -- ---------------- a nested thread on johnsmith's review ----------------
    CALL create_comment(3, v_r_john, NULL, 'Which colour did you get?');
    SELECT MAX(id) INTO v_c1 FROM comment;
    CALL create_comment(2, v_r_john, v_c1, 'Matte black! Still looks new after 3 months.');   -- author replies
    SELECT MAX(id) INTO v_c2 FROM comment;
    CALL create_comment(4, v_r_john, v_c2, 'Does the paint scratch easily?');
    SELECT MAX(id) INTO v_c3 FROM comment;
    CALL create_comment(2, v_r_john, v_c3, 'Not so far, and I drop it a lot.');               -- author replies again
    CALL create_comment(12, v_r_john, NULL, 'Agreed, best bottle I have owned.');

    -- ---------------- kevinoh's review ----------------
    CALL create_comment(9, v_r_kevin, NULL, 'Heavy, but worth it for how cold it stays.');
    SELECT MAX(id) INTO v_c1 FROM comment;
    CALL create_comment(12, v_r_kevin, v_c1, 'True, I just use a lighter one for runs now.');

    -- ---------------- nancylim's review ----------------
    CALL create_comment(2, v_r_nancy, NULL, 'Mine does not leak. Maybe the seal is loose?');
    SELECT MAX(id) INTO v_c1 FROM comment;
    CALL create_comment(11, v_r_nancy, v_c1, 'Thanks, I will check the seal.');

    -- ---------------- graceful deletion example on janetaylor's review ----------------
    -- mikewong comments, tomkoh replies, then mikewong deletes his comment:
    -- it stays as "[This comment has been deleted]" and tomkoh's reply is kept.
    CALL create_comment(4, v_r_jane, NULL, 'Is it dishwasher safe?');
    SELECT MAX(id) INTO v_c4 FROM comment;
    CALL create_comment(10, v_r_jane, v_c4, 'Hand wash only, the box says so.');
    CALL delete_comment(4, v_c4);

    RAISE NOTICE 'Sample data loaded: % reviews, % comments.',
        (SELECT COUNT(*) FROM review), (SELECT COUNT(*) FROM comment);
END $$;
