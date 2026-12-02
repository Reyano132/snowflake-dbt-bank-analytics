/* =====================================================================================
   06 - PERFORMANCE & COST
   Run as: BANK_ADMIN, after a dbt build
   -------------------------------------------------------------------------------------
     * fct_transactions is clustered by transaction_date (set in dbt via cluster_by), so
       date-range queries prune micro-partitions.
     * Search optimization speeds up point lookups ("all transactions of account 2378").
     * ACCOUNT_USAGE answers "what does this cost and which query is slow".
   If you changed DBT_DEV_SCHEMA in set_env.ps1, replace DBT_DEV below with your prefix.
   ===================================================================================== */

USE ROLE BANK_ADMIN;
USE WAREHOUSE BANK_BI_WH;
USE SCHEMA BANK_ANALYTICS_DEV.DBT_DEV_MARTS;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;   -- measure real work, not the result cache

-- 1. Clustering health for the date clustering key
SELECT SYSTEM$CLUSTERING_INFORMATION('BANK_ANALYTICS_DEV.DBT_DEV_MARTS.FCT_TRANSACTIONS', '(transaction_date)');

-- 2. Pruning: compare "partitions scanned" vs "partitions total" in the Query Profile
SELECT region_name, SUM(signed_amount)
FROM FCT_TRANSACTIONS
WHERE transaction_date BETWEEN '1998-01-01' AND '1998-03-31'
GROUP BY 1;

-- 3. Point lookups: search optimization on account_id
ALTER TABLE FCT_TRANSACTIONS ADD SEARCH OPTIMIZATION ON EQUALITY(account_id);
SHOW TABLES LIKE 'FCT_TRANSACTIONS';                    -- see search_optimization_progress
SELECT * FROM FCT_TRANSACTIONS WHERE account_id = 2378 ORDER BY transaction_date;

-- 4. Slowest dbt queries in the last 7 days (dbt sets query_tag on every query)
SELECT query_tag, LEFT(query_text, 80) AS query, total_elapsed_time / 1000 AS seconds,
       bytes_scanned, partitions_scanned, partitions_total
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE query_tag ILIKE 'dbt_bank%' AND start_time > DATEADD(DAY, -7, CURRENT_TIMESTAMP())
ORDER BY total_elapsed_time DESC
LIMIT 20;

-- 5. Credits per warehouse this month
SELECT warehouse_name, SUM(credits_used) AS credits
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE start_time >= DATE_TRUNC('MONTH', CURRENT_DATE()) AND warehouse_name LIKE 'BANK_%'
GROUP BY 1 ORDER BY 2 DESC;

-- 6. Slowest dbt models over time, from the audit table dbt writes after every run
SELECT node_id, COUNT(*) AS runs, AVG(execution_seconds) AS avg_seconds
FROM BANK_ANALYTICS_DEV.DBT_DEV_AUDIT.DBT_RUN_LOG
WHERE resource_type = 'model'
GROUP BY 1 ORDER BY 3 DESC;

-- Clean up: search optimization has ongoing cost
ALTER TABLE FCT_TRANSACTIONS DROP SEARCH OPTIMIZATION;
