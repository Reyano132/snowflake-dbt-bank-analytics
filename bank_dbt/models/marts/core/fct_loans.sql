-- One row per loan: terms, current status, and when it first went into default, taken from
-- the status history captured by the snap_loans snapshot.
with loans as (

    select * from {{ ref('stg_berka__loans') }}

),

accounts as (

    select account_id, owner_client_id, district_id, region_name from {{ ref('dim_accounts') }}

),

history as (

    select
        snap.loan_id,
        count(*)                                                as n_status_versions,
        min(iff(status.is_default, snap.status_as_of_date, null)) as first_default_date
    from {{ ref('snap_loans') }} as snap
    left join {{ ref('seed_loan_status') }} as status
        on snap.status_code = status.status_code
    group by snap.loan_id

)

select
    loans.loan_id,
    loans.account_id,
    accounts.owner_client_id                                    as client_id,
    accounts.district_id,
    accounts.region_name,
    loans.granted_date,
    to_number(to_char(loans.granted_date, 'YYYYMMDD'))          as granted_date_key,
    loans.loan_amount,
    loans.duration_months,
    loans.monthly_payment,
    dateadd('month', loans.duration_months, loans.granted_date) as scheduled_end_date,
    loans.status_code,
    loans.status_name,
    loans.is_finished,
    loans.is_default,
    history.first_default_date,
    coalesce(history.n_status_versions, 1)                      as n_status_versions,
    loans.status_as_of_date
from loans
left join accounts
    on loans.account_id = accounts.account_id
left join history
    on loans.loan_id = history.loan_id
