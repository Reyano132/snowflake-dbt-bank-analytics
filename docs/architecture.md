# Architecture & design decisions

## Data flow

```mermaid
flowchart LR
    subgraph Source
        K[Berka dataset<br/>8 files, 1993-1998]
    end
    subgraph Ingestion
        P[prepare_batches.py<br/>quarterly extracts]
        S[(Internal stage<br/>BERKA_STAGE)]
        T[TASK_LOAD_RAW<br/>SP_LOAD_RAW / COPY INTO]
        A[TASK_AUDIT_TRANS<br/>stream-triggered audit]
    end
    subgraph BANK_RAW
        R[(8 raw tables<br/>append-only VARCHAR)]
    end
    subgraph "dbt - BANK_ANALYTICS_DEV"
        STG[staging<br/>views] --> INT[intermediate]
        STG --> SNAP[snap_loans<br/>SCD2]
        INT --> CORE[core: dims + facts<br/>incremental]
        SNAP --> CORE
        CORE --> RISK[risk marts]
        CORE --> CUST[customer 360]
        CORE --> FIN[finance<br/>dynamic table]
    end
    K --> P --> S --> T --> R
    R -.stream.-> A
    R --> STG
    RISK --> APP[Streamlit in Snowflake<br/>Loan Risk Dashboard]
    FIN --> APP
```

## Data model (marts)

```mermaid
erDiagram
    DIM_CLIENTS ||--o{ DIM_ACCOUNTS : owns
    DIM_DISTRICTS ||--o{ DIM_ACCOUNTS : "located in"
    DIM_DISTRICTS ||--o{ DIM_CLIENTS : "lives in"
    DIM_ACCOUNTS ||--o{ FCT_TRANSACTIONS : has
    DIM_ACCOUNTS ||--o{ FCT_ACCOUNT_DAILY_BALANCE : has
    DIM_ACCOUNTS ||--o| FCT_LOANS : "may have"
    DIM_DATE ||--o{ FCT_TRANSACTIONS : "date_key"
    DIM_DATE ||--o{ FCT_LOANS : "granted_date_key"
    FCT_LOANS ||--|| MART_LOAN_RISK_FEATURES : "1 row per loan"
    DIM_CLIENTS ||--|| MART_CUSTOMER_360 : "1 row per client"
```

## Layers

| Layer | Materialization | Purpose |
|---|---|---|
| `staging` | view | 1:1 with sources. Rename, type, decode Czech codes via seeds, de-duplicate on `_loaded_at`. Nothing else. |
| `intermediate` | view / table | Reusable building blocks: enriched transactions, monthly balances per account, client demographics, pre-loan behaviour. |
| `snapshots` | snapshot | `snap_loans`: SCD2 history of loan status (check strategy). |
| `marts/core` | table / incremental | Kimball star schema: `dim_date`, `dim_districts`, `dim_clients`, `dim_accounts`, `fct_transactions`, `fct_account_daily_balance`, `fct_loans`. |
| `marts/risk`, `customer`, `finance` | table / dynamic table | Business-facing marts owned by a group. |

## Decisions

**Raw is VARCHAR and append-only.** Loads never fail on a bad value; typing happens in staging
with `try_to_*`, where a failed cast becomes NULL and a `not_null` test catches it. Every row
keeps its batch, file and load time, so any mart row can be traced back to the file it came from.

**Decoding rules live in macros and are unit tested.** The birth number trick (month + 50 for
women) and the YYMMDD dates are easy to get subtly wrong, so `macros/berka.sql` holds them in
one place and a dbt unit test pins the behaviour.

**Two incremental strategies, chosen per table.**
* `fct_transactions` uses **merge** on `transaction_id`: transactions are immutable, but a
  re-sent file must not create duplicates.
* `fct_account_daily_balance` uses **delete+insert**: a late transaction changes the
  end-of-day balance of a day that was already built, so all days from the earliest new
  transaction are rebuilt rather than appended.

**Loan status history from a snapshot, not from the source.** The source only gives the current
status. The snapshot turns quarterly extracts into a history, which gives `fct_loans` a
`first_default_date`. (The dataset ships only final statuses, so `prepare_batches.py`
simulates the path there. See the README.)

**No look-ahead in risk features.** `int_loans__pre_loan_behaviour` only uses the months before
the loan was granted: the bank had exactly this information when it approved the loan. A unit
test checks that the loan month itself and older history are excluded.

**One dev database, a schema prefix per developer.** Everything builds into
`BANK_ANALYTICS_DEV`; `generate_schema_name` prefixes every schema with `DBT_DEV_SCHEMA`, so
developers and CI runs (`CI_<run id>`) never overwrite each other. The database is transient:
everything in it can be rebuilt by dbt, so fail-safe storage would be wasted money.

**Access as code.** `BANK_ANALYST` gets `SELECT` through the dbt `grants` config and schema
`USAGE` through an on-run-end hook, so permissions are reviewed in the same pull request as
the models they cover.

**Contracts on public models.** `mart_loan_risk_features` and `mart_customer_360` are
`access: public` with enforced contracts: a change to a column name or type fails the build
instead of silently breaking the dashboard.

**Cost.** XSMALL warehouses, 60-second auto-suspend, one warehouse per workload, a resource
monitor capping credits, a transient dev database, and `query_tag` on every dbt query so
cost can be attributed (`snowflake/06_performance.sql`).
