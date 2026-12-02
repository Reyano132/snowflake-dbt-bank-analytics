/* =====================================================================================
   02 - DATABASES, SCHEMAS & GRANTS
   Run as: BANK_ADMIN
   -------------------------------------------------------------------------------------
     BANK_RAW            landing zone, append-only, owned by the loader
       .BERKA            raw tables + internal stage
       .AUDIT            load audit written by tasks
     BANK_ANALYTICS_DEV  built by dbt; every developer gets their own schemas
                         (DBT_DEV_STAGING, DBT_DEV_MARTS ...). Transient = no fail-safe cost
                         for objects dbt can rebuild at any time.
   ===================================================================================== */

USE ROLE BANK_ADMIN;

CREATE DATABASE IF NOT EXISTS BANK_RAW COMMENT = 'Raw Berka bank extracts';
CREATE SCHEMA  IF NOT EXISTS BANK_RAW.BERKA;
CREATE SCHEMA  IF NOT EXISTS BANK_RAW.AUDIT;

CREATE TRANSIENT DATABASE IF NOT EXISTS BANK_ANALYTICS_DEV
  DATA_RETENTION_TIME_IN_DAYS = 1 COMMENT = 'dbt models (dev)';

-- Loader owns raw objects
GRANT USAGE ON DATABASE BANK_RAW TO ROLE BANK_LOADER;
GRANT USAGE, CREATE TABLE, CREATE STAGE, CREATE FILE FORMAT, CREATE STREAM, CREATE TASK,
      CREATE PROCEDURE, CREATE VIEW
  ON SCHEMA BANK_RAW.BERKA TO ROLE BANK_LOADER;
GRANT USAGE, CREATE TABLE ON SCHEMA BANK_RAW.AUDIT TO ROLE BANK_LOADER;

-- Transformer reads raw (current AND future tables)
GRANT USAGE ON DATABASE BANK_RAW TO ROLE BANK_TRANSFORMER;
GRANT USAGE ON SCHEMA BANK_RAW.BERKA TO ROLE BANK_TRANSFORMER;
GRANT USAGE ON SCHEMA BANK_RAW.AUDIT TO ROLE BANK_TRANSFORMER;
GRANT SELECT ON ALL TABLES IN SCHEMA BANK_RAW.BERKA    TO ROLE BANK_TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA BANK_RAW.BERKA TO ROLE BANK_TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA BANK_RAW.AUDIT TO ROLE BANK_TRANSFORMER;

-- Transformer creates its own schemas in the analytics database
GRANT USAGE, CREATE SCHEMA ON DATABASE BANK_ANALYTICS_DEV TO ROLE BANK_TRANSFORMER;

-- Analysts: database usage here; schema usage + SELECT are granted by dbt (grants config +
-- on-run-end hook), so access is declared in code next to the models.
GRANT USAGE ON DATABASE BANK_ANALYTICS_DEV TO ROLE BANK_ANALYST;

SHOW SCHEMAS IN DATABASE BANK_RAW;
