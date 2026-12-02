/* =====================================================================================
   04 - STREAMS (CDC) & TASKS (ORCHESTRATION)
   Run as: BANK_LOADER
   -------------------------------------------------------------------------------------
   Task graph:
       TASK_LOAD_RAW        CRON daily 06:00 UTC  -> CALL SP_LOAD_RAW()
         └── TASK_AUDIT_TRANS   AFTER the load, only if TRANS_STREAM has new rows
                                -> one audit row per loaded file (rows, amount, date range)
   An APPEND_ONLY stream tracks inserts only, which is all an append-only raw table needs.
   WHEN SYSTEM$STREAM_HAS_DATA(...) skips the run, and the warehouse, when nothing arrived.
   ===================================================================================== */

USE ROLE BANK_LOADER;
USE WAREHOUSE BANK_LOAD_WH;
USE SCHEMA BANK_RAW.BERKA;

CREATE OR REPLACE STREAM TRANS_STREAM ON TABLE TRANS APPEND_ONLY = TRUE
  COMMENT = 'New transaction rows since the audit task last consumed it';

CREATE TABLE IF NOT EXISTS BANK_RAW.AUDIT.TRANS_LOAD_AUDIT (
  audited_at      TIMESTAMP_LTZ,
  batch_id        NUMBER,
  source_file     VARCHAR,
  rows_loaded     NUMBER,
  accounts        NUMBER,
  total_amount    NUMBER(18, 2),
  min_trans_date  VARCHAR,
  max_trans_date  VARCHAR
);

CREATE OR REPLACE TASK TASK_LOAD_RAW
  WAREHOUSE = BANK_LOAD_WH
  SCHEDULE = 'USING CRON 0 6 * * * UTC'
  COMMENT = 'Daily: load any new files from the stage'
AS
  CALL BANK_RAW.BERKA.SP_LOAD_RAW();

CREATE OR REPLACE TASK TASK_AUDIT_TRANS
  WAREHOUSE = BANK_LOAD_WH
  AFTER TASK_LOAD_RAW
  WHEN SYSTEM$STREAM_HAS_DATA('BANK_RAW.BERKA.TRANS_STREAM')
AS
  INSERT INTO BANK_RAW.AUDIT.TRANS_LOAD_AUDIT
  SELECT CURRENT_TIMESTAMP(), batch_id, _source_file, COUNT(*), COUNT(DISTINCT account_id),
         SUM(TRY_TO_NUMBER(amount, 18, 2)), MIN(trans_date), MAX(trans_date)
  FROM BANK_RAW.BERKA.TRANS_STREAM
  GROUP BY batch_id, _source_file;

-- Resume children first, then (optionally) the root
ALTER TASK TASK_AUDIT_TRANS RESUME;
-- ALTER TASK TASK_LOAD_RAW RESUME;     -- uncomment to really schedule it

/* Try it: upload a batch WITHOUT loading it, then run the graph by hand
     .\scripts\upload_batch.ps1 -Batch 1 -SkipCopy                                      */
EXECUTE TASK TASK_LOAD_RAW;

SELECT name, state, scheduled_time, completed_time, error_message
FROM TABLE(INFORMATION_SCHEMA.TASK_HISTORY(
       SCHEDULED_TIME_RANGE_START => DATEADD(HOUR, -2, CURRENT_TIMESTAMP())))
ORDER BY scheduled_time DESC;

SELECT * FROM BANK_RAW.AUDIT.TRANS_LOAD_AUDIT ORDER BY audited_at DESC;

-- Cost hygiene: suspend when you're done
ALTER TASK TASK_LOAD_RAW SUSPEND;
ALTER TASK TASK_AUDIT_TRANS SUSPEND;
