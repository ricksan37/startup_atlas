{# One row per searched company, with the SIRENE legal unit it is matched to,
   or the reason it is not. A candidate matches when the company's name key
   equals the key of its legal name, acronym, trade name or a shop sign. When
   several legal units match, tie-breaks keep one only if it scores strictly
   higher: active, head office in the company's commune, created before the
   first funding round. Otherwise the company goes to manual review. #}

with candidates as (

    select * from {{ ref('stg_sirene__candidates') }}
    -- Legal form 1000 is a sole trader: the legal name is a person's name, and a
    -- funded start-up is never one, so such candidates are never matched.
    where coalesce(legal_form_code, '') != '1000'

),

companies as (

    select * from {{ ref('int_companies_joined') }}

),

rounds as (

    select * from {{ ref('int_rounds_consolidated') }}

),

{# The same companies the collection script searched: every company that is
   not placed abroad. Those with no candidate have no staging row. #}
searched as (

    select company_id
    from companies
    where coalesce(city_is_foreign, false) = false

),

first_rounds as (

    select company_id, min(round_date) as first_round_date
    from rounds
    group by 1

),

keyed as (

    select
        candidates.*,
        {{ company_name_key('companies.company_name') }} as company_key,
        list_transform(
            list_filter(
                list_concat([candidates.legal_name, candidates.acronym, candidates.trade_name],
                            coalesce(candidates.shop_signs, [])),
                lambda n: n is not null),
            lambda n: {{ company_name_key('n') }}) as candidate_keys,
        companies.commune_code as company_commune_code,
        first_rounds.first_round_date
    from candidates
    inner join companies
        on candidates.company_id = companies.company_id
    left join first_rounds
        on candidates.company_id = first_rounds.company_id

),

flagged as (

    select
        *,
        list_contains(candidate_keys, company_key) as is_exact,
        length(company_key) >= 4
            and list_has_any(
                list_transform(candidate_keys, lambda c: length(c) >= 4 and (contains(c, company_key) or contains(company_key, c))),
                [true]) as is_partial,
        -- SIRENE codes Paris, Lyon and Marseille head offices by arrondissement; the atlas by commune.
        case
            when head_office_commune_code between '75101' and '75120' then '75056'
            when head_office_commune_code between '69381' and '69389' then '69123'
            when head_office_commune_code between '13201' and '13216' then '13055'
            else head_office_commune_code
        end = company_commune_code as is_same_commune,
        created_on <= first_round_date as is_created_before_first_round
    from keyed

),

exact_units as (

    select
        company_id,
        siren,
        any_value(flagged) as unit,
        (case when bool_or(is_active) then 4 else 0 end)
            + (case when bool_or(is_same_commune) then 2 else 0 end)
            + (case when bool_or(is_created_before_first_round) then 1 else 0 end) as tie_break_score
    from flagged
    where is_exact
    group by 1, 2

),

ranked_units as (

    select
        *,
        count(*) over (partition by company_id) as exact_units_count,
        row_number() over (partition by company_id order by tie_break_score desc, siren) as unit_rank,
        lead(tie_break_score) over (partition by company_id order by tie_break_score desc, siren) as runner_up_score
    from exact_units

),

chosen as (

    select
        company_id,
        exact_units_count,
        unit,
        case
            when exact_units_count = 1 then 'exact'
            when tie_break_score > runner_up_score then 'exact_tie_break'
            else 'ambiguous'
        end as exact_kind
    from ranked_units
    where unit_rank = 1

),

partial_companies as (

    select distinct company_id
    from flagged
    where is_partial and not is_exact

),

final as (

    select
        searched.company_id,
        case
            when chosen.exact_kind in ('exact', 'exact_tie_break') then chosen.exact_kind || '_' || chosen.unit.search_scope
            when chosen.exact_kind = 'ambiguous' then 'ambiguous'
            when partial_companies.company_id is not null then 'partial'
            else 'no_match'
        end as sirene_match_method,
        coalesce(chosen.exact_units_count, 0) as exact_units_count,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.siren end as siren,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.legal_name end as legal_name,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.created_on end as created_on,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.legal_form_code end as legal_form_code,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.headcount_band_code end as headcount_band_code,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.headcount_band_year end as headcount_band_year,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.is_active end as is_active,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.activity_code end as activity_code,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.head_office_address end as head_office_address,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.head_office_commune_code end as head_office_commune_code,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.head_office_latitude end as head_office_latitude,
        case when chosen.exact_kind != 'ambiguous' then chosen.unit.head_office_longitude end as head_office_longitude,
        case when chosen.exact_kind != 'ambiguous' then not chosen.unit.is_created_before_first_round end as is_created_after_first_round
    from searched
    left join chosen
        on searched.company_id = chosen.company_id
    left join partial_companies
        on searched.company_id = partial_companies.company_id

)

select
    *,
    -- A legal unit created after the company's first round is usually a homonym.
    sirene_match_method in ('ambiguous', 'partial')
        or coalesce(is_created_after_first_round, false) as needs_review
from final
