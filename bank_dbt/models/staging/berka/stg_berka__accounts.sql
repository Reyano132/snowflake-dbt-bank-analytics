with source as (

    select * from {{ source('berka', 'account') }}

),

deduped as (

    select *
    from source
    qualify row_number() over (partition by account_id order by _loaded_at desc) = 1

),

frequency as (

    select * from {{ ref('seed_statement_frequency') }}

)

select
    try_to_number(deduped.account_id)                   as account_id,
    try_to_number(deduped.district_id)                  as district_id,
    coalesce(frequency.statement_frequency, 'unknown')  as statement_frequency,
    {{ berka_date('deduped.opened_on') }}               as opened_date,
    deduped.batch_id,
    deduped._loaded_at
from deduped
left join frequency
    on trim(deduped.frequency) = frequency.frequency_code
