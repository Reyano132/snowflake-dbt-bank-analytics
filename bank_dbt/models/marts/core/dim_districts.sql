select
    district_id,
    district_name,
    region_name,
    inhabitants,
    n_cities,
    urban_ratio_pct,
    avg_salary,
    unemployment_rate_95,
    unemployment_rate_96,
    unemployment_rate_96 - unemployment_rate_95                 as unemployment_change,
    entrepreneurs_per_1000,
    crimes_96,
    round(crimes_96 * 1000 / nullif(inhabitants, 0), 2)         as crimes_per_1000_inhabitants
from {{ ref('stg_berka__districts') }}
