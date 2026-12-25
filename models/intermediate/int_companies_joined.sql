{# One row per company, whether it is known through its funding rounds, its
   exit, or both. Round attributes win when both exist: exits carry no city,
   founding year or sectors. When the source holds a company under two records,
   the attributes come from the one kept, under the name and city set in
   company_merges; its rounds and exits come from both. #}

with rounds as (

    select * from {{ ref('stg_funding__rounds') }}

),

exits as (

    select * from {{ ref('stg_funding__exits') }}

),

consolidated_rounds as (

    select * from {{ ref('int_rounds_consolidated') }}

),

consolidated_exits as (

    select * from {{ ref('int_exits_consolidated') }}

),

company_merges as (

    select
        cast(company_id as uuid) as company_id,
        cast(kept_company_id as uuid) as kept_company_id,
        kept_company_name,
        kept_company_city
    from {{ ref('company_merges') }}

),

cities as (

    select * from {{ ref('int_cities_geocoded') }}

),

{# any_value is safe here: the source repeats the same company attributes on
   every round of a company. #}
companies_from_rounds as (

    select
        company_id,
        any_value(company_name) as company_name,
        any_value(company_country) as company_country,
        any_value(company_city) as company_city,
        any_value(company_founded_year) as company_founded_year,
        any_value(company_sectors) as company_sectors,
        any_value(company_url) as company_url
    from rounds
    where company_id not in (select company_id from company_merges)
    group by 1

),

companies_from_exits as (

    select
        company_id,
        any_value(company_name) as company_name,
        any_value(company_country) as company_country,
        any_value(company_url) as company_url
    from exits
    where company_id not in (select company_id from company_merges)
    group by 1

),

{# A company can absorb several records, each repeating its name and city. #}
kept_attributes as (

    select
        kept_company_id as company_id,
        any_value(kept_company_name) as company_name,
        any_value(nullif(kept_company_city, '')) as company_city
    from company_merges
    group by 1

),

joined as (

    select
        coalesce(r.company_id, e.company_id) as company_id,
        coalesce(kept_attributes.company_name, r.company_name, e.company_name) as company_name,
        coalesce(r.company_country, e.company_country) as company_country,
        coalesce(kept_attributes.company_city, r.company_city) as company_city,
        r.company_founded_year,
        r.company_sectors,
        coalesce(r.company_url, e.company_url) as company_url,
        coalesce(r.company_id, e.company_id)
            in (select company_id from consolidated_rounds) as has_rounds,
        coalesce(r.company_id, e.company_id)
            in (select company_id from consolidated_exits) as has_exit
    from companies_from_rounds as r
    full outer join companies_from_exits as e
        on r.company_id = e.company_id
    left join kept_attributes
        on coalesce(r.company_id, e.company_id) = kept_attributes.company_id

),

{# Geography is attached here, once, so every mart reads the same company
   attributes. #}
with_geography as (

    select
        joined.*,
        cities.match_method as city_match_method,
        cities.is_foreign as city_is_foreign,
        cities.commune_code,
        cities.commune_name,
        cities.department_code,
        cities.department_name,
        cities.region_code,
        cities.region_name,
        cities.latitude,
        cities.longitude
    from joined
    left join cities
        on {{ city_key('joined.company_city') }} = cities.city_key

)

select * from with_geography
