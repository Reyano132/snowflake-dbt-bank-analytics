{{ config(severity='warn', warn_if='>0', error_if='>5000') }}

/*
  Ledger integrity: for every transaction,
      previous balance + signed amount = balance reported after the transaction.
  The source gives transactions a date but no time, so when an account has several
  transactions on one day their order is ambiguous (we use transaction_id). A handful of
  mismatches on such days is expected, hence severity warn; thousands would mean the
  sign mapping in seed_transaction_types is wrong, and the test errors.
*/
with ordered as (

    select
        account_id,
        transaction_id,
        transaction_date,
        signed_amount,
        balance_after,
        lag(balance_after) over (
            partition by account_id order by transaction_date, transaction_id
        ) as previous_balance
    from {{ ref('fct_transactions') }}

)

select *
from ordered
where abs(coalesce(previous_balance, 0) + signed_amount - balance_after) > 0.01
