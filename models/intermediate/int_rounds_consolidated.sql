{# One row per real funding round: the source holds some companies under two
   records, and some rounds with them. Rounds of a merged company move to the
   record kept, and rounds listed as duplicates are dropped. Company attributes
   are left out on purpose: int_companies_joined holds the ones to use. #}

with rounds as (

    select * from {{ ref('stg_funding__rounds') }}

),

company_merges as (

    select
        cast(company_id as uuid) as company_id,
        cast(kept_company_id as uuid) as kept_company_id
    from {{ ref('company_merges') }}

),

round_duplicates as (

    select cast(round_id as uuid) as round_id
    from {{ ref('round_duplicates') }}

),

final as (

    select
        rounds.round_id,
        coalesce(company_merges.kept_company_id, rounds.company_id) as company_id,
        rounds.round_date,
        rounds.stage,
        rounds.amount_eur,
        rounds.currency,
        rounds.investors,
        rounds.source_tier,
        rounds.confidence,
        rounds.round_url
    from rounds
    left join company_merges
        on rounds.company_id = company_merges.company_id
    left join round_duplicates
        on rounds.round_id = round_duplicates.round_id
    where round_duplicates.round_id is null

)

select * from final
