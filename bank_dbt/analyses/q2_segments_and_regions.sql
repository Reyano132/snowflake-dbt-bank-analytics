-- Business questions 2 and 3: customer segments by region, and the cash-flow trend.
select
    region_name,
    customer_segment,
    count(*)                                            as clients,
    round(avg(tenure_months), 1)                        as avg_tenure_months,
    round(avg(n_cards), 2)                              as cards_per_client,
    round(avg(avg_month_end_balance_12m), 0)            as avg_balance_12m
from {{ ref('mart_customer_360') }}
group by 1, 2
order by 1, 3 desc;

-- select month_start_date, region_name, deposits, withdrawals, net_flow
-- from {{ ref('mart_regional_cashflow_monthly') }} order by 1, 2;
