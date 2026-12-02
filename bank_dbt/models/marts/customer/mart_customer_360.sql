/*
  Business question 2: who are our customers and what do they hold?
  One row per client: demographics, products held (accounts, cards, loan, standing orders),
  tenure, and money in/out over the last 12 months of data. Ends with a simple segment.
*/
with clients as (

    select * from {{ ref('int_clients__demographics') }}

),

dispositions as (

    select client_id, account_id, disposition_type from {{ ref('stg_berka__dispositions') }}

),

accounts as (

    select * from {{ ref('dim_accounts') }}

),

-- products across every account the client can operate
holdings as (

    select
        dispositions.client_id,
        count(distinct dispositions.account_id)                 as n_accounts,
        count_if(dispositions.disposition_type = 'OWNER')       as n_accounts_owned,
        min(accounts.opened_date)                               as first_account_opened,
        sum(accounts.n_cards)                                   as n_cards,
        max_by(accounts.best_card_type,
               case accounts.best_card_type when 'gold' then 3 when 'classic' then 2
                    when 'junior' then 1 else 0 end)            as best_card_type,
        boolor_agg(accounts.has_loan)                           as has_loan,
        max(accounts.loan_status)                               as loan_status,
        sum(accounts.n_standing_orders)                         as n_standing_orders
    from dispositions
    inner join accounts
        on dispositions.account_id = accounts.account_id
    group by dispositions.client_id

),

-- activity on OWNED accounts in the trailing 12 months
activity as (

    select
        dispositions.client_id,
        sum(monthly.inflow)                                     as inflow_12m,
        sum(monthly.outflow)                                    as outflow_12m,
        avg(monthly.month_end_balance)                          as avg_month_end_balance_12m,
        sum(monthly.n_transactions)                             as n_transactions_12m
    from {{ ref('int_account_monthly_balances') }} as monthly
    inner join dispositions
        on monthly.account_id = dispositions.account_id
       and dispositions.disposition_type = 'OWNER'
    where monthly.balance_month > dateadd('month', -12, '{{ var("as_of_date") }}'::date)
    group by dispositions.client_id

),

joined as (

    select
        clients.client_id,
        clients.gender,
        clients.age,
        clients.age_band,
        clients.region_name,
        clients.district_name,
        holdings.n_accounts,
        holdings.n_accounts_owned,
        holdings.first_account_opened,
        {{ months_between_dates('holdings.first_account_opened', "'" ~ var('as_of_date') ~ "'::date") }} as tenure_months,
        coalesce(holdings.n_cards, 0)                           as n_cards,
        holdings.best_card_type,
        coalesce(holdings.has_loan, false)                      as has_loan,
        holdings.loan_status,
        coalesce(holdings.n_standing_orders, 0)                 as n_standing_orders,
        coalesce(activity.inflow_12m, 0)                        as inflow_12m,
        coalesce(activity.outflow_12m, 0)                       as outflow_12m,
        activity.avg_month_end_balance_12m,
        coalesce(activity.n_transactions_12m, 0)                as n_transactions_12m
    from clients
    left join holdings
        on clients.client_id = holdings.client_id
    left join activity
        on clients.client_id = activity.client_id

)

select
    cast(client_id as number(38, 0))                            as client_id,
    cast(gender as varchar)                                     as gender,
    cast(age as number(38, 0))                                  as age,
    cast(age_band as varchar)                                   as age_band,
    cast(region_name as varchar)                                as region_name,
    cast(district_name as varchar)                              as district_name,
    cast(n_accounts as number(38, 0))                           as n_accounts,
    cast(n_accounts_owned as number(38, 0))                     as n_accounts_owned,
    cast(first_account_opened as date)                          as first_account_opened,
    cast(tenure_months as number(38, 0))                        as tenure_months,
    cast(n_cards as number(38, 0))                              as n_cards,
    cast(best_card_type as varchar)                             as best_card_type,
    cast(has_loan as boolean)                                   as has_loan,
    cast(loan_status as varchar)                                as loan_status,
    cast(n_standing_orders as number(38, 0))                    as n_standing_orders,
    cast(inflow_12m as number(18, 2))                           as inflow_12m,
    cast(outflow_12m as number(18, 2))                          as outflow_12m,
    cast(avg_month_end_balance_12m as number(18, 2))            as avg_month_end_balance_12m,
    cast(n_transactions_12m as number(38, 0))                   as n_transactions_12m,
    cast(
        case
            when best_card_type = 'gold' or avg_month_end_balance_12m >= 70000 then 'premium'
            when has_loan then 'borrower'
            when n_transactions_12m = 0 then 'dormant'
            when age < 25 then 'young'
            else 'mass market'
        end as varchar
    )                                                           as customer_segment
from joined
