with source as (

    select * from {{ source('berka', 'disp') }}

),

deduped as (

    select *
    from source
    qualify row_number() over (partition by disp_id order by _loaded_at desc) = 1

)

select
    try_to_number(disp_id)                              as disposition_id,
    try_to_number(client_id)                            as client_id,
    try_to_number(account_id)                           as account_id,
    -- some exports call the secondary user USER instead of DISPONENT
    case upper(trim(disp_type))
        when 'OWNER' then 'OWNER'
        else 'DISPONENT'
    end                                                 as disposition_type,
    _loaded_at
from deduped
