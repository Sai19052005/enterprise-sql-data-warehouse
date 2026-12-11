/*
===============================================================================
DDL Script: Create Gold Layer (Star Schema with dim_date & SCD Type 2)
===============================================================================
Script Purpose:
    Builds the analytics-ready Gold layer in a Star Schema design:
      - gold.dim_date             : Conformed calendar dimension (2010–2030)
      - gold.dim_customers        : Enriched customer dimension (CRM + ERP)
      - gold.dim_products         : SCD Type 2 product dimension (preserves full history)
      - gold.dim_products_current : Convenience view for currently active products
      - gold.fact_sales           : Sales fact view with date keys, point-in-time
                                    product matching, cost, and gross profit metrics
===============================================================================
*/

-- =============================================================================
-- 1. Create Dimension Table: gold.dim_date (Calendar Dimension 2010-2030)
-- =============================================================================
IF OBJECT_ID('gold.dim_date', 'U') IS NOT NULL
    DROP TABLE gold.dim_date;
GO

CREATE TABLE gold.dim_date (
    date_key        INT          NOT NULL PRIMARY KEY, -- YYYYMMDD
    full_date       DATE         NOT NULL,
    calendar_year   INT          NOT NULL,
    calendar_quarter INT         NOT NULL,
    quarter_name    NVARCHAR(10) NOT NULL,
    month_number    INT          NOT NULL,
    month_name      NVARCHAR(20) NOT NULL,
    month_short     CHAR(3)      NOT NULL,
    year_month      CHAR(7)      NOT NULL,             -- YYYY-MM
    day_of_month    INT          NOT NULL,
    day_of_week     INT          NOT NULL,             -- 1 = Sunday .. 7 = Saturday (default DATEFIRST 7)
    day_name        NVARCHAR(20) NOT NULL,
    week_of_year    INT          NOT NULL,
    is_weekend      BIT          NOT NULL,
    fiscal_year     INT          NOT NULL,             -- Fiscal year starting April 1
    fiscal_quarter  INT          NOT NULL
);
GO

WITH date_series AS (
    SELECT CAST('2010-01-01' AS DATE) AS dt
    UNION ALL
    SELECT DATEADD(DAY, 1, dt)
    FROM date_series
    WHERE dt < '2030-12-31'
)
INSERT INTO gold.dim_date (
    date_key,
    full_date,
    calendar_year,
    calendar_quarter,
    quarter_name,
    month_number,
    month_name,
    month_short,
    year_month,
    day_of_month,
    day_of_week,
    day_name,
    week_of_year,
    is_weekend,
    fiscal_year,
    fiscal_quarter
)
SELECT
    CAST(CONVERT(VARCHAR(8), dt, 112) AS INT)              AS date_key,
    dt                                                     AS full_date,
    YEAR(dt)                                               AS calendar_year,
    DATEPART(QUARTER, dt)                                  AS calendar_quarter,
    'Q' + CAST(DATEPART(QUARTER, dt) AS NVARCHAR(1))       AS quarter_name,
    MONTH(dt)                                              AS month_number,
    DATENAME(MONTH, dt)                                    AS month_name,
    LEFT(DATENAME(MONTH, dt), 3)                           AS month_short,
    CONVERT(CHAR(7), dt, 120)                              AS year_month,
    DAY(dt)                                                AS day_of_month,
    DATEPART(WEEKDAY, dt)                                  AS day_of_week,
    DATENAME(WEEKDAY, dt)                                  AS day_name,
    DATEPART(ISO_WEEK, dt)                                 AS week_of_year,
    CASE WHEN DATENAME(WEEKDAY, dt) IN ('Saturday', 'Sunday') THEN 1 ELSE 0 END AS is_weekend,
    CASE WHEN MONTH(dt) >= 4 THEN YEAR(dt) + 1 ELSE YEAR(dt) END                AS fiscal_year,
    CASE
        WHEN MONTH(dt) BETWEEN 4 AND 6  THEN 1
        WHEN MONTH(dt) BETWEEN 7 AND 9  THEN 2
        WHEN MONTH(dt) BETWEEN 10 AND 12 THEN 3
        ELSE 4
    END                                                    AS fiscal_quarter
FROM date_series
OPTION (MAXRECURSION 0);
GO

-- =============================================================================
-- 2. Create Dimension View: gold.dim_customers
-- =============================================================================
IF OBJECT_ID('gold.dim_customers', 'V') IS NOT NULL
    DROP VIEW gold.dim_customers;
GO

CREATE VIEW gold.dim_customers AS
SELECT
    ROW_NUMBER() OVER (ORDER BY ci.cst_id) AS customer_key,
    ci.cst_id                              AS customer_id,
    ci.cst_key                             AS customer_number,
    ci.cst_firstname                       AS first_name,
    ci.cst_lastname                        AS last_name,
    CONCAT(ci.cst_firstname, ' ', ci.cst_lastname) AS full_name,
    la.cntry                               AS country,
    ci.cst_marital_status                  AS marital_status,
    CASE
        WHEN ci.cst_gndr != 'n/a' THEN ci.cst_gndr
        ELSE COALESCE(ca.gen, 'n/a')
    END                                    AS gender,
    ca.bdate                               AS birthdate,
    ci.cst_create_date                     AS create_date
FROM silver.crm_cust_info ci
LEFT JOIN silver.erp_cust_az12 ca
    ON ci.cst_key = ca.cid
LEFT JOIN silver.erp_loc_a101 la
    ON ci.cst_key = la.cid;
GO

-- =============================================================================
-- 3. Create Dimension View: gold.dim_products (SCD Type 2 - Full History)
-- =============================================================================
IF OBJECT_ID('gold.dim_products', 'V') IS NOT NULL
    DROP VIEW gold.dim_products;
GO

CREATE VIEW gold.dim_products AS
SELECT
    ROW_NUMBER() OVER (ORDER BY pn.prd_key, pn.prd_start_dt, pn.prd_id) AS product_key,
    pn.prd_id                                    AS product_id,
    pn.prd_key                                   AS product_number,
    pn.prd_nm                                    AS product_name,
    pn.cat_id                                    AS category_id,
    pc.cat                                       AS category,
    pc.subcat                                    AS subcategory,
    pc.maintenance                               AS maintenance,
    pn.prd_cost                                  AS cost,
    pn.prd_line                                  AS product_line,
    pn.prd_start_dt                              AS effective_start_date,
    pn.prd_end_dt                                AS effective_end_date,
    CASE WHEN pn.prd_end_dt IS NULL THEN 1 ELSE 0 END AS is_current
FROM silver.crm_prd_info pn
LEFT JOIN silver.erp_px_cat_g1v2 pc
    ON pn.cat_id = pc.id;
GO

-- =============================================================================
-- 4. Convenience View: gold.dim_products_current (Active Products Only)
-- =============================================================================
IF OBJECT_ID('gold.dim_products_current', 'V') IS NOT NULL
    DROP VIEW gold.dim_products_current;
GO

CREATE VIEW gold.dim_products_current AS
SELECT
    product_key,
    product_id,
    product_number,
    product_name,
    category_id,
    category,
    subcategory,
    maintenance,
    cost,
    product_line,
    effective_start_date
FROM gold.dim_products
WHERE is_current = 1;
GO

-- =============================================================================
-- 5. Create Fact View: gold.fact_sales (Point-in-Time SCD2 Join + Margin KPIs)
-- =============================================================================
IF OBJECT_ID('gold.fact_sales', 'V') IS NOT NULL
    DROP VIEW gold.fact_sales;
GO

CREATE VIEW gold.fact_sales AS
SELECT
    sd.sls_ord_num                                            AS order_number,
    pr.product_key                                            AS product_key,
    cu.customer_key                                           AS customer_key,
    CAST(CONVERT(VARCHAR(8), sd.sls_order_dt, 112) AS INT)    AS order_date_key,
    CAST(CONVERT(VARCHAR(8), sd.sls_ship_dt, 112) AS INT)     AS shipping_date_key,
    CAST(CONVERT(VARCHAR(8), sd.sls_due_dt, 112) AS INT)      AS due_date_key,
    sd.sls_order_dt                                           AS order_date,
    sd.sls_ship_dt                                            AS shipping_date,
    sd.sls_due_dt                                             AS due_date,
    DATEDIFF(DAY, sd.sls_order_dt, sd.sls_ship_dt)            AS shipping_days,
    sd.sls_quantity                                           AS quantity,
    sd.sls_price                                              AS unit_price,
    pr.cost                                                   AS unit_cost,
    sd.sls_sales                                              AS sales_amount,
    sd.sls_quantity * pr.cost                                 AS total_cost,
    sd.sls_sales - (sd.sls_quantity * pr.cost)                AS gross_profit
FROM silver.crm_sales_details sd
LEFT JOIN gold.dim_customers cu
    ON sd.sls_cust_id = cu.customer_id
OUTER APPLY (
    -- Point-in-time SCD Type 2 lookup: match the product version active on order_date,
    -- falling back to the current version if order_date is missing or predates history.
    SELECT TOP 1
        p.product_key,
        p.cost
    FROM gold.dim_products p
    WHERE p.product_number = sd.sls_prd_key
    ORDER BY
        CASE
            WHEN sd.sls_order_dt >= p.effective_start_date
             AND (sd.sls_order_dt <= p.effective_end_date OR p.effective_end_date IS NULL)
                THEN 1
            WHEN p.is_current = 1
                THEN 2
            ELSE 3
        END,
        p.effective_start_date DESC
) pr;
GO
