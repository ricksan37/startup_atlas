{# One row per company with the founding year that can be trusted, from the two
   sources that know it. Tech.eu gives the year of the company but fills some of
   them by default; SIRENE gives the date of the legal unit, which is matched by
   name and can be a namesake. A year is kept when both agree, or when only one
   is plausible; it is left out when they contradict each other. #}

with companies as (

    select * from {{ ref('int_companies_joined') }}

),

sirene as (

    select * from {{ ref('int_companies_sirene_matched') }}
    where not needs_review

),

first_rounds as (

    select company_id, min(year(round_date)) as first_round_year
    from {{ ref('int_rounds_consolidated') }}
    group by 1

),

candidates as (

    select
        companies.company_id,
        companies.company_founded_year as source_year,
        -- 2007 is given to far more companies than its neighbours, and SIRENE
        -- rarely confirms it: a default value, no proof on its own.
        coalesce(companies.company_founded_year != 2007, false)
            and coalesce(companies.company_founded_year <= first_rounds.first_round_year, true)
            as is_source_plausible,
        year(sirene.created_on) as sirene_year,
        -- A funded start-up is a share company (SAS, SA...) and raises money in
        -- its first years: an older unit is often a namesake, or a holding.
        left(sirene.legal_form_code, 2) in ('55', '56', '57')
            and first_rounds.first_round_year - year(sirene.created_on) between 0 and 10
            as is_sirene_plausible
    from companies
    left join sirene
        on companies.company_id = sirene.company_id
    left join first_rounds
        on companies.company_id = first_rounds.company_id

),

compared as (

    select
        *,
        case
            -- One year apart is an agreement: a company often starts before its
            -- legal unit exists.
            when abs(source_year - sirene_year) <= 1 then 'confirmed'
            when is_source_plausible and is_sirene_plausible then 'conflicting'
            when is_sirene_plausible then 'sirene_only'
            when is_source_plausible then 'tech_eu_only'
            else 'unknown'
        end as founded_year_status
    from candidates

)

select
    company_id,
    case
        when founded_year_status in ('confirmed', 'sirene_only') then sirene_year
        when founded_year_status = 'tech_eu_only' then source_year
    end as founded_year,
    founded_year_status
from compared
