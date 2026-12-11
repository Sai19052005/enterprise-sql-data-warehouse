# Enterprise SQL Server Data Warehouse & Analytics Platform

An end-to-end **SQL Server (T-SQL)** data warehouse implementing the **Medallion Architecture** (`Bronze` → `Silver` → `Gold` → `Analytics`) with **ETL Audit Logging**, a conformed **`dim_date`** calendar dimension, **SCD Type 2** historical product tracking, and an **Analytics KPI & RFM Segmentation** layer.

---

## Architecture Overview

```mermaid
flowchart LR
    subgraph Sources["Source Systems (CSV)"]
        CRM["CRM<br/>cust_info, prd_info, sales_details"]
        ERP["ERP<br/>CUST_AZ12, LOC_A101, PX_CAT_G1V2"]
    end

    subgraph Bronze["Bronze Layer (Raw)"]
        B1["BULK INSERT<br/>Raw Source Tables"]
    end

    subgraph Silver["Silver Layer (Cleansed)"]
        S1["Deduplication, Standardization,<br/>SCD2 History Dates"]
    end

    subgraph Gold["Gold Layer (Star Schema)"]
        G1["dim_date (2010–2030)<br/>dim_customers<br/>dim_products (SCD Type 2)<br/>fact_sales (Margin + Point-in-Time Join)"]
    end

    subgraph Analytics["Analytics Layer (BI Ready)"]
        A1["Monthly Trends (MoM/YoY/YTD)<br/>Product ABC Pareto<br/>Customer RFM Segmentation"]
    end

    subgraph Meta["Metadata & Observability"]
        M1["meta.etl_run_log<br/>Batch ID, Row Counts, Duration (ms), Errors"]
    end

    CRM --> B1
    ERP --> B1
    B1 --> S1
    S1 --> G1
    G1 --> A1
    B1 -.-> M1
    S1 -.-> M1
```

---

## Key Engineering Features

- **Medallion Architecture (`bronze`, `silver`, `gold`, `analytics`, `meta`)**: Clean separation between raw ingestion, data cleansing, dimensional modeling, and reporting.
- **ETL Observability & Audit Logging (`meta.etl_run_log`)**: Every Bronze and Silver procedure run generates a `UNIQUEIDENTIFIER` batch ID and logs row counts (`@@ROWCOUNT`), millisecond durations, statuses (`SUCCESS` / `FAILED`), and exception messages.
- **Conformed Calendar Dimension (`gold.dim_date`)**: Pre-populated physical table (2010–2030) with integer `YYYYMMDD` primary keys, fiscal year/quarter, ISO week, and weekend indicators.
- **SCD Type 2 Product History (`gold.dim_products`)**: Preserves full historical product cost changes (`effective_start_date`, `effective_end_date`, `is_current`), joined point-in-time to `gold.fact_sales` for accurate historical gross profit calculation.
- **Business Intelligence Layer (`05_analytics/`)**:
  - **Executive Sales Trends**: MoM growth %, YoY growth %, YTD running revenue, and gross margin %.
  - **Product ABC Analysis**: Pareto revenue classification (`A / B / C` tiers).
  - **Customer RFM Segmentation**: `NTILE(5)` Recency, Frequency, and Monetary scoring with actionable customer segments (*Champions*, *Loyal Customers*, *At Risk*, *Lost*).
- **Automated SQL Data Quality Suite (`04_tests/`)**: Validates primary key uniqueness, SCD Type 2 non-overlapping dates, referential integrity, and financial calculation accuracy.

---

## Star Schema Data Model

```mermaid
erDiagram
    FACT_SALES }o--|| DIM_CUSTOMERS : "customer_key"
    FACT_SALES }o--|| DIM_PRODUCTS : "product_key (SCD2)"
    FACT_SALES }o--|| DIM_DATE : "order_date_key"

    FACT_SALES {
        nvarchar order_number
        int product_key FK
        int customer_key FK
        int order_date_key FK
        int shipping_days
        int quantity
        int unit_price
        int unit_cost
        int sales_amount
        int total_cost
        int gross_profit
    }

    DIM_CUSTOMERS {
        int customer_key PK
        int customer_id
        nvarchar customer_number
        nvarchar full_name
        nvarchar country
        nvarchar marital_status
        nvarchar gender
        date birthdate
    }

    DIM_PRODUCTS {
        int product_key PK
        nvarchar product_number
        nvarchar product_name
        nvarchar category
        nvarchar subcategory
        int cost
        date effective_start_date
        date effective_end_date
        int is_current
    }

    DIM_DATE {
        int date_key PK
        date full_date
        int calendar_year
        int calendar_quarter
        nvarchar month_name
        bit is_weekend
        int fiscal_year
    }
```

---

## Repository Structure

```text
sql-data-warehouse-project/
├── 00_setup/                  # SQL Server setup guide & Mac Docker helper
├── 01_datasets/               # Source CSV files (source_crm/ and source_erp/)
├── 02_docs/                   # Requirements, data catalog, naming conventions
├── 03_scripts/
│   ├── init_database.sql      # Creates DataWarehouse DB & schemas
│   ├── meta/                  # ETL audit log table & logging procedure
│   ├── bronze/                # Raw DDL & BULK INSERT stored procedure
│   ├── silver/                # Cleansed DDL & transformation stored procedure
│   └── gold/                  # dim_date, dim_customers, SCD2 dim_products, fact_sales
├── 04_tests/                  # Silver & Gold data quality verification scripts
└── 05_analytics/              # Executive KPIs, Product ABC, RFM Segmentation, ETL Monitoring
```

---

## How to Run

1. **Setup SQL Server**: Install SQL Server (or run via Docker using `00_setup/mac-docker/`).
2. **Dataset Path**: Place `01_datasets/` at `C:\sql\dwh_project\01_datasets\` (or update the 6 `BULK INSERT` paths in `03_scripts/bronze/proc_load_bronze.sql`).
3. **Execute Scripts in Order**:
   ```sql
   -- 1. Initialize database and schemas
   -- Run: 03_scripts/init_database.sql

   -- 2. Create ETL audit logging objects
   -- Run: 03_scripts/meta/ddl_meta.sql

   -- 3. Create & load Bronze layer
   -- Run: 03_scripts/bronze/ddl_bronze.sql
   -- Run: 03_scripts/bronze/proc_load_bronze.sql
   EXEC bronze.load_bronze;

   -- 4. Create & load Silver layer
   -- Run: 03_scripts/silver/ddl_silver.sql
   -- Run: 03_scripts/silver/proc_load_silver.sql
   EXEC silver.load_silver;

   -- 5. Build Gold Star Schema (dim_date + SCD Type 2 + fact_sales)
   -- Run: 03_scripts/gold/ddl_gold.sql

   -- 6. Build Analytics KPI & RFM views
   -- Run: 05_analytics/01_executive_kpis.sql
   -- Run: 05_analytics/02_customer_rfm_segmentation.sql
   ```
4. **Verify Quality & Monitor ETL**:
   - Run `04_tests/quality_checks_silver.sql` and `04_tests/quality_checks_gold.sql` (expect 0 rows returned).
   - Run `05_analytics/03_etl_monitoring_queries.sql` to inspect batch durations and row counts.

---

## License
Distributed under the [MIT License](LICENSE).
