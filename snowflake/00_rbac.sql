/* =====================================================================================
   00 - ROLE-BASED ACCESS CONTROL
   Run as: ACCOUNTADMIN (or USERADMIN + SECURITYADMIN)
   -------------------------------------------------------------------------------------
   Every project role is prefixed BANK_ so this project can live in the same account as
   other projects without sharing privileges.

       SYSADMIN
         └── BANK_ADMIN               owns databases and warehouses
               ├── BANK_LOADER        stages + COPY INTO + tasks on BANK_RAW
               ├── BANK_TRANSFORMER   dbt: reads BANK_RAW, builds BANK_ANALYTICS_DEV
               └── BANK_ANALYST       read-only access to the marts (dashboard, ad-hoc SQL)
   ===================================================================================== */

USE ROLE USERADMIN;

CREATE ROLE IF NOT EXISTS BANK_ADMIN         COMMENT = 'Owner of the bank analytics project';
CREATE ROLE IF NOT EXISTS BANK_LOADER        COMMENT = 'Loads raw files into BANK_RAW';
CREATE ROLE IF NOT EXISTS BANK_TRANSFORMER   COMMENT = 'dbt transformation role';
CREATE ROLE IF NOT EXISTS BANK_ANALYST       COMMENT = 'Read-only access to the marts';

USE ROLE SECURITYADMIN;

GRANT ROLE BANK_LOADER       TO ROLE BANK_ADMIN;
GRANT ROLE BANK_TRANSFORMER  TO ROLE BANK_ADMIN;
GRANT ROLE BANK_ANALYST      TO ROLE BANK_ADMIN;
GRANT ROLE BANK_ADMIN        TO ROLE SYSADMIN;

-- Grant every project role to yourself so you can switch between them
SET my_user = CURRENT_USER();
GRANT ROLE BANK_ADMIN        TO USER IDENTIFIER($my_user);
GRANT ROLE BANK_LOADER       TO USER IDENTIFIER($my_user);
GRANT ROLE BANK_TRANSFORMER  TO USER IDENTIFIER($my_user);
GRANT ROLE BANK_ANALYST      TO USER IDENTIFIER($my_user);

USE ROLE ACCOUNTADMIN;
GRANT CREATE DATABASE      ON ACCOUNT TO ROLE BANK_ADMIN;
GRANT CREATE WAREHOUSE     ON ACCOUNT TO ROLE BANK_ADMIN;
GRANT EXECUTE TASK         ON ACCOUNT TO ROLE BANK_LOADER;
GRANT EXECUTE MANAGED TASK ON ACCOUNT TO ROLE BANK_LOADER;
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE BANK_ADMIN;   -- ACCOUNT_USAGE (06)

/* -------------------------------------------------------------------------------------
   KEY-PAIR AUTHENTICATION (dbt, the Snowflake CLI and CI use it; no passwords anywhere)
     openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out rsa_key.p8 -nocrypt
     openssl rsa -in rsa_key.p8 -pubout -out rsa_key.pub
   Paste the public key body (without BEGIN/END lines) below. Never commit rsa_key.p8.
   ------------------------------------------------------------------------------------- */
-- ALTER USER IDENTIFIER($my_user) SET RSA_PUBLIC_KEY = 'MIIBIjANBgkqh...';

SHOW GRANTS TO ROLE BANK_ADMIN;
