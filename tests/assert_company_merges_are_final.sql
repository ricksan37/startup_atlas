{# The models apply company_merges and round_duplicates once. A record kept in
   one row and dropped in another, or missing from the source, would send rounds
   to a company that does not exist, or drop a round for good. Returns the
   offending ids. #}

with kept_companies as (

    select distinct cast(kept_company_id as uuid) as company_id
    from {{ ref('company_merges') }}

),

kept_rounds as (

    select distinct cast(kept_round_id as uuid) as round_id
    from {{ ref('round_duplicates') }}

)

select 'company' as kind, company_id as id
from kept_companies
where company_id in (select cast(company_id as uuid) from {{ ref('company_merges') }})
    or (
        company_id not in (select company_id from {{ ref('stg_funding__rounds') }})
        and company_id not in (select company_id from {{ ref('stg_funding__exits') }})
    )

union all

select 'round', round_id
from kept_rounds
where round_id in (select cast(round_id as uuid) from {{ ref('round_duplicates') }})
    or round_id not in (select round_id from {{ ref('stg_funding__rounds') }})
