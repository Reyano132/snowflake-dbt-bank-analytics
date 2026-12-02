-- The loan extract is re-sent in full every batch, so the latest row per loan carries its
-- current status. snap_loans keeps the history of those status changes.
with source as (

    select * from {{ source('berka', 'loan') }}

),

latest as (

    select *
    from source
    qualify row_number() over (partition by loan_id order by batch_id desc, _loaded_at desc) = 1

),

status as (

    select * from {{ ref('seed_loan_status') }}

)

select
    try_to_number(latest.loan_id)                       as loan_id,
    try_to_number(latest.account_id)                    as account_id,
    {{ berka_date('latest.granted_on') }}               as granted_date,
    try_to_decimal(latest.amount, 18, 2)                as loan_amount,
    try_to_number(latest.duration)                      as duration_months,
    try_to_decimal(latest.payments, 18, 2)              as monthly_payment,
    upper(trim(latest.status))                          as status_code,
    status.status_name,
    status.is_finished,
    status.is_default,
    try_to_date(latest.extracted_at)                    as status_as_of_date,
    latest.batch_id,
    latest._loaded_at
from latest
left join status
    on upper(trim(latest.status)) = status.status_code
