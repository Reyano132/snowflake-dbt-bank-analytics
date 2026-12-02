with source as (

    select * from {{ source('berka', 'district') }}

),

deduped as (

    select *
    from source
    qualify row_number() over (partition by district_id order by _loaded_at desc) = 1

)

select
    try_to_number(district_id)                          as district_id,
    trim(district_name)                                 as district_name,
    initcap(trim(region))                               as region_name,
    try_to_number(inhabitants)                          as inhabitants,
    try_to_number(n_cities)                             as n_cities,
    try_to_decimal(urban_ratio, 5, 1)                   as urban_ratio_pct,
    try_to_number(avg_salary)                           as avg_salary,
    try_to_decimal(unemployment_rate_95, 5, 2)          as unemployment_rate_95,
    try_to_decimal(unemployment_rate_96, 5, 2)          as unemployment_rate_96,
    try_to_number(entrepreneurs_per_1000)               as entrepreneurs_per_1000,
    try_to_number(crimes_95)                            as crimes_95,
    try_to_number(crimes_96)                            as crimes_96,
    _loaded_at
from deduped
