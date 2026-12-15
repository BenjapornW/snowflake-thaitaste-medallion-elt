-- =============================================================================
-- CHAPTER 08: STREAMS & INCREMENTAL LOADS (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA RAW;

-- -----------------------------------------------------------------------------
-- PART 1: CREATE APPEND-ONLY STREAMS ON RAW TABLES (Run BEFORE uploading Day 2)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE STREAM STREAM_RAW_CUSTOMERS   ON TABLE RAW_CUSTOMERS   APPEND_ONLY = TRUE;
CREATE OR REPLACE STREAM STREAM_RAW_PRODUCTS    ON TABLE RAW_PRODUCTS    APPEND_ONLY = TRUE;
CREATE OR REPLACE STREAM STREAM_RAW_ORDERS      ON TABLE RAW_ORDERS      APPEND_ONLY = TRUE;
CREATE OR REPLACE STREAM STREAM_RAW_ORDER_ITEMS ON TABLE RAW_ORDER_ITEMS APPEND_ONLY = TRUE;
CREATE OR REPLACE STREAM STREAM_RAW_EVENTS      ON TABLE RAW_EVENTS      APPEND_ONLY = TRUE;

-- Verify all 5 streams start empty (SYSTEM$STREAM_HAS_DATA = FALSE)
THAITASTE_SHOP.RAW.THAITASTE_LANDING_STAGETHAITASTE_SHOP.RAW.THAITASTE_LANDING_STAGESELECT 
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_CUSTOMERS')   AS has_customers,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_PRODUCTS')    AS has_products,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_ORDERS')      AS has_orders,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_ORDER_ITEMS') AS has_order_items,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_EVENTS')      AS has_events;

-- =============================================================================
-- UPLOAD STEP (In Snowsight UI):
-- Upload the 5 Day 2 (*_20261102.*) files to THAITASTE_LANDING_STAGE:
--   1. customers_20261102_thai.csv
--   2. products_20261102_thai.csv
--   3. orders_20261102.csv (original file)
--   4. order_items_20261102.csv (original file)
--   5. events_20261102.json (original file)
-- =============================================================================

LIST @THAITASTE_LANDING_STAGE;
-- -----------------------------------------------------------------------------
-- PART 2: LOAD DAY 2 FILES INTO RAW & CHECK STREAMS
-- -----------------------------------------------------------------------------
COPY INTO RAW_CUSTOMERS (
    customer_id, first_name, last_name, email, phone, city, state, signup_date, updated_at,
    source_file, file_row_number
)
FROM (
    SELECT $1, $2, $3, $4, $5, $6, $7, $8, $9, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*customers.*[.]csv'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_CSV_FORMAT');

COPY INTO RAW_PRODUCTS (
    product_id, product_name, category, brand, unit_price, updated_at,
    source_file, file_row_number
)
FROM (
    SELECT $1, $2, $3, $4, $5, $6, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*products.*[.]csv'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_CSV_FORMAT');

COPY INTO RAW_ORDERS (
    order_id, customer_id, order_ts, status, payment_method, shipping_city, updated_at,
    source_file, file_row_number
)
FROM (
    SELECT $1, $2, $3, $4, $5, $6, $7, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*orders_.*[.]csv'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_CSV_FORMAT')
ON_ERROR = 'CONTINUE';

COPY INTO RAW_ORDER_ITEMS (
    order_item_id, order_id, product_id, quantity, unit_price, discount_pct,
    source_file, file_row_number
)
FROM (
    SELECT $1, $2, $3, $4, $5, $6, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*order_items.*[.]csv'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_CSV_FORMAT')
ON_ERROR = 'CONTINUE';

COPY INTO RAW_EVENTS (
    raw_data, source_file, file_row_number
)
FROM (
    SELECT $1, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*events.*[.]json'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_JSON_FORMAT');

-- Confirm all 5 streams now hold ONLY Day 2 delta rows (TRUE)
SELECT 
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_CUSTOMERS')   AS has_customers,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_PRODUCTS')    AS has_products,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_ORDERS')      AS has_orders,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_ORDER_ITEMS') AS has_order_items,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_EVENTS')      AS has_events;

-- -----------------------------------------------------------------------------
-- PART 3: INCREMENTAL MERGE FROM STREAMS -> CLEAN (SILVER LAYER)
-- -----------------------------------------------------------------------------

-- 3A. Merge Stream -> CLEAN_CUSTOMERS
MERGE INTO THAITASTE_SHOP.CLEAN.CLEAN_CUSTOMERS tgt
USING (
    SELECT 
        customer_id,
        TRIM(first_name)                            AS first_name,
        TRIM(last_name)                             AS last_name,
        TRIM(first_name) || ' ' || TRIM(last_name)  AS full_name,
        LOWER(TRIM(email))                          AS email,
        SPLIT_PART(LOWER(TRIM(email)), '@', 2)      AS email_domain,
        TRIM(phone)                                 AS phone,
        TRIM(city)                                  AS city,
        TRIM(state)                                 AS state,
        signup_date,
        updated_at
    FROM THAITASTE_SHOP.RAW.STREAM_RAW_CUSTOMERS
    QUALIFY ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY updated_at DESC, loaded_at DESC) = 1
) src
ON tgt.customer_id = src.customer_id
WHEN MATCHED AND src.updated_at > tgt.updated_at THEN UPDATE SET
    tgt.first_name   = src.first_name,
    tgt.last_name    = src.last_name,
    tgt.full_name    = src.full_name,
    tgt.email        = src.email,
    tgt.email_domain = src.email_domain,
    tgt.phone        = src.phone,
    tgt.city         = src.city,
    tgt.state        = src.state,
    tgt.updated_at   = src.updated_at
WHEN NOT MATCHED THEN INSERT (
    customer_id, first_name, last_name, full_name, email, email_domain, phone, city, state, signup_date, updated_at
) VALUES (
    src.customer_id, src.first_name, src.last_name, src.full_name, src.email, src.email_domain, src.phone, src.city, src.state, src.signup_date, src.updated_at
);

-- 3B. Merge Stream -> CLEAN_PRODUCTS
MERGE INTO THAITASTE_SHOP.CLEAN.CLEAN_PRODUCTS tgt
USING (
    SELECT 
        product_id,
        TRIM(product_name)  AS product_name,
        TRIM(category)      AS category,
        TRIM(brand)         AS brand,
        unit_price,
        updated_at
    FROM THAITASTE_SHOP.RAW.STREAM_RAW_PRODUCTS
    QUALIFY ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY updated_at DESC, loaded_at DESC) = 1
) src
ON tgt.product_id = src.product_id
WHEN MATCHED AND src.updated_at > tgt.updated_at THEN UPDATE SET
    tgt.product_name = src.product_name,
    tgt.category     = src.category,
    tgt.brand        = src.brand,
    tgt.unit_price   = src.unit_price,
    tgt.updated_at   = src.updated_at
WHEN NOT MATCHED THEN INSERT (
    product_id, product_name, category, brand, unit_price, updated_at
) VALUES (
    src.product_id, src.product_name, src.category, src.brand, src.unit_price, src.updated_at
);

-- 3C. Merge Stream -> CLEAN_ORDERS (updates Day 1 status changes + inserts Day 2 orders)
MERGE INTO THAITASTE_SHOP.CLEAN.CLEAN_ORDERS tgt
USING (
    SELECT 
        order_id,
        customer_id,
        order_ts,
        CAST(order_ts AS DATE)      AS order_date,
        UPPER(TRIM(status))         AS status,
        UPPER(TRIM(payment_method)) AS payment_method,
        TRIM(shipping_city)         AS shipping_city,
        updated_at
    FROM THAITASTE_SHOP.RAW.STREAM_RAW_ORDERS
    QUALIFY ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY updated_at DESC, loaded_at DESC) = 1
) src
ON tgt.order_id = src.order_id
WHEN MATCHED AND src.updated_at > tgt.updated_at THEN UPDATE SET
    tgt.status         = src.status,
    tgt.payment_method = src.payment_method,
    tgt.shipping_city  = src.shipping_city,
    tgt.updated_at     = src.updated_at
WHEN NOT MATCHED THEN INSERT (
    order_id, customer_id, order_ts, order_date, status, payment_method, shipping_city, updated_at
) VALUES (
    src.order_id, src.customer_id, src.order_ts, src.order_date, src.status, src.payment_method, src.shipping_city, src.updated_at
);

-- 3D. Merge Stream -> CLEAN_ORDER_ITEMS
MERGE INTO THAITASTE_SHOP.CLEAN.CLEAN_ORDER_ITEMS tgt
USING (
    SELECT 
        order_item_id,
        order_id,
        product_id,
        quantity,
        unit_price,
        discount_pct,
        ROUND(quantity * unit_price, 2) AS gross_amount,
        ROUND(quantity * unit_price * (1 - COALESCE(discount_pct, 0) / 100), 2) AS net_amount
    FROM THAITASTE_SHOP.RAW.STREAM_RAW_ORDER_ITEMS
    WHERE quantity > 0
    QUALIFY ROW_NUMBER() OVER (PARTITION BY order_item_id ORDER BY loaded_at DESC) = 1
) src
ON tgt.order_item_id = src.order_item_id
WHEN NOT MATCHED THEN INSERT (
    order_item_id, order_id, product_id, quantity, unit_price, discount_pct, gross_amount, net_amount
) VALUES (
    src.order_item_id, src.order_id, src.product_id, src.quantity, src.unit_price, src.discount_pct, src.gross_amount, src.net_amount
);

-- 3E. Append Stream -> CLEAN_EVENTS & CLEAN_EVENT_ITEMS (single transaction so both read the stream)
BEGIN TRANSACTION;

INSERT INTO THAITASTE_SHOP.CLEAN.CLEAN_EVENTS
SELECT 
    raw_data:event_id::VARCHAR                      AS event_id,
    raw_data:event_ts::TIMESTAMP_NTZ                AS event_ts,
    CAST(raw_data:event_ts::TIMESTAMP_NTZ AS DATE)  AS event_date,
    LOWER(TRIM(raw_data:event_type::VARCHAR))       AS event_type,
    raw_data:session_id::VARCHAR                    AS session_id,
    LOWER(TRIM(raw_data:page::VARCHAR))             AS page,
    raw_data:order_id::INT                          AS order_id,
    raw_data:user.customer_id::INT                  AS customer_id,
    LOWER(TRIM(raw_data:user.device.type::VARCHAR)) AS device_type,
    TRIM(raw_data:user.device.os::VARCHAR)          AS device_os
FROM THAITASTE_SHOP.RAW.STREAM_RAW_EVENTS
QUALIFY ROW_NUMBER() OVER (PARTITION BY raw_data:event_id::VARCHAR ORDER BY loaded_at DESC) = 1;

INSERT INTO THAITASTE_SHOP.CLEAN.CLEAN_EVENT_ITEMS
SELECT 
    e.raw_data:event_id::VARCHAR                    AS event_id,
    e.raw_data:event_ts::TIMESTAMP_NTZ              AS event_ts,
    LOWER(TRIM(e.raw_data:event_type::VARCHAR))     AS event_type,
    e.raw_data:session_id::VARCHAR                  AS session_id,
    e.raw_data:order_id::INT                        AS order_id,
    e.raw_data:user.customer_id::INT                AS customer_id,
    item.index                                      AS item_position,
    item.value:product_id::INT                      AS product_id,
    TRY_TO_NUMBER(item.value:qty::VARCHAR)          AS quantity,
    item.value:qty::VARCHAR                         AS raw_quantity
FROM THAITASTE_SHOP.RAW.STREAM_RAW_EVENTS e,
LATERAL FLATTEN(input => e.raw_data:items) item
QUALIFY ROW_NUMBER() OVER (PARTITION BY e.raw_data:event_id::VARCHAR, item.index ORDER BY e.loaded_at DESC) = 1;

COMMIT;


-- Confirm all 5 streams now hold ONLY Day 2 delta rows (TRUE)
SELECT 
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_CUSTOMERS')   AS has_customers,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_PRODUCTS')    AS has_products,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_ORDERS')      AS has_orders,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_ORDER_ITEMS') AS has_order_items,
    SYSTEM$STREAM_HAS_DATA('STREAM_RAW_EVENTS')      AS has_events;

-- -----------------------------------------------------------------------------
-- PART 4: INCREMENTAL MERGE FROM CLEAN -> MARTS (GOLD LAYER + SCD TYPE 2)
-- -----------------------------------------------------------------------------

-- 4A. SCD Type 2 Merge into DIM_CUSTOMER (expires 30 updated customers + inserts 50 new rows)
MERGE INTO THAITASTE_SHOP.MARTS.DIM_CUSTOMER tgt
USING (
    WITH source_data AS (
        SELECT 
            customer_id, full_name, email, email_domain, phone, city, state, signup_date, updated_at,
            HASH(full_name, email, phone, city, state) AS row_hash
        FROM THAITASTE_SHOP.CLEAN.CLEAN_CUSTOMERS
    ),
    changed_or_new AS (
        SELECT s.*
        FROM source_data s
        LEFT JOIN THAITASTE_SHOP.MARTS.DIM_CUSTOMER d
            ON s.customer_id = d.customer_id AND d.is_current = TRUE
        WHERE d.customer_id IS NULL OR s.row_hash <> d.row_hash
    )
    SELECT c.customer_id AS merge_key, c.*
    FROM changed_or_new c
    INNER JOIN THAITASTE_SHOP.MARTS.DIM_CUSTOMER d
        ON c.customer_id = d.customer_id AND d.is_current = TRUE
    UNION ALL
    SELECT NULL AS merge_key, c.*
    FROM changed_or_new c
) src
ON tgt.customer_id = src.merge_key AND tgt.is_current = TRUE
WHEN MATCHED THEN UPDATE SET
    tgt.valid_to   = src.updated_at,
    tgt.is_current = FALSE
WHEN NOT MATCHED THEN INSERT (
    customer_id, full_name, email, email_domain, phone, city, state, signup_date,
    row_hash, valid_from, valid_to, is_current
) VALUES (
    src.customer_id, src.full_name, src.email, src.email_domain, src.phone, src.city, src.state, src.signup_date,
    src.row_hash, src.updated_at, '9999-12-31 23:59:59'::TIMESTAMP_NTZ, TRUE
);

-- 4B. SCD Type 1 Merge into DIM_PRODUCT (updates 5 prices in-place)
MERGE INTO THAITASTE_SHOP.MARTS.DIM_PRODUCT tgt
USING (
    SELECT 
        product_id, product_name, category, brand, unit_price AS current_unit_price, updated_at
    FROM THAITASTE_SHOP.CLEAN.CLEAN_PRODUCTS
) src
ON tgt.product_id = src.product_id
WHEN MATCHED AND src.updated_at > tgt.updated_at THEN UPDATE SET
    tgt.product_name       = src.product_name,
    tgt.category           = src.category,
    tgt.brand              = src.brand,
    tgt.current_unit_price = src.current_unit_price,
    tgt.updated_at         = src.updated_at
WHEN NOT MATCHED THEN INSERT (
    product_key, product_id, product_name, category, brand, current_unit_price, updated_at
) VALUES (
    (SELECT COALESCE(MAX(product_key), 0) FROM THAITASTE_SHOP.MARTS.DIM_PRODUCT) + ROW_NUMBER() OVER (ORDER BY src.product_id),
    src.product_id, src.product_name, src.category, src.brand, src.current_unit_price, src.updated_at
);

-- 4C. Incremental Merge into FACT_SALES (updates Day 1 order statuses + inserts Day 2 sales)
MERGE INTO THAITASTE_SHOP.MARTS.FACT_SALES tgt
USING (
    SELECT 
        oi.order_item_id,
        o.order_id,
        TO_NUMBER(TO_CHAR(o.order_date, 'YYYYMMDD')) AS order_date_key,
        o.order_date,
        o.order_ts,
        o.customer_id,
        p.product_key,
        oi.product_id,
        o.status AS order_status,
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
        ON oi.product_id = p.product_id
) src
ON tgt.order_item_id = src.order_item_id
WHEN MATCHED AND tgt.order_status <> src.order_status THEN UPDATE SET
    tgt.order_status = src.order_status
WHEN NOT MATCHED THEN INSERT (
    order_item_id, order_id, order_date_key, order_date, order_ts, customer_id, product_key, product_id,
    order_status, payment_method, shipping_city, quantity, unit_price, discount_pct, gross_amount, net_amount
) VALUES (
    src.order_item_id, src.order_id, src.order_date_key, src.order_date, src.order_ts, src.customer_id, src.product_key, src.product_id,
    src.order_status, src.payment_method, src.shipping_city, src.quantity, src.unit_price, src.discount_pct, src.gross_amount, src.net_amount
);

-- -----------------------------------------------------------------------------
-- PART 5: VERIFY STREAMS CONSUMED & SCD TYPE 2 HISTORY
-- -----------------------------------------------------------------------------
SELECT customer_key, customer_id, full_name, city, state, valid_from, valid_to, is_current
FROM THAITASTE_SHOP.MARTS.DIM_CUSTOMER
WHERE customer_id = 1021
ORDER BY customer_key;

