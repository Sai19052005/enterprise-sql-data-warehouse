/*
===============================================================================
Stored Procedure: Load Silver Layer (Bronze -> Silver)
===============================================================================
Script Purpose:
    Transforms, cleanses, and standardizes data from the 'bronze' schema into
    the 'silver' schema, while logging every step's row count, duration (ms),
    and status into 'meta.etl_run_log'.

Usage Example:
    EXEC silver.load_silver;
===============================================================================
*/
CREATE OR ALTER PROCEDURE silver.load_silver AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @batch_id         UNIQUEIDENTIFIER = NEWID(),
        @batch_start_time DATETIME2        = SYSDATETIME(),
        @batch_end_time   DATETIME2,
        @start_time       DATETIME2,
        @end_time         DATETIME2,
        @rows_loaded      INT,
        @current_table    NVARCHAR(100)    = N'silver.load_silver';

    BEGIN TRY
        PRINT '================================================';
        PRINT 'Loading Silver Layer | Batch ID: ' + CAST(@batch_id AS NVARCHAR(36));
        PRINT '================================================';

        -- ------------------------------------------------
        -- 1. silver.crm_cust_info
        -- ------------------------------------------------
        SET @current_table = N'silver.crm_cust_info';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE silver.crm_cust_info;

        INSERT INTO silver.crm_cust_info (
            cst_id,
            cst_key,
            cst_firstname,
            cst_lastname,
            cst_marital_status,
            cst_gndr,
            cst_create_date
        )
        SELECT
            cst_id,
            cst_key,
            TRIM(cst_firstname) AS cst_firstname,
            TRIM(cst_lastname)  AS cst_lastname,
            CASE
                WHEN UPPER(TRIM(cst_marital_status)) = 'S' THEN 'Single'
                WHEN UPPER(TRIM(cst_marital_status)) = 'M' THEN 'Married'
                ELSE 'n/a'
            END AS cst_marital_status,
            CASE
                WHEN UPPER(TRIM(cst_gndr)) = 'F' THEN 'Female'
                WHEN UPPER(TRIM(cst_gndr)) = 'M' THEN 'Male'
                ELSE 'n/a'
            END AS cst_gndr,
            cst_create_date
        FROM (
            SELECT
                *,
                ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC) AS flag_last
            FROM bronze.crm_cust_info
            WHERE cst_id IS NOT NULL
        ) t
        WHERE flag_last = 1;

        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'silver', N'silver.load_silver', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        -- ------------------------------------------------
        -- 2. silver.crm_prd_info (preserves full SCD Type 2 history)
        -- ------------------------------------------------
        SET @current_table = N'silver.crm_prd_info';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE silver.crm_prd_info;

        INSERT INTO silver.crm_prd_info (
            prd_id,
            cat_id,
            prd_key,
            prd_nm,
            prd_cost,
            prd_line,
            prd_start_dt,
            prd_end_dt
        )
        SELECT
            prd_id,
            REPLACE(SUBSTRING(prd_key, 1, 5), '-', '_') AS cat_id,
            SUBSTRING(prd_key, 7, LEN(prd_key))         AS prd_key,
            prd_nm,
            ISNULL(prd_cost, 0)                         AS prd_cost,
            CASE
                WHEN UPPER(TRIM(prd_line)) = 'M' THEN 'Mountain'
                WHEN UPPER(TRIM(prd_line)) = 'R' THEN 'Road'
                WHEN UPPER(TRIM(prd_line)) = 'S' THEN 'Other Sales'
                WHEN UPPER(TRIM(prd_line)) = 'T' THEN 'Touring'
                ELSE 'n/a'
            END AS prd_line,
            CAST(prd_start_dt AS DATE) AS prd_start_dt,
            CAST(
                DATEADD(DAY, -1, LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt))
                AS DATE
            ) AS prd_end_dt
        FROM bronze.crm_prd_info;

        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'silver', N'silver.load_silver', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        -- ------------------------------------------------
        -- 3. silver.crm_sales_details
        -- ------------------------------------------------
        SET @current_table = N'silver.crm_sales_details';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE silver.crm_sales_details;

        INSERT INTO silver.crm_sales_details (
            sls_ord_num,
            sls_prd_key,
            sls_cust_id,
            sls_order_dt,
            sls_ship_dt,
            sls_due_dt,
            sls_sales,
            sls_quantity,
            sls_price
        )
        SELECT
            sls_ord_num,
            sls_prd_key,
            sls_cust_id,
            CASE
                WHEN sls_order_dt = 0 OR LEN(sls_order_dt) != 8 THEN NULL
                ELSE CAST(CAST(sls_order_dt AS VARCHAR(8)) AS DATE)
            END AS sls_order_dt,
            CASE
                WHEN sls_ship_dt = 0 OR LEN(sls_ship_dt) != 8 THEN NULL
                ELSE CAST(CAST(sls_ship_dt AS VARCHAR(8)) AS DATE)
            END AS sls_ship_dt,
            CASE
                WHEN sls_due_dt = 0 OR LEN(sls_due_dt) != 8 THEN NULL
                ELSE CAST(CAST(sls_due_dt AS VARCHAR(8)) AS DATE)
            END AS sls_due_dt,
            CASE
                WHEN sls_sales IS NULL OR sls_sales <= 0 OR sls_sales != sls_quantity * ABS(sls_price)
                    THEN sls_quantity * ABS(sls_price)
                ELSE sls_sales
            END AS sls_sales,
            sls_quantity,
            CASE
                WHEN sls_price IS NULL OR sls_price <= 0
                    THEN sls_sales / NULLIF(sls_quantity, 0)
                ELSE sls_price
            END AS sls_price
        FROM bronze.crm_sales_details;

        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'silver', N'silver.load_silver', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        -- ------------------------------------------------
        -- 4. silver.erp_cust_az12
        -- ------------------------------------------------
        SET @current_table = N'silver.erp_cust_az12';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE silver.erp_cust_az12;

        INSERT INTO silver.erp_cust_az12 (cid, bdate, gen)
        SELECT
            CASE
                WHEN cid LIKE 'NAS%' THEN SUBSTRING(cid, 4, LEN(cid))
                ELSE cid
            END AS cid,
            CASE
                WHEN bdate > GETDATE() THEN NULL
                ELSE bdate
            END AS bdate,
            CASE
                WHEN UPPER(TRIM(gen)) IN ('F', 'FEMALE') THEN 'Female'
                WHEN UPPER(TRIM(gen)) IN ('M', 'MALE') THEN 'Male'
                ELSE 'n/a'
            END AS gen
        FROM bronze.erp_cust_az12;

        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'silver', N'silver.load_silver', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        -- ------------------------------------------------
        -- 5. silver.erp_loc_a101
        -- ------------------------------------------------
        SET @current_table = N'silver.erp_loc_a101';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE silver.erp_loc_a101;

        INSERT INTO silver.erp_loc_a101 (cid, cntry)
        SELECT
            REPLACE(cid, '-', '') AS cid,
            CASE
                WHEN TRIM(cntry) = 'DE' THEN 'Germany'
                WHEN TRIM(cntry) IN ('US', 'USA') THEN 'United States'
                WHEN TRIM(cntry) = '' OR cntry IS NULL THEN 'n/a'
                ELSE TRIM(cntry)
            END AS cntry
        FROM bronze.erp_loc_a101;

        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'silver', N'silver.load_silver', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        -- ------------------------------------------------
        -- 6. silver.erp_px_cat_g1v2
        -- ------------------------------------------------
        SET @current_table = N'silver.erp_px_cat_g1v2';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE silver.erp_px_cat_g1v2;

        INSERT INTO silver.erp_px_cat_g1v2 (id, cat, subcat, maintenance)
        SELECT id, cat, subcat, maintenance
        FROM bronze.erp_px_cat_g1v2;

        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'silver', N'silver.load_silver', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        SET @batch_end_time = SYSDATETIME();
        PRINT 'Silver Layer Load Completed in ' + CAST(DATEDIFF(MILLISECOND, @batch_start_time, @batch_end_time) AS NVARCHAR(20)) + ' ms.';
    END TRY
    BEGIN CATCH
        DECLARE @err_msg NVARCHAR(MAX) = ERROR_MESSAGE();
        SET @end_time = SYSDATETIME();

        EXEC meta.log_etl_step
            @batch_id       = @batch_id,
            @layer          = N'silver',
            @procedure_name = N'silver.load_silver',
            @target_table   = @current_table,
            @rows_loaded    = 0,
            @start_time     = @start_time,
            @end_time       = @end_time,
            @status         = N'FAILED',
            @error_message  = @err_msg;

        PRINT 'ERROR OCCURRED DURING LOADING SILVER LAYER: ' + @err_msg;
        THROW;
    END CATCH
END;
GO
