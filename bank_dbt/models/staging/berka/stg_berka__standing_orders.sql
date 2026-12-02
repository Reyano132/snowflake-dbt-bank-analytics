with source as (

    select * from {{ source('berka', 'standing_order') }}

),

deduped as (

    select *
    from source
    qualify row_number() over (partition by order_id order by _loaded_at desc) = 1

),

purposes as (

    select * from {{ ref('seed_k_symbols') }}

)

select
    try_to_number(deduped.order_id)                     as standing_order_id,
    try_to_number(deduped.account_id)                   as account_id,
    nullif(trim(deduped.bank_to), '')                   as recipient_bank,
    nullif(trim(deduped.account_to), '')                as recipient_account,
    try_to_decimal(deduped.amount, 18, 2)               as amount,
    coalesce(purposes.purpose, 'other')                 as purpose,
    deduped._loaded_at
from deduped
left join purposes
    on trim(deduped.k_symbol) = purposes.k_symbol_code
