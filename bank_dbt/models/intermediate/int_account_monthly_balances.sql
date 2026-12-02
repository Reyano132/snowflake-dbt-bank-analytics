{{ config(materialized='table') }}

-- One row per account per month with activity: flows, balance statistics and risk signals.
-- A table, not a view: three downstream models aggregate it over different windows.
with transactions as (

    select * from {{ ref('int_transactions__enriched') }}

),

monthly as (

    select
        account_id,
        transaction_month                                       as balance_month,
        count(*)                                                as n_transactions,
        sum(iff(signed_amount > 0, signed_amount, 0))           as inflow,
        sum(iff(signed_amount < 0, -signed_amount, 0))          as outflow,
        sum(iff(is_cash_withdrawal, amount, 0))                 as cash_withdrawn,
        sum(iff(is_penalty_interest, 1, 0))                     as penalty_charges,
        min(balance_after)                                      as min_balance,
        avg(balance_after)                                      as avg_balance
    from transactions
    group by account_id, transaction_month

),

month_end as (

    select
        account_id,
        transaction_month                                       as balance_month,
        balance_after                                           as month_end_balance
    from transactions
    qualify row_number() over (
        partition by account_id, transaction_month
        order by transaction_date desc, transaction_id desc
    ) = 1

)

select
    monthly.account_id,
    monthly.balance_month,
    monthly.n_transactions,
    monthly.inflow,
    monthly.outflow,
    monthly.inflow - monthly.outflow                            as net_flow,
    monthly.cash_withdrawn,
    monthly.penalty_charges,
    monthly.min_balance,
    monthly.avg_balance,
    month_end.month_end_balance
from monthly
inner join month_end
    on monthly.account_id = month_end.account_id
   and monthly.balance_month = month_end.balance_month
