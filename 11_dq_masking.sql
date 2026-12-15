-- =============================================================================
-- CHAPTER 11: DATA QUALITY CHECKS & DYNAMIC DATA MASKING (THAITASTE SHOP)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- PART 1: AUTOMATED DATA QUALITY MONITORING VIEW (Run as THAITASTE_DE_ROLE)
-- -----------------------------------------------------------------------------
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA MARTS;

CREATE OR REPLACE VIEW DQ_CHECKS AS

-- Check 1: Duplicate Order IDs in CLEAN_ORDERS
SELECT 
    'Duplicate Order IDs in CLEAN_ORDERS' AS check_name,
    COUNT(*) - COUNT(DISTINCT order_id) AS failed_records,
    CASE WHEN COUNT(*) - COUNT(DISTINCT order_id) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM THAITASTE_SHOP.CLEAN.CLEAN_ORDERS

UNION ALL

-- Check 2: Orphaned Customer IDs in FACT_SALES (missing in DIM_CUSTOMER)
SELECT 
    'Orphaned Customer Keys in FACT_SALES' AS check_name,
    COUNT(*) AS failed_records,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM THAITASTE_SHOP.MARTS.FACT_SALES f
LEFT JOIN THAITASTE_SHOP.MARTS.DIM_CUSTOMER d
    ON f.customer_id = d.customer_id
WHERE d.customer_id IS NULL

UNION ALL

-- Check 3: Orphaned Product Keys in FACT_SALES
SELECT 
    'Orphaned Product Keys in FACT_SALES' AS check_name,
    COUNT(*) AS failed_records,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM THAITASTE_SHOP.MARTS.FACT_SALES f
WHERE f.product_key IS NULL

UNION ALL

-- Check 4: Negative or Zero Net Revenue in FACT_SALES
SELECT 
    'Negative or Zero Net Revenue Lines' AS check_name,
    COUNT(*) AS failed_records,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM THAITASTE_SHOP.MARTS.FACT_SALES
WHERE net_amount <= 0

UNION ALL

-- Check 5: Multiple Active Current Rows per Customer in DIM_CUSTOMER (SCD Type 2 integrity)
SELECT 
    'Multiple Active Rows per Customer (SCD2)' AS check_name,
    COUNT(*) AS failed_records,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM (
    SELECT customer_id
    FROM THAITASTE_SHOP.MARTS.DIM_CUSTOMER
    WHERE is_current = TRUE
    GROUP BY customer_id
    HAVING COUNT(*) > 1
)

UNION ALL

-- Check 6: Order Status Mismatch between CLEAN_ORDERS and FACT_SALES
SELECT 
    'Status Sync Mismatch (CLEAN vs MARTS)' AS check_name,
    COUNT(*) AS failed_records,
    CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END AS status
FROM THAITASTE_SHOP.MARTS.FACT_SALES f
INNER JOIN THAITASTE_SHOP.CLEAN.CLEAN_ORDERS o
    ON f.order_id = o.order_id
WHERE f.order_status <> o.status;

-- Run the Data Quality dashboard check (all 6 checks should show PASS with 0 failures!)
SELECT * FROM DQ_CHECKS;

-- -----------------------------------------------------------------------------
-- PART 2: ROLE-BASED PII GOVERNANCE WITH DYNAMIC DATA MASKING (Enterprise)
-- -----------------------------------------------------------------------------
USE ROLE ACCOUNTADMIN;

-- 1. Create a read-only Analyst role and grant access to MARTS
CREATE ROLE IF NOT EXISTS THAITASTE_ANALYST_ROLE;
GRANT ROLE THAITASTE_ANALYST_ROLE TO ROLE SYSADMIN;

SET GRANT_ANALYST = 'GRANT ROLE THAITASTE_ANALYST_ROLE TO USER "' || CURRENT_USER() || '"';
EXECUTE IMMEDIATE $GRANT_ANALYST;

GRANT USAGE ON WAREHOUSE THAITASTE_WH TO ROLE THAITASTE_ANALYST_ROLE;
GRANT USAGE ON DATABASE THAITASTE_SHOP TO ROLE THAITASTE_ANALYST_ROLE;
GRANT USAGE ON SCHEMA THAITASTE_SHOP.MARTS TO ROLE THAITASTE_ANALYST_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA THAITASTE_SHOP.MARTS TO ROLE THAITASTE_ANALYST_ROLE;
GRANT SELECT ON ALL VIEWS IN SCHEMA THAITASTE_SHOP.MARTS TO ROLE THAITASTE_ANALYST_ROLE;

-- 2. Create Dynamic Data Masking Policy (shows full email to DE_ROLE/ACCOUNTADMIN, masks for Analysts)
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;
USE DATABASE THAITASTE_SHOP;
USE SCHEMA MARTS;

CREATE OR REPLACE MASKING POLICY EMAIL_MASK_POLICY AS (val STRING) RETURNS STRING ->
    CASE 
        WHEN CURRENT_ROLE() IN ('THAITASTE_DE_ROLE', 'ACCOUNTADMIN', 'SYSADMIN') THEN val
        ELSE '*****@' || SPLIT_PART(val, '@', 2)
    END;

-- 3. Attach the masking policy to DIM_CUSTOMER.EMAIL
ALTER TABLE THAITASTE_SHOP.MARTS.DIM_CUSTOMER 
    MODIFY COLUMN email SET MASKING POLICY EMAIL_MASK_POLICY;

-- 4. Test 1: Query as THAITASTE_DE_ROLE (sees unmasked emails)
SELECT customer_id, full_name, email, city
FROM THAITASTE_SHOP.MARTS.DIM_CUSTOMER
LIMIT 5;

-- 5. Test 2: Switch to THAITASTE_ANALYST_ROLE (sees *****@gmail.com / *****@hotmail.co.th!)
USE ROLE THAITASTE_ANALYST_ROLE;
USE WAREHOUSE THAITASTE_WH;

SELECT customer_id, full_name, email, city
FROM THAITASTE_SHOP.MARTS.DIM_CUSTOMER
LIMIT 5;

-- 6. Switch back to THAITASTE_DE_ROLE before Chapter 12
USE ROLE THAITASTE_DE_ROLE;
