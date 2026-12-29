DROP DATABASE IF EXISTS credit_risk_management;
CREATE DATABASE credit_risk_management 
CHARACTER SET utf8mb4;
USE credit_risk_management;

USE credit_risk_management;
DROP TABLE IF EXISTS credit_risk_clean;
DROP TABLE IF EXISTS credit_risk_raw;
DROP TABLE IF EXISTS credit_risk_raw_fixed;

CREATE TABLE credit_risk_raw (
    Loan_ID TEXT, Customer_ID TEXT, Application_Date TEXT, Loan_Amount_GBP TEXT, Annual_Income_GBP TEXT,
    Employment_Status TEXT, Employment_Years TEXT, Credit_Score TEXT, Debt_to_Income_Ratio TEXT,
    Loan_Term_Months TEXT, Interest_Rate_Pct TEXT, Loan_Purpose TEXT, Home_Ownership TEXT, Region TEXT,
    Age TEXT, Existing_Debt_GBP TEXT, Monthly_Repayment_GBP TEXT, Missed_Payments_12M TEXT,
    Days_Past_Due TEXT, Outstanding_Balance_GBP TEXT, Loan_Status TEXT, Default_Flag TEXT,
    Default_Date TEXT, Recovery_Amount_GBP TEXT, Application_Channel TEXT, Risk_Grade TEXT
) CHARACTER SET utf8mb4;


SET SQL_SAFE_UPDATES = 0;

-- Loan amount: strip £, Â, commas; blank -> NULL; sentinel values -> NULL
UPDATE credit_risk_staging_v2
SET Loan_Amount_GBP = NULLIF(REPLACE(REPLACE(REPLACE(TRIM(Loan_Amount_GBP),'Â',''),'£',''),',',''), '');

UPDATE credit_risk_staging_v2
SET Loan_Amount_GBP = NULL
WHERE Loan_Amount_GBP IN ('-2000','0','999999');

-- Annual income
UPDATE credit_risk_staging_v2
SET Annual_Income_GBP = NULLIF(REPLACE(REPLACE(REPLACE(TRIM(Annual_Income_GBP),'Â',''),'£',''),',',''), '');

-- Employment status
UPDATE credit_risk_staging_v2
SET Employment_Status = CASE
    WHEN TRIM(Employment_Status) = '' THEN NULL
    WHEN LOWER(TRIM(Employment_Status)) = 'employed' THEN 'Employed'
    WHEN LOWER(TRIM(Employment_Status)) IN ('part time','part-time') THEN 'Part-Time'
    WHEN LOWER(TRIM(Employment_Status)) IN ('self employed','self-employed') THEN 'Self-Employed'
    ELSE TRIM(Employment_Status) END;

-- Credit score (only cast values that are numeric)
UPDATE credit_risk_staging_v2
SET Credit_Score = NULL
WHERE TRIM(Credit_Score) = ''
   OR TRIM(Credit_Score) NOT REGEXP '^[0-9]+$'
   OR CAST(Credit_Score AS SIGNED) NOT BETWEEN 300 AND 850;

-- Loan purpose / region / risk grade
UPDATE credit_risk_staging_v2
SET Loan_Purpose = NULLIF(CONCAT(UPPER(LEFT(TRIM(Loan_Purpose),1)), LOWER(SUBSTRING(TRIM(Loan_Purpose),2))), ''),
    Region       = NULLIF(CONCAT(UPPER(LEFT(TRIM(Region),1)),       LOWER(SUBSTRING(TRIM(Region),2))), ''),
    Risk_Grade   = NULLIF(UPPER(TRIM(Risk_Grade)), '');

-- Loan status and default flag
UPDATE credit_risk_staging_v2
SET Loan_Status = CASE
    WHEN LOWER(TRIM(Loan_Status)) IN ('active','act') THEN 'Active'
    WHEN LOWER(TRIM(Loan_Status)) = 'late' THEN 'Late'
    WHEN LOWER(TRIM(Loan_Status)) IN ('closed','close') THEN 'Closed'
    WHEN LOWER(TRIM(Loan_Status)) IN ('defaulted','default') THEN 'Defaulted'
    ELSE NULLIF(TRIM(Loan_Status),'') END,
Default_Flag = CASE
    WHEN LOWER(TRIM(Default_Flag)) IN ('yes','y','1') THEN 'Yes'
    WHEN LOWER(TRIM(Default_Flag)) IN ('no','n','0') THEN 'No'
    ELSE NULL END;

-- DTI (valid range 0–1)
UPDATE credit_risk_staging_v2
SET Debt_to_Income_Ratio = NULL
WHERE TRIM(Debt_to_Income_Ratio) = ''
   OR TRIM(Debt_to_Income_Ratio) NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'
   OR CAST(Debt_to_Income_Ratio AS DECIMAL(10,4)) > 1;

SET SQL_SAFE_UPDATES = 1;

 DESCRIBE credit_risk_raw;
 
 SELECT COUNT(*) 
 FROM credit_risk_raw;
 
SELECT Loan_ID,
 Customer_ID,
 Application_Date,
 Loan_Amount_GBP, 
 Loan_Status
FROM credit_risk_raw
LIMIT 5;

-- Check repeated Loan IDs
SELECT Loan_ID, COUNT(*) AS Total
FROM credit_risk_raw
GROUP BY Loan_ID
HAVING COUNT(*) > 1;

SELECT *
FROM credit_risk_raw
WHERE Loan_ID IN (
    SELECT Loan_ID
    FROM (
        SELECT Loan_ID
        FROM credit_risk_raw
        GROUP BY Loan_ID
        HAVING COUNT(*) > 1
    ) AS duplicates
)
ORDER BY Loan_ID;

-- Clean the application date
SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_raw
SET Application_Date =
    DATE_FORMAT(
        STR_TO_DATE(Application_Date, '%d/%m/%Y'),
        '%Y-%m-%d'
    )
WHERE Application_Date IS NOT NULL
  AND Application_Date REGEXP
      '^[0-9]{2}/[0-9]{2}/[0-9]{4}$'
  AND STR_TO_DATE(
      Application_Date, '%d/%m/%Y'
  ) IS NOT NULL;
  
  -- Investigate invalid loan amounts
SELECT Loan_ID, Loan_Amount_GBP
FROM credit_risk_raw
WHERE Loan_Amount_GBP IS NULL
   OR TRIM(Loan_Amount_GBP) = ''
   OR TRIM(Loan_Amount_GBP) NOT REGEXP
      '^[0-9]+(\\.[0-9]+)?$'
   OR CAST(Loan_Amount_GBP AS DECIMAL(15,2)) = 0
   OR CAST(Loan_Amount_GBP AS DECIMAL(15,2)) = 999999;
 
 -- Remove the currency symbols and commas
 SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_raw
SET Loan_Amount_GBP =
    REPLACE(
        REPLACE(
            REPLACE(Loan_Amount_GBP, 'Â', ''),
            '£', ''
        ),
        ',', ''
    )
WHERE Loan_Amount_GBP LIKE '%£%'
   OR Loan_Amount_GBP LIKE '%Â%'
   OR Loan_Amount_GBP LIKE '%,%';
  -- Check result  
   
SELECT Loan_ID, Loan_Amount_GBP
FROM credit_risk_raw
WHERE Loan_ID IN (
    'LN100008',
    'LN100044',
    'LN100201',
    'LN100386',
    'LN101981'
);

SET SQL_SAFE_UPDATES = 1;

-- Check the 16 records
SELECT
    Loan_ID,
    Customer_ID,
    Loan_Amount_GBP,
    Loan_Status,
    Outstanding_Balance_GBP
FROM credit_risk_raw
WHERE Loan_Amount_GBP IN ('999999', '0', '-2000')
ORDER BY Loan_Amount_GBP;

-- Replace invalid loan amounts with NULL
SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_raw
SET Loan_Amount_GBP = NULL
WHERE Loan_Amount_GBP IN ('-2000', '0', '999999');

SET SQL_SAFE_UPDATES = 1;

-- verify the cleaning
SELECT
    COUNT(*) AS Total_Rows,
    SUM(Loan_Amount_GBP IS NULL) AS Missing_Loan_Amounts
FROM credit_risk_raw;

-- Investigate Annual Income
SELECT
    Customer_ID,
    Annual_Income_GBP
FROM credit_risk_raw
WHERE Annual_Income_GBP IS NULL
   OR TRIM(Annual_Income_GBP) = ''
   OR TRIM(Annual_Income_GBP) NOT REGEXP
      '^[0-9]+(\\.[0-9]+)?$'
   OR CAST(Annual_Income_GBP AS DECIMAL(15,2)) <= 0;
   
   -- Remove commas from Annual Income
   
   SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_raw
SET Annual_Income_GBP =
    REPLACE(Annual_Income_GBP, ',', '')
WHERE Annual_Income_GBP LIKE '%,%';

-- Replace blank income values with NULL
UPDATE credit_risk_raw
SET Annual_Income_GBP = NULL
WHERE TRIM(Annual_Income_GBP) = '';

SET SQL_SAFE_UPDATES = 1;
   
-- Verify the cleaning
SELECT
    COUNT(*) AS Total_Records,
    SUM(Annual_Income_GBP IS NULL) AS Missing_Income,
    SUM(Annual_Income_GBP LIKE '%,%') AS Values_With_Commas
FROM credit_risk_raw;

-- Check the income range
SELECT
    MIN(CAST(Annual_Income_GBP AS DECIMAL(15,2))) AS Minimum_Income,
    MAX(CAST(Annual_Income_GBP AS DECIMAL(15,2))) AS Maximum_Income,
    ROUND(AVG(CAST(Annual_Income_GBP AS DECIMAL(15,2))), 2) AS Average_Income
FROM credit_risk_raw;

-- Investigate Employment Status
SELECT
    Employment_Status,
    COUNT(*) AS Total_Records
FROM credit_risk_raw
GROUP BY Employment_Status
ORDER BY Employment_Status;

-- Clean Employment Status 
SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_raw
SET Employment_Status =
    CASE
        WHEN TRIM(Employment_Status) = ''
            THEN NULL
        WHEN LOWER(TRIM(Employment_Status)) = 'employed'
            THEN 'Employed'
        WHEN LOWER(TRIM(Employment_Status)) IN
             ('part time', 'part-time')
            THEN 'Part-Time'
        WHEN LOWER(TRIM(Employment_Status)) IN
             ('self employed', 'self-employed')
            THEN 'Self-Employed'
        ELSE TRIM(Employment_Status)
    END;

SET SQL_SAFE_UPDATES = 1;

-- verify the cleaning
SELECT
    Employment_Status,
    COUNT(*) AS Total_Records
FROM credit_risk_raw
GROUP BY Employment_Status
ORDER BY Employment_Status;

-- Check the minimum and maximum employment years

SELECT
    MIN(CAST(Employment_Years AS SIGNED)) AS Minimum_Years,
    MAX(CAST(Employment_Years AS SIGNED)) AS Maximum_Years,
    SUM(
        Employment_Years IS NULL
        OR TRIM(Employment_Years) = ''
    ) AS Missing_Values
FROM credit_risk_raw;

SELECT
    Customer_ID,
    Age,
    Employment_Status,
    Employment_Years
FROM credit_risk_raw
WHERE CAST(Employment_Years AS SIGNED) < 0
   OR CAST(Employment_Years AS SIGNED) > 50
   OR CAST(Employment_Years AS SIGNED) >
      CAST(Age AS SIGNED) - 16;
      
      -- Investigate the Age column
      SELECT
    MIN(CAST(Age AS SIGNED)) AS Minimum_Age,
    MAX(CAST(Age AS SIGNED)) AS Maximum_Age,
    SUM(Age IS NULL OR TRIM(Age) = '') AS Missing_Age
FROM credit_risk_raw;

SELECT
    Customer_ID,
    Age,
    Employment_Status,
    Employment_Years
FROM credit_risk_raw
WHERE CAST(Age AS SIGNED) < 18
   OR CAST(Age AS SIGNED) > 100
ORDER BY CAST(Age AS SIGNED);

-- Investigate Employment_Years
SELECT
    Customer_ID,
    Age,
    Employment_Status,
    Employment_Years
FROM credit_risk_raw
WHERE TRIM(Employment_Years) NOT REGEXP '^[0-9]+$'
   OR CAST(Employment_Years AS SIGNED) < 0
   OR CAST(Employment_Years AS SIGNED) > CAST(Age AS SIGNED) - 16
ORDER BY CAST(Employment_Years AS SIGNED);

-- Investigate Employment_Years Across the Entire Dataset
SELECT
    MIN(CAST(Employment_Years AS SIGNED)) AS Min_Employment_Years,
    MAX(CAST(Employment_Years AS SIGNED)) AS Max_Employment_Years,
    COUNT(*) AS Total_Records
FROM credit_risk_raw
WHERE TRIM(Employment_Years) REGEXP '^[0-9]+$';

-- Investigate and Clean Credit Scores
-- Check invalid or out-of-range credit scores
SELECT Customer_ID, 
       Credit_Score
FROM credit_risk_raw
WHERE Credit_Score IS NULL
   OR TRIM(Credit_Score) = ''
   OR CAST(Credit_Score AS SIGNED) < 300
   OR CAST(Credit_Score AS SIGNED) > 850;

-- Replace invalid or blank credit scores with NULL
SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_raw
SET Credit_Score = NULL
WHERE TRIM(Credit_Score) = ''
   OR CAST(Credit_Score AS SIGNED) < 300
   OR CAST(Credit_Score AS SIGNED) > 850;

SET SQL_SAFE_UPDATES = 1;

-- Clean Categorical Text (Loan Purpose & Region)
SET SQL_SAFE_UPDATES = 0;

-- Clean Loan Purpose
UPDATE credit_risk_raw
SET Loan_Purpose = 
    CASE 
        WHEN TRIM(Loan_Purpose) = '' OR Loan_Purpose IS NULL THEN NULL
        ELSE CONCAT(UPPER(SUBSTRING(TRIM(Loan_Purpose), 1, 1)), LOWER(SUBSTRING(TRIM(Loan_Purpose), 2)))
    END;

-- Clean Region
UPDATE credit_risk_raw
SET Region = 
    CASE 
        WHEN TRIM(Region) = '' OR Region IS NULL THEN NULL
        ELSE CONCAT(UPPER(SUBSTRING(TRIM(Region), 1, 1)), LOWER(SUBSTRING(TRIM(Region), 2)))
    END;

SET SQL_SAFE_UPDATES = 1;

-- Standardize Loan Status and Default Flag
SET SQL_SAFE_UPDATES = 0;

-- Standardize Loan Status
UPDATE credit_risk_raw
SET Loan_Status =
    CASE
        WHEN LOWER(TRIM(Loan_Status)) IN ('active', 'act') THEN 'Active'
        WHEN LOWER(TRIM(Loan_Status)) IN ('late') THEN 'Late'
        WHEN LOWER(TRIM(Loan_Status)) IN ('closed', 'close') THEN 'Closed'
        WHEN LOWER(TRIM(Loan_Status)) IN ('defaulted', 'default') THEN 'Defaulted'
        ELSE TRIM(Loan_Status)
    END;

-- Standardize Default Flag to 'Yes' / 'No'
UPDATE credit_risk_raw
SET Default_Flag =
    CASE
        WHEN LOWER(TRIM(Default_Flag)) IN ('yes', 'y', '1') THEN 'Yes'
        WHEN LOWER(TRIM(Default_Flag)) IN ('no', 'n', '0') THEN 'No'
        ELSE NULL
    END;

SET SQL_SAFE_UPDATES = 1;

-- Investigate and Clean Debt-to-Income (DTI) Ratio
-- Check invalid DTI values
SELECT Customer_ID, Debt_to_Income_Ratio
FROM credit_risk_raw
WHERE Debt_to_Income_Ratio IS NULL
   OR CAST(Debt_to_Income_Ratio AS DECIMAL(5,4)) < 0
   OR CAST(Debt_to_Income_Ratio AS DECIMAL(5,4)) > 1.0;

-- Replace invalid DTI values with NULL
SET SQL_SAFE_UPDATES = 0;

SET SQL_SAFE_UPDATES = 0;

-- 1. Replace empty strings or blank spaces with NULL first
UPDATE credit_risk_raw
SET Debt_to_Income_Ratio = NULL
WHERE Debt_to_Income_Ratio IS NULL
   OR TRIM(Debt_to_Income_Ratio) = '';

-- 2. Clean out any commas or percentage signs if present
UPDATE credit_risk_raw
SET Debt_to_Income_Ratio = REPLACE(REPLACE(Debt_to_Income_Ratio, ',', ''), '%', '')
WHERE Debt_to_Income_Ratio LIKE '%,%' 
   OR Debt_to_Income_Ratio LIKE '%-%';

-- 3. Now safely update out-of-range values to NULL
UPDATE credit_risk_raw 
SET Debt_to_Income_Ratio = NULL 
WHERE Debt_to_Income_Ratio IS NOT NULL
  AND (
        CAST(Debt_to_Income_Ratio AS DECIMAL(5,4)) < 0 
     OR CAST(Debt_to_Income_Ratio AS DECIMAL(5,4)) > 1.0
      );

SET SQL_SAFE_UPDATES = 1;

-- Inspect and Validate Recovery Amount and Risk Grade
-- Check recovery amounts for loans that never defaulted
SELECT Loan_ID, Loan_Status, Default_Flag, Recovery_Amount_GBP
FROM credit_risk_raw
WHERE Default_Flag = 'No' AND Recovery_Amount_GBP > 0;

-- Standardize Risk Grade casing and whitespace
SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_raw
SET Risk_Grade = UPPER(TRIM(Risk_Grade))
WHERE Risk_Grade IS NOT NULL;

SET SQL_SAFE_UPDATES = 1;

-- Final Sanity Check Query
SELECT 
    COUNT(*) AS Total_Rows,
    SUM(CASE WHEN Loan_Amount_GBP IS NULL THEN 1 ELSE 0 END) AS Missing_Loan_Amounts,
    SUM(CASE WHEN Annual_Income_GBP IS NULL THEN 1 ELSE 0 END) AS Missing_Incomes,
    SUM(CASE WHEN Credit_Score IS NULL THEN 1 ELSE 0 END) AS Missing_Credit_Scores,
    SUM(CASE WHEN Default_Flag = 'Yes' THEN 1 ELSE 0 END) AS Total_Defaults
FROM credit_risk_raw;

USE credit_risk_management;

-- Create the clean table from your raw data
CREATE TABLE credit_risk_clean AS
SELECT * 
FROM credit_risk_raw
WHERE Loan_ID IS NOT NULL;

-- Verify it works
SELECT * 
FROM credit_risk_clean ;


USE credit_risk_management;

SHOW TABLES;

SELECT
    'Raw' AS Table_Name,
    COUNT(*) AS Total_Records
FROM credit_risk_raw

UNION ALL

SELECT
    'Clean' AS Table_Name,
    COUNT(*) AS Total_Records
FROM credit_risk_clean;

-- Investigate duplicate Loan IDs

SELECT
    COUNT(*) AS Total_Records,
    COUNT(DISTINCT Loan_ID) AS Unique_Loan_IDs,
    COUNT(*) - COUNT(DISTINCT Loan_ID)
        AS Duplicate_Occurrences,
    SUM(
        Loan_ID IS NULL
        OR TRIM(Loan_ID) = ''
    ) AS Missing_Loan_IDs
FROM credit_risk_raw;

-- Identify the repeated Loan IDs

SELECT
    Loan_ID,
    COUNT(*) AS Number_of_Records
FROM credit_risk_raw
GROUP BY Loan_ID
HAVING COUNT(*) > 1
ORDER BY Number_of_Records DESC, Loan_ID;

-- Compare the repeated Loan IDs

SELECT
    Loan_ID,
    Customer_ID,
    Application_Date,
    Loan_Amount_GBP,
    Loan_Status,
    Default_Flag,
    Outstanding_Balance_GBP
FROM credit_risk_raw
WHERE Loan_ID IN (
    SELECT Loan_ID
    FROM (
        SELECT Loan_ID
        FROM credit_risk_raw
        GROUP BY Loan_ID
        HAVING COUNT(*) > 1
    ) AS Duplicate_Loans
)
ORDER BY Loan_ID, Customer_ID;

-- Create the staging table
USE credit_risk_management;

CREATE TABLE credit_risk_staging
LIKE credit_risk_raw;

INSERT INTO credit_risk_staging
SELECT *
FROM credit_risk_raw;

SELECT
    'Raw' AS Table_Name,
    COUNT(*) AS Total_Records
FROM credit_risk_raw

UNION ALL

SELECT
    'Staging' AS Table_Name,
    COUNT(*) AS Total_Records
FROM credit_risk_staging;

-- Check the staging table before cleaning

SELECT
    Loan_ID,
    Customer_ID,
    Loan_Amount_GBP,
    CASE
        WHEN Loan_ID IN (
            SELECT Loan_ID
            FROM credit_risk_staging
            GROUP BY Loan_ID
            HAVING COUNT(*) > 1
        )
        THEN 'Duplicate Loan ID'
        ELSE 'Unique Loan ID'
    END AS Loan_ID_Quality
FROM credit_risk_staging
ORDER BY Loan_ID
LIMIT 20;

SELECT
    COUNT(*) AS Total_Records,
    COUNT(DISTINCT Loan_ID) AS Unique_Loan_IDs,
    COUNT(*) - COUNT(DISTINCT Loan_ID)
        AS Duplicate_Occurrences
FROM credit_risk_staging;

-- Create a permanent Loan ID quality flag

ALTER TABLE credit_risk_staging
ADD COLUMN Loan_ID_Quality VARCHAR(30);

-- Populate the column

SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_staging AS s
JOIN (
    SELECT
        Loan_ID,
        COUNT(*) AS Loan_Count
    FROM credit_risk_staging
    GROUP BY Loan_ID
) AS d
ON s.Loan_ID = d.Loan_ID
SET s.Loan_ID_Quality =
    CASE
        WHEN d.Loan_Count > 1
            THEN 'Duplicate Loan ID'
        ELSE 'Unique Loan ID'
    END;

SET SQL_SAFE_UPDATES = 1;

-- Validate your results

SELECT
    Loan_ID_Quality,
    COUNT(*) AS Total_Records
FROM credit_risk_staging
GROUP BY Loan_ID_Quality;

-- Check whether your raw data is still original

SELECT
    'Raw' AS Table_Name,
    SUM(Application_Date LIKE '%/%') AS Dates_With_Slashes,
    SUM(Loan_Amount_GBP LIKE '%£%') AS Amounts_With_Currency_Symbol,
    SUM(Loan_Amount_GBP LIKE '%,%') AS Amounts_With_Commas
FROM credit_risk_raw

UNION ALL

SELECT
    'Staging' AS Table_Name,
    SUM(Application_Date LIKE '%/%') AS Dates_With_Slashes,
    SUM(Loan_Amount_GBP LIKE '%£%') AS Amounts_With_Currency_Symbol,
    SUM(Loan_Amount_GBP LIKE '%,%') AS Amounts_With_Commas
FROM credit_risk_staging;

-- Create the original table
USE credit_risk_management;

CREATE TABLE credit_risk_original
LIKE credit_risk_raw;

SELECT
    COUNT(*) AS Total_Records
FROM credit_risk_original;

SELECT
    SUM(Application_Date LIKE '%/%')
        AS Dates_With_Slashes,
    SUM(Loan_Amount_GBP LIKE '%£%')
        AS Amounts_With_Currency_Symbol,
    SUM(Loan_Amount_GBP LIKE '%,%')
        AS Amounts_With_Commas
FROM credit_risk_original;

-- Create a fresh staging table
USE credit_risk_management;

CREATE TABLE credit_risk_staging_v2
LIKE credit_risk_original;

-- Copy the original records

INSERT INTO credit_risk_staging_v2
SELECT *
FROM credit_risk_original;

SELECT
    COUNT(*) AS Total_Records
FROM credit_risk_staging_v2;

-- Profile the application dates

SELECT
    CASE
        WHEN Application_Date IS NULL
             OR TRIM(Application_Date) = ''
            THEN 'Missing Date'

        WHEN Application_Date REGEXP
             '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
            THEN 'YYYY-MM-DD'

        WHEN Application_Date REGEXP
             '^[0-9]{2}/[0-9]{2}/[0-9]{4}$'
            THEN 'Slash Date - Format Unconfirmed'

        WHEN Application_Date REGEXP
             '^[0-9]{2}-[0-9]{2}-[0-9]{4}$'
            THEN 'Hyphen Date - Format Unconfirmed'

        ELSE 'Other Format'
    END AS Date_Format,
    COUNT(*) AS Total_Records
FROM credit_risk_staging_v2
GROUP BY Date_Format
ORDER BY Total_Records DESC;

-- Examine the nine hyphen dates

SELECT
    Loan_ID,
    Application_Date
FROM credit_risk_staging_v2
WHERE Application_Date REGEXP
    '^[0-9]{2}-[0-9]{2}-[0-9]{4}$'
ORDER BY Application_Date;

-- Investigate the slash dates

SELECT
    COUNT(*) AS Total_Slash_Dates,

    SUM(
        CAST(SUBSTRING_INDEX(Application_Date, '/', 1)
            AS UNSIGNED) > 12
    ) AS First_Number_Above_12,

    SUM(
        CAST(
            SUBSTRING_INDEX(
                SUBSTRING_INDEX(Application_Date, '/', 2),
                '/', -1
            ) AS UNSIGNED
        ) > 12
    ) AS Second_Number_Above_12

FROM credit_risk_staging_v2
WHERE Application_Date REGEXP
    '^[0-9]{2}/[0-9]{2}/[0-9]{4}$';
    
    -- Preserve the original dates
    
    DESCRIBE credit_risk_staging_v2;
    
    ALTER TABLE credit_risk_staging_v2
ADD COLUMN Application_Date_Original TEXT;

SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_staging_v2
SET Application_Date_Original = Application_Date;

SET SQL_SAFE_UPDATES = 1;

SELECT
    Loan_ID,
    Application_Date,
    Application_Date_Original
FROM credit_risk_staging_v2
LIMIT 10;
    
    SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_staging_v2
SET Application_Date =
    CASE
        WHEN Application_Date_Original REGEXP
            '^[0-9]{2}/[0-9]{2}/[0-9]{4}$'
        THEN DATE_FORMAT(
            STR_TO_DATE(
                Application_Date_Original,
                '%d/%m/%Y'
            ),
            '%Y-%m-%d'
        )

        WHEN Application_Date_Original REGEXP
            '^[0-9]{2}-[0-9]{2}-[0-9]{4}$'
        THEN DATE_FORMAT(
            STR_TO_DATE(
                Application_Date_Original,
                '%m-%d-%Y'
            ),
            '%Y-%m-%d'
        )

        ELSE NULL
    END;

SET SQL_SAFE_UPDATES = 1;

-- Validate your cleaning

SELECT
    COUNT(*) AS Total_Records,
    COUNT(Application_Date) AS Standardised_Dates,
    SUM(Application_Date IS NULL) AS Missing_Dates,
    MIN(Application_Date) AS Earliest_Date,
    MAX(Application_Date) AS Latest_Date
FROM credit_risk_staging_v2;

SET SQL_SAFE_UPDATES = 0;

-- Loan amount: strip £, Â, commas; blank -> NULL; sentinel values -> NULL
UPDATE credit_risk_staging_v2
SET Loan_Amount_GBP = NULLIF(REPLACE(REPLACE(REPLACE(TRIM(Loan_Amount_GBP),'Â',''),'£',''),',',''), '');

UPDATE credit_risk_staging_v2
SET Loan_Amount_GBP = NULL
WHERE Loan_Amount_GBP IN ('-2000','0','999999');

-- Annual income
UPDATE credit_risk_staging_v2
SET Annual_Income_GBP = NULLIF(REPLACE(REPLACE(REPLACE(TRIM(Annual_Income_GBP),'Â',''),'£',''),',',''), '');

-- Employment status
UPDATE credit_risk_staging_v2
SET Employment_Status = CASE
    WHEN TRIM(Employment_Status) = '' THEN NULL
    WHEN LOWER(TRIM(Employment_Status)) = 'employed' THEN 'Employed'
    WHEN LOWER(TRIM(Employment_Status)) IN ('part time','part-time') THEN 'Part-Time'
    WHEN LOWER(TRIM(Employment_Status)) IN ('self employed','self-employed') THEN 'Self-Employed'
    ELSE TRIM(Employment_Status) END;

-- Credit score (only cast values that are numeric)
UPDATE credit_risk_staging_v2
SET Credit_Score = NULL
WHERE TRIM(Credit_Score) = ''
   OR TRIM(Credit_Score) NOT REGEXP '^[0-9]+$'
   OR CAST(Credit_Score AS SIGNED) NOT BETWEEN 300 AND 850;

-- Loan purpose / region / risk grade
UPDATE credit_risk_staging_v2
SET Loan_Purpose = NULLIF(CONCAT(UPPER(LEFT(TRIM(Loan_Purpose),1)), LOWER(SUBSTRING(TRIM(Loan_Purpose),2))), ''),
    Region       = NULLIF(CONCAT(UPPER(LEFT(TRIM(Region),1)),       LOWER(SUBSTRING(TRIM(Region),2))), ''),
    Risk_Grade   = NULLIF(UPPER(TRIM(Risk_Grade)), '');

-- Loan status and default flag
UPDATE credit_risk_staging_v2
SET Loan_Status = CASE
    WHEN LOWER(TRIM(Loan_Status)) IN ('active','act') THEN 'Active'
    WHEN LOWER(TRIM(Loan_Status)) = 'late' THEN 'Late'
    WHEN LOWER(TRIM(Loan_Status)) IN ('closed','close') THEN 'Closed'
    WHEN LOWER(TRIM(Loan_Status)) IN ('defaulted','default') THEN 'Defaulted'
    ELSE NULLIF(TRIM(Loan_Status),'') END,
Default_Flag = CASE
    WHEN LOWER(TRIM(Default_Flag)) IN ('yes','y','1') THEN 'Yes'
    WHEN LOWER(TRIM(Default_Flag)) IN ('no','n','0') THEN 'No'
    ELSE NULL END;

-- DTI (valid range 0–1)
UPDATE credit_risk_staging_v2
SET Debt_to_Income_Ratio = NULL
WHERE TRIM(Debt_to_Income_Ratio) = ''
   OR TRIM(Debt_to_Income_Ratio) NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'
   OR CAST(Debt_to_Income_Ratio AS DECIMAL(10,4)) > 1;

SET SQL_SAFE_UPDATES = 1;

-- Logical consistency checks

-- Default flag vs status
SELECT Loan_Status, Default_Flag, COUNT(*) 
FROM credit_risk_staging_v2 
GROUP BY 1,2;

-- Recovery or default date on non-defaulted loans
SELECT COUNT(*) 
FROM credit_risk_staging_v2
WHERE Default_Flag = 'No' AND (Default_Date <> '' OR CAST(NULLIF(Recovery_Amount_GBP,'') AS DECIMAL(15,2)) > 0);

-- Outstanding balance above original loan amount
SELECT COUNT(*) 
FROM credit_risk_staging_v2
WHERE CAST(Outstanding_Balance_GBP AS DECIMAL(15,2)) > CAST(Loan_Amount_GBP AS DECIMAL(15,2));

SET SQL_SAFE_UPDATES = 0;

UPDATE credit_risk_staging_v2
SET Default_Flag = CASE WHEN Loan_Status = 'Defaulted' THEN 'Yes' ELSE 'No' END;

SET SQL_SAFE_UPDATES = 1;

-- check: should show only Defaulted/Yes and the others/No
SELECT Loan_Status, Default_Flag, COUNT(*) 
FROM credit_risk_staging_v2 
GROUP BY 1,2;

-- checks 
SELECT
    Loan_ID,
    Customer_ID,
    CAST(Application_Date AS DATE) AS Application_Date,

    CASE WHEN REPLACE(REPLACE(REPLACE(TRIM(Loan_Amount_GBP),'Â',''),'£',''),',','') REGEXP '^[0-9]+(\\.[0-9]+)?$'
         THEN CAST(REPLACE(REPLACE(REPLACE(TRIM(Loan_Amount_GBP),'Â',''),'£',''),',','') AS DECIMAL(15,2)) END AS Loan_Amount_GBP,

    CASE WHEN REPLACE(REPLACE(REPLACE(TRIM(Annual_Income_GBP),'Â',''),'£',''),',','') REGEXP '^[0-9]+(\\.[0-9]+)?$'
         THEN CAST(REPLACE(REPLACE(REPLACE(TRIM(Annual_Income_GBP),'Â',''),'£',''),',','') AS DECIMAL(15,2)) END AS Annual_Income_GBP,

    Employment_Status,

    CASE WHEN TRIM(Employment_Years) REGEXP '^[0-9]+$'
          AND CAST(Employment_Years AS SIGNED) BETWEEN 0 AND 50
         THEN CAST(Employment_Years AS SIGNED) END AS Employment_Years,

    CASE WHEN TRIM(Credit_Score) REGEXP '^[0-9]+$'
          AND CAST(Credit_Score AS SIGNED) BETWEEN 300 AND 850
         THEN CAST(Credit_Score AS SIGNED) END AS Credit_Score,

    CASE WHEN TRIM(Debt_to_Income_Ratio) REGEXP '^[0-9]+(\\.[0-9]+)?$'
          AND CAST(Debt_to_Income_Ratio AS DECIMAL(10,4)) <= 1
         THEN CAST(Debt_to_Income_Ratio AS DECIMAL(10,4)) END AS Debt_to_Income_Ratio,

    CASE WHEN TRIM(Loan_Term_Months) REGEXP '^[0-9]+$'
         THEN CAST(Loan_Term_Months AS SIGNED) END AS Loan_Term_Months,

    CASE WHEN TRIM(Interest_Rate_Pct) REGEXP '^[0-9]+(\\.[0-9]+)?$'
         THEN CAST(Interest_Rate_Pct AS DECIMAL(6,2)) END AS Interest_Rate_Pct,

    NULLIF(TRIM(Loan_Purpose),'')        AS Loan_Purpose,
    NULLIF(TRIM(Home_Ownership),'')      AS Home_Ownership,
    NULLIF(TRIM(Region),'')              AS Region,

    CASE WHEN TRIM(Age) REGEXP '^[0-9]+$'
          AND CAST(Age AS SIGNED) BETWEEN 18 AND 100
         THEN CAST(Age AS SIGNED) END AS Age,

    CASE WHEN REPLACE(TRIM(Existing_Debt_GBP),',','') REGEXP '^[0-9]+(\\.[0-9]+)?$'
         THEN CAST(REPLACE(TRIM(Existing_Debt_GBP),',','') AS DECIMAL(15,2)) END AS Existing_Debt_GBP,

    CASE WHEN REPLACE(TRIM(Monthly_Repayment_GBP),',','') REGEXP '^[0-9]+(\\.[0-9]+)?$'
         THEN CAST(REPLACE(TRIM(Monthly_Repayment_GBP),',','') AS DECIMAL(15,2)) END AS Monthly_Repayment_GBP,

    CASE WHEN TRIM(Missed_Payments_12M) REGEXP '^[0-9]+$'
         THEN CAST(Missed_Payments_12M AS SIGNED) END AS Missed_Payments_12M,

    CASE WHEN TRIM(Days_Past_Due) REGEXP '^[0-9]+$'
         THEN CAST(Days_Past_Due AS SIGNED) END AS Days_Past_Due,

    CASE WHEN REPLACE(TRIM(Outstanding_Balance_GBP),',','') REGEXP '^[0-9]+(\\.[0-9]+)?$'
         THEN CAST(REPLACE(TRIM(Outstanding_Balance_GBP),',','') AS DECIMAL(15,2)) END AS Outstanding_Balance_GBP,

    Loan_Status,
    CASE WHEN Loan_Status = 'Defaulted' THEN 'Yes' ELSE 'No' END AS Default_Flag,

    CASE
        WHEN TRIM(Default_Date) REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
            THEN STR_TO_DATE(TRIM(Default_Date), '%Y-%m-%d')
        WHEN TRIM(Default_Date) REGEXP '^[0-9]{2}/[0-9]{2}/[0-9]{4}$'
            THEN STR_TO_DATE(TRIM(Default_Date), '%d/%m/%Y')
    END AS Default_Date,

    CASE WHEN REPLACE(TRIM(Recovery_Amount_GBP),',','') REGEXP '^[0-9]+(\\.[0-9]+)?$'
         THEN CAST(REPLACE(TRIM(Recovery_Amount_GBP),',','') AS DECIMAL(15,2)) END AS Recovery_Amount_GBP,

    NULLIF(TRIM(Application_Channel),'') AS Application_Channel,
    NULLIF(UPPER(TRIM(Risk_Grade)),'')   AS Risk_Grade

FROM (
    SELECT s.*,
           ROW_NUMBER() OVER (PARTITION BY Loan_ID ORDER BY Customer_ID) AS rn
    FROM credit_risk_staging_v2 s
) AS t
WHERE rn = 1;


SELECT
    Loan_ID, Customer_ID,
    CAST(Application_Date AS DATE) AS Application_Date,

    CASE WHEN REPLACE(REPLACE(REPLACE(TRIM(Loan_Amount_GBP),'Â',''),'£',''),',','') REGEXP '^[0-9]+(\\.[0-9]+)?$'
          AND REPLACE(REPLACE(REPLACE(TRIM(Loan_Amount_GBP),'Â',''),'£',''),',','') NOT IN ('0','999999')
         THEN CAST(REPLACE(REPLACE(REPLACE(TRIM(Loan_Amount_GBP),'Â',''),'£',''),',','') AS DECIMAL(15,2)) END AS Loan_Amount_GBP,

    CASE WHEN REPLACE(REPLACE(REPLACE(TRIM(Annual_Income_GBP),'Â',''),'£',''),',','') REGEXP '^[0-9]+(\\.[0-9]+)?$'
         THEN CAST(REPLACE(REPLACE(REPLACE(TRIM(Annual_Income_GBP),'Â',''),'£',''),',','') AS DECIMAL(15,2)) END AS Annual_Income_GBP,

    CASE LOWER(TRIM(Employment_Status))
        WHEN 'employed' THEN 'Employed'
        WHEN 'part time' THEN 'Part-Time'   WHEN 'part-time' THEN 'Part-Time'
        WHEN 'self employed' THEN 'Self-Employed' WHEN 'self-employed' THEN 'Self-Employed'
        WHEN 'unemployed' THEN 'Unemployed' WHEN 'retired' THEN 'Retired'
        ELSE NULL END AS Employment_Status,

    CASE WHEN TRIM(Employment_Years) REGEXP '^[0-9]+$' AND CAST(Employment_Years AS SIGNED) BETWEEN 0 AND 50
         THEN CAST(Employment_Years AS SIGNED) END AS Employment_Years,

    CASE WHEN TRIM(Credit_Score) REGEXP '^[0-9]+$' AND CAST(Credit_Score AS SIGNED) BETWEEN 300 AND 850
         THEN CAST(Credit_Score AS SIGNED) END AS Credit_Score,

    CASE WHEN TRIM(Debt_to_Income_Ratio) REGEXP '^[0-9]+(\\.[0-9]+)?$' AND CAST(Debt_to_Income_Ratio AS DECIMAL(10,4)) <= 1
         THEN CAST(Debt_to_Income_Ratio AS DECIMAL(10,4)) END AS Debt_to_Income_Ratio,

    -- accepts 36 or 36.0, keeps only valid terms
    CASE WHEN TRIM(Loan_Term_Months) REGEXP '^[0-9]+(\\.0+)?$'
          AND CAST(TRIM(Loan_Term_Months) AS DECIMAL(10,0)) IN (12,24,36,48,60)
         THEN CAST(TRIM(Loan_Term_Months) AS DECIMAL(10,0)) END AS Loan_Term_Months,

    -- valid rate 1–40
    CASE WHEN TRIM(Interest_Rate_Pct) REGEXP '^[0-9]+(\\.[0-9]+)?$'
          AND CAST(Interest_Rate_Pct AS DECIMAL(6,2)) BETWEEN 1 AND 40
         THEN CAST(Interest_Rate_Pct AS DECIMAL(6,2)) END AS Interest_Rate_Pct,

    CASE WHEN UPPER(TRIM(Loan_Purpose)) IN ('','NULL') THEN NULL
         ELSE CONCAT(UPPER(LEFT(TRIM(Loan_Purpose),1)), LOWER(SUBSTRING(TRIM(Loan_Purpose),2))) END AS Loan_Purpose,
    NULLIF(NULLIF(TRIM(Home_Ownership),''),'NULL') AS Home_Ownership,
    CASE WHEN UPPER(TRIM(Region)) IN ('','NULL') THEN NULL
         ELSE CONCAT(UPPER(LEFT(TRIM(Region),1)), LOWER(SUBSTRING(TRIM(Region),2))) END AS Region,

    CASE WHEN TRIM(Age) REGEXP '^[0-9]+$' AND CAST(Age AS SIGNED) BETWEEN 18 AND 100
         THEN CAST(Age AS SIGNED) END AS Age,

    CASE WHEN TRIM(Existing_Debt_GBP) REGEXP '^[0-9]+(\\.[0-9]+)?$' THEN CAST(TRIM(Existing_Debt_GBP) AS DECIMAL(15,2)) END AS Existing_Debt_GBP,
    CASE WHEN TRIM(Monthly_Repayment_GBP) REGEXP '^[0-9]+(\\.[0-9]+)?$' THEN CAST(TRIM(Monthly_Repayment_GBP) AS DECIMAL(15,2)) END AS Monthly_Repayment_GBP,

    -- valid range 0–12
    CASE WHEN TRIM(Missed_Payments_12M) REGEXP '^[0-9]+$' AND CAST(Missed_Payments_12M AS SIGNED) BETWEEN 0 AND 12
         THEN CAST(Missed_Payments_12M AS SIGNED) END AS Missed_Payments_12M,

    CASE WHEN TRIM(Days_Past_Due) REGEXP '^[0-9]+$' THEN CAST(Days_Past_Due AS SIGNED) END AS Days_Past_Due,

    CASE WHEN TRIM(Outstanding_Balance_GBP) REGEXP '^[0-9]+(\\.[0-9]+)?$' THEN CAST(TRIM(Outstanding_Balance_GBP) AS DECIMAL(15,2)) END AS Outstanding_Balance_GBP,

    CASE WHEN LOWER(TRIM(Loan_Status)) IN ('defaulted','default') THEN 'Defaulted'
         WHEN LOWER(TRIM(Loan_Status)) IN ('active','act') THEN 'Active'
         WHEN LOWER(TRIM(Loan_Status)) IN ('closed','close') THEN 'Closed'
         WHEN LOWER(TRIM(Loan_Status)) = 'late' THEN 'Late' END AS Loan_Status,

    CASE WHEN LOWER(TRIM(Loan_Status)) IN ('defaulted','default') THEN 'Yes' ELSE 'No' END AS Default_Flag,

    -- future default dates (after today) become NULL
    CASE
        WHEN TRIM(Default_Date) REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
             AND STR_TO_DATE(TRIM(Default_Date),'%Y-%m-%d') <= CURDATE()
            THEN STR_TO_DATE(TRIM(Default_Date),'%Y-%m-%d')
        WHEN TRIM(Default_Date) REGEXP '^[0-9]{2}/[0-9]{2}/[0-9]{4}$'
             AND STR_TO_DATE(TRIM(Default_Date),'%d/%m/%Y') <= CURDATE()
            THEN STR_TO_DATE(TRIM(Default_Date),'%d/%m/%Y')
    END AS Default_Date,

    CASE WHEN TRIM(Recovery_Amount_GBP) REGEXP '^[0-9]+(\\.[0-9]+)?$' THEN CAST(TRIM(Recovery_Amount_GBP) AS DECIMAL(15,2)) END AS Recovery_Amount_GBP,

    NULLIF(NULLIF(TRIM(Application_Channel),''),'NULL') AS Application_Channel,
    NULLIF(NULLIF(UPPER(TRIM(Risk_Grade)),''),'NULL')   AS Risk_Grade

FROM (
    SELECT s.*,
           ROW_NUMBER() OVER (PARTITION BY TRIM(Loan_ID) ORDER BY Customer_ID) AS rn
    FROM (
        SELECT TRIM(Loan_ID) AS Loan_ID, TRIM(Customer_ID) AS Customer_ID,
               Application_Date, Loan_Amount_GBP, Annual_Income_GBP, Employment_Status,
               Employment_Years, Credit_Score, Debt_to_Income_Ratio, Loan_Term_Months,
               Interest_Rate_Pct, Loan_Purpose, Home_Ownership, Region, Age,
               Existing_Debt_GBP, Monthly_Repayment_GBP, Missed_Payments_12M, Days_Past_Due,
               Outstanding_Balance_GBP, Loan_Status, Default_Flag, Default_Date,
               Recovery_Amount_GBP, Application_Channel, Risk_Grade
        FROM credit_risk_staging_v2
    ) s
) AS t
WHERE rn = 1;

SELECT Loan_Term_Months, COUNT(*) 
FROM credit_risk_staging_v2 
GROUP BY 1;


USE credit_risk_management;
DROP TABLE IF EXISTS credit_risk_final;

CREATE TABLE credit_risk_final AS
SELECT
  Loan_ID, Customer_ID,
  CAST(Application_Date AS DATE)                                   AS Application_Date,
  CAST(IF(la > 0 AND la <> 999999, la, NULL) AS DECIMAL(15,2))     AS Loan_Amount_GBP,
  CAST(IF(inc > 0, inc, NULL) AS DECIMAL(15,2))                    AS Annual_Income_GBP,
  CASE LOWER(TRIM(es))
    WHEN 'employed' THEN 'Employed'     WHEN 'unemployed' THEN 'Unemployed'
    WHEN 'retired' THEN 'Retired'       WHEN 'part time' THEN 'Part-Time'
    WHEN 'part-time' THEN 'Part-Time'   WHEN 'self employed' THEN 'Self-Employed'
    WHEN 'self-employed' THEN 'Self-Employed' END                  AS Employment_Status,
  CAST(IF(ey BETWEEN 0 AND 50, ey, NULL) AS SIGNED)                AS Employment_Years,
  CAST(IF(cs BETWEEN 300 AND 850, cs, NULL) AS SIGNED)             AS Credit_Score,
  CAST(IF(dti BETWEEN 0 AND 1, dti, NULL) AS DECIMAL(6,4))         AS Debt_to_Income_Ratio,
  CAST(IF(term IN (12,24,36,48,60), term, NULL) AS SIGNED)         AS Loan_Term_Months,
  CAST(IF(ir BETWEEN 1 AND 40, ir, NULL) AS DECIMAL(6,2))          AS Interest_Rate_Pct,
  NULLIF(NULLIF(TRIM(Loan_Purpose),''),'NULL')                     AS Loan_Purpose,
  NULLIF(NULLIF(TRIM(Home_Ownership),''),'NULL')                   AS Home_Ownership,
  NULLIF(NULLIF(TRIM(Region),''),'NULL')                           AS Region,
  CAST(IF(age BETWEEN 18 AND 100, age, NULL) AS SIGNED)            AS Age,
  CAST(IF(debt >= 0, debt, NULL) AS DECIMAL(15,2))                 AS Existing_Debt_GBP,
  CAST(IF(rep >= 0, rep, NULL) AS DECIMAL(15,2))                   AS Monthly_Repayment_GBP,
  CAST(IF(mp BETWEEN 0 AND 12, mp, NULL) AS SIGNED)                AS Missed_Payments_12M,
  CAST(IF(dpd >= 0, dpd, NULL) AS SIGNED)                          AS Days_Past_Due,
  CAST(IF(bal >= 0, bal, NULL) AS DECIMAL(15,2))                   AS Outstanding_Balance_GBP,
  Loan_Status,
  IF(Loan_Status = 'Defaulted', 'Yes', 'No')                       AS Default_Flag,
  IF(dd <= CURDATE(), dd, NULL)                                    AS Default_Date,
  CAST(IF(rec >= 0, rec, NULL) AS DECIMAL(15,2))                   AS Recovery_Amount_GBP,
  NULLIF(NULLIF(TRIM(Application_Channel),''),'NULL')              AS Application_Channel,
  NULLIF(NULLIF(UPPER(TRIM(Risk_Grade)),''),'NULL')                AS Risk_Grade
FROM (
  SELECT
    TRIM(Loan_ID) AS Loan_ID, TRIM(Customer_ID) AS Customer_ID, Application_Date,
    IF(REGEXP_REPLACE(Loan_Amount_GBP,'[£Â, ]','')   REGEXP '^-?[0-9]+(\\.[0-9]+)?$', REGEXP_REPLACE(Loan_Amount_GBP,'[£Â, ]','')+0, NULL)   AS la,
    IF(REGEXP_REPLACE(Annual_Income_GBP,'[£Â, ]','') REGEXP '^-?[0-9]+(\\.[0-9]+)?$', REGEXP_REPLACE(Annual_Income_GBP,'[£Â, ]','')+0, NULL) AS inc,
    Employment_Status AS es,
    IF(TRIM(Employment_Years)   REGEXP '^-?[0-9]+$', Employment_Years+0, NULL)   AS ey,
    IF(TRIM(Credit_Score)       REGEXP '^-?[0-9]+$', Credit_Score+0, NULL)       AS cs,
    IF(TRIM(Debt_to_Income_Ratio) REGEXP '^-?[0-9]+(\\.[0-9]+)?$', Debt_to_Income_Ratio+0, NULL) AS dti,
    IF(TRIM(Loan_Term_Months)   REGEXP '^-?[0-9]+$', Loan_Term_Months+0, NULL)   AS term,
    IF(TRIM(Interest_Rate_Pct)  REGEXP '^-?[0-9]+(\\.[0-9]+)?$', Interest_Rate_Pct+0, NULL)  AS ir,
    IF(TRIM(Age)                REGEXP '^-?[0-9]+$', Age+0, NULL)                AS age,
    IF(TRIM(Existing_Debt_GBP)  REGEXP '^-?[0-9]+(\\.[0-9]+)?$', Existing_Debt_GBP+0, NULL)  AS debt,
    IF(TRIM(Monthly_Repayment_GBP) REGEXP '^-?[0-9]+(\\.[0-9]+)?$', Monthly_Repayment_GBP+0, NULL) AS rep,
    IF(TRIM(Missed_Payments_12M) REGEXP '^-?[0-9]+$', Missed_Payments_12M+0, NULL) AS mp,
    IF(TRIM(Days_Past_Due)      REGEXP '^-?[0-9]+$', Days_Past_Due+0, NULL)      AS dpd,
    IF(TRIM(Outstanding_Balance_GBP) REGEXP '^-?[0-9]+(\\.[0-9]+)?$', Outstanding_Balance_GBP+0, NULL) AS bal,
    IF(TRIM(Recovery_Amount_GBP) REGEXP '^-?[0-9]+(\\.[0-9]+)?$', Recovery_Amount_GBP+0, NULL) AS rec,
   CASE
  WHEN TRIM(Default_Date) REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN STR_TO_DATE(TRIM(Default_Date),'%Y-%m-%d')
  WHEN TRIM(Default_Date) REGEXP '^[0-9]{2}/[0-9]{2}/[0-9]{4}$' THEN STR_TO_DATE(TRIM(Default_Date),'%d/%m/%Y')
END AS dd,
    Loan_Purpose, Home_Ownership, Region, Loan_Status, Application_Channel, Risk_Grade,
    ROW_NUMBER() OVER (PARTITION BY TRIM(Loan_ID) ORDER BY Customer_ID) AS rn
  FROM credit_risk_staging_v2
) t
WHERE rn = 1;

-- checks
SELECT COUNT(*) AS Total_Rows, SUM(Default_Flag='Yes') AS Defaults,
       MIN(Loan_Term_Months) AS Min_Term, MAX(Loan_Term_Months) AS Max_Term,
       MAX(Interest_Rate_Pct) AS Max_Rate, MAX(Missed_Payments_12M) AS Max_Missed
FROM credit_risk_final;


SELECT * 
FROM credit_risk_management.credit_risk_final;

SELECT
    s.Loan_ID,
    s.Customer_ID,
    s.Loan_Amount_GBP,
    s.Loan_Status,
    s.Loan_ID_Quality
FROM credit_risk_staging AS s
LEFT JOIN credit_risk_final AS f
    ON s.Loan_ID = f.Loan_ID
   AND s.Customer_ID = f.Customer_ID
WHERE f.Loan_ID IS NULL
ORDER BY s.Loan_ID;


SELECT
    s.Loan_ID,
    s.Customer_ID,
    s.Loan_Amount_GBP,
    s.Loan_Status,
    s.Loan_ID_Quality
FROM credit_risk_staging AS s
LEFT JOIN credit_risk_final AS f
    ON TRIM(s.Loan_ID) = TRIM(f.Loan_ID)
   AND TRIM(s.Customer_ID) = TRIM(f.Customer_ID)
WHERE f.Loan_ID IS NULL
ORDER BY s.Loan_ID;

-- Create an exception table

CREATE TABLE IF NOT EXISTS credit_risk_exceptions AS
SELECT s.*
FROM credit_risk_staging AS s
LEFT JOIN credit_risk_final AS f
    ON TRIM(s.Loan_ID) = TRIM(f.Loan_ID)
   AND TRIM(s.Customer_ID) = TRIM(f.Customer_ID)
WHERE f.Loan_ID IS NULL;

-- Validate the exception table

SELECT
    COUNT(*) AS Total_Exceptions,
    COUNT(DISTINCT Loan_ID) AS Distinct_Loan_IDs
FROM credit_risk_exceptions;

-- Check missing values in the final dataset

SELECT
    COUNT(*) AS Total_Records,

    SUM(
        NULLIF(TRIM(Loan_Amount_GBP), '') IS NULL
    ) AS Missing_Loan_Amount,

    SUM(
        NULLIF(TRIM(Annual_Income_GBP), '') IS NULL
    ) AS Missing_Annual_Income,

    SUM(
        NULLIF(TRIM(Credit_Score), '') IS NULL
    ) AS Missing_Credit_Score,

    SUM(
        NULLIF(TRIM(Loan_Term_Months), '') IS NULL
    ) AS Missing_Loan_Term,

    SUM(
        NULLIF(TRIM(Interest_Rate_Pct), '') IS NULL
    ) AS Missing_Interest_Rate,

    SUM(
        NULLIF(TRIM(Age), '') IS NULL
    ) AS Missing_Age,

    SUM(
        NULLIF(TRIM(Loan_Status), '') IS NULL
    ) AS Missing_Loan_Status

FROM credit_risk_management.credit_risk_final;

-- Check invalid financial values

SELECT
    COUNT(*) AS Total_Records,

    SUM(
        CAST(Loan_Amount_GBP AS DECIMAL(15,2)) <= 0
    ) AS Invalid_Loan_Amounts,

    SUM(
        CAST(Loan_Amount_GBP AS DECIMAL(15,2)) > 100000
    ) AS High_Loan_Amounts,

    SUM(
        CAST(Annual_Income_GBP AS DECIMAL(15,2)) <= 0
    ) AS Invalid_Annual_Income,

    SUM(
        CAST(Annual_Income_GBP AS DECIMAL(15,2)) > 200000
    ) AS High_Annual_Income

FROM credit_risk_management.credit_risk_final;

SELECT
    MIN(CAST(NULLIF(TRIM(Credit_Score), '') AS UNSIGNED))
        AS Minimum_Credit_Score,
    MAX(CAST(NULLIF(TRIM(Credit_Score), '') AS UNSIGNED))
        AS Maximum_Credit_Score
FROM credit_risk_management.credit_risk_final;

SELECT
    COUNT(*) AS Total_Records,

    SUM(
        CAST(Debt_to_Income_Ratio AS DECIMAL(10,4)) < 0
    ) AS Negative_DTI,

    SUM(
        CAST(Debt_to_Income_Ratio AS DECIMAL(10,4)) > 1
    ) AS DTI_Above_100_Percent,

    SUM(
        NULLIF(TRIM(Debt_to_Income_Ratio), '') IS NULL
    ) AS Missing_DTI,

    MIN(
        CAST(NULLIF(TRIM(Debt_to_Income_Ratio), '')
        AS DECIMAL(10,4))
    ) AS Minimum_DTI,

    MAX(
        CAST(NULLIF(TRIM(Debt_to_Income_Ratio), '')
        AS DECIMAL(10,4))
    ) AS Maximum_DTI

FROM credit_risk_management.credit_risk_final;

SELECT
    Loan_Term_Months,
    COUNT(*) AS Total_Loans
FROM credit_risk_management.credit_risk_final
GROUP BY Loan_Term_Months
ORDER BY
    CAST(Loan_Term_Months AS UNSIGNED);
    
    -- Interest Rate Validation
    
    SELECT
    COUNT(*) AS Total_Records,

    SUM(
        CAST(Interest_Rate_Pct AS DECIMAL(10,2)) < 0
    ) AS Negative_Interest_Rates,

    SUM(
        CAST(Interest_Rate_Pct AS DECIMAL(10,2)) > 50
    ) AS High_Interest_Rates,

    SUM(
        NULLIF(TRIM(Interest_Rate_Pct), '') IS NULL
    ) AS Missing_Interest_Rates,

    MIN(
        CAST(NULLIF(TRIM(Interest_Rate_Pct), '')
        AS DECIMAL(10,2))
    ) AS Minimum_Interest_Rate,

    MAX(
        CAST(NULLIF(TRIM(Interest_Rate_Pct), '')
        AS DECIMAL(10,2))
    ) AS Maximum_Interest_Rate

FROM credit_risk_management.credit_risk_final;

-- Loan Status and Default Flag Validation

SELECT
    Loan_Status,
    Default_Flag,
    COUNT(*) AS Total_Loans
FROM credit_risk_management.credit_risk_final
GROUP BY
    Loan_Status,
    Default_Flag
ORDER BY
    Loan_Status,
    Default_Flag;
    
    -- Default Date Validation
    
 SELECT
    Loan_Status,
    Default_Flag,

    COUNT(*) AS Total_Loans,

    SUM(
        NULLIF(TRIM(Default_Date), '') IS NULL
    ) AS Missing_Default_Date,

    SUM(
        NULLIF(TRIM(Default_Date), '') IS NOT NULL
    ) AS Has_Default_Date

FROM credit_risk_management.credit_risk_final

GROUP BY
    Loan_Status,
    Default_Flag

ORDER BY
    Loan_Status;   
    
    -- Investigate the 10 Records
    
  SELECT
    Loan_ID,
    Customer_ID,
    Application_Date,
    Loan_Status,
    Default_Flag,
    Default_Date
FROM credit_risk_management.credit_risk_final
WHERE
    (
        Loan_Status = 'Defaulted'
        AND NULLIF(TRIM(Default_Date), '') IS NULL
    )
    OR
    (
        Loan_Status <> 'Defaulted'
        AND NULLIF(TRIM(Default_Date), '') IS NOT NULL
    )
ORDER BY Loan_Status, Loan_ID;  

-- Create a Data Quality Flag

SELECT
    Loan_ID,
    Loan_Status,
    Default_Flag,
    Default_Date,

    CASE
        WHEN Loan_Status = 'Defaulted'
             AND NULLIF(TRIM(Default_Date), '') IS NULL
        THEN 'Missing Default Date'

        WHEN Loan_Status <> 'Defaulted'
             AND NULLIF(TRIM(Default_Date), '') IS NOT NULL
        THEN 'Review Historical Default'

        ELSE 'No Date Issue Detected'
    END AS Default_Date_Quality

FROM credit_risk_management.credit_risk_final;

-- Count Each Data Quality Category

SELECT
    Default_Date_Quality,
    COUNT(*) AS Total_Records
FROM (
    SELECT
        CASE
            WHEN Loan_Status = 'Defaulted'
                 AND NULLIF(TRIM(Default_Date), '') IS NULL
            THEN 'Missing Default Date'

            WHEN Loan_Status <> 'Defaulted'
                 AND NULLIF(TRIM(Default_Date), '') IS NOT NULL
            THEN 'Review Historical Default'

            ELSE 'No Date Issue Detected'
        END AS Default_Date_Quality
    FROM credit_risk_management.credit_risk_final
) AS Quality_Check

GROUP BY Default_Date_Quality
ORDER BY Total_Records DESC;

ALTER TABLE credit_risk_management.credit_risk_final
ADD COLUMN Default_Date_Quality VARCHAR(50);