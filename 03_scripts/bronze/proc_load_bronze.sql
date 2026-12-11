/*
===============================================================================
Stored Procedure: Load Bronze Layer (Source -> Bronze)
===============================================================================
Script Purpose:
    Loads raw CSV data from CRM and ERP source systems into the 'bronze' schema.
    - Truncates each target table before loading.
    - Uses BULK INSERT for high-throughput ingestion.
    - Logs row counts, duration (ms), and status to 'meta.etl_run_log'.

Usage Example:
    EXEC bronze.load_bronze;

Note:
    The BULK INSERT paths point to 'C:\sql\dwh_project\01_datasets\'.
    Update these paths if your datasets are stored in another directory.
===============================================================================
*/
CREATE OR ALTER PROCEDURE bronze.load_bronze AS
BEGIN
    SET NOCOUNT ON;

    DECLARE
        @batch_id         UNIQUEIDENTIFIER = NEWID(),
        @batch_start_time DATETIME2        = SYSDATETIME(),
        @batch_end_time   DATETIME2,
        @start_time       DATETIME2,
        @end_time         DATETIME2,
        @rows_loaded      INT,
        @current_table    NVARCHAR(100)    = N'bronze.load_bronze';

    BEGIN TRY
        PRINT '================================================';
        PRINT 'Loading Bronze Layer | Batch ID: ' + CAST(@batch_id AS NVARCHAR(36));
        PRINT '================================================';

        -- ------------------------------------------------
        -- CRM Tables
        -- ------------------------------------------------
        SET @current_table = N'bronze.crm_cust_info';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE bronze.crm_cust_info;
        BULK INSERT bronze.crm_cust_info
        FROM 'C:\sql\dwh_project\01_datasets\source_crm\cust_info.csv'
        WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', TABLOCK);
        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'bronze', N'bronze.load_bronze', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        SET @current_table = N'bronze.crm_prd_info';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE bronze.crm_prd_info;
        BULK INSERT bronze.crm_prd_info
        FROM 'C:\sql\dwh_project\01_datasets\source_crm\prd_info.csv'
        WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', TABLOCK);
        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'bronze', N'bronze.load_bronze', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        SET @current_table = N'bronze.crm_sales_details';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE bronze.crm_sales_details;
        BULK INSERT bronze.crm_sales_details
        FROM 'C:\sql\dwh_project\01_datasets\source_crm\sales_details.csv'
        WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', TABLOCK);
        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'bronze', N'bronze.load_bronze', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        -- ------------------------------------------------
        -- ERP Tables
        -- ------------------------------------------------
        SET @current_table = N'bronze.erp_loc_a101';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE bronze.erp_loc_a101;
        BULK INSERT bronze.erp_loc_a101
        FROM 'C:\sql\dwh_project\01_datasets\source_erp\loc_a101.csv'
        WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', TABLOCK);
        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'bronze', N'bronze.load_bronze', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        SET @current_table = N'bronze.erp_cust_az12';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE bronze.erp_cust_az12;
        BULK INSERT bronze.erp_cust_az12
        FROM 'C:\sql\dwh_project\01_datasets\source_erp\cust_az12.csv'
        WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', TABLOCK);
        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'bronze', N'bronze.load_bronze', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        SET @current_table = N'bronze.erp_px_cat_g1v2';
        SET @start_time = SYSDATETIME();
        TRUNCATE TABLE bronze.erp_px_cat_g1v2;
        BULK INSERT bronze.erp_px_cat_g1v2
        FROM 'C:\sql\dwh_project\01_datasets\source_erp\px_cat_g1v2.csv'
        WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', TABLOCK);
        SET @rows_loaded = @@ROWCOUNT;
        SET @end_time = SYSDATETIME();
        EXEC meta.log_etl_step @batch_id, N'bronze', N'bronze.load_bronze', @current_table, @rows_loaded, @start_time, @end_time, N'SUCCESS';

        SET @batch_end_time = SYSDATETIME();
        PRINT 'Bronze Layer Load Completed in ' + CAST(DATEDIFF(MILLISECOND, @batch_start_time, @batch_end_time) AS NVARCHAR(20)) + ' ms.';
    END TRY
    BEGIN CATCH
        DECLARE @err_msg NVARCHAR(MAX) = ERROR_MESSAGE();
        SET @end_time = SYSDATETIME();

        EXEC meta.log_etl_step
            @batch_id       = @batch_id,
            @layer          = N'bronze',
            @procedure_name = N'bronze.load_bronze',
            @target_table   = @current_table,
            @rows_loaded    = 0,
            @start_time     = @start_time,
            @end_time       = @end_time,
            @status         = N'FAILED',
            @error_message  = @err_msg;

        PRINT 'ERROR OCCURRED DURING LOADING BRONZE LAYER: ' + @err_msg;
        THROW;
    END CATCH
END;
GO
