/* =====================================================================================
   03 - FILE FORMAT, STAGE, RAW TABLES & COPY INTO
   Run as: BANK_LOADER
   -------------------------------------------------------------------------------------
   Design choices:
     * ELT, not ETL: raw tables are append-only and all VARCHAR. Typing, decoding and
       de-duplication happen in dbt staging, so a bad value never blocks a load.
     * Every row carries lineage: batch_id + extracted_at (from the extract) and
       _source_file, _source_row_number, _loaded_at (added during COPY).
     * COPY INTO keeps 64 days of load metadata per table, so re-running a COPY on files
       it already loaded is a no-op: loads are idempotent.
   ===================================================================================== */

USE ROLE BANK_LOADER;
USE WAREHOUSE BANK_LOAD_WH;
USE SCHEMA BANK_RAW.BERKA;

CREATE FILE FORMAT IF NOT EXISTS FF_CSV
  TYPE = CSV
  FIELD_DELIMITER = ','
  SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  EMPTY_FIELD_AS_NULL = TRUE
  NULL_IF = ('', 'NULL', '?')          -- the Berka district file uses '?' for unknown
  ERROR_ON_COLUMN_COUNT_MISMATCH = TRUE
  COMPRESSION = AUTO;

CREATE STAGE IF NOT EXISTS BERKA_STAGE
  FILE_FORMAT = FF_CSV
  DIRECTORY = (ENABLE = TRUE)
  COMMENT = 'Landing area: one folder per batch (batch_000/, batch_001/ ...)';

/* ------------------------------------ raw tables ------------------------------------ */
CREATE TABLE IF NOT EXISTS DISTRICT (
  district_id VARCHAR, district_name VARCHAR, region VARCHAR, inhabitants VARCHAR,
  munis_lt_500 VARCHAR, munis_500_1999 VARCHAR, munis_2000_9999 VARCHAR, munis_ge_10000 VARCHAR,
  n_cities VARCHAR, urban_ratio VARCHAR, avg_salary VARCHAR,
  unemployment_rate_95 VARCHAR, unemployment_rate_96 VARCHAR, entrepreneurs_per_1000 VARCHAR,
  crimes_95 VARCHAR, crimes_96 VARCHAR,
  batch_id NUMBER, extracted_at VARCHAR,
  _source_file VARCHAR, _source_row_number NUMBER, _loaded_at TIMESTAMP_LTZ
) COMMENT = 'Demographic data per district (77 districts, 8 regions)';

CREATE TABLE IF NOT EXISTS CLIENT (
  client_id VARCHAR, birth_number VARCHAR, district_id VARCHAR,
  batch_id NUMBER, extracted_at VARCHAR,
  _source_file VARCHAR, _source_row_number NUMBER, _loaded_at TIMESTAMP_LTZ
) COMMENT = 'Clients. birth_number encodes birth date and gender (month + 50 for women).';

CREATE TABLE IF NOT EXISTS ACCOUNT (
  account_id VARCHAR, district_id VARCHAR, frequency VARCHAR, opened_on VARCHAR,
  batch_id NUMBER, extracted_at VARCHAR,
  _source_file VARCHAR, _source_row_number NUMBER, _loaded_at TIMESTAMP_LTZ
);

CREATE TABLE IF NOT EXISTS DISP (
  disp_id VARCHAR, client_id VARCHAR, account_id VARCHAR, disp_type VARCHAR,
  batch_id NUMBER, extracted_at VARCHAR,
  _source_file VARCHAR, _source_row_number NUMBER, _loaded_at TIMESTAMP_LTZ
) COMMENT = 'Dispositions: which client may operate which account (OWNER / DISPONENT)';

CREATE TABLE IF NOT EXISTS CARD (
  card_id VARCHAR, disp_id VARCHAR, card_type VARCHAR, issued_on VARCHAR,
  batch_id NUMBER, extracted_at VARCHAR,
  _source_file VARCHAR, _source_row_number NUMBER, _loaded_at TIMESTAMP_LTZ
);

CREATE TABLE IF NOT EXISTS LOAN (
  loan_id VARCHAR, account_id VARCHAR, granted_on VARCHAR, amount VARCHAR, duration VARCHAR,
  payments VARCHAR, status VARCHAR,
  batch_id NUMBER, extracted_at VARCHAR,
  _source_file VARCHAR, _source_row_number NUMBER, _loaded_at TIMESTAMP_LTZ
) COMMENT = 'Full loan extract every batch; a loan reappears whenever its status changes';

CREATE TABLE IF NOT EXISTS STANDING_ORDER (
  order_id VARCHAR, account_id VARCHAR, bank_to VARCHAR, account_to VARCHAR, amount VARCHAR,
  k_symbol VARCHAR,
  batch_id NUMBER, extracted_at VARCHAR,
  _source_file VARCHAR, _source_row_number NUMBER, _loaded_at TIMESTAMP_LTZ
);

CREATE TABLE IF NOT EXISTS TRANS (
  trans_id VARCHAR, account_id VARCHAR, trans_date VARCHAR, trans_type VARCHAR, operation VARCHAR,
  amount VARCHAR, balance VARCHAR, k_symbol VARCHAR, partner_bank VARCHAR, partner_account VARCHAR,
  batch_id NUMBER, extracted_at VARCHAR,
  _source_file VARCHAR, _source_row_number NUMBER, _loaded_at TIMESTAMP_LTZ
) COMMENT = '~1M account transactions, 1993-1998';

/* -------------------------------------------------------------------------------------
   One procedure wraps every COPY. Called by scripts/upload_batch.ps1 and by the task in 04.
   Snowflake Scripting; fully-qualified names so it works from any context.
   ------------------------------------------------------------------------------------- */
CREATE OR REPLACE PROCEDURE BANK_RAW.BERKA.SP_LOAD_RAW()
RETURNS VARCHAR
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
BEGIN
  COPY INTO BANK_RAW.BERKA.DISTRICT
    FROM (SELECT $1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,
                 METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
          FROM @BANK_RAW.BERKA.BERKA_STAGE)
    PATTERN = '.*/district[.]csv.*' FILE_FORMAT = (FORMAT_NAME = 'BANK_RAW.BERKA.FF_CSV');

  COPY INTO BANK_RAW.BERKA.CLIENT
    FROM (SELECT $1,$2,$3,$4,$5, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
          FROM @BANK_RAW.BERKA.BERKA_STAGE)
    PATTERN = '.*/client[.]csv.*' FILE_FORMAT = (FORMAT_NAME = 'BANK_RAW.BERKA.FF_CSV');

  COPY INTO BANK_RAW.BERKA.ACCOUNT
    FROM (SELECT $1,$2,$3,$4,$5,$6, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
          FROM @BANK_RAW.BERKA.BERKA_STAGE)
    PATTERN = '.*/account[.]csv.*' FILE_FORMAT = (FORMAT_NAME = 'BANK_RAW.BERKA.FF_CSV');

  COPY INTO BANK_RAW.BERKA.DISP
    FROM (SELECT $1,$2,$3,$4,$5,$6, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
          FROM @BANK_RAW.BERKA.BERKA_STAGE)
    PATTERN = '.*/disp[.]csv.*' FILE_FORMAT = (FORMAT_NAME = 'BANK_RAW.BERKA.FF_CSV');

  COPY INTO BANK_RAW.BERKA.CARD
    FROM (SELECT $1,$2,$3,$4,$5,$6, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
          FROM @BANK_RAW.BERKA.BERKA_STAGE)
    PATTERN = '.*/card[.]csv.*' FILE_FORMAT = (FORMAT_NAME = 'BANK_RAW.BERKA.FF_CSV');

  COPY INTO BANK_RAW.BERKA.LOAN
    FROM (SELECT $1,$2,$3,$4,$5,$6,$7,$8,$9, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
          FROM @BANK_RAW.BERKA.BERKA_STAGE)
    PATTERN = '.*/loan[.]csv.*' FILE_FORMAT = (FORMAT_NAME = 'BANK_RAW.BERKA.FF_CSV');

  COPY INTO BANK_RAW.BERKA.STANDING_ORDER
    FROM (SELECT $1,$2,$3,$4,$5,$6,$7,$8, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
          FROM @BANK_RAW.BERKA.BERKA_STAGE)
    PATTERN = '.*/standing_order[.]csv.*' FILE_FORMAT = (FORMAT_NAME = 'BANK_RAW.BERKA.FF_CSV');

  COPY INTO BANK_RAW.BERKA.TRANS
    FROM (SELECT $1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12, METADATA$FILENAME, METADATA$FILE_ROW_NUMBER, CURRENT_TIMESTAMP()
          FROM @BANK_RAW.BERKA.BERKA_STAGE)
    PATTERN = '.*/trans[.]csv.*' FILE_FORMAT = (FORMAT_NAME = 'BANK_RAW.BERKA.FF_CSV');

  RETURN 'SP_LOAD_RAW finished';
END;
$$;

-- Now load batch 0:  .\scripts\upload_batch.ps1 -Batch 0   (PUT files, then CALL SP_LOAD_RAW)

/* ---------------------------------- explore & check ---------------------------------- */
LIST @BERKA_STAGE;

-- Query staged files directly, before loading
SELECT $1 AS trans_id, $3 AS trans_date, $6 AS amount, METADATA$FILENAME
FROM @BERKA_STAGE/batch_000/ (FILE_FORMAT => 'FF_CSV', PATTERN => '.*trans[.]csv.*')
LIMIT 10;

-- What was loaded, per file
SELECT file_name, status, row_count, first_error_message
FROM TABLE(INFORMATION_SCHEMA.COPY_HISTORY(TABLE_NAME => 'TRANS',
           START_TIME => DATEADD(DAY, -1, CURRENT_TIMESTAMP())));

SELECT batch_id, COUNT(*) AS rows_loaded, MIN(trans_date), MAX(trans_date)
FROM TRANS GROUP BY batch_id ORDER BY batch_id;
