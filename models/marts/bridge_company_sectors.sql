{# One row per company and sector: a company can carry several sectors, and a
   count by sector must find it under each of them. #}

with companies as (

    select company_id, company_sectors
    from {{ ref('int_companies_joined') }}
    where company_sectors is not null

),

exploded as (

    select distinct
        company_id,
        unnest(company_sectors) as sector
    from companies

)

select
    cast(company_id as varchar) || '|' || sector as company_sector_id,
    company_id,
    sector
from exploded
