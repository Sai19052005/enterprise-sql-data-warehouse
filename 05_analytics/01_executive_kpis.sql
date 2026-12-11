/*
===============================================================================
Analytics Layer: Executive Sales Trends & Product ABC Performance
===============================================================================
Script Purpose:
    Creates business-ready analytical views in the 'analytics' schema:
      1. analytics.vw_monthly_sales_trends
         - Monthly revenue, total cost, gross profit, gross margin %
         - Month-over-Month (MoM) & Year-over-Year (YoY) revenue growth %
         - Year-to-Date (YTD) running total revenue
      2. analytics.vw_product_abc_performance
         - Revenue, units sold, profit, and margin % per product
         - Pareto ABC tier classification (A = top 80%, B = next 15%, C = bottom 5%)
===============================================================================
*/

-- =============================================================================
-- 1. Monthly Sales Trends (MoM, YoY, YTD Running Total)
-- =============================================================================
IF OBJECT_ID('analytics.vw_monthly_sales_trends', 'V') IS NOT NULL
    DROP VIEW analytics.vw_monthly_sales_trends;
GO

CREATE VIEW analytics.vw_monthly_sales_trends AS
WITH monthly_base AS (
    SELECT
        d.calendar_year,
        d.month_number,
        d.month_name,
        d.year_month,
        COUNT(DISTINCT f.order_number) AS total_orders,
        COUNT(DISTINCT f.customer_key) AS active_customers,
        SUM(f.quantity)                AS total_units_sold,
        SUM(f.sales_amount)            AS total_revenue,
        SUM(f.total_cost)              AS total_cost,
        SUM(f.gross_profit)            AS total_gross_profit
    FROM gold.fact_sales f
    INNER JOIN gold.dim_date d
        ON f.order_date_key = d.date_key
    GROUP BY
        d.calendar_year,
        d.month_number,
        d.month_name,
        d.year_month
)
SELECT
    calendar_year,
    month_number,
    month_name,
    year_month,
    total_orders,
    active_customers,
    total_units_sold,
    total_revenue,
    total_cost,
    total_gross_profit,
    CAST(
        CASE WHEN total_revenue = 0 THEN 0
             ELSE (total_gross_profit * 100.0) / total_revenue
        END AS DECIMAL(6,2)
    ) AS gross_margin_pct,
    SUM(total_revenue) OVER (
        PARTITION BY calendar_year
        ORDER BY month_number
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS ytd_revenue,
    CAST(
        (total_revenue - LAG(total_revenue, 1) OVER (ORDER BY calendar_year, month_number)) * 100.0
        / NULLIF(LAG(total_revenue, 1) OVER (ORDER BY calendar_year, month_number), 0)
        AS DECIMAL(8,2)
    ) AS mom_growth_pct,
    CAST(
        (total_revenue - LAG(total_revenue, 12) OVER (ORDER BY calendar_year, month_number)) * 100.0
        / NULLIF(LAG(total_revenue, 12) OVER (ORDER BY calendar_year, month_number), 0)
        AS DECIMAL(8,2)
    ) AS yoy_growth_pct
FROM monthly_base;
GO

-- =============================================================================
-- 2. Product Performance & ABC Pareto Classification
-- =============================================================================
IF OBJECT_ID('analytics.vw_product_abc_performance', 'V') IS NOT NULL
    DROP VIEW analytics.vw_product_abc_performance;
GO

CREATE VIEW analytics.vw_product_abc_performance AS
WITH product_totals AS (
    SELECT
        p.product_number,
        MAX(p.product_name)            AS product_name,
        MAX(p.category)                AS category,
        MAX(p.subcategory)             AS subcategory,
        MAX(p.product_line)            AS product_line,
        COUNT(DISTINCT f.order_number) AS total_orders,
        SUM(f.quantity)                AS total_units_sold,
        SUM(f.sales_amount)            AS total_revenue,
        SUM(f.total_cost)              AS total_cost,
        SUM(f.gross_profit)            AS total_gross_profit
    FROM gold.fact_sales f
    INNER JOIN gold.dim_products p
        ON f.product_key = p.product_key
    GROUP BY p.product_number
),
pareto AS (
    SELECT
        *,
        SUM(total_revenue) OVER () AS grand_total_revenue,
        SUM(total_revenue) OVER (
            ORDER BY total_revenue DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_revenue
    FROM product_totals
)
SELECT
    product_number,
    product_name,
    category,
    subcategory,
    product_line,
    total_orders,
    total_units_sold,
    total_revenue,
    total_cost,
    total_gross_profit,
    CAST(
        CASE WHEN total_revenue = 0 THEN 0
             ELSE (total_gross_profit * 100.0) / total_revenue
        END AS DECIMAL(6,2)
    ) AS gross_margin_pct,
    CAST((total_revenue * 100.0) / NULLIF(grand_total_revenue, 0) AS DECIMAL(6,2))      AS revenue_share_pct,
    CAST((cumulative_revenue * 100.0) / NULLIF(grand_total_revenue, 0) AS DECIMAL(6,2)) AS cumulative_revenue_pct,
    CASE
        WHEN (cumulative_revenue * 100.0) / NULLIF(grand_total_revenue, 0) <= 80.0 THEN 'A - Top Performers'
        WHEN (cumulative_revenue * 100.0) / NULLIF(grand_total_revenue, 0) <= 95.0 THEN 'B - Mid Performers'
        ELSE 'C - Long Tail'
    END AS abc_tier
FROM pareto;
GO
