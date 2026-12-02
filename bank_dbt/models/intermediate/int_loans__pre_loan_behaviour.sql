/*
  How did the account behave in the N months BEFORE the loan was granted?
  (N = var pre_loan_window_months.) Only data the bank had at decision time is used, so
  these features could have been used to approve or refuse the loan: no look-ahead leakage.
*/
with loans as (

    select loan_id, account_id, granted_date from {{ ref('stg_berka__loans') }}

),

monthly as (

    select * from {{ ref('int_account_monthly_balances') }}

),

window_months as (

    select
        loans.loan_id,
        monthly.*
    from loans
    inner join monthly
        on loans.account_id = monthly.account_id
       and monthly.balance_month >= dateadd('month', -{{ var('pre_loan_window_months') }}, date_trunc('month', loans.granted_date))
       and monthly.balance_month <  date_trunc('month', loans.granted_date)

)

select
    loans.loan_id,
    loans.account_id,
    count(window_months.balance_month)                          as months_observed,
    avg(window_months.avg_balance)                              as avg_balance,
    min(window_months.min_balance)                              as min_balance,
    avg(window_months.month_end_balance)                        as avg_month_end_balance,
    avg(window_months.inflow)                                   as avg_monthly_inflow,
    avg(window_months.outflow)                                  as avg_monthly_outflow,
    sum(window_months.cash_withdrawn) / nullif(sum(window_months.outflow), 0) as cash_withdrawal_share,
    coalesce(sum(window_months.penalty_charges), 0)             as penalty_interest_charges,
    coalesce(sum(iff(window_months.min_balance < 0, 1, 0)), 0)  as months_with_negative_balance
from loans
left join window_months
    on loans.loan_id = window_months.loan_id
group by loans.loan_id, loans.account_id
