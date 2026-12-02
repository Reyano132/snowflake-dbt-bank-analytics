-- The snapshot must have exactly one current (open) version per loan.
select loan_id, count(*) as open_versions
from {{ ref('snap_loans') }}
where dbt_valid_to = to_timestamp_ntz('9999-12-31 23:59:59')
group by loan_id
having count(*) <> 1
