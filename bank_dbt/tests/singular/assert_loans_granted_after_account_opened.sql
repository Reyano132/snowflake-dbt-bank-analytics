-- A loan can't be granted on an account before the account exists.
select
    loans.loan_id,
    loans.granted_date,
    accounts.opened_date
from {{ ref('fct_loans') }} as loans
inner join {{ ref('dim_accounts') }} as accounts
    on loans.account_id = accounts.account_id
where loans.granted_date < accounts.opened_date
