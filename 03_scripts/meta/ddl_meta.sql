/*
===============================================================================
DDL Script: Create Metadata & ETL Audit Logging Objects
===============================================================================
Script Purpose:
    Creates the 'meta.etl_run_log' table and helper procedure 'meta.log_etl_step'
    to track every ETL execution across Bronze and Silver layers, including:
      - Batch ID (groups all table loads in a single procedure run)
      - Layer, procedure name, and target table
      - Row counts loaded and execution duration in milliseconds
      - Execution status (SUCCESS / FAILED) and error details
===============================================================================
*/

IF OBJECT_ID('meta.etl_run_log', 'U') IS NOT NULL
    DROP TABLE meta.etl_run_log;
GO

CREATE TABLE meta.etl_run_log (
    log_id          INT IDENTITY(1,1) PRIMARY KEY,
    batch_id        UNIQUEIDENTIFIER  NOT NULL,
    layer           NVARCHAR(20)      NOT NULL,
    procedure_name  NVARCHAR(100)     NOT NULL,
    target_table    NVARCHAR(100)     NOT NULL,
    rows_loaded     INT               NULL,
    start_time      DATETIME2         NOT NULL,
    end_time        DATETIME2         NOT NULL,
    duration_ms     INT               NOT NULL,
    status          NVARCHAR(20)      NOT NULL,
    error_message   NVARCHAR(MAX)     NULL,
    logged_at       DATETIME2         NOT NULL DEFAULT SYSDATETIME()
);
GO

CREATE OR ALTER PROCEDURE meta.log_etl_step
    @batch_id       UNIQUEIDENTIFIER,
    @layer          NVARCHAR(20),
    @procedure_name NVARCHAR(100),
    @target_table   NVARCHAR(100),
    @rows_loaded    INT = NULL,
    @start_time     DATETIME2,
    @end_time       DATETIME2,
    @status         NVARCHAR(20),
    @error_message  NVARCHAR(MAX) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO meta.etl_run_log (
        batch_id,
        layer,
        procedure_name,
        target_table,
        rows_loaded,
        start_time,
        end_time,
        duration_ms,
        status,
        error_message
    )
    VALUES (
        @batch_id,
        @layer,
        @procedure_name,
        @target_table,
        @rows_loaded,
        @start_time,
        @end_time,
        DATEDIFF(MILLISECOND, @start_time, @end_time),
        @status,
        @error_message
    );
END;
GO
