with source as (

    select * from {{ source('berka', 'trans') }}

),

deduped as (

    select *
    from source
    qualify row_number() over (partition by trans_id order by _loaded_at desc) = 1

),

types as (

    select * from {{ ref('seed_transaction_types') }}

),

operations as (

    select * from {{ ref('seed_operations') }}

),

purposes as (

    select * from {{ ref('seed_k_symbols') }}

)

select
    try_to_number(deduped.trans_id)                     as transaction_id,
    try_to_number(deduped.account_id)                   as account_id,
    {{ berka_date('deduped.trans_date') }}              as transaction_date,
    types.type_name                                     as transaction_type,
    coalesce(operations.operation_name, 'other')        as operation,
    coalesce(operations.channel, 'other')               as channel,
    try_to_decimal(deduped.amount, 18, 2)               as amount,
    try_to_decimal(deduped.amount, 18, 2) * types.direction as signed_amount,
    try_to_decimal(deduped.balance, 18, 2)              as balance_after,
    purposes.purpose,
    nullif(trim(deduped.partner_bank), '')              as partner_bank,
    -- some exports store account numbers as floats, e.g. 41403269.0
    nullif(split_part(trim(deduped.partner_account), '.', 1), '') as partner_account,
    deduped.batch_id,
    deduped._loaded_at
from deduped
left join types
    on trim(deduped.trans_type) = types.type_code
left join operations
    on trim(deduped.operation) = operations.operation_code
left join purposes
    on trim(deduped.k_symbol) = purposes.k_symbol_code
