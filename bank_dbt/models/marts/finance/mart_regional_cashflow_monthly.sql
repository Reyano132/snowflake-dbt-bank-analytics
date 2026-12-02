{{ config(
    materialized='dynamic_table',
    target_lag='1 day',
    snowflake_warehouse=target.warehouse,
    refresh_mode='AUTO',
    copy_grants=false
) }}

/*
  Business question 3: how are deposits and withdrawals trending by region?
  DYNAMIC TABLE: dbt only declares the query; Snowflake keeps the result fresh (within
  target_lag) whenever fct_account_daily_balance changes, incrementally when it can.
  Inspect with:  SHOW DYNAMIC TABLES;
*/
select
    cast(date_trunc('month', balance_date) as date)             as month_start_date,
    region_name,
    sum(inflow)                                                 as deposits,
    sum(outflow)                                                as withdrawals,
    sum(net_flow)                                               as net_flow,
    sum(n_transactions)                                         as n_transactions,
    count(distinct account_id)                                  as active_accounts
from {{ ref('fct_account_daily_balance') }}
group by 1, 2
