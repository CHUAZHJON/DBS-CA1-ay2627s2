-- =====================================================================
-- ST0525 DBS CA1 - create_comment, get_comments, delete_comment
-- Run in pgAdmin (Query Tool) on "ecommerce", after file 01.
--
-- As with reviews, p_member_id is the logged-in member: the Node app
-- takes it from the login token (JWT), never from the form.
-- =====================================================================


-- ---------------------------------------------------------------------
-- create_comment: post a top-level comment on a review, or reply to
-- an existing comment on that review.
--   Top-level: CALL create_comment(member_id, review_id, NULL, text);
--   Reply:     CALL create_comment(member_id, review_id, parent_comment_id, text);
--   e.g. CALL create_comment(3, 1, NULL, 'Which colour did you get?');
--        CALL create_comment(2, 1, 1, 'Matte black!');
--
-- Business rules enforced:
--  * Any member except the review author may post a top-level comment.
--  * The review author may only reply to comments made by OTHER members.
--  * A reply must be on the same review as the comment it replies to.
--  * Nobody can reply to a deleted comment.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.create_comment(
    IN p_member_id         INT,
    IN p_review_id         INT,
    IN p_parent_comment_id INT,
    IN p_comment_text      TEXT
)
AS $$
DECLARE
    v_id             INT;
    v_review_author  INT;       -- member who wrote the review
    v_parent_review  INT;       -- review the parent comment belongs to
    v_parent_author  INT;       -- member who wrote the parent comment
    v_parent_deleted BOOLEAN;
BEGIN
    -- 1. Member must exist
    SELECT id INTO v_id FROM public.member WHERE id = p_member_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Member not found.';
    END IF;

    -- 2. Review must exist (and remember who wrote it)
    SELECT member_id INTO v_review_author FROM public.review WHERE id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review not found.';
    END IF;

    -- 3. Comment text: not empty, not too long
    IF p_comment_text IS NULL OR TRIM(p_comment_text) = '' THEN
        RAISE EXCEPTION 'Comment cannot be empty.';
    END IF;
    IF LENGTH(TRIM(p_comment_text)) > 500 THEN
        RAISE EXCEPTION 'Comment cannot be longer than 500 characters.';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        -- 4a. Top-level comment: not allowed for the review author
        IF p_member_id = v_review_author THEN
            RAISE EXCEPTION 'You cannot post a top-level comment on your own review. You can reply to other members'' comments instead.';
        END IF;
    ELSE
        -- 4b. Reply: the parent comment must exist ...
        SELECT review_id, member_id, is_deleted
        INTO v_parent_review, v_parent_author, v_parent_deleted
        FROM public.comment
        WHERE id = p_parent_comment_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'The comment you are replying to does not exist.';
        END IF;

        -- ... be on the same review ...
        IF v_parent_review <> p_review_id THEN
            RAISE EXCEPTION 'The comment you are replying to is not on this review.';
        END IF;

        -- ... and not be deleted
        IF v_parent_deleted THEN
            RAISE EXCEPTION 'You cannot reply to a deleted comment.';
        END IF;

        -- The review author may only reply to OTHER members' comments
        IF p_member_id = v_review_author AND v_parent_author = p_member_id THEN
            RAISE EXCEPTION 'As the review author, you can only reply to comments made by other members.';
        END IF;
    END IF;

    INSERT INTO public.comment (review_id, member_id, parent_comment_id, comment_text)
    VALUES (p_review_id, p_member_id, p_parent_comment_id, TRIM(p_comment_text));
END;
$$
LANGUAGE plpgsql;


-- ---------------------------------------------------------------------
-- get_comments: all comments on a review, as a nested thread
--   SELECT * FROM get_comments(review_id, viewer_member_id);
--   e.g. SELECT * FROM get_comments(1, 3);
--
-- Rows come back in thread order (each reply straight under the comment
-- it answers), with depth = how far to indent it (0 = top-level).
-- The page can therefore show any depth of nesting without extra logic.
--
-- WITH RECURSIVE (a "recursive query") is used to walk the tree:
--   - the first SELECT finds the top-level comments (depth 0)
--   - the second SELECT is repeated, each time finding the replies of
--     the rows found in the round before (depth + 1), until none are left
--   - path is the list of ids from the top-level comment down to this
--     one; sorting by path keeps every reply under its parent, in the
--     order the comments were posted
--
-- can_reply / can_delete tell the page which buttons to show for the
-- viewer, using the same rules as create_comment / delete_comment.
-- (The procedures still check again, so hiding a button is not the
-- only protection.)
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.get_comments(INT, INT);

CREATE OR REPLACE FUNCTION public.get_comments(
    IN p_review_id INT,
    IN p_member_id INT
)
RETURNS TABLE (
    comment_id        INT,
    parent_comment_id INT,
    member_id         INT,
    member_username   VARCHAR,
    comment_text      TEXT,
    is_deleted        BOOLEAN,
    depth             INT,
    created_at        TIMESTAMP,
    can_reply         BOOLEAN,
    can_delete        BOOLEAN
)
AS $$
DECLARE
    v_review_author INT;
BEGIN
    -- Review must exist (and remember who wrote it)
    SELECT r.member_id INTO v_review_author FROM public.review r WHERE r.id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review not found.';
    END IF;

    -- Every column is prefixed (c. / t. / m.) because the output column
    -- names above are also variable names inside this function.
    RETURN QUERY
    WITH RECURSIVE thread AS (
        -- top-level comments of this review
        SELECT c.id, c.parent_comment_id, c.member_id, c.comment_text,
               c.is_deleted, c.created_at,
               0 AS lvl,
               ARRAY[c.id] AS path
        FROM public.comment c
        WHERE c.review_id = p_review_id
          AND c.parent_comment_id IS NULL

        UNION ALL

        -- replies to the rows found so far, one level deeper each round
        SELECT c.id, c.parent_comment_id, c.member_id, c.comment_text,
               c.is_deleted, c.created_at,
               t.lvl + 1,
               t.path || c.id
        FROM public.comment c
        JOIN thread t ON c.parent_comment_id = t.id
    )
    SELECT t.id,
           t.parent_comment_id,
           -- a deleted comment shows no author and no text
           CASE WHEN t.is_deleted THEN NULL ELSE t.member_id END,
           CASE WHEN t.is_deleted THEN NULL ELSE m.username END,
           CASE WHEN t.is_deleted THEN '[This comment has been deleted]' ELSE t.comment_text END,
           t.is_deleted,
           t.lvl,
           t.created_at,
           -- reply: not to a deleted comment; the review author only to others
           (NOT t.is_deleted
               AND p_member_id IS NOT NULL
               AND (p_member_id <> v_review_author OR t.member_id <> p_member_id)),
           -- delete: only your own comment, and only once
           (NOT t.is_deleted AND t.member_id = p_member_id)
    FROM thread t
    JOIN public.member m ON m.id = t.member_id
    ORDER BY t.path;
END;
$$
LANGUAGE plpgsql;


-- ---------------------------------------------------------------------
-- delete_comment: delete one of MY comments
--   CALL delete_comment(member_id, comment_id);
--   e.g. CALL delete_comment(3, 1);
--
-- Graceful removal:
--  * Comment has replies -> it is only marked as deleted (its text is
--    removed) so the replies of other members are not lost. It then
--    shows as "[This comment has been deleted]".
--  * Comment has no replies -> it is deleted for real. If its parent
--    was a "deleted" placeholder that now has no replies left, the
--    placeholder is no longer needed and is removed too (and so on up
--    the thread), using a basic LOOP (Lecture 7).
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.delete_comment(
    IN p_member_id  INT,
    IN p_comment_id INT
)
AS $$
DECLARE
    v_owner_id       INT;
    v_is_deleted     BOOLEAN;
    v_reply_count    INT;
    v_current_id     INT;      -- comment being removed in the loop
    v_parent_id      INT;
    v_parent_deleted BOOLEAN;
BEGIN
    -- 1. Comment must exist
    SELECT member_id, is_deleted INTO v_owner_id, v_is_deleted
    FROM public.comment
    WHERE id = p_comment_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment not found.';
    END IF;

    -- 2. Cannot delete twice
    IF v_is_deleted THEN
        RAISE EXCEPTION 'This comment has already been deleted.';
    END IF;

    -- 3. Only the author of the comment can delete it
    IF v_owner_id <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own comments.';
    END IF;

    -- 4. Does anyone reply to it?
    SELECT COUNT(*) INTO v_reply_count
    FROM public.comment
    WHERE parent_comment_id = p_comment_id;

    IF v_reply_count > 0 THEN
        -- Keep the row as a placeholder so the replies stay in the thread
        UPDATE public.comment
        SET is_deleted   = TRUE,
            comment_text = '[deleted]'
        WHERE id = p_comment_id;
        RAISE NOTICE 'Comment % has % reply(s), so it is shown as deleted and the replies are kept.',
            p_comment_id, v_reply_count;
    ELSE
        -- No replies: delete it, then tidy up empty placeholders above it
        v_current_id := p_comment_id;
        LOOP
            SELECT parent_comment_id INTO v_parent_id
            FROM public.comment WHERE id = v_current_id;

            DELETE FROM public.comment WHERE id = v_current_id;

            -- Stop when we reach a top-level comment
            EXIT WHEN v_parent_id IS NULL;

            -- Stop unless the parent is a deleted placeholder with no replies left
            SELECT is_deleted INTO v_parent_deleted FROM public.comment WHERE id = v_parent_id;
            SELECT COUNT(*) INTO v_reply_count FROM public.comment WHERE parent_comment_id = v_parent_id;
            EXIT WHEN NOT v_parent_deleted OR v_reply_count > 0;

            -- The placeholder is no longer needed: remove it in the next round
            v_current_id := v_parent_id;
        END LOOP;
        RAISE NOTICE 'Comment % deleted.', p_comment_id;
    END IF;
END;
$$
LANGUAGE plpgsql;
