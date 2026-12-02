-- One row per client: demographics plus how many accounts they can operate / own.
with clients as (

    select * from {{ ref('int_clients__demographics') }}

),

dispositions as (

    select
        client_id,
        count(*)                                                as n_accounts,
        count_if(disposition_type = 'OWNER')                    as n_accounts_owned
    from {{ ref('stg_berka__dispositions') }}
    group by client_id

)

select
    clients.client_id,
    clients.gender,
    clients.birth_date,
    clients.age,
    clients.age_band,
    clients.district_id,
    clients.district_name,
    clients.region_name,
    coalesce(dispositions.n_accounts, 0)                        as n_accounts,
    coalesce(dispositions.n_accounts_owned, 0)                  as n_accounts_owned
from clients
left join dispositions
    on clients.client_id = dispositions.client_id
