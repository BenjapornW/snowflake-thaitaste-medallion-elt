-- =============================================================================
-- CHAPTER 12: SERVING THE BUSINESS - EXECUTIVE ANALYTICS (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA MARTS;

-- -----------------------------------------------------------------------------
-- KPI 1: Daily Revenue & Day-over-Day Growth Trend using LAG()
-- -----------------------------------------------------------------------------
WITH daily_sales AS (
    SELECT 
        d.full_date,
        d.day_name,
        COUNT(DISTINCT f.order_id)  AS total_orders,
        SUM(f.quantity)             AS total_units,
        SUM(f.net_amount)           AS net_revenue_thb
    FROM FACT_SALES f
    INNER JOIN DIM_DATE d
        ON f.order_date_key = d.date_key
    WHERE f.order_status <> 'CANCELLED'
    GROUP BY d.full_date, d.day_name
)
SELECT 
    full_date,
    day_name,
    total_orders,
    total_units,
    net_revenue_thb,
    LAG(net_revenue_thb) OVER (ORDER BY full_date) AS prev_day_revenue_thb,
    ROUND(
        (net_revenue_thb - LAG(net_revenue_thb) OVER (ORDER BY full_date)) 
        / NULLIF(LAG(net_revenue_thb) OVER (ORDER BY full_date), 0) * 100, 
        2
    ) AS dod_growth_pct
FROM daily_sales
ORDER BY full_date;

-- -----------------------------------------------------------------------------
-- KPI 2: Product Category Revenue Share using RATIO_TO_REPORT()
-- -----------------------------------------------------------------------------
SELECT 
    p.category,
    COUNT(DISTINCT f.order_id)                                  AS total_orders,
    SUM(f.quantity)                                             AS units_sold,
    SUM(f.net_amount)                                           AS net_revenue_thb,
    ROUND(RATIO_TO_REPORT(SUM(f.net_amount)) OVER () * 100, 2)  AS revenue_share_pct
FROM FACT_SALES f
INNER JOIN DIM_PRODUCT p
    ON f.product_key = p.product_key
WHERE f.order_status <> 'CANCELLED'
GROUP BY p.category
ORDER BY net_revenue_thb DESC;

-- -----------------------------------------------------------------------------
-- KPI 3: Top 10 ThaiTaste Shop Customers by Lifetime Value (Current Profile)
-- -----------------------------------------------------------------------------
SELECT 
    c.customer_id,
    c.full_name,
    c.city AS current_city,
    c.state AS current_province,
    COUNT(DISTINCT f.order_id)  AS total_orders,
    SUM(f.quantity)             AS total_items,
    SUM(f.net_amount)           AS lifetime_value_thb
FROM FACT_SALES f
INNER JOIN DIM_CUSTOMER c
    ON f.customer_id = c.customer_id
    AND c.is_current = TRUE
WHERE f.order_status <> 'CANCELLED'
GROUP BY c.customer_id, c.full_name, c.city, c.state
ORDER BY lifetime_value_thb DESC
LIMIT 10;

-- -----------------------------------------------------------------------------
-- KPI 4: Order Cancellation Rate by Thai Payment Method (PromptPay, Card, etc.)
-- -----------------------------------------------------------------------------
SELECT 
    payment_method,
    COUNT(DISTINCT order_id)                                               AS total_orders,
    COUNT(DISTINCT CASE WHEN order_status = 'CANCELLED' THEN order_id END) AS cancelled_orders,
    ROUND(
        COUNT(DISTINCT CASE WHEN order_status = 'CANCELLED' THEN order_id END) 
        / NULLIF(COUNT(DISTINCT order_id), 0) * 100, 
        2
    ) AS cancellation_rate_pct
FROM FACT_SALES
GROUP BY payment_method
ORDER BY total_orders DESC;

-- -----------------------------------------------------------------------------
-- KPI 5: Clickstream Funnel & Session Conversion Rate (Clean Events -> Purchases)
-- -----------------------------------------------------------------------------
SELECT 
    event_date,
    device_type,
    COUNT(DISTINCT session_id)                                                  AS total_sessions,
    COUNT(DISTINCT CASE WHEN event_type = 'add_to_cart' THEN session_id END)    AS cart_sessions,
    COUNT(DISTINCT CASE WHEN event_type = 'purchase' THEN session_id END)       AS purchase_sessions,
    ROUND(
        COUNT(DISTINCT CASE WHEN event_type = 'purchase' THEN session_id END) 
        / NULLIF(COUNT(DISTINCT session_id), 0) * 100, 
        2
    ) AS session_conversion_pct
FROM THAITASTE_SHOP.CLEAN.CLEAN_EVENTS
GROUP BY event_date, device_type
ORDER BY event_date, total_sessions DESC;

-- -----------------------------------------------------------------------------
-- KPI 6: Point-in-Time Revenue by Customer Province (SCD Type 2 Historical Join)
-- -----------------------------------------------------------------------------
SELECT 
    c.state AS customer_province_at_order,
    COUNT(DISTINCT f.order_id)  AS total_orders,
    SUM(f.net_amount)           AS net_revenue_thb,
    ROUND(RATIO_TO_REPORT(SUM(f.net_amount)) OVER () * 100, 2) AS province_share_pct
FROM FACT_SALES f
INNER JOIN DIM_CUSTOMER c
    ON f.customer_id = c.customer_id
    AND f.order_ts >= c.valid_from
    AND f.order_ts < c.valid_to
WHERE f.order_status <> 'CANCELLED'
GROUP BY c.state
ORDER BY net_revenue_thb DESC;
