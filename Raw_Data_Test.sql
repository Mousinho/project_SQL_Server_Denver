-- =============================================
-- SUMMARY: Script to create DB, staging table, and import CSV with logging
-- =============================================

-- 1. Create database (only if it does not exist)
IF DB_ID('TEST_ST') IS NULL
    CREATE DATABASE TEST_ST;
GO

-- 2. Switch to the database
USE TEST_ST;
GO

-- 3. Create staging table (drop if exists to reload fresh data)
IF OBJECT_ID('dbo.RawData_CSV', 'U') IS NOT NULL
    DROP TABLE dbo.RawData_CSV;

CREATE TABLE dbo.RawData_CSV (
    SiteID VARCHAR(100),            
    SiteName VARCHAR(100),          
    BusAddr1 VARCHAR(100),          
    BusAddr2 VARCHAR(100),          
    BusCity VARCHAR(100),           
    BusState VARCHAR(100),          
    BusZipCode VARCHAR(100),        
    FirstName VARCHAR(100),       
    MiddleName VARCHAR(100),      
    LastName VARCHAR(100),          
    Address1 VARCHAR(100),         
    Address2 VARCHAR(100),      
    City VARCHAR(100),          
    State VARCHAR(100),            
    ZipCode VARCHAR(100),          
    HomePhone VARCHAR(100),        
    CellPhone VARCHAR(100),     
    Email VARCHAR(150),            
    RFID VARCHAR(500),              
    VehDesc VARCHAR(100),        
    ARMPlan VARCHAR(100),           
    ARMStatus VARCHAR(100),        
    ARMJoined VARCHAR(50),          
    ARMLastBillDate VARCHAR(50),   
    ARMExpires VARCHAR(50),        
    CustomerID VARCHAR(100),       
    CardID VARCHAR(100),          
    PaymentToken VARCHAR(100),     
    TokenAuthorizerCode VARCHAR(100) 
);

-- 4. Create log table if it does not exist
IF OBJECT_ID('dbo.ETL_Log', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ETL_Log (
        LogID INT IDENTITY PRIMARY KEY,
        ProcessName NVARCHAR(100),
        StartTime DATETIME2,
        EndTime DATETIME2,
        RowsAffected BIGINT,
        Status NVARCHAR(50),
        Message NVARCHAR(MAX)
    );
END;

-- 5. Variables for logging
DECLARE @StartTime DATETIME2 = SYSDATETIME();
DECLARE @Rows BIGINT;
DECLARE @Status NVARCHAR(50) = 'SUCCESS';
DECLARE @Message NVARCHAR(MAX) = 'BULK INSERT completed successfully.';

BEGIN TRY
    -- 6. Import data from CSV
    BULK INSERT dbo.RawData_CSV
    FROM 'C:\Test\test.csv'
    WITH (
        FIRSTROW = 2,
        FIELDTERMINATOR = ';',
        ROWTERMINATOR = '0x0a',
        TABLOCK,
        CODEPAGE = '65001',
        ERRORFILE = 'C:\Test\errors.log'
    );

    -- 7. Count inserted rows
    SELECT @Rows = COUNT(*) FROM dbo.RawData_CSV;
END TRY
BEGIN CATCH
    SET @Status = 'FAILED';
    SET @Message = ERROR_MESSAGE();
    SET @Rows = 0;
END CATCH;

-- 8. Insert log entry
INSERT INTO dbo.ETL_Log (ProcessName, StartTime, EndTime, RowsAffected, Status, Message)
VALUES ('Import_RawData_CSV', @StartTime, SYSDATETIME(), @Rows, @Status, @Message);

-- 9. Show log
SELECT * FROM dbo.ETL_Log ORDER BY LogID DESC;
