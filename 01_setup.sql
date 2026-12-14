-- =============================================================================
-- CHAPTER 01: PROJECT SETUP (THAITASTE SHOP)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- PART 1: ACCOUNTADMIN SETUP (Role, Warehouse, Cost Guardrail & Privileges)
-- -----------------------------------------------------------------------------
USE ROLE ACCOUNTADMIN;

-- 1. Create dedicated pipeline role and roll it up to SYSADMIN
CREATE ROLE IF NOT EXISTS THAITASTE_DE_ROLE;
GRANT ROLE THAITASTE_DE_ROLE TO ROLE SYSADMIN;

-- Grant the role to your current user
SET GRANT_SQL = 'GRANT ROLE THAITASTE_DE_ROLE TO USER "' || CURRENT_USER() || '"';
EXECUTE IMMEDIATE $GRANT_SQL;


-- 2. Create an X-Small warehouse with 60s auto-suspend
CREATE WAREHOUSE IF NOT EXISTS THAITASTE_WH
    WAREHOUSE_SIZE = 'XSMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE;

-- 3. Create a 10-credit monthly Resource Monitor as a cost safety net
CREATE RESOURCE MONITOR IF NOT EXISTS THAITASTE_RM
    WITH CREDIT_QUOTA = 10
    FREQUENCY = MONTHLY
    START_TIMESTAMP = IMMEDIATELY
    TRIGGERS 
        ON 80 PERCENT DO NOTIFY
        ON 100 PERCENT DO SUSPEND;

-- Attach the resource monitor to the warehouse
ALTER WAREHOUSE THAITASTE_WH SET RESOURCE_MONITOR = THAITASTE_RM;

-- 4. Grant least-privilege permissions to the pipeline role
GRANT USAGE, OPERATE ON WAREHOUSE THAITASTE_WH TO ROLE THAITASTE_DE_ROLE;
GRANT CREATE DATABASE ON ACCOUNT TO ROLE THAITASTE_DE_ROLE;
GRANT EXECUTE TASK ON ACCOUNT TO ROLE THAITASTE_DE_ROLE;


-- -----------------------------------------------------------------------------
-- PART 2: MEDALLION ARCHITECTURE SETUP (Run as THAITASTE_DE_ROLE)
-- -----------------------------------------------------------------------------
USE ROLE THAITASTE_DE_ROLE;
USE WAREHOUSE THAITASTE_WH;

-- 5. Create the ThaiTaste Shop database (owned by THAITASTE_DE_ROLE)
CREATE DATABASE IF NOT EXISTS THAITASTE_SHOP;
USE DATABASE THAITASTE_SHOP;

-- 6. Create the three Medallion schemas (Bronze, Silver, Gold)
CREATE SCHEMA IF NOT EXISTS RAW;    -- Bronze: Exact landing layer
CREATE SCHEMA IF NOT EXISTS CLEAN;  -- Silver: Deduplicated, typed & validated
CREATE SCHEMA IF NOT EXISTS MARTS;  -- Gold: Dimensional Star Schema

-- 7. Verify schemas and ownership
SHOW SCHEMAS IN DATABASE THAITASTE_SHOP;
