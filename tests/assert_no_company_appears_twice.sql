{# Two companies with the same name, accents and punctuation aside, are usually
   one company that the source recorded twice. A warning, not an error: two real
   companies can share a name. Check each pair, then add it to company_merges. #}

{{ config(severity='warn') }}

select
    regexp_replace(lower(strip_accents(company_name)), '[^a-z0-9]', '', 'g') as name_key,
    string_agg(company_name, ' / ' order by company_id) as companies
from {{ ref('dim_companies') }}
group by 1
having count(*) > 1
