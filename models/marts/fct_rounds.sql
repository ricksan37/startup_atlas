{# One row per funding round, widened with the company attributes the
   cockpit's timeline filters on, so it needs no join at display time. The
   company attributes come from int_companies_joined, like dim_companies. #}

with rounds as (

    select * from {{ ref('int_rounds_consolidated') }}

),

companies as (

    select * from {{ ref('int_companies_joined') }}

),

round_investors as (

    select * from {{ ref('int_round_investors_normalized') }}

),

investor_counts as (

    select
        round_id,
        count(*) as investors_count
    from round_investors
    group by 1

),

final as (

    select
        rounds.round_id,
        rounds.company_id,
        rounds.round_date,
        rounds.stage,
        rounds.amount_eur,
        rounds.currency,
        coalesce(investor_counts.investors_count, 0) as investors_count,
        rounds.source_tier,
        rounds.confidence,
        rounds.round_url,

        companies.company_name,
        companies.company_sectors,
        companies.company_founded_year,
        companies.company_city,
        companies.commune_code,
        companies.department_code,
        companies.department_name,
        companies.region_code,
        companies.region_name,
        companies.city_is_foreign,
        companies.has_exit as company_has_exit
    from rounds
    inner join companies
        on rounds.company_id = companies.company_id
    left join investor_counts
        on rounds.round_id = investor_counts.round_id

)

select * from final
