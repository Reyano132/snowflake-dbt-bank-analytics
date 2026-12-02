/*
  Business question 1: which account behaviours precede a loan default?
  One row per loan: the loan's outcome, the borrower's profile, the district's economy and
  the account's behaviour in the months BEFORE the loan (no look-ahead). Feeds the risk
  dashboard.

  risk_band is a transparent rule set, the kind a credit policy team writes down:
    high   - balance went negative or penalty interest was charged before the loan
    medium - average balance below 3 monthly instalments
    low    - everything else
*/
with loans as (

    select * from {{ ref('fct_loans') }}

),

behaviour as (

    select * from {{ ref('int_loans__pre_loan_behaviour') }}

),

clients as (

    select * from {{ ref('int_clients__demographics') }}

),

districts as (

    select * from {{ ref('dim_districts') }}

),

joined as (

    select
        loans.loan_id,
        loans.client_id,
        loans.region_name,
        districts.district_name,
        loans.granted_date,
        loans.loan_amount,
        loans.duration_months,
        loans.monthly_payment,
        loans.status_name,
        loans.is_default,
        clients.gender,
        clients.age_band,
        districts.avg_salary                                    as district_avg_salary,
        districts.unemployment_rate_96                          as district_unemployment_rate,
        behaviour.months_observed,
        behaviour.avg_balance,
        behaviour.min_balance,
        behaviour.avg_monthly_inflow,
        behaviour.avg_monthly_outflow,
        behaviour.cash_withdrawal_share,
        behaviour.penalty_interest_charges,
        behaviour.months_with_negative_balance,
        loans.monthly_payment / nullif(behaviour.avg_monthly_inflow, 0) as payment_to_income_ratio
    from loans
    left join behaviour
        on loans.loan_id = behaviour.loan_id
    left join clients
        on loans.client_id = clients.client_id
    left join districts
        on loans.district_id = districts.district_id

)

select
    cast(loan_id as number(38, 0))                              as loan_id,
    cast(client_id as number(38, 0))                            as client_id,
    cast(region_name as varchar)                                as region_name,
    cast(district_name as varchar)                              as district_name,
    cast(granted_date as date)                                  as granted_date,
    cast(loan_amount as number(18, 2))                          as loan_amount,
    cast(duration_months as number(38, 0))                      as duration_months,
    cast(monthly_payment as number(18, 2))                      as monthly_payment,
    cast(status_name as varchar)                                as status_name,
    cast(is_default as boolean)                                 as is_default,
    cast(gender as varchar)                                     as gender,
    cast(age_band as varchar)                                   as age_band,
    cast(district_avg_salary as number(38, 0))                  as district_avg_salary,
    cast(district_unemployment_rate as number(5, 2))            as district_unemployment_rate,
    cast(months_observed as number(38, 0))                      as months_observed,
    cast(avg_balance as number(18, 2))                          as avg_balance,
    cast(min_balance as number(18, 2))                          as min_balance,
    cast(avg_monthly_inflow as number(18, 2))                   as avg_monthly_inflow,
    cast(avg_monthly_outflow as number(18, 2))                  as avg_monthly_outflow,
    cast(cash_withdrawal_share as number(10, 4))                as cash_withdrawal_share,
    cast(penalty_interest_charges as number(38, 0))             as penalty_interest_charges,
    cast(months_with_negative_balance as number(38, 0))         as months_with_negative_balance,
    cast(payment_to_income_ratio as number(10, 4))              as payment_to_income_ratio,
    cast(
        case
            when min_balance < 0 or penalty_interest_charges > 0 then 'high'
            when avg_balance < 3 * monthly_payment then 'medium'
            else 'low'
        end as varchar
    )                                                           as risk_band
from joined
