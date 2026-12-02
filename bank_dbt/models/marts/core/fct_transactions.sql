{{ config(
    materialized='incremental',
    incremental_strategy='merge',
    unique_key='transaction_id',
    on_schema_change='append_new_columns',
    cluster_by=['transaction_date']
) }}

/*
  Transaction fact, ~1M rows. INCREMENTAL: each run only processes rows that landed after
  the newest _loaded_at already in the table (minus an optional lookback for late data),
  and MERGEs them on transaction_id, so a re-sent transaction updates instead of duplicating.
  Clustered by transaction_date so date-filtered queries prune micro-partitions.
*/
with transactions as (

    select * from {{ ref('int_transactions__enriched') }}
    {% if is_incremental() %}
    where _loaded_at > (
        select dateadd('hour', -{{ var('incremental_lookback_hours') }}, max(_loaded_at)) from {{ this }}
    )
    {% endif %}

)

select
    transaction_id,
    account_id,
    district_id,
    region_name,
    transaction_date,
    to_number(to_char(transaction_date, 'YYYYMMDD'))            as date_key,
    transaction_month,
    transaction_type,
    operation,
    channel,
    purpose,
    amount,
    signed_amount,
    balance_after,
    partner_bank,
    partner_account,
    is_cash_withdrawal,
    is_penalty_interest,
    batch_id,
    _loaded_at,
    current_timestamp()                                         as dbt_updated_at
from transactions
