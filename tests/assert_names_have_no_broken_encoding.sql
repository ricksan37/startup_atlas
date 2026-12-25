{# repair_mojibake lists the broken sequences seen so far, so a new dump can
   bring one it does not know. Returns every name shown on the map that still
   holds a trace of one: add its sequence to the macro. #}

with names as (

    select 'company' as kind, company_name as name from {{ ref('dim_companies') }}
    union all
    select 'city', company_city from {{ ref('dim_companies') }}
    union all
    select 'investor', investor_name from {{ ref('dim_investors') }}

)

select kind, name
from names
-- Leftovers of a wrong decoding, then HTML entities such as "&#039;".
where regexp_matches(name, '[√‚Ã¬]|&#?[a-z0-9]+;')
