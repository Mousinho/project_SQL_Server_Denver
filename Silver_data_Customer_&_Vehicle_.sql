-- =============================================
-- SUMMARY: Create and populate Customer and Vehicle tables with logging
-- =============================================

-- 1. Create log table if it doesn't exist (reusing existing ETL_Log table)
DECLARE @StartTime DATETIME2 = SYSDATETIME();
DECLARE @Rows BIGINT = 0;
DECLARE @Status NVARCHAR(50) = 'SUCCESS';
DECLARE @Message NVARCHAR(MAX) = 'Customer and Vehicle tables created and populated successfully.';

BEGIN TRY

    /* =====================================================
       Drop tables in correct order to avoid FK constraint errors
       ===================================================== */
    -- First drop the child table (Vehicle) that references the parent (Customer)
    IF OBJECT_ID('dbo.Vehicle', 'U') IS NOT NULL
        DROP TABLE dbo.Vehicle;
    
    -- Then drop the parent table (Customer)
    IF OBJECT_ID('dbo.Customer', 'U') IS NOT NULL
        DROP TABLE dbo.Customer;

    /* =====================================================
       Create Customer table
       ===================================================== */

    CREATE TABLE dbo.Customer (
        CustomerID NVARCHAR(64) PRIMARY KEY,          -- Unique customer identifier (hash or given)
        FullName NVARCHAR(200),                       -- Customer's full name
        Address1 NVARCHAR(200),                       -- Main address
        Address2 NVARCHAR(200),                       -- Additional address line
        City NVARCHAR(100),                           -- City name
        State NVARCHAR(50),                           -- State abbreviation
        ZipCode NVARCHAR(20),                         -- Postal code
        HomePhone NVARCHAR(50),                       -- Landline number
        CellPhone NVARCHAR(50),                       -- Mobile number
        Email NVARCHAR(200),                          -- Email address (lowercased and cleaned)
        SiteID NVARCHAR(50),                          -- ID of the site where customer is registered
        SiteName NVARCHAR(200),                       -- Name of the site
        BusAddr1 NVARCHAR(200),                       -- Business address line 1
        BusAddr2 NVARCHAR(200),                       -- Business address line 2
        BusCity NVARCHAR(100),                        -- Business city
        BusState NVARCHAR(50),                        -- Business state
        BusZipCode NVARCHAR(20),                      -- Business postal code
        PaymentToken NVARCHAR(200),                   -- Payment token (if any)
        TokenAuthorizerCode NVARCHAR(200)             -- Authorizer code
    );

    /* =====================================================
       Create Vehicle table
       ===================================================== */

    CREATE TABLE dbo.Vehicle (
        VehicleID INT IDENTITY PRIMARY KEY,           -- Auto-increment vehicle ID
        CustomerID NVARCHAR(64) NOT NULL,             -- Foreign key reference to Customer
        RFID NVARCHAR(50),                            -- RFID tag 
        RFID_INFO NVARCHAR(50),                       -- Additional RFID info
        VehDesc NVARCHAR(200),                        -- Vehicle description
        ARMPlan NVARCHAR(50),                         -- Subscription plan
        ARMStatus NVARCHAR(50),                       -- Subscription status (Active/Inactive)
        ARMJoined DATE,                               -- Date joined
        ARMLastBillDate DATE,                         -- Last billing date
        ARMExpires DATE,                              -- Expiry date
        CardID NVARCHAR(50),                          -- Associated card ID
        FOREIGN KEY (CustomerID) REFERENCES dbo.Customer(CustomerID) -- Enforce referential integrity
    );

    /* =====================================================
       Insert into Customer table
       ===================================================== */
    INSERT INTO dbo.Customer (
        CustomerID, FullName, Address1, Address2, City, State, ZipCode,
        HomePhone, CellPhone, Email, SiteID, SiteName, BusAddr1, BusAddr2,
        BusCity, BusState, BusZipCode, PaymentToken, TokenAuthorizerCode
    )
    SELECT DISTINCT  -- DISTINCT ensures no duplicate customers
        CustomerID, FullName, Address1, Address2, City, State, ZipCode,
        HomePhone, CellPhone, Email, SiteID, SiteName, BusAddr1, BusAddr2,
        BusCity, BusState, BusZipCode, PaymentToken, TokenAuthorizerCode
    FROM dbo.Bronze_Data;

    -- Get customer count
    SELECT @Rows = COUNT(*) FROM dbo.Customer;
    SET @Message = CONCAT('Customer table loaded with ', @Rows, ' records.');

    /* =====================================================
       Insert into Vehicle table
       ===================================================== */
    INSERT INTO dbo.Vehicle (
        CustomerID, RFID, RFID_INFO, VehDesc, ARMPlan, ARMStatus,
        ARMJoined, ARMLastBillDate, ARMExpires, CardID
    )
    SELECT
        CustomerID, RFID, 
        CASE WHEN RFID IS NULL THEN NULL ELSE 'RFID-' + RIGHT(RFID, 4) END AS RFID_INFO,
        VehDesc, ARMPlan, ARMStatus,
        ARMJoined, ARMLastBillDate, ARMExpires, CardID
    FROM dbo.Bronze_Data
   -- WHERE RFID IS NOT NULL;  -- Only insert records with vehicle info

    -- Get vehicle count
    SELECT @Rows = COUNT(*) FROM dbo.Vehicle;
    SET @Message = CONCAT(@Message, ' Vehicle table loaded with ', @Rows, ' records.');


END TRY
BEGIN CATCH
    SET @Status = 'FAILED';
    SET @Message = ERROR_MESSAGE();
    SET @Rows = 0;
END CATCH;



-- Write to log
INSERT INTO dbo.ETL_Log (ProcessName, StartTime, EndTime, RowsAffected, Status, Message)
VALUES ('Create_and_Load_Customer_Vehicle', @StartTime, SYSDATETIME(), @Rows, @Status, @Message);

-- Show latest log entries
SELECT * FROM dbo.ETL_Log 
WHERE ProcessName = 'Create_and_Load_Customer_Vehicle'
ORDER BY LogID DESC;

-- Quick check of loaded data
--SELECT * FROM dbo.Customer;
--SELECT * FROM dbo.Vehicle;