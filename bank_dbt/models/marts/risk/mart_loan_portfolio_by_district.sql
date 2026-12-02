-- Loan book by district: exposure, default rate and the district's economy side by side.
with loans as (

    select * from {{ ref('fct_loans') }}

),

districts as (

    select * from {{ ref('dim_districts') }}

)

select
    districts.district_id,
    districts.district_name,
    districts.region_name,
    districts.avg_salary,
    districts.unemployment_rate_96,
    count(loans.loan_id)                                        as n_loans,
    coalesce(sum(loans.loan_amount), 0)                         as total_loan_amount,
    count_if(loans.is_default)                                  as n_defaulted,
    coalesce(sum(iff(loans.is_default, loans.loan_amount, 0)), 0) as defaulted_amount,
    round(count_if(loans.is_default) / nullif(count(loans.loan_id), 0), 4) as default_rate,
    round(sum(iff(loans.is_default, loans.loan_amount, 0))
          / nullif(sum(loans.loan_amount), 0), 4)               as default_rate_by_amount
from districts
left join loans
    on districts.district_id = loans.district_id
group by 1, 2, 3, 4, 5
