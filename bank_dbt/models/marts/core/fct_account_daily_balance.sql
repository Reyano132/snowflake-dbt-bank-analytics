{{ config(
    materialized='incremental',
    incremental_strategy='delete+insert',
    unique_key=['account_id', 'balance_date'],
    cluster_by=['balance_date']
) }}

/*
  One row per account per day with activity: daily flows and end-of-day balance.
  INCREMENTAL with DELETE+INSERT: when new transactions land, every day from the earliest
  new transaction date onwards is recomputed in full (delete the old rows for those keys,
  insert the fresh ones). That stays correct even if a late transaction lands on a day that
  was already built, which a plain append would get wrong.
*/
with transactions as (

    select * from {{ ref('int_transactions__enriched') }}
    {% if is_incremental() %}
    where transaction_date >= (
        select coalesce(min(transaction_date), '9999-12-31'::date)
        from {{ ref('int_transactions__enriched') }}
        where _loaded_at > (select max(_loaded_at) from {{ this }})
    )
    {% endif %}

),

daily as (

    select
        account_id,
        any_value(region_name)                                  as region_name,
        transaction_date                                        as balance_date,
        count(*)                                                as n_transactions,
        sum(iff(signed_amount > 0, signed_amount, 0))           as inflow,
        sum(iff(signed_amount < 0, -signed_amount, 0))          as outflow,
        sum(signed_amount)                                      as net_flow,
        max(_loaded_at)                                         as _loaded_at
    from transactions
    group by account_id, transaction_date

),

end_of_day as (

    select
        account_id,
        transaction_date                                        as balance_date,
        balance_after                                           as end_of_day_balance
    from transactions
    qualify row_number() over (
        partition by account_id, transaction_date order by transaction_id desc
    ) = 1

)

select
    daily.account_id,
    daily.region_name,
    daily.balance_date,
    daily.n_transactions,
    daily.inflow,
    daily.outflow,
    daily.net_flow,
    end_of_day.end_of_day_balance,
    daily._loaded_at
from daily
inner join end_of_day
    on daily.account_id = end_of_day.account_id
   and daily.balance_date = end_of_day.balance_date
