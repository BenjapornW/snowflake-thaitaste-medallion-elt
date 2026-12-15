-- =============================================================================
-- CHAPTER 04: SEMI-STRUCTURED JSON PROCESSING (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA RAW;

-- 2. Inspect raw VARIANT payload structure
SELECT 
    raw_data,
    source_file,
    file_row_number
FROM RAW_EVENTS
LIMIT 5;

-- 3. Extract top-level and nested fields using colon (:) and dot (.) paths + :: casting
SELECT 
    raw_data:event_id::VARCHAR              AS event_id,
    raw_data:event_ts::TIMESTAMP_NTZ        AS event_ts,
    raw_data:event_type::VARCHAR            AS event_type,
    raw_data:session_id::VARCHAR            AS session_id,
    raw_data:page::VARCHAR                  AS page,
    raw_data:order_id::INT                  AS order_id,
    raw_data:user.customer_id::INT          AS customer_id,
    raw_data:user.device.type::VARCHAR      AS device_type,
    raw_data:user.device.os::VARCHAR        AS device_os,
    ARRAY_SIZE(raw_data:items)              AS items_in_event
FROM RAW_EVENTS
LIMIT 15;

-- 4. Explode nested cart arrays with LATERAL FLATTEN & safely cast 'two' with TRY_TO_NUMBER
SELECT 
    e.raw_data:event_id::VARCHAR            AS event_id,
    e.raw_data:event_ts::TIMESTAMP_NTZ      AS event_ts,
    e.raw_data:event_type::VARCHAR          AS event_type,
    e.raw_data:session_id::VARCHAR          AS session_id,
    e.raw_data:order_id::INT                AS order_id,
    e.raw_data:user.customer_id::INT        AS customer_id,
    item.index                              AS item_position,
    item.value:product_id::INT              AS product_id,
    item.value:qty::VARCHAR                 AS raw_qty,
    TRY_TO_NUMBER(item.value:qty::VARCHAR)  AS clean_qty
FROM RAW_EVENTS e,
LATERAL FLATTEN(input => e.raw_data:items) item
WHERE e.raw_data:order_id::INT = 500701;

-- 5. Audit all JSON items where qty could not be converted to a number (catches 'two')
SELECT 
    e.raw_data:event_id::VARCHAR            AS event_id,
    e.raw_data:order_id::INT                AS order_id,
    item.value:product_id::INT              AS product_id,
    item.value:qty::VARCHAR                 AS bad_qty_value,
    e.source_file,
    e.file_row_number
FROM RAW_EVENTS e,
LATERAL FLATTEN(input => e.raw_data:items) item
WHERE TRY_TO_NUMBER(item.value:qty::VARCHAR) IS NULL;
