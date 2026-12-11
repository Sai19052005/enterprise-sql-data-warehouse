/*
===============================================================================
Operations: ETL Audit & Pipeline Monitoring Queries
===============================================================================
Script Purpose:
    Ready-to-run monitoring queries against 'meta.etl_run_log' for observing
    pipeline health, batch durations, row counts, and errors.
===============================================================================
*/

-- 1. Latest Batch Run Summary (by layer & batch)
SELECT TOP 20
    batch_id,
    layer,
    procedure_name,
    COUNT(*)                        AS tables_processed,
    SUM(ISNULL(rows_loaded, 0))     AS total_rows_loaded,
    SUM(duration_ms)                AS total_duration_ms,
    MIN(start_time)                 AS batch_start_time,
    MAX(end_time)                   AS batch_end_time,
    CASE
        WHEN SUM(CASE WHEN status = 'FAILED' THEN 1 ELSE 0 END) > 0 THEN 'FAILED'
        ELSE 'SUCCESS'
    END                             AS batch_status
FROM meta.etl_run_log
GROUP BY batch_id, layer, procedure_name
ORDER BY batch_start_time DESC;

-- 2. Detailed Table-Level Execution Log (most recent 30 steps)
SELECT TOP 30
    log_id,
    batch_id,
    layer,
    target_table,
    rows_loaded,
    duration_ms,
    status,
    error_message,
    logged_at
FROM meta.etl_run_log
ORDER BY log_id DESC;

-- 3. Any Failed ETL Runs
SELECT
    log_id,
    batch_id,
    layer,
    procedure_name,
    target_table,
    error_message,
    logged_at
FROM meta.etl_run_log
WHERE status = 'FAILED'
ORDER BY logged_at DESC;
