-- =============================================
-- SUMMARY: Clean, transform and load Bronze_Data with logging
-- =============================================

-- 1. Create log table if it doesn't exist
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

DECLARE @StartTime DATETIME2 = SYSDATETIME();
DECLARE @Rows BIGINT = 0;
DECLARE @Status NVARCHAR(50) = 'SUCCESS';
DECLARE @Message NVARCHAR(MAX) = 'Bronze_Data load completed successfully.';

BEGIN TRY
    -- ======================
    -- Step 1: Clean Phone Numbers
    DROP TABLE IF EXISTS #RawData_st1;
    SELECT 
        [SiteID],
        [SiteName],
        [BusAddr1],
        [BusAddr2],
        [BusCity],
        [BusState],
        [BusZipCode],
        [FirstName],
        [MiddleName],
        [LastName],
        [Address1],
        [Address2],
        [City],
        [State],
        [ZipCode],
        TRANSLATE(HomePhone, '()- .+/', '       ') AS HomePhone,
        TRANSLATE(CellPhone, '()- .+/', '       ') AS CellPhone,
        [Email],
        [RFID],
        [VehDesc],
        [ARMPlan],
        [ARMStatus],
        [ARMJoined],
        [ARMLastBillDate],
        [ARMExpires],
        [CustomerID],
        [CardID],
        [PaymentToken],
        [TokenAuthorizerCode]   
    INTO #RawData_st1
    FROM RawData_CSV;

	--Checking the data
	SELECT * FROM #RawData_st1;

    -- ======================
    -- Step 2: Normalize RFID
    DROP TABLE IF EXISTS #RawData_st2;
    WITH CleanedData AS (
        SELECT *,
               TRIM('|' FROM RFID) AS CleanRFID
        FROM #RawData_st1
    ),
    SplitRFID AS (
        SELECT 
            c.[SiteID], c.[SiteName], c.[BusAddr1], c.[BusAddr2], c.[BusCity],
            c.[BusState], c.[BusZipCode], c.[FirstName], c.[MiddleName], c.[LastName],
            c.[Address1], c.[Address2], c.[City], c.[State], c.[ZipCode],
            c.[HomePhone], c.[CellPhone], c.[Email],
            TRIM(s.value) AS RFID,
            c.[VehDesc], c.[ARMPlan], c.[ARMStatus],
            c.[ARMJoined], c.[ARMLastBillDate], c.[ARMExpires],
            c.[CustomerID], c.[CardID], c.[PaymentToken], c.[TokenAuthorizerCode]
        FROM CleanedData c
        OUTER APPLY (
            SELECT value FROM STRING_SPLIT(c.CleanRFID, '|')
        ) AS s
    )
    SELECT * INTO #RawData_st2 FROM SplitRFID;

	--Checking the data
	SELECT * FROM #RawData_st2;

    -- ======================
    -- Step 3: Standardize Dates
    DROP TABLE IF EXISTS #RawData_st3;
    SELECT 
        [SiteID], [SiteName], [BusAddr1], [BusAddr2], [BusCity],
        [BusState], [BusZipCode], [FirstName], [MiddleName], [LastName],
        [Address1], [Address2], [City], [State], [ZipCode],
        [HomePhone], [CellPhone], [Email], [RFID], [VehDesc], [ARMPlan], [ARMStatus],
        CAST([ARMJoined] AS DATE) AS ARMJoined,
        CASE WHEN [ARMLastBillDate] = '' THEN NULL ELSE CAST([ARMLastBillDate] AS DATE) END AS ARMLastBillDate,
        CASE WHEN [ARMExpires] = '' THEN NULL ELSE CAST([ARMExpires] AS DATE) END AS ARMExpires,
        [CustomerID], [CardID], [PaymentToken], [TokenAuthorizerCode]
    INTO #RawData_st3
    FROM #RawData_st2;

    -- ======================
    -- Step 4: Subscription Status
    DROP TABLE IF EXISTS #RawData_st4;
    DECLARE @ReferenceDate DATE;
    SELECT @ReferenceDate = DATEADD(month, -1, MAX(ARMLastBillDate))
    FROM #RawData_st3
    WHERE ARMLastBillDate IS NOT NULL;

    SELECT *,
        CASE 
            WHEN (ARMExpires <= @ReferenceDate) 
              OR (ARMLastBillDate <= @ReferenceDate)
              OR (DATEDIFF(day, ARMJoined, @ReferenceDate) > 30 AND ARMLastBillDate IS NULL)
            THEN 'Inactive'
            ELSE 'Active'
        END AS SubscriptionStatus
    INTO #RawData_st4
    FROM #RawData_st3;

	--Checking the data
	SELECT * FROM #RawData_st3;

    -- ======================
    -- Step 5: Create Bronze_Data
    IF OBJECT_ID('dbo.Bronze_Data', 'U') IS NOT NULL
        DROP TABLE dbo.Bronze_Data;

    SELECT 
        [SiteID], [SiteName], [BusAddr1], [BusAddr2], [BusCity], [BusState], [BusZipCode],
        CASE 
            WHEN [FirstName] IS NULL AND [LastName] IS NULL THEN NULL
            ELSE CONCAT(
                UPPER(ISNULL([FirstName], '')),
                CASE WHEN [MiddleName] IS NOT NULL AND LEN(LTRIM(RTRIM([MiddleName]))) > 0 
                     THEN ' ' + UPPER([MiddleName]) ELSE '' END,
                CASE WHEN [LastName] IS NOT NULL AND LEN(LTRIM(RTRIM([LastName]))) > 0 
                     THEN ' ' + REPLACE(UPPER([LastName]), '-', ' ') ELSE '' END
            )
        END AS FullName,
        [Address1], [Address2], [City], [State], [ZipCode],
        [HomePhone], [CellPhone],
        LOWER([Email]) AS Email,
        CASE
            WHEN [RFID] IS NULL OR UPPER([RFID]) LIKE '%NO%' THEN NULL
            ELSE LEFT([RFID], 10)
        END AS RFID,
        [VehDesc],
        [ARMPlan],
        SubscriptionStatus AS ARMStatus,
        [ARMJoined], [ARMLastBillDate], [ARMExpires],
		
		-- Create a custom CustomerID
        ISNULL([CustomerID], LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', CONCAT(
            COALESCE([FirstName], '-1'), COALESCE([LastName], '-1'),
            COALESCE([CellPhone], '-1'), COALESCE([Email], '-1'))), 2))) AS CustomerID,
        [CardID], [PaymentToken], [TokenAuthorizerCode]
    INTO dbo.Bronze_Data
    FROM #RawData_st4;

	--Checking the data
	SELECT * FROM #RawData_st4;

    -- Count created records
    SELECT @Rows = COUNT(*) FROM dbo.Bronze_Data;

END TRY
BEGIN CATCH
    SET @Status = 'FAILED';
    SET @Message = ERROR_MESSAGE();
    SET @Rows = 0;
END CATCH;

-- Write to log
INSERT INTO dbo.ETL_Log (ProcessName, StartTime, EndTime, RowsAffected, Status, Message)
VALUES ('Transform_and_Load_Bronze_Data', @StartTime, SYSDATETIME(), @Rows, @Status, @Message);

-- Show log
SELECT * FROM dbo.ETL_Log ORDER BY LogID DESC;

