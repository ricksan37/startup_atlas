{# One row per investor after merging spelling variants. No amount invested:
   the source does not say how much each investor put into a round. #}

with round_investors as (

    select * from {{ ref('int_round_investors_normalized') }}

),

rounds as (

    select * from {{ ref('int_rounds_consolidated') }}

),

final as (

    select
        round_investors.investor_key,
        any_value(round_investors.investor_name) as investor_name,
        count(*) as rounds_count,
        count(distinct rounds.company_id) as companies_count,
        min(rounds.round_date) as first_round_date,
        max(rounds.round_date) as last_round_date,
        histogram(rounds.stage) as rounds_by_stage
    from round_investors
    inner join rounds
        on round_investors.round_id = rounds.round_id
    group by 1

)

select * from final
