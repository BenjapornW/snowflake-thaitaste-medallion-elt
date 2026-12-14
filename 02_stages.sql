-- =============================================================================
-- CHAPTER 02: STAGES & FILE FORMATS (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA RAW;

-- 2. Create CSV File Format (skips header, handles quoted strings & null text)
CREATE OR REPLACE FILE FORMAT THAITASTE_CSV_FORMAT
    TYPE = 'CSV'
    FIELD_DELIMITER = ','
    SKIP_HEADER = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    NULL_IF = ('NULL', 'null', '');

-- 3. Create JSON File Format (NDJSON - one JSON object per line)
CREATE OR REPLACE FILE FORMAT THAITASTE_JSON_FORMAT
    TYPE = 'JSON';

-- 4. Create Internal Stage with Directory Table enabled
CREATE OR REPLACE STAGE THAITASTE_LANDING_STAGE
    DIRECTORY = (ENABLE = TRUE);

-- =============================================================================
-- UPLOAD STEP (In Snowsight UI):
-- Navigate to: Data -> Databases -> THAITASTE_SHOP -> RAW -> Stages -> THAITASTE_LANDING_STAGE
-- Click "+ Files" and upload the 5 Day 1 files:
--   1. customers_20261101.csv (or day 1 customers file)
--   2. products_20261101.csv
--   3. orders_20261101.csv
--   4. order_items_20261101.csv
--   5. events_20261101.json
-- =============================================================================

-- 5. Verify all 5 files landed (check size, MD5 checksum, and timestamp)
LIST @THAITASTE_LANDING_STAGE;

-- 6. Preview first 10 rows of staged orders using positional notation ($1, $2...)
SELECT 
    $1 AS order_id,
    $2 AS customer_id,
    $3 AS order_time,
    $4 AS status,
    $5 AS payment_method,
    $6 AS city,
    $7 AS updated_at
FROM @THAITASTE_LANDING_STAGE
(FILE_FORMAT => 'THAITASTE_CSV_FORMAT', PATTERN => '.*orders.*[.]csv')
LIMIT 10;

-- 7. Inspect file lineage metadata before loading
SELECT 
    METADATA$FILENAME AS source_file,
    METADATA$FILE_ROW_NUMBER AS line_number,
    $1 AS order_id,
    $4 AS status
FROM @THAITASTE_LANDING_STAGE
(FILE_FORMAT => 'THAITASTE_CSV_FORMAT', PATTERN => '.*orders.*[.]csv')
LIMIT 10;

-- 8. Profile row counts by order status directly from the stage
SELECT 
    $4 AS status,
    COUNT(*) AS row_count
FROM @THAITASTE_LANDING_STAGE
(FILE_FORMAT => 'THAITASTE_CSV_FORMAT', PATTERN => '.*orders.*[.]csv')
GROUP BY 1;

-- 9. Preview raw JSON clickstream events as VARIANT
SELECT $1
FROM @THAITASTE_LANDING_STAGE
(FILE_FORMAT => 'THAITASTE_JSON_FORMAT', PATTERN => '.*events.*[.]json')
LIMIT 5;
