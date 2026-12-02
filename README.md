# Retail Bank Analytics — Snowflake + dbt

![dbt](https://img.shields.io/badge/dbt-1.10-FF694B?logo=dbt&logoColor=white)
![Snowflake](https://img.shields.io/badge/Snowflake-29B5E8?logo=snowflake&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.11-3776AB?logo=python&logoColor=white)
![CI](https://img.shields.io/badge/CI-GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)

An end-to-end analytics platform for a retail bank, built on **Snowflake** and **dbt** with
real anonymised banking data: **~1 million transactions, 4,500 accounts, 5,300 clients and
682 loans** from a Czech bank (1993–1998).

It goes from raw files to tested marts and a dashboard: incremental loads, change data
capture, SCD2 history, a dynamic table, data contracts, 115 data tests, unit tests and CI.

## The business problem

The bank's data sits in eight files from its core system, in Czech, with dates as `YYMMDD`
numbers and birth date and gender packed into one "birth number". The bank wants to know:

1. **Credit risk:** which account behaviours precede a loan default?
2. **Customer 360:** who are our clients, what products do they hold, which segment are they in?
3. **Cash flow:** how are deposits and withdrawals trending in each region?

## Architecture

```mermaid
flowchart LR
    F[Quarterly extracts<br/>CSV] --> S[(Snowflake<br/>internal stage)]
    S -->|COPY INTO<br/>task + stored proc| R[(BANK_RAW<br/>append-only)]
    R -->|stream| AU[load audit]
    R --> STG[dbt staging]
    STG --> INT[intermediate]
    STG --> SN[snapshot<br/>loan status SCD2]
    INT --> M[core star schema<br/>incremental facts]
    SN --> M
    M --> RK[risk marts]
    M --> C3[customer 360]
    M --> DT[finance<br/>dynamic table]
    RK --> APP[Streamlit in Snowflake<br/>dashboard]
    DT --> APP
```

More detail, the data model and the reasoning behind each design choice:
[docs/architecture.md](docs/architecture.md).


![Lineage graph](docs/screenshots/lineage.png)
![Dashboard](docs/screenshots/dashboard_risk.png)

## What's inside

### Snowflake ([`snowflake/`](snowflake))

| Script | Shows |
|---|---|
| [00_rbac.sql](snowflake/00_rbac.sql) | Role hierarchy (admin, loader, transformer, analyst), key-pair auth |
| [01_warehouses_resource_monitor.sql](snowflake/01_warehouses_resource_monitor.sql) | One XSMALL warehouse per workload, auto-suspend, resource monitor, statement timeout |
| [02_databases_schemas.sql](snowflake/02_databases_schemas.sql) | RAW database + transient DEV analytics database, future grants |
| [03_stage_file_formats_raw_tables.sql](snowflake/03_stage_file_formats_raw_tables.sql) | File format, internal stage, append-only raw tables with lineage columns, idempotent `COPY INTO` in a stored procedure |
| [04_streams_tasks.sql](snowflake/04_streams_tasks.sql) | Stream (CDC) + task graph: scheduled load, stream-triggered audit |
| [05_time_travel_clone.sql](snowflake/05_time_travel_clone.sql) | Zero-copy clone, time travel restore, UNDROP |
| [06_performance.sql](snowflake/06_performance.sql) | Clustering, pruning, search optimization, cost and slow-query analysis |

### dbt ([`bank_dbt/`](bank_dbt))

| Feature | Where |
|---|---|
| Sources with freshness checks | `models/staging/berka/_berka__sources.yml` |
| Seeds translating Czech codes | `seeds/` |
| Staging → intermediate → marts (Kimball star schema) | `models/` |
| Incremental **merge** and **delete+insert** | `fct_transactions`, `fct_account_daily_balance` |
| Snapshot (SCD2, check strategy) | `snapshots/snap_loans.yml` |
| Dynamic table | `mart_regional_cashflow_monthly` |
| 115 data tests: generic, `dbt_utils`, `dbt_expectations`, custom generic, singular (ledger balance reconciliation) | `*.yml`, `tests/` |
| Unit tests | `_berka__unit_tests.yml`, `_intermediate__unit_tests.yml` |
| Model contracts + groups + access (public / private) | `_risk__models.yml`, `_customer__models.yml`, `_groups.yml` |
| Grants as code, `query_tag` on every query | `macros/grants.sql`, `dbt_project.yml` |
| Run audit log (on-run-start / on-run-end hooks) | `macros/run_audit.sql` |
| Semantic layer: 7 metrics incl. default rate | `models/semantic/_semantic_models.yml` |
| Exposures, selectors, analyses | `models/exposures.yml`, `selectors.yml`, `analyses/` |
| Schema-per-developer (and per CI run) in the dev database | `profiles.yml`, `macros/generate_schema_name.sql` |

### CI ([`.github/workflows/dbt_ci.yml`](.github/workflows/dbt_ci.yml))

* Every push and pull request: `sqlfluff lint` + `dbt parse` (no warehouse needed).
* When Snowflake secrets are configured: `dbt build` into throw-away `CI_<run id>` schemas in
  the dev database, then drop them.

## Run it yourself

**Prerequisites:** a Snowflake account (the free trial works; search optimization in `06`
needs Enterprise edition, which trials are) and Python 3.10–3.12.

1. **Data.** Download the Berka dataset (search Kaggle for "Berka dataset" / "PKDD'99
   financial data"; also published by the CTU relational dataset repository) and put the
   8 files (`account`, `card`, `client`, `disp`, `district`, `loan`, `order`, `trans`,
   `.asc` or `.csv`) in `data/raw/`.

2. **Python**
   ```powershell
   py -3.11 -m venv .venv
   ```
   ```powershell
   .\.venv\Scripts\Activate.ps1
   ```
   ```powershell
   python -m pip install -r requirements.txt
   ```

3. **Snowflake setup.** Run `snowflake/00` to `03` in a Snowsight worksheet (or
   `snow sql -f <file> -c bank`). Set up key-pair auth as described in `00_rbac.sql`.

4. **Connections.** Add a `bank` connection (role `BANK_LOADER`, warehouse `BANK_LOAD_WH`,
   `authenticator = "SNOWFLAKE_JWT"`) to `%USERPROFILE%\.snowflake\config.toml`. Copy
   `scripts/set_env.example.ps1` to `scripts/set_env.ps1`, fill it in, and load it:
   ```powershell
   . .\scripts\set_env.ps1
   ```

5. **Prepare and load the initial batch**
   ```powershell
   python scripts/prepare_batches.py
   ```
   ```powershell
   .\scripts\upload_batch.ps1 -Batch 0
   ```

6. **Build**
   ```powershell
   cd bank_dbt
   ```
   ```powershell
   dbt deps
   ```
   ```powershell
   dbt build
   ```
   ```powershell
   dbt docs generate
   ```
   ```powershell
   dbt docs serve
   ```

7. **Simulate scheduled loads, one quarter at a time** (batches 1–8). Each run lands the next
   extract, checks freshness and runs `dbt build`; watch `fct_transactions` grow by MERGE and
   `snap_loans` record loans going from "running OK" into default.
   ```powershell
   cd ..
   ```
   ```powershell
   .\scripts\run_batch.ps1 -Batch 1
   ```

   Everything lands in `BANK_ANALYTICS_DEV`, in schemas prefixed with your `DBT_DEV_SCHEMA`
   (default `dbt_dev`): `DBT_DEV_STAGING`, `DBT_DEV_MARTS`, `DBT_DEV_SNAPSHOTS` ...

8. **Explore Snowflake features.** Run `snowflake/05_time_travel_clone.sql` and
   `06_performance.sql` against the marts you just built.

9. **Dashboard.** In Snowsight go to Projects > Streamlit > + Streamlit App (role
   `BANK_ADMIN`, warehouse `BANK_BI_WH`, location `BANK_ANALYTICS_DEV.PUBLIC`) and paste
   [`streamlit/loan_risk_app.py`](streamlit/loan_risk_app.py). It has three tabs (loan risk,
   customers, cash flow) with region and year filters, and reads `BANK_ANALYTICS_DEV.DBT_DEV_MARTS`.

**CI secrets** (optional, for the build job): `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`,
`SNOWFLAKE_PRIVATE_KEY` (contents of the `.p8` file).

**Cost hygiene:** suspend the tasks (end of `04`), drop search optimization (end of `06`),
and the resource monitor caps spend at 20 credits a month.

## About the data

The Berka dataset was released for the PKDD'99 Discovery Challenge: real, anonymised data from
a Czech bank. The source only contains each loan's **final** status, so
`prepare_batches.py` simulates the path there across the quarterly batches
(a loan that ended unpaid shows "running OK", then "in debt", then "finished, unpaid") so the
snapshot has a realistic history to capture. Everything else is the original data.
