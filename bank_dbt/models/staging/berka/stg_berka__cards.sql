with source as (

    select * from {{ source('berka', 'card') }}

),

deduped as (

    select *
    from source
    qualify row_number() over (partition by card_id order by _loaded_at desc) = 1

)

select
    try_to_number(card_id)                              as card_id,
    try_to_number(disp_id)                              as disposition_id,
    lower(trim(card_type))                              as card_type,
    {{ berka_date('issued_on') }}                       as issued_date,
    _loaded_at
from deduped
