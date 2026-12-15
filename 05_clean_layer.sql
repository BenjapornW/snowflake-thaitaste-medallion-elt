-- =============================================================================
-- CHAPTER 05: THE CLEAN (SILVER) LAYER (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA CLEAN;

-- 2. Clean Customers (deduplicated + standardized lowercase email & domain)
CREATE OR REPLACE TABLE CLEAN_CUSTOMERS AS
SELECT 
    customer_id,
    TRIM(first_name)                                    AS first_name,
    TRIM(last_name)                                     AS last_name,
    TRIM(first_name) || ' ' || TRIM(last_name)          AS full_name,
    LOWER(TRIM(email))                                  AS email,
    SPLIT_PART(LOWER(TRIM(email)), '@', 2)              AS email_domain,
    TRIM(phone)                                         AS phone,
    TRIM(city)                                          AS city,
    TRIM(state)                                         AS state,
    signup_date,
    updated_at
FROM THAITASTE_SHOP.RAW.RAW_CUSTOMERS
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY customer_id 
    ORDER BY updated_at DESC, loaded_at DESC
) = 1;

-- 3. Clean Products (deduplicated)
CREATE OR REPLACE TABLE CLEAN_PRODUCTS AS
SELECT 
    product_id,
    TRIM(product_name)                                  AS product_name,
    TRIM(category)                                      AS category,
    TRIM(brand)                                         AS brand,
    unit_price,
    updated_at
FROM THAITASTE_SHOP.RAW.RAW_PRODUCTS
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY product_id 
    ORDER BY updated_at DESC, loaded_at DESC
) = 1;

-- 4. Clean Orders (removes the 4 duplicate order rows using QUALIFY)
CREATE OR REPLACE TABLE CLEAN_ORDERS AS
SELECT 
    order_id,
    customer_id,
    order_ts,
    CAST(order_ts AS DATE)                              AS order_date,
    UPPER(TRIM(status))                                 AS status,
    UPPER(TRIM(payment_method))                         AS payment_method,
    TRIM(shipping_city)                                 AS shipping_city,
    updated_at
FROM THAITASTE_SHOP.RAW.RAW_ORDERS
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY order_id 
    ORDER BY updated_at DESC, loaded_at DESC
) = 1;

-- 5. Clean Order Items (calculates gross & net line amounts in THB)
CREATE OR REPLACE TABLE CLEAN_ORDER_ITEMS AS
SELECT 
    order_item_id,
    order_id,
    product_id,
    quantity,
    unit_price,
    discount_pct,
    ROUND(quantity * unit_price, 2)                                     AS gross_amount,
    ROUND(quantity * unit_price * (1 - COALESCE(discount_pct, 0) / 100), 2) AS net_amount
FROM THAITASTE_SHOP.RAW.RAW_ORDER_ITEMS
WHERE quantity > 0
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY order_item_id 
    ORDER BY loaded_at DESC
) = 1;

-- 6. Clean Clickstream Events (session & page-level events)
CREATE OR REPLACE TABLE CLEAN_EVENTS AS
SELECT 
    raw_data:event_id::VARCHAR                          AS event_id,
    raw_data:event_ts::TIMESTAMP_NTZ                    AS event_ts,
    CAST(raw_data:event_ts::TIMESTAMP_NTZ AS DATE)      AS event_date,
    LOWER(TRIM(raw_data:event_type::VARCHAR))           AS event_type,
    raw_data:session_id::VARCHAR                        AS session_id,
    LOWER(TRIM(raw_data:page::VARCHAR))                 AS page,
    raw_data:order_id::INT                              AS order_id,
    raw_data:user.customer_id::INT                      AS customer_id,
    LOWER(TRIM(raw_data:user.device.type::VARCHAR))     AS device_type,
    TRIM(raw_data:user.device.os::VARCHAR)              AS device_os
FROM THAITASTE_SHOP.RAW.RAW_EVENTS
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY raw_data:event_id::VARCHAR 
    ORDER BY loaded_at DESC
) = 1;

-- 7. Clean Flattened Event Items (explodes cart arrays & safely handles 'two')
CREATE OR REPLACE TABLE CLEAN_EVENT_ITEMS AS
SELECT 
    e.raw_data:event_id::VARCHAR                        AS event_id,
    e.raw_data:event_ts::TIMESTAMP_NTZ                  AS event_ts,
    LOWER(TRIM(e.raw_data:event_type::VARCHAR))         AS event_type,
    e.raw_data:session_id::VARCHAR                      AS session_id,
    e.raw_data:order_id::INT                            AS order_id,
    e.raw_data:user.customer_id::INT                    AS customer_id,
    item.index                                          AS item_position,
    item.value:product_id::INT                          AS product_id,
    TRY_TO_NUMBER(item.value:qty::VARCHAR)              AS quantity,
    item.value:qty::VARCHAR                             AS raw_quantity
FROM THAITASTE_SHOP.RAW.RAW_EVENTS e,
LATERAL FLATTEN(input => e.raw_data:items) item
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY e.raw_data:event_id::VARCHAR, item.index 
    ORDER BY e.loaded_at DESC
) = 1;

-- 8. Verify Silver layer row counts (CLEAN_ORDERS should drop from 1,204 to 1,200)
SELECT 'CLEAN_CUSTOMERS'    AS table_name, COUNT(*) AS row_count FROM CLEAN_CUSTOMERS
UNION ALL
SELECT 'CLEAN_PRODUCTS'     AS table_name, COUNT(*) AS row_count FROM CLEAN_PRODUCTS
UNION ALL
SELECT 'CLEAN_ORDERS'       AS table_name, COUNT(*) AS row_count FROM CLEAN_ORDERS
UNION ALL
SELECT 'CLEAN_ORDER_ITEMS'  AS table_name, COUNT(*) AS row_count FROM CLEAN_ORDER_ITEMS
UNION ALL
SELECT 'CLEAN_EVENTS'       AS table_name, COUNT(*) AS row_count FROM CLEAN_EVENTS
UNION ALL
SELECT 'CLEAN_EVENT_ITEMS'  AS table_name, COUNT(*) AS row_count FROM CLEAN_EVENT_ITEMS;
