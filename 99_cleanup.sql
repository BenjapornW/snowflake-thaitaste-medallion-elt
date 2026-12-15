-- =============================================================================
-- CHAPTER 99: COST HYGIENE & RESOURCE CLEANUP (THAITASTE SHOP)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- OPTION A: SAFE PAUSE (Keeps tables & dashboard intact, stops all background spend)
-- Run this if you still want to show the project or take screenshots later.
-- -----------------------------------------------------------------------------
USE ROLE THAITASTE_DE_ROLE;
USE DATABASE THAITASTE_SHOP;

-- 1. Suspend automated Task DAG (suspending root stops the entire tree)
ALTER TASK IF EXISTS THAITASTE_SHOP.RAW.TASK_INGEST_RAW SUSPEND;

-- 2. Suspend Dynamic Tables so they do not refresh hourly
ALTER DYNAMIC TABLE IF EXISTS THAITASTE_SHOP.MARTS.DT_DAILY_CATEGORY_SALES SUSPEND;
ALTER DYNAMIC TABLE IF EXISTS THAITASTE_SHOP.MARTS.DT_CITY_PAYMENT_SUMMARY SUSPEND;

-- 3. Immediately suspend the compute warehouse
ALTER WAREHOUSE IF EXISTS THAITASTE_WH SUSPEND;

-- Verify tasks and dynamic tables are suspended
SHOW TASKS IN SCHEMA THAITASTE_SHOP.RAW;
SHOW DYNAMIC TABLES IN SCHEMA THAITASTE_SHOP.MARTS;


-- -----------------------------------------------------------------------------
-- OPTION B: FULL TEARDOWN (Removes all database, compute, governance & role objects)
-- WARNING: Permanently deletes THAITASTE_SHOP and all data!
-- Only run this after you have pushed all SQL files & dashboard screenshots to GitHub.
-- -----------------------------------------------------------------------------
USE ROLE ACCOUNTADMIN;

-- 1. Drop the entire database (cascades to RAW, CLEAN, MARTS, tables, views, streams, tasks, dynamic tables & stages)
DROP DATABASE IF EXISTS THAITASTE_SHOP;

-- 2. Drop the compute warehouse and monthly resource monitor
DROP WAREHOUSE IF EXISTS THAITASTE_WH;
DROP RESOURCE MONITOR IF EXISTS THAITASTE_RM;

-- 3. Drop the custom pipeline and analyst roles
DROP ROLE IF EXISTS THAITASTE_ANALYST_ROLE;
DROP ROLE IF EXISTS THAITASTE_DE_ROLE;

-- 4. Verify all ThaiTaste Shop objects have been cleanly removed
SHOW DATABASES LIKE 'THAITASTE_SHOP';
SHOW WAREHOUSES LIKE 'THAITASTE_WH';
SHOW ROLES LIKE 'THAITASTE_%';
