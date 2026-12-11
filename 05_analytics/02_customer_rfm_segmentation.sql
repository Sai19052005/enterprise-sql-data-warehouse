/*
===============================================================================
Analytics Layer: Customer RFM Segmentation
===============================================================================
Script Purpose:
    Builds 'analytics.vw_customer_rfm' to segment customers based on:
      - Recency   (R): Days since last order (relative to dataset max order date)
      - Frequency (F): Total distinct orders placed
      - Monetary  (M): Total lifetime revenue generated
    Scores each dimension from 1 (lowest) to 5 (highest) using NTILE(5) and
    assigns actionable marketing segments (Champions, Loyal, At Risk, etc.).
===============================================================================
*/

IF OBJECT_ID('analytics.vw_customer_rfm', 'V') IS NOT NULL
    DROP VIEW analytics.vw_customer_rfm;
GO

CREATE VIEW analytics.vw_customer_rfm AS
WITH reference_date AS (
    SELECT MAX(order_date) AS max_order_date
    FROM gold.fact_sales
),
customer_metrics AS (
    SELECT
        c.customer_key,
        c.customer_number,
        c.full_name,
        c.country,
        c.gender,
        MIN(f.order_date)                                      AS first_order_date,
        MAX(f.order_date)                                      AS last_order_date,
        DATEDIFF(DAY, MAX(f.order_date), r.max_order_date)     AS recency_days,
        COUNT(DISTINCT f.order_number)                         AS frequency_orders,
        SUM(f.sales_amount)                                    AS monetary_value,
        SUM(f.gross_profit)                                    AS lifetime_gross_profit
    FROM gold.fact_sales f
    INNER JOIN gold.dim_customers c
        ON f.customer_key = c.customer_key
    CROSS JOIN reference_date r
    WHERE f.order_date IS NOT NULL
    GROUP BY
        c.customer_key,
        c.customer_number,
        c.full_name,
        c.country,
        c.gender,
        r.max_order_date
),
rfm_scores AS (
    SELECT
        *,
        NTILE(5) OVER (ORDER BY recency_days DESC)    AS r_score, -- Lower days = higher score (5)
        NTILE(5) OVER (ORDER BY frequency_orders ASC) AS f_score, -- Higher orders = higher score (5)
        NTILE(5) OVER (ORDER BY monetary_value ASC)   AS m_score  -- Higher spend = higher score (5)
    FROM customer_metrics
)
SELECT
    customer_key,
    customer_number,
    full_name,
    country,
    gender,
    first_order_date,
    last_order_date,
    recency_days,
    frequency_orders,
    monetary_value,
    lifetime_gross_profit,
    r_score,
    f_score,
    m_score,
    CAST(r_score AS CHAR(1)) + CAST(f_score AS CHAR(1)) + CAST(m_score AS CHAR(1)) AS rfm_code,
    CASE
        WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN 'Champions'
        WHEN r_score >= 3 AND f_score >= 4                  THEN 'Loyal Customers'
        WHEN r_score >= 4 AND f_score IN (2, 3)             THEN 'Potential Loyalists'
        WHEN r_score >= 4 AND f_score = 1                   THEN 'New Customers'
        WHEN r_score <= 2 AND f_score >= 3 AND m_score >= 3 THEN 'At Risk'
        WHEN r_score <= 2 AND f_score <= 2 AND m_score >= 3 THEN 'Hibernating High-Value'
        WHEN r_score = 1  AND f_score <= 2                  THEN 'Lost'
        ELSE 'Needs Attention'
    END AS customer_segment
FROM rfm_scores;
GO
