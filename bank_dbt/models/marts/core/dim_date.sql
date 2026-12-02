-- Calendar dimension, generated. Also the MetricFlow time spine (see _core__models.yml).
with spine as (

    {{ dbt_utils.date_spine(
        datepart="day",
        start_date="cast('1993-01-01' as date)",
        end_date="cast('2000-01-01' as date)"
    ) }}

)

select
    cast(date_day as date)                                      as date_day,
    to_number(to_char(date_day, 'YYYYMMDD'))                    as date_key,
    year(date_day)                                              as year,
    quarter(date_day)                                           as quarter,
    month(date_day)                                             as month,
    monthname(date_day)                                         as month_name,
    to_char(date_day, 'YYYY-MM')                                as year_month,
    cast(date_trunc('month', date_day) as date)                 as month_start_date,
    dayofweekiso(date_day)                                      as day_of_week_iso,
    dayofweekiso(date_day) in (6, 7)                            as is_weekend
from spine
