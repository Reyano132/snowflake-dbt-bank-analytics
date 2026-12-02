with source as (

    select * from {{ source('berka', 'client') }}

),

deduped as (

    select *
    from source
    qualify row_number() over (partition by client_id order by _loaded_at desc) = 1

)

select
    try_to_number(client_id)                            as client_id,
    try_to_number(district_id)                          as district_id,
    {{ birth_number_gender('birth_number') }}           as gender,
    {{ birth_number_date('birth_number') }}             as birth_date,
    batch_id,
    _loaded_at
from deduped
