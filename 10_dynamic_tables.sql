-- =============================================================================
-- CHAPTER 10: DECLARATIVE PIPELINES WITH DYNAMIC TABLES (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA MARTS;

-- 2. Create a Dynamic Table for Daily Category Sales Summary (Gold Mart)
-- Snowflake automatically builds the incremental refresh pipeline from CLEAN tables
CREATE OR REPLACE DYNAMIC TABLE DT_DAILY_CATEGORY_SALES
    TARGET_LAG = '1 hour'
    WAREHOUSE = THAITASTE_WH
    REFRESH_MODE = INCREMENTAL
AS
SELECT 
    o.order_date,
    p.category,
    COUNT(DISTINCT o.order_id)  AS total_orders,
    SUM(oi.quantity)            AS total_units_sold,
    SUM(oi.gross_amount)        AS gross_revenue_thb,
    SUM(oi.net_amount)          AS net_revenue_thb
FROM THAITASTE_SHOP.CLEAN.CLEAN_ORDERS o
INNER JOIN THAITASTE_SHOP.CLEAN.CLEAN_ORDER_ITEMS oi
    ON o.order_id = oi.order_id
INNER JOIN THAITASTE_SHOP.CLEAN.CLEAN_PRODUCTS p
    ON oi.product_id = p.product_id
WHERE o.status <> 'CANCELLED'
GROUP BY 
    o.order_date,
    p.category;

-- 3. Create a Second Downstream Dynamic Table (Chained DAG: City & Payment Mix)
CREATE OR REPLACE DYNAMIC TABLE DT_CITY_PAYMENT_SUMMARY
    TARGET_LAG = '1 hour'
    WAREHOUSE = THAITASTE_WH
    REFRESH_MODE = INCREMENTAL
AS
SELECT 
    order_date,
    shipping_city,
    payment_method,
    COUNT(DISTINCT order_id) AS total_orders
FROM THAITASTE_SHOP.CLEAN.CLEAN_ORDERS
WHERE status <> 'CANCELLED'
GROUP BY 
    order_date,
    shipping_city,
    payment_method;

-- 4. Query your Dynamic Tables immediately (populated upon creation!)
SELECT * 
FROM DT_DAILY_CATEGORY_SALES
ORDER BY order_date, net_revenue_thb DESC;

SELECT * 
FROM DT_CITY_PAYMENT_SUMMARY
ORDER BY order_date, total_orders DESC
LIMIT 15;

-- 5. Inspect Dynamic Table refresh history & mode
SELECT 
    name,
    state,
    refresh_action,
    refresh_trigger,
    data_timestamp
FROM TABLE(THAITASTE_SHOP.INFORMATION_SCHEMA.DYNAMIC_TABLE_REFRESH_HISTORY())
ORDER BY data_timestamp DESC;

-- -----------------------------------------------------------------------------
-- 6. IMPORTANT TRIAL CREDIT SAFETY — SUSPEND DYNAMIC TABLES AFTER TESTING!
-- -----------------------------------------------------------------------------
ALTER DYNAMIC TABLE THAITASTE_SHOP.MARTS.DT_DAILY_CATEGORY_SALES SUSPEND;
ALTER DYNAMIC TABLE THAITASTE_SHOP.MARTS.DT_CITY_PAYMENT_SUMMARY SUSPEND;

SHOW DYNAMIC TABLES IN SCHEMA THAITASTE_SHOP.MARTS;
