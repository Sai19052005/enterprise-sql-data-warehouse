# Data Catalog — Gold, Analytics & Metadata Layers

## Overview
The warehouse exposes a **Star Schema** in the `gold` schema (including a conformed calendar dimension and an SCD Type 2 product dimension), an operational `meta` schema for ETL audit logging, and an `analytics` schema with business KPI views.

---

## Gold Layer (Star Schema)

### 1. `gold.dim_date` (Table)
- **Purpose:** Conformed calendar dimension covering `2010-01-01` through `2030-12-31` for time-intelligence queries.
- **Key Columns:** `date_key` (PK, `YYYYMMDD`), `full_date`, `calendar_year`, `calendar_quarter`, `quarter_name`, `month_number`, `month_name`, `month_short`, `year_month`, `day_of_month`, `day_of_week`, `day_name`, `week_of_year`, `is_weekend`, `fiscal_year`, `fiscal_quarter`.

---

### 2. `gold.dim_customers` (View)
- **Purpose:** Unified customer dimension combining CRM master records with ERP demographic and geographic attributes.

| Column Name | Data Type | Description |
| :--- | :--- | :--- |
| `customer_key` | INT | Surrogate key uniquely identifying each customer. |
| `customer_id` | INT | Source CRM numerical customer identifier. |
| `customer_number` | NVARCHAR(50) | Alphanumeric business key for the customer. |
| `first_name` | NVARCHAR(50) | Cleansed first name. |
| `last_name` | NVARCHAR(50) | Cleansed last name. |
| `full_name` | NVARCHAR(101) | Concatenated first and last name. |
| `country` | NVARCHAR(50) | Standardized country of residence (from ERP). |
| `marital_status` | NVARCHAR(50) | Normalized marital status (`Single`, `Married`, `n/a`). |
| `gender` | NVARCHAR(50) | Reconciled gender (CRM primary, ERP fallback). |
| `birthdate` | DATE | Customer date of birth (`YYYY-MM-DD`). |
| `create_date` | DATE | Date the customer record was created in CRM. |

---

### 3. `gold.dim_products` (View — SCD Type 2)
- **Purpose:** Product catalog dimension preserving **full historical versions** (SCD Type 2) for accurate point-in-time cost and margin analysis. *(Use `gold.dim_products_current` when only active products are needed.)*

| Column Name | Data Type | Description |
| :--- | :--- | :--- |
| `product_key` | INT | Surrogate key uniquely identifying each product version. |
| `product_id` | INT | Source CRM product record ID. |
| `product_number` | NVARCHAR(50) | Business key identifying the product across versions. |
| `product_name` | NVARCHAR(50) | Descriptive product name. |
| `category_id` | NVARCHAR(50) | Extracted category identifier. |
| `category` | NVARCHAR(50) | High-level product category (from ERP). |
| `subcategory` | NVARCHAR(50) | Detailed product subcategory (from ERP). |
| `maintenance` | NVARCHAR(50) | Maintenance flag (`Yes` / `No`). |
| `cost` | INT | Unit cost effective during this version's date range. |
| `product_line` | NVARCHAR(50) | Normalized product line (`Mountain`, `Road`, `Touring`, `Other Sales`). |
| `effective_start_date` | DATE | Start date for this SCD Type 2 version. |
| `effective_end_date` | DATE | End date for this version (`NULL` if current). |
| `is_current` | INT | `1` if active version, `0` if historical. |

---

### 4. `gold.fact_sales` (View)
- **Purpose:** Line-item sales transactions joined to `dim_customers`, `dim_date`, and point-in-time `dim_products` (SCD Type 2).

| Column Name | Data Type | Description |
| :--- | :--- | :--- |
| `order_number` | NVARCHAR(50) | Sales order identifier (e.g., `SO54496`). |
| `product_key` | INT | Surrogate key matching the product version active on `order_date`. |
| `customer_key` | INT | Surrogate key referencing `gold.dim_customers`. |
| `order_date_key` | INT | Foreign key (`YYYYMMDD`) referencing `gold.dim_date`. |
| `shipping_date_key` | INT | Foreign key (`YYYYMMDD`) referencing `gold.dim_date`. |
| `due_date_key` | INT | Foreign key (`YYYYMMDD`) referencing `gold.dim_date`. |
| `order_date` | DATE | Date the order was placed. |
| `shipping_date` | DATE | Date the order shipped. |
| `due_date` | DATE | Payment due date. |
| `shipping_days` | INT | Fulfillment lead time in days (`shipping_date - order_date`). |
| `quantity` | INT | Units ordered. |
| `unit_price` | INT | Selling price per unit. |
| `unit_cost` | INT | Point-in-time unit cost from `dim_products`. |
| `sales_amount` | INT | Line-item revenue. |
| `total_cost` | INT | Line-item cost (`quantity * unit_cost`). |
| `gross_profit` | INT | Line-item gross profit (`sales_amount - total_cost`). |

---

## Analytics Layer (`analytics` schema)
- **`analytics.vw_monthly_sales_trends`**: Monthly revenue, cost, gross profit, margin %, YTD running total, MoM growth %, and YoY growth %.
- **`analytics.vw_product_abc_performance`**: Product profitability and Pareto ABC tiering (`A`, `B`, `C`).
- **`analytics.vw_customer_rfm`**: Customer RFM scoring (`NTILE(5)`) and behavioral segmentation (`Champions`, `Loyal Customers`, `At Risk`, etc.).

## Metadata Layer (`meta` schema)
- **`meta.etl_run_log`**: Structured audit trail recording `batch_id`, `layer`, `target_table`, `rows_loaded`, `duration_ms`, `status`, and `error_message` for every ETL run.
