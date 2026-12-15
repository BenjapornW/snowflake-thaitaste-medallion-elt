-- =============================================================================
-- CHAPTER 06: DIMENSIONAL MODELING - STAR SCHEMA (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA MARTS;

-- 2. Generate Calendar Dimension (DIM_DATE) using GENERATOR() & ROW_NUMBER()
CREATE OR REPLACE TABLE DIM_DATE AS
WITH date_spine AS (
    SELECT 
        DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1, '2026-01-01'::DATE) AS full_date
    FROM TABLE(GENERATOR(ROWCOUNT => 730)) -- 2 full years (2026–2027)
)
SELECT 
    TO_NUMBER(TO_CHAR(full_date, 'YYYYMMDD'))       AS date_key,
    full_date,
    YEAR(full_date)                                 AS year_num,
    QUARTER(full_date)                              AS quarter_num,
    MONTH(full_date)                                AS month_num,
    MONTHNAME(full_date)                            AS month_name,
    WEEKOFYEAR(full_date)                           AS week_of_year,
    DAY(full_date)                                  AS day_of_month,
    DAYOFWEEK(full_date)                            AS day_of_week_num,
    DAYNAME(full_date)                              AS day_name,
    CASE WHEN DAYOFWEEK(full_date) IN (0, 6) THEN TRUE ELSE FALSE END AS is_weekend
FROM date_spine;

-- 3. Create Product Dimension (DIM_PRODUCT - SCD Type 1)
CREATE OR REPLACE TABLE DIM_PRODUCT AS
SELECT 
    ROW_NUMBER() OVER (ORDER BY product_id)         AS product_key,
    product_id,
    product_name,
    category,
    brand,
    unit_price                                      AS current_unit_price,
    updated_at
FROM THAITASTE_SHOP.CLEAN.CLEAN_PRODUCTS;

-- 4. Create Sales Fact Table (FACT_SALES at order-line grain)
CREATE OR REPLACE TABLE FACT_SALES AS
SELECT 
    oi.order_item_id,
    o.order_id,
    TO_NUMBER(TO_CHAR(o.order_date, 'YYYYMMDD'))    AS order_date_key,
    o.order_date,
    o.order_ts,
    o.customer_id,
    p.product_key,
    oi.product_id,
    o.status                                        AS order_status,
    o.payment_method,
    o.shipping_city,
    oi.quantity,
    oi.unit_price,
    oi.discount_pct,
    oi.gross_amount,
    oi.net_amount
FROM THAITASTE_SHOP.CLEAN.CLEAN_ORDER_ITEMS oi
INNER JOIN THAITASTE_SHOP.CLEAN.CLEAN_ORDERS o
    ON oi.order_id = o.order_id
LEFT JOIN THAITASTE_SHOP.MARTS.DIM_PRODUCT p
    ON oi.product_id = p.product_id;
select * from fact_sales
-- 5. Verify Gold Star Schema tables & sample revenue metrics
SELECT 'DIM_DATE'    AS table_name, COUNT(*) AS row_count FROM DIM_DATE
UNION ALL
SELECT 'DIM_PRODUCT' AS table_name, COUNT(*) AS row_count FROM DIM_PRODUCT
UNION ALL
SELECT 'FACT_SALES'  AS table_name, COUNT(*) AS row_count FROM FACT_SALES;

-- Quick check: Total THB revenue by product category
SELECT 
    p.category,
    COUNT(DISTINCT f.order_id) AS total_orders,
    SUM(f.quantity)            AS units_sold,
    SUM(f.net_amount)          AS net_revenue_thb
FROM FACT_SALES f
JOIN DIM_PRODUCT p ON f.product_key = p.product_key
WHERE f.order_status <> 'CANCELLED'
GROUP BY p.category
ORDER BY net_revenue_thb DESC;
