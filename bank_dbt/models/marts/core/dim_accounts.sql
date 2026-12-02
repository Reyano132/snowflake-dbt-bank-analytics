with accounts as (

    select * from {{ ref('stg_berka__accounts') }}

),

districts as (

    select district_id, district_name, region_name from {{ ref('stg_berka__districts') }}

),

dispositions as (

    select * from {{ ref('stg_berka__dispositions') }}

),

owners as (

    select account_id, client_id as owner_client_id
    from dispositions
    where disposition_type = 'OWNER'
    qualify row_number() over (partition by account_id order by disposition_id) = 1

),

holders as (

    select account_id, count(*) - 1 as n_disponents
    from dispositions
    group by account_id

),

cards as (

    select
        dispositions.account_id,
        count(*)                                                as n_cards,
        -- best card on the account: gold > classic > junior
        max_by(cards.card_type,
               case cards.card_type when 'gold' then 3 when 'classic' then 2 else 1 end) as best_card_type
    from {{ ref('stg_berka__cards') }} as cards
    inner join dispositions
        on cards.disposition_id = dispositions.disposition_id
    group by dispositions.account_id

),

loans as (

    select account_id, loan_id, status_name as loan_status
    from {{ ref('stg_berka__loans') }}

),

standing_orders as (

    select account_id, count(*) as n_standing_orders, sum(amount) as standing_orders_amount
    from {{ ref('stg_berka__standing_orders') }}
    group by account_id

)

select
    accounts.account_id,
    owners.owner_client_id,
    accounts.district_id,
    districts.district_name,
    districts.region_name,
    accounts.statement_frequency,
    accounts.opened_date,
    {{ months_between_dates('accounts.opened_date', "'" ~ var('as_of_date') ~ "'::date") }} as tenure_months,
    coalesce(holders.n_disponents, 0)                           as n_disponents,
    coalesce(cards.n_cards, 0)                                  as n_cards,
    cards.best_card_type,
    loans.loan_id is not null                                   as has_loan,
    loans.loan_status,
    coalesce(standing_orders.n_standing_orders, 0)              as n_standing_orders,
    coalesce(standing_orders.standing_orders_amount, 0)         as standing_orders_amount
from accounts
left join districts
    on accounts.district_id = districts.district_id
left join owners
    on accounts.account_id = owners.account_id
left join holders
    on accounts.account_id = holders.account_id
left join cards
    on accounts.account_id = cards.account_id
left join loans
    on accounts.account_id = loans.account_id
left join standing_orders
    on accounts.account_id = standing_orders.account_id
