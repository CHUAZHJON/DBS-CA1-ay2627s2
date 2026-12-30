-- =====================================================================
-- ST0525 DBS CA1 - Admin dashboard: get_sale_order_summary
-- Run in pgAdmin (Query Tool) on "ecommerce". Can be re-run.
--
-- Objects in this file:
--   1. sale_order_line_view      - one row per item sold, with the order,
--                                  customer and product details joined in
--   2. check_sale_order_filters  - procedure that validates the filters
--   3. get_sale_order_summary    - summarised data: filter + group +
--                                  aggregate + sort (the dashboard)
--   4. get_sale_order_details    - the individual order lines behind the
--                                  summary, with the same filters
--
-- All retrieval logic is here in the database, as the brief requires:
-- the Node app only passes the admin's choices through.
--
-- Assumptions:
--   * sale_order_item has no price column, so an item's value is
--     quantity x the product's current unit_price.
--   * CANCELLED orders are counted as orders, but their items are not
--     counted as quantity sold or revenue.
--   * Age group is worked out from member.dob on today's date.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. sale_order_line_view
-- A view is a saved SELECT. It joins the 4 tables once (Lecture 6), so
-- both functions below start from the same rows instead of repeating
-- the joins. One row = one product in one order.
-- ---------------------------------------------------------------------
DROP VIEW IF EXISTS public.sale_order_line_view;

CREATE VIEW public.sale_order_line_view AS
SELECT so.id              AS order_id,
       so.order_datetime,
       so.status,
       m.id               AS member_id,
       m.username         AS customer_name,
       m.gender,
       -- age today, put into a group (DATE_PART: Lecture 5)
       CASE
           WHEN DATE_PART('year', AGE(CURRENT_DATE, m.dob)) < 25 THEN 'Under 25'
           WHEN DATE_PART('year', AGE(CURRENT_DATE, m.dob)) < 35 THEN '25-34'
           WHEN DATE_PART('year', AGE(CURRENT_DATE, m.dob)) < 45 THEN '35-44'
           ELSE '45 and above'
       END                AS age_group,
       p.id               AS product_id,
       p.name             AS product_name,
       p.product_type,
       soi.quantity,
       p.unit_price,
       soi.quantity * p.unit_price AS line_total
FROM public.sale_order so
JOIN public.member m            ON m.id = so.member_id
JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
JOIN public.product p           ON p.id = soi.product_id;


-- ---------------------------------------------------------------------
-- 2. check_sale_order_filters
-- Shared validation for both functions. NULL means "no filter".
-- Raises an exception with a clear message for any invalid choice.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.check_sale_order_filters(
    IN p_start_date   DATE,
    IN p_end_date     DATE,
    IN p_product_type VARCHAR,
    IN p_gender       CHAR,
    IN p_age_group    VARCHAR,
    IN p_status       VARCHAR
)
AS $$
DECLARE
    v_type VARCHAR;
BEGIN
    IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after end date.';
    END IF;

    IF p_gender IS NOT NULL AND p_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Gender must be M or F.';
    END IF;

    IF p_age_group IS NOT NULL AND p_age_group NOT IN ('Under 25', '25-34', '35-44', '45 and above') THEN
        RAISE EXCEPTION 'Age group must be one of: Under 25, 25-34, 35-44, 45 and above.';
    END IF;

    IF p_status IS NOT NULL AND p_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION 'Order status must be COMPLETED, PACKING or CANCELLED.';
    END IF;

    IF p_product_type IS NOT NULL THEN
        SELECT product_type INTO v_type FROM public.product WHERE product_type = p_product_type;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Unknown product category: %.', p_product_type;
        END IF;
    END IF;
END;
$$
LANGUAGE plpgsql;


-- ---------------------------------------------------------------------
-- 3. get_sale_order_summary
-- Summarised sales, grouped the way the admin chooses.
--
--   SELECT * FROM get_sale_order_summary();                    -- by product, highest revenue first
--   SELECT * FROM get_sale_order_summary(p_group_by => 'all'); -- one row of totals (the stat cards)
--   SELECT * FROM get_sale_order_summary(p_group_by => 'age_group', p_gender => 'F');
--   SELECT * FROM get_sale_order_summary(p_group_by => 'customer', p_sort_by => 'orders', p_min_orders => 3);
--
-- Every parameter has a DEFAULT, so any of them can be left out, and
-- "p_name => value" gives a value to one parameter by name.
--
-- p_group_by : all | product | product_type | customer | gender | age_group | month | status
-- p_sort_by  : amount (highest revenue) | orders (most orders) | quantity (most items)
--              | latest (latest order date) | name (group name A-Z)
-- p_min_orders : only show groups with at least this many orders (HAVING)
--
-- How it works (one query):
--   FROM the view        -> joined rows (join)
--   WHERE                -> only the rows that match the filters (filter)
--   GROUP BY 1           -> rows with the same group label together (group)
--   COUNT / SUM / ROUND  -> the totals of each group (aggregate)
--   HAVING               -> drop small groups (filter on the totals)
--   ORDER BY CASE ...    -> the sort the admin picked (sort)
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.get_sale_order_summary(DATE, DATE, VARCHAR, CHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR, INT);

CREATE OR REPLACE FUNCTION public.get_sale_order_summary(
    IN p_start_date   DATE    DEFAULT NULL,       -- orders on or after this date
    IN p_end_date     DATE    DEFAULT NULL,       -- orders on or before this date
    IN p_product_type VARCHAR DEFAULT NULL,       -- e.g. 'Sports Bottle'
    IN p_gender       CHAR    DEFAULT NULL,       -- 'M' or 'F'
    IN p_age_group    VARCHAR DEFAULT NULL,       -- e.g. '25-34'
    IN p_status       VARCHAR DEFAULT NULL,       -- 'COMPLETED', 'PACKING', 'CANCELLED'
    IN p_group_by     VARCHAR DEFAULT 'product',
    IN p_sort_by      VARCHAR DEFAULT 'amount',
    IN p_min_orders   INT     DEFAULT 1
)
RETURNS TABLE (
    group_label       VARCHAR,    -- e.g. a product name, 'Female', '25-34', '2025-03'
    order_count       BIGINT,     -- number of orders
    cancelled_count   BIGINT,     -- how many of those were cancelled
    customer_count    BIGINT,     -- number of different customers
    total_quantity    NUMERIC,    -- items sold (not counting cancelled orders)
    total_revenue     NUMERIC,    -- S$ sold (not counting cancelled orders)
    avg_order_value   NUMERIC,    -- revenue / orders that were not cancelled
    latest_order_date TIMESTAMP   -- most recent order in the group
)
AS $$
BEGIN
    -- Validate the filters (shared with get_sale_order_details)
    CALL public.check_sale_order_filters(p_start_date, p_end_date, p_product_type,
                                         p_gender, p_age_group, p_status);

    IF p_group_by IS NULL OR p_group_by NOT IN
       ('all', 'product', 'product_type', 'customer', 'gender', 'age_group', 'month', 'status') THEN
        RAISE EXCEPTION 'Group by must be one of: all, product, product_type, customer, gender, age_group, month, status.';
    END IF;

    IF p_sort_by IS NULL OR p_sort_by NOT IN ('amount', 'orders', 'quantity', 'latest', 'name') THEN
        RAISE EXCEPTION 'Sort by must be one of: amount, orders, quantity, latest, name.';
    END IF;

    IF p_min_orders IS NULL OR p_min_orders < 1 THEN
        RAISE EXCEPTION 'Minimum number of orders must be at least 1.';
    END IF;

    -- Inner query (g) filters, groups and aggregates; the outer query sorts.
    -- Columns are prefixed (l. / g.) because the output column names
    -- above are also variable names inside this function.
    RETURN QUERY
    SELECT g.group_label, g.order_count, g.cancelled_count, g.customer_count,
           g.total_quantity, g.total_revenue, g.avg_order_value, g.latest_order_date
    FROM (
        SELECT
            CASE p_group_by
                WHEN 'all'          THEN 'All orders'
                WHEN 'product'      THEN l.product_name
                WHEN 'product_type' THEN l.product_type
                WHEN 'customer'     THEN l.customer_name
                WHEN 'gender'       THEN CASE l.gender WHEN 'M' THEN 'Male' ELSE 'Female' END
                WHEN 'age_group'    THEN l.age_group
                WHEN 'month'        THEN TO_CHAR(l.order_datetime, 'YYYY-MM')
                WHEN 'status'       THEN l.status
            END                                                       AS group_label,
            COUNT(DISTINCT l.order_id)                                AS order_count,
            COUNT(DISTINCT CASE WHEN l.status = 'CANCELLED' THEN l.order_id END)
                                                                      AS cancelled_count,
            COUNT(DISTINCT l.member_id)                               AS customer_count,
            SUM(CASE WHEN l.status <> 'CANCELLED' THEN l.quantity ELSE 0 END)
                                                                      AS total_quantity,
            ROUND(SUM(CASE WHEN l.status <> 'CANCELLED' THEN l.line_total ELSE 0 END), 2)
                                                                      AS total_revenue,
            -- average value of an order that was not cancelled (0 if there are none)
            CASE
                WHEN COUNT(DISTINCT CASE WHEN l.status <> 'CANCELLED' THEN l.order_id END) = 0 THEN 0
                ELSE ROUND(SUM(CASE WHEN l.status <> 'CANCELLED' THEN l.line_total ELSE 0 END)
                           / COUNT(DISTINCT CASE WHEN l.status <> 'CANCELLED' THEN l.order_id END), 2)
            END                                                       AS avg_order_value,
            MAX(l.order_datetime)                                     AS latest_order_date
        FROM public.sale_order_line_view l
        WHERE (p_start_date   IS NULL OR l.order_datetime >= p_start_date)
          AND (p_end_date     IS NULL OR l.order_datetime <  p_end_date + 1)   -- whole end day included
          AND (p_product_type IS NULL OR l.product_type = p_product_type)
          AND (p_gender       IS NULL OR l.gender       = p_gender)
          AND (p_age_group    IS NULL OR l.age_group    = p_age_group)
          AND (p_status       IS NULL OR l.status       = p_status)
        GROUP BY 1
        HAVING COUNT(DISTINCT l.order_id) >= p_min_orders
    ) g
    ORDER BY
        CASE WHEN p_sort_by = 'amount'   THEN g.total_revenue     END DESC,
        CASE WHEN p_sort_by = 'orders'   THEN g.order_count       END DESC,
        CASE WHEN p_sort_by = 'quantity' THEN g.total_quantity    END DESC,
        CASE WHEN p_sort_by = 'latest'   THEN g.latest_order_date END DESC,
        g.group_label;                      -- 'name', and the tie-breaker for the others
END;
$$
LANGUAGE plpgsql;


-- ---------------------------------------------------------------------
-- 4. get_sale_order_details
-- The individual order lines (one product in one order) that match the
-- same filters - the "Order details" view of the dashboard and the
-- table in the brief's example.
--
--   SELECT * FROM get_sale_order_details();
--   SELECT * FROM get_sale_order_details(p_gender => 'F', p_sort_by => 'amount');
--
-- p_sort_by : latest (newest order first) | amount (highest line total)
--             | quantity (most items) | name (customer A-Z)
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.get_sale_order_details(DATE, DATE, VARCHAR, CHAR, VARCHAR, VARCHAR, VARCHAR);

CREATE OR REPLACE FUNCTION public.get_sale_order_details(
    IN p_start_date   DATE    DEFAULT NULL,
    IN p_end_date     DATE    DEFAULT NULL,
    IN p_product_type VARCHAR DEFAULT NULL,
    IN p_gender       CHAR    DEFAULT NULL,
    IN p_age_group    VARCHAR DEFAULT NULL,
    IN p_status       VARCHAR DEFAULT NULL,
    IN p_sort_by      VARCHAR DEFAULT 'latest'
)
RETURNS TABLE (
    order_id       INT,
    order_datetime TIMESTAMP,
    customer_name  VARCHAR,
    gender         CHAR,
    age_group      TEXT,
    product_name   VARCHAR,
    product_type   VARCHAR,
    quantity       NUMERIC,
    unit_price     NUMERIC,
    total_amount   NUMERIC,
    status         VARCHAR
)
AS $$
BEGIN
    CALL public.check_sale_order_filters(p_start_date, p_end_date, p_product_type,
                                         p_gender, p_age_group, p_status);

    IF p_sort_by = 'orders' THEN
        RAISE EXCEPTION 'Sorting by number of orders only works when the results are grouped.';
    END IF;
    IF p_sort_by IS NULL OR p_sort_by NOT IN ('latest', 'amount', 'quantity', 'name') THEN
        RAISE EXCEPTION 'Sort by must be one of: latest, amount, quantity, name.';
    END IF;

    RETURN QUERY
    SELECT l.order_id, l.order_datetime, l.customer_name, l.gender, l.age_group,
           l.product_name, l.product_type, l.quantity, l.unit_price,
           ROUND(l.line_total, 2), l.status
    FROM public.sale_order_line_view l
    WHERE (p_start_date   IS NULL OR l.order_datetime >= p_start_date)
      AND (p_end_date     IS NULL OR l.order_datetime <  p_end_date + 1)
      AND (p_product_type IS NULL OR l.product_type = p_product_type)
      AND (p_gender       IS NULL OR l.gender       = p_gender)
      AND (p_age_group    IS NULL OR l.age_group    = p_age_group)
      AND (p_status       IS NULL OR l.status       = p_status)
    ORDER BY
        CASE WHEN p_sort_by = 'amount'   THEN l.line_total    END DESC,
        CASE WHEN p_sort_by = 'quantity' THEN l.quantity      END DESC,
        CASE WHEN p_sort_by = 'name'     THEN l.customer_name END,
        l.order_datetime DESC,
        l.order_id;
END;
$$
LANGUAGE plpgsql;
