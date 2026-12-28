-- =====================================================================
-- ST0525 DBS CA1 - Review & Comment tables
-- =====================================================================

DROP TABLE IF EXISTS public.comment CASCADE;
DROP TABLE IF EXISTS public.review CASCADE;

-- ---------------------------------------------------------------------
-- REVIEW
-- A member's rating and written review of a product they bought.
--
-- Design decisions:
--  * Member and product are M:N (a member can review many products,
--    a product can be reviewed by many members). REVIEW is the
--    associative entity that turns this into two 1:M relationships:
--    member 1:M review, product 1:M review.
--  * Candidate keys: id, and (member_id, product_id).
--    id is chosen as the primary key because COMMENT has to reference
--    a review, and a single-column foreign key is simpler.
--    (member_id, product_id) is still kept unique with UNIQUE, which
--    means one review per member per product. A member can buy the
--    same product in several orders, but should not be able to post
--    several reviews and skew the rating; they update their review.
--  * Deleting a member or product is NOT cascaded to reviews (default
--    NO ACTION): they are independent objects, and a delete that wipes
--    reviews by accident is worse than a delete that is refused.
--  * The rule "only products from a COMPLETED order can be reviewed"
--    needs data from other tables, so it is checked in create_review.
--  * rating, review_text and updated_at are the three fields a review
--    must display (see brief, page 6).
-- ---------------------------------------------------------------------
CREATE TABLE public.review (
    id          SERIAL PRIMARY KEY,
    member_id   INTEGER   NOT NULL,
    product_id  INTEGER   NOT NULL,
    rating      INTEGER   NOT NULL,
    review_text TEXT      NOT NULL,
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_review_member  FOREIGN KEY (member_id)  REFERENCES public.member(id),
    CONSTRAINT fk_review_product FOREIGN KEY (product_id) REFERENCES public.product(id),
    CONSTRAINT uq_review_member_product UNIQUE (member_id, product_id),
    CONSTRAINT chk_review_rating CHECK (rating BETWEEN 1 AND 5)
);


-- ---------------------------------------------------------------------
-- COMMENT
-- A comment on a review, or a reply to another comment.
--
-- Design decisions:
--  * Relationships: review 1:M comment, member 1:M comment, and
--    comment 1:M comment (a comment can have many replies).
--  * parent_comment_id is NULL for a top-level comment, and holds the
--    id of another comment for a reply. A reply can itself be replied
--    to, so comments can be nested to any depth.
--  * ON DELETE CASCADE on review_id: a comment cannot exist without
--    its review, so deleting a review deletes all of its comments
--    (also a brief requirement for delete_review).
--  * is_deleted (graceful removal): if a comment that has replies is
--    deleted, delete_comment only marks it is_deleted = TRUE and removes
--    its text. It is shown as "[This comment has been deleted]" and the
--    replies of other members stay in the conversation. A comment with
--    no replies is deleted for real.
--  * ON DELETE CASCADE on parent_comment_id: a reply cannot exist
--    without the comment it answers, so if a parent row is removed,
--    its replies go too (safety net; delete_comment normally keeps a
--    parent that has replies, see is_deleted). SET NULL was rejected
--    because it would turn replies into top-level comments - and a
--    review author's reply would then become a top-level comment on
--    their own review, which the business rules do not allow.
--  * Rules that depend on who is calling are checked in the stored
--    procedures: the review author cannot post a top-level comment on
--    their own review, a reply must be on the same review as the
--    comment it replies to (create_comment), and a member can only
--    delete their own comment (delete_comment).
-- ---------------------------------------------------------------------
CREATE TABLE public.comment (
    id                SERIAL PRIMARY KEY,
    review_id         INTEGER   NOT NULL,
    member_id         INTEGER   NOT NULL,
    parent_comment_id INTEGER,
    comment_text      TEXT      NOT NULL,
    is_deleted        BOOLEAN   NOT NULL DEFAULT FALSE,
    created_at        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_comment_review FOREIGN KEY (review_id)
        REFERENCES public.review(id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_member FOREIGN KEY (member_id)
        REFERENCES public.member(id),
    CONSTRAINT fk_comment_parent FOREIGN KEY (parent_comment_id)
        REFERENCES public.comment(id) ON DELETE CASCADE
);
