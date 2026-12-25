{# One row per company with its funding and exit summary, read as is by the
   map: dots, lists and company card. #}

with companies as (

    select * from {{ ref('int_companies_joined') }}

),

rounds as (

    select * from {{ ref('int_rounds_consolidated') }}

),

exits as (

    select * from {{ ref('int_exits_consolidated') }}

),

founding_years as (

    select * from {{ ref('int_companies_founding_year') }}

),

round_summary as (

    select
        company_id,
        count(*) as rounds_count,
        count(amount_eur) as disclosed_rounds_count,
        min(round_date) as first_round_date,
        max(round_date) as last_round_date,
        {# Same-day rounds are ordered by amount, then id, so the result is
           stable from one build to the next. #}
        first(stage order by round_date desc, amount_eur desc nulls last, round_id) as last_round_stage,
        sum(amount_eur) as disclosed_raised_eur,
        max(amount_eur) as largest_round_eur
    from rounds
    group by 1

),

latest_exit as (

    select
        company_id,
        first(exit_type order by exit_date desc, exit_id) as exit_type,
        max(exit_date) as exit_date,
        first(acquirers order by exit_date desc, exit_id) as exit_acquirers
    from exits
    group by 1

),

final as (

    select
        companies.company_id,
        companies.company_name,
        companies.company_country,
        companies.company_city,
        founding_years.founded_year,
        founding_years.founded_year_status,
        companies.company_sectors,
        companies.company_url,
        companies.has_rounds,
        companies.has_exit,

        companies.city_match_method,
        companies.city_is_foreign,
        companies.commune_code,
        companies.commune_name,
        companies.department_code,
        companies.department_name,
        companies.region_code,
        companies.region_name,
        companies.latitude,
        companies.longitude,

        coalesce(round_summary.rounds_count, 0) as rounds_count,
        coalesce(round_summary.disclosed_rounds_count, 0) as disclosed_rounds_count,
        round_summary.first_round_date,
        round_summary.last_round_date,
        round_summary.last_round_stage,
        round_summary.disclosed_raised_eur,
        -- A total is complete only when every round has a known amount.
        round_summary.rounds_count > 0
            and round_summary.disclosed_rounds_count = round_summary.rounds_count
            as is_raised_total_complete,
        round_summary.largest_round_eur,
        latest_exit.exit_type,
        latest_exit.exit_date,
        latest_exit.exit_acquirers
    from companies
    left join founding_years
        on companies.company_id = founding_years.company_id
    left join round_summary
        on companies.company_id = round_summary.company_id
    left join latest_exit
        on companies.company_id = latest_exit.company_id

)

select * from final
