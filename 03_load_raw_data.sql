-- =============================================================================
-- CHAPTER 03: LOADING THE RAW LAYER (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA RAW;

-- 2. Create Raw Customers Table
CREATE OR REPLACE TABLE RAW_CUSTOMERS (
    customer_id     INT,
    first_name      VARCHAR,
    last_name       VARCHAR,
    email           VARCHAR,
    phone           VARCHAR,
    city            VARCHAR,
    state           VARCHAR,
    signup_date     DATE,
    updated_at      TIMESTAMP_NTZ,
    source_file     VARCHAR,
    file_row_number INT,
    loaded_at       TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- 3. Create Raw Products Table
CREATE OR REPLACE TABLE RAW_PRODUCTS (
    product_id      INT,
    product_name    VARCHAR,
    category        VARCHAR,
    brand           VARCHAR,
    unit_price      NUMBER(10, 2),
    updated_at      TIMESTAMP_NTZ,
    source_file     VARCHAR,
    file_row_number INT,
    loaded_at       TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- 4. Create Raw Orders Table
CREATE OR REPLACE TABLE RAW_ORDERS (
    order_id        INT,
    customer_id     INT,
    order_ts        TIMESTAMP_NTZ,
    status          VARCHAR,
    payment_method  VARCHAR,
    shipping_city   VARCHAR,
    updated_at      TIMESTAMP_NTZ,
    source_file     VARCHAR,
    file_row_number INT,
    loaded_at       TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- 5. Create Raw Order Items Table
CREATE OR REPLACE TABLE RAW_ORDER_ITEMS (
    order_item_id   INT,
    order_id        INT,
    product_id      INT,
    quantity        INT,
    unit_price      NUMBER(10, 2),
    discount_pct    NUMBER(5, 2),
    source_file     VARCHAR,
    file_row_number INT,
    loaded_at       TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- 6. Create Raw Clickstream Events Table (VARIANT for semi-structured JSON)
CREATE OR REPLACE TABLE RAW_EVENTS (
    raw_data        VARIANT,
    source_file     VARCHAR,
    file_row_number INT,
    loaded_at       TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- Load Day 1 Files Using COPY INTO
-- 7. Load Customers (strict - expects 0 errors)
COPY INTO RAW_CUSTOMERS (
    customer_id, first_name, last_name, email, phone, city, state, signup_date, updated_at,
    source_file, file_row_number
)
FROM (
    SELECT 
        $1, $2, $3, $4, $5, $6, $7, $8, $9,
        METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*customers.*[.]csv'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_CSV_FORMAT');

-- 8. Load Products (strict - expects 0 errors)
COPY INTO RAW_PRODUCTS (
    product_id, product_name, category, brand, unit_price, updated_at,
    source_file, file_row_number
)
FROM (
    SELECT 
        $1, $2, $3, $4, $5, $6,
        METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*products.*[.]csv'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_CSV_FORMAT');

-- 9. Load Orders (ON_ERROR = 'CONTINUE' skips corrupt timestamp & truncated row)
COPY INTO RAW_ORDERS (
    order_id, customer_id, order_ts, status, payment_method, shipping_city, updated_at,
    source_file, file_row_number
)
FROM (
    SELECT 
        $1, $2, $3, $4, $5, $6, $7,
        METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*orders_.*[.]csv'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_CSV_FORMAT')
ON_ERROR = 'CONTINUE';

-- 10. Load Order Items (ON_ERROR = 'CONTINUE' skips text 'two' in quantity)
COPY INTO RAW_ORDER_ITEMS (
    order_item_id, order_id, product_id, quantity, unit_price, discount_pct,
    source_file, file_row_number
)
FROM (
    SELECT 
        $1, $2, $3, $4, $5, $6,
        METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*order_items.*[.]csv'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_CSV_FORMAT')
ON_ERROR = 'CONTINUE';

-- 11. Load Clickstream Events JSON into VARIANT column
COPY INTO RAW_EVENTS (
    raw_data, source_file, file_row_number
)
FROM (
    SELECT 
        $1,
        METADATA$FILENAME, METADATA$FILE_ROW_NUMBER
    FROM @THAITASTE_LANDING_STAGE
)
PATTERN = '.*events.*[.]json'
FILE_FORMAT = (FORMAT_NAME = 'THAITASTE_JSON_FORMAT');


-- 12. Verify loaded row counts across all 5 Raw tables
SELECT 'RAW_CUSTOMERS'   AS table_name, COUNT(*) AS row_count FROM RAW_CUSTOMERS
UNION ALL
SELECT 'RAW_PRODUCTS'    AS table_name, COUNT(*) AS row_count FROM RAW_PRODUCTS
UNION ALL
SELECT 'RAW_ORDERS'      AS table_name, COUNT(*) AS row_count FROM RAW_ORDERS
UNION ALL
SELECT 'RAW_ORDER_ITEMS' AS table_name, COUNT(*) AS row_count FROM RAW_ORDER_ITEMS
UNION ALL
SELECT 'RAW_EVENTS'      AS table_name, COUNT(*) AS row_count FROM RAW_EVENTS;
