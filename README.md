# ThaiTaste Shop: End-to-End Snowflake Data Pipeline

![ThaiTaste Shop Cover](img/thaitaste-cover.svg)

An end-to-end data engineering and analytics project built in **Snowflake**. This project takes raw, messy daily sales and website clickstream files for **ThaiTaste Shop**—an online Thai retail store—and transforms them into a clean, automated, and secure **Star Schema** powering an executive dashboard.

---
## Architecture Diagram

![ThaiTaste Shop Pipeline Architecture](img/thaitaste-pipeline-diagram.svg)
---

## What Problem Does This Solve?

Every morning at **6:00 AM (`Asia/Bangkok`)**, ThaiTaste Shop’s website drops five raw data files (`customers`, `products`, `orders`, `order_items`, and website `events` JSON) into storage. Like real company data, these files have messy problems that break normal reports:

* **Broken & Messy Data:** Rows with missing columns, impossible timestamps (like `25:61`), and words (like `"two"`) typed into number columns.
* **Duplicate Orders:** Retried uploads that create duplicate order rows and risk double-counting revenue.
* **Nested Website Logs:** Complex JSON clickstream files where shopping cart items are nested inside arrays.
* **Moving Customers:** Customers who relocate to new provinces (like moving from Bangkok to Chiang Mai)—we need to keep their old address for past sales while updating their current profile.
* **Sensitive Customer Info (PII):** Analysts need to analyze sales without seeing private customer email addresses.

---

## How the Pipeline Works (Medallion Architecture)

The data flows through three layers inside Snowflake (`THAITASTE_SHOP`):

```text
[ Daily CSV & JSON Files ]
           │
           ▼  (COPY INTO + ON_ERROR = 'CONTINUE')
┌─────────────────────┐
│   1. RAW (Bronze)   │  Exact copy of raw files + error logging (VALIDATE)
└─────────────────────┘
           │
           ▼  (Append-Only Streams + QUALIFY Deduplication + LATERAL FLATTEN)
┌─────────────────────┐
│  2. CLEAN (Silver)  │  Deduplicated, standardized, & flattened tables
└─────────────────────┘
           │
           ▼  (Task DAG + MERGE + SCD Type 2 + Dynamic Tables)
┌─────────────────────┐
│   3. MARTS (Gold)   │  Star Schema (FACT_SALES, DIM_CUSTOMER, DIM_PRODUCT, DIM_DATE)
└─────────────────────┘
           │
           ▼  (Data Quality Checks + Dynamic Data Masking)
[ Executive Dashboard & Business KPIs ]
```

---

## Step-by-Step Project Breakdown

| File | Chapter | What It Does (In Plain English) |
| :--- | :--- | :--- |
| `01_setup.sql` | **Project Setup** | Creates a dedicated role (`THAITASTE_DE_ROLE`), an `X-Small` compute warehouse that auto-pauses after 60 seconds, a 10-credit monthly spending limit, and the `RAW`, `CLEAN`, and `MARTS` schemas. |
| `02_stages.sql` | **Stages & Formats** | Sets up file parsing rules for CSV and JSON files and creates an internal landing stage to inspect files before loading. |
| `03_load_raw.sql` | **Raw Ingestion** | Loads raw files into Snowflake while safely skipping broken rows (`ON_ERROR = 'CONTINUE'`) and auditing skipped records with `VALIDATE()`. |
| `04_json_events.sql` | **JSON Parsing** | Unpacks nested website clickstream JSON files using `LATERAL FLATTEN()` and safely handles text values like `"two"` using `TRY_TO_NUMBER()`. |
| `05_clean_layer.sql` | **Clean Layer** | Removes duplicate records using `QUALIFY ROW_NUMBER()`, standardizes emails to lowercase, and calculates net THB revenue per item. |
| `06_star_schema.sql` | **Star Schema** | Builds a calendar table (`DIM_DATE`), product catalog (`DIM_PRODUCT`), and central sales table (`FACT_SALES`). |
| `07_scd_type2.sql` | **Customer History** | Tracks customer address changes over time (**SCD Type 2**) using `HASH()` change detection so past orders keep their historical province. |
| `08_streams.sql` | **Incremental Loads** | Uses **Snowflake Streams** to process only brand-new or updated Day 2 records without reloading old data. |
| `09_task.sql` | **Task Automation** | Connects ingestion, cleaning, and mart updates into an automated **5-task workflow (DAG)** scheduled at 6:00 AM Bangkok time. |
| `10_dynamic_tables.sql` | **Dynamic Tables** | Demonstrates Snowflake’s declarative **Dynamic Tables** (`TARGET_LAG = '1 hour'`) as a low-maintenance alternative to manual tasks. |
| `11_dq_masking.sql` | **Quality & Security** | Runs 6 automated data quality checks (`DQ_CHECKS`) and hides customer emails (`*****@gmail.com`) from analysts using **Dynamic Data Masking**. |
| `12_analytics.sql` | **Business KPIs** | Queries the Gold tables for daily revenue growth (`LAG`), category share (`RATIO_TO_REPORT`), PromptPay vs. Card trends, and website conversion rates. |
| `99_cleanup.sql` | **Cost Cleanup** | Suspends tasks, dynamic tables, and compute warehouses to keep cloud costs at zero when idle. |

---

## Key Business Insights (ThaiTaste Shop)

* **Total Net Revenue:** ~14M THB across 3 days of active orders (`Bangkok`, `Chiang Mai`, `Phuket`, `Chonburi`, and more).
* **Top Categories:** Electronics and Home & Kitchen lead overall revenue share.
* **Payment Preferences:** Mobile Banking, Card, TrueMoney, and PromptPay account for the majority of checkout volume.
* **Data Quality:** 100% pass rate across all 6 automated checks (zero duplicates, zero orphaned keys, and full status sync).

![ThaiTaste Dashboardr](img/thaitaste_dashboard.png)
