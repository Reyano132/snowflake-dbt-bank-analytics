/* =====================================================================================
   05 - TIME TRAVEL & ZERO-COPY CLONING
   Run as: BANK_TRANSFORMER (owner of the dbt tables), after a dbt build
   -------------------------------------------------------------------------------------
     * Zero-copy clone: a full copy of the marts in seconds that costs nothing until the
       copy diverges. Ideal for testing a risky change against real data.
     * Time travel: query, restore or UNDROP data as it was up to DATA_RETENTION_TIME ago
       (1 day in BANK_ANALYTICS_DEV, see 02).
   If you changed DBT_DEV_SCHEMA in set_env.ps1, replace DBT_DEV below with your prefix.
   ===================================================================================== */

USE ROLE BANK_TRANSFORMER;
USE WAREHOUSE BANK_TRANSFORM_WH;
USE SCHEMA BANK_ANALYTICS_DEV.DBT_DEV_MARTS;

-- 1. Clone the marts schema into a QA sandbox (metadata only, instant)
CREATE OR REPLACE SCHEMA BANK_ANALYTICS_DEV.QA_MARTS CLONE BANK_ANALYTICS_DEV.DBT_DEV_MARTS;
SELECT COUNT(*) FROM BANK_ANALYTICS_DEV.QA_MARTS.FCT_TRANSACTIONS;

-- 2. "Accident": wipe the loans fact
SET before_delete = CURRENT_TIMESTAMP();
DELETE FROM FCT_LOANS;
SELECT COUNT(*) FROM FCT_LOANS;                                                        -- 0

-- 3. Look back in time, then restore from the table as it was
SELECT COUNT(*) FROM FCT_LOANS AT (TIMESTAMP => $before_delete::TIMESTAMP_LTZ);
INSERT INTO FCT_LOANS SELECT * FROM FCT_LOANS AT (TIMESTAMP => $before_delete::TIMESTAMP_LTZ);
SELECT COUNT(*) FROM FCT_LOANS;                                                        -- back

-- 4. UNDROP
DROP TABLE DIM_DISTRICTS;
UNDROP TABLE DIM_DISTRICTS;

-- Clean up
DROP SCHEMA IF EXISTS BANK_ANALYTICS_DEV.QA_MARTS;
