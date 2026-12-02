-- Business question 1: which pre-loan behaviours separate good loans from defaults?
-- Compile with `dbt compile -s q1_what_precedes_default` and run the SQL from target/.
select
    is_default,
    count(*)                                            as loans,
    round(avg(avg_balance), 0)                          as avg_balance,
    round(avg(min_balance), 0)                          as avg_min_balance,
    round(avg(payment_to_income_ratio), 3)              as avg_payment_to_income,
    round(avg(cash_withdrawal_share), 3)                as avg_cash_share,
    round(avg(iff(penalty_interest_charges > 0, 1, 0)), 3) as share_with_penalty_interest,
    round(avg(iff(months_with_negative_balance > 0, 1, 0)), 3) as share_with_negative_balance
from {{ ref('mart_loan_risk_features') }}
group by is_default
order by is_default;

-- How well does the rule-based risk band rank defaults?
-- select risk_band, count(*) loans, avg(iff(is_default,1,0)) default_rate
-- from {{ ref('mart_loan_risk_features') }} group by 1 order by 3 desc;
