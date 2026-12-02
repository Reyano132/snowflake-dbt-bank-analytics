-- Transactions with the account's district and region attached, plus behaviour flags used
-- by the monthly balance and loan-risk models.
with transactions as (

    select * from {{ ref('stg_berka__transactions') }}

),

accounts as (

    select account_id, district_id from {{ ref('stg_berka__accounts') }}

),

districts as (

    select district_id, region_name from {{ ref('stg_berka__districts') }}

)

select
    transactions.transaction_id,
    transactions.account_id,
    accounts.district_id,
    districts.region_name,
    transactions.transaction_date,
    cast(date_trunc('month', transactions.transaction_date) as date) as transaction_month,
    transactions.transaction_type,
    transactions.operation,
    transactions.channel,
    transactions.purpose,
    transactions.amount,
    transactions.signed_amount,
    transactions.balance_after,
    transactions.partner_bank,
    transactions.partner_account,
    transactions.channel = 'cash' and transactions.transaction_type = 'debit' as is_cash_withdrawal,
    coalesce(transactions.purpose = 'penalty interest', false)              as is_penalty_interest,
    transactions.batch_id,
    transactions._loaded_at
from transactions
left join accounts
    on transactions.account_id = accounts.account_id
left join districts
    on accounts.district_id = districts.district_id
