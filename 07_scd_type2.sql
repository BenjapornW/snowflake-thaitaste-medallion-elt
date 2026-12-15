-- =============================================================================
-- CHAPTER 07: SLOWLY CHANGING DIMENSIONS - SCD TYPE 2 (THAITASTE SHOP)
-- =============================================================================

-- 1. Set working context
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA MARTS;

-- 2. Create DIM_CUSTOMER table with surrogate key, hash & validity columns
CREATE OR REPLACE TABLE DIM_CUSTOMER (
    customer_key    INT AUTOINCREMENT START 1 INCREMENT 1,
    customer_id     INT,
    full_name       VARCHAR,
    email           VARCHAR,
    email_domain    VARCHAR,
    phone           VARCHAR,
    city            VARCHAR,
    state           VARCHAR,
    signup_date     DATE,
    row_hash        NUMBER,
    valid_from      TIMESTAMP_NTZ,
    valid_to        TIMESTAMP_NTZ,
    is_current      BOOLEAN
);


-- 3. Initial load of Day 1 customers into DIM_CUSTOMER
INSERT INTO DIM_CUSTOMER (
    customer_id, full_name, email, email_domain, phone, city, state, signup_date,
    row_hash, valid_from, valid_to, is_current
)
SELECT 
    customer_id,
    full_name,
    email,
    email_domain,
    phone,
    city,
    state,
    signup_date,
    HASH(full_name, email, phone, city, state)   AS row_hash,
    updated_at                                  AS valid_from,
    '9999-12-31 23:59:59'::TIMESTAMP_NTZ        AS valid_to,
    TRUE                                        AS is_current
FROM THAITASTE_SHOP.CLEAN.CLEAN_CUSTOMERS;

-- 4. Verify initial Day 1 load (500 active customers)
SELECT 
    is_current,
    COUNT(*) AS customer_count
FROM DIM_CUSTOMER
GROUP BY is_current;

-- =============================================================================
-- 5. Reusable SCD Type 2 MERGE Pattern (Will also be used in Chapters 08 & 09)
-- =============================================================================
-- This MERGE uses a UNION ALL staging query:
--   Branch 1 (merge_key = customer_id): Matches existing current rows to expire them
--   Branch 2 (merge_key = NULL): Never matches, forcing an INSERT for the new version
MERGE INTO DIM_CUSTOMER tgt
USING (
    WITH source_data AS (
        SELECT 
            customer_id,
            full_name,
            email,
            email_domain,
            phone,
            city,
            state,
            signup_date,
            updated_at,
            HASH(full_name, email, phone, city, state) AS row_hash
        FROM THAITASTE_SHOP.CLEAN.CLEAN_CUSTOMERS
    ),
    changed_or_new AS (
        SELECT s.*
        FROM source_data s
        LEFT JOIN DIM_CUSTOMER d
            ON s.customer_id = d.customer_id
            AND d.is_current = TRUE
        WHERE d.customer_id IS NULL               -- Brand-new customer
           OR s.row_hash <> d.row_hash            -- Existing customer with changed attributes
    )
    -- Branch 1: For updates, match existing current row to expire it
    SELECT 
        c.customer_id AS merge_key,
        c.*
    FROM changed_or_new c
    INNER JOIN DIM_CUSTOMER d
        ON c.customer_id = d.customer_id
        AND d.is_current = TRUE

    UNION ALL

    -- Branch 2: For both inserts and updates, insert new active version
    SELECT 
        NULL AS merge_key,
        c.*
    FROM changed_or_new c
) src
ON tgt.customer_id = src.merge_key
   AND tgt.is_current = TRUE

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
