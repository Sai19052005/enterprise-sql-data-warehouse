/*
===============================================================================
Quality Checks: Gold Layer & Star Schema Integrity
===============================================================================
Script Purpose:
    Validates integrity, uniqueness, SCD Type 2 rules, and referential
    connectivity across the Gold Star Schema:
      - gold.dim_date
      - gold.dim_customers
      - gold.dim_products (SCD Type 2)
      - gold.fact_sales

Expected Result:
    Every validation query below should return 0 rows.
===============================================================================
*/

-- ====================================================================
-- 1. Checking 'gold.dim_date'
-- ====================================================================
-- Check for gaps or duplicate date_keys (Expectation: 0 rows)
SELECT
    date_key,
    COUNT(*) AS duplicate_count
FROM gold.dim_date
GROUP BY date_key
HAVING COUNT(*) > 1;

-- ====================================================================
-- 2. Checking 'gold.dim_customers'
-- ====================================================================
-- Check for uniqueness of customer_key (Expectation: 0 rows)
SELECT
    customer_key,
    COUNT(*) AS duplicate_count
FROM gold.dim_customers
GROUP BY customer_key
HAVING COUNT(*) > 1;

-- ====================================================================
-- 3. Checking 'gold.dim_products' (SCD Type 2)
-- ====================================================================
-- Check for uniqueness of product_key (Expectation: 0 rows)
SELECT
    product_key,
    COUNT(*) AS duplicate_count
FROM gold.dim_products
GROUP BY product_key
HAVING COUNT(*) > 1;

-- Check that each product_number has at most ONE current record (Expectation: 0 rows)
SELECT
    product_number,
    SUM(is_current) AS active_version_count
FROM gold.dim_products
GROUP BY product_number
HAVING SUM(is_current) > 1;

-- Check for invalid SCD Type 2 date ranges where end < start (Expectation: 0 rows)
SELECT *
FROM gold.dim_products
WHERE effective_end_date IS NOT NULL
  AND effective_end_date < effective_start_date;

-- ====================================================================
-- 4. Checking 'gold.fact_sales'
-- ====================================================================
-- Check referential integrity between fact_sales and all dimensions (Expectation: 0 rows)
SELECT
    f.order_number,
    f.customer_key,
    f.product_key,
    f.order_date_key
FROM gold.fact_sales f
LEFT JOIN gold.dim_customers c
    ON c.customer_key = f.customer_key
LEFT JOIN gold.dim_products p
    ON p.product_key = f.product_key
LEFT JOIN gold.dim_date d
    ON d.date_key = f.order_date_key
WHERE p.product_key IS NULL
   OR c.customer_key IS NULL
   OR (f.order_date_key IS NOT NULL AND d.date_key IS NULL);

-- Check profit calculation consistency (Expectation: 0 rows)
SELECT *
FROM gold.fact_sales
WHERE gross_profit != sales_amount - total_cost;
