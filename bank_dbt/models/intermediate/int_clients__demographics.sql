with clients as (

    select * from {{ ref('stg_berka__clients') }}

),

districts as (

    select * from {{ ref('stg_berka__districts') }}

),

aged as (

    select
        clients.client_id,
        clients.gender,
        clients.birth_date,
        floor({{ months_between_dates('clients.birth_date', "'" ~ var('as_of_date') ~ "'::date") }} / 12) as age,
        clients.district_id,
        districts.district_name,
        districts.region_name,
        districts.avg_salary                                    as district_avg_salary,
        districts.unemployment_rate_96                          as district_unemployment_rate
    from clients
    left join districts
        on clients.district_id = districts.district_id

)

select
    *,
    case
        when age < 25 then '18-24'
        when age < 35 then '25-34'
        when age < 50 then '35-49'
        when age < 65 then '50-64'
        else '65+'
    end                                                         as age_band
from aged
