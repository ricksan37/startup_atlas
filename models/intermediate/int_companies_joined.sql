{# One row per company, whether it is known through its funding rounds, its
   exit, or both. Round attributes win when both exist: exits carry no city,
   founding year or sectors. #}

with rounds as (

    select * from {{ ref('stg_funding__rounds') }}

),

exits as (

    select * from {{ ref('stg_funding__exits') }}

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
    group by 1

),

companies_from_exits as (

    select
        company_id,
        any_value(company_name) as company_name,
        any_value(company_country) as company_country,
        any_value(company_url) as company_url
    from exits
    group by 1

),

joined as (

    select
        coalesce(r.company_id, e.company_id) as company_id,
        coalesce(r.company_name, e.company_name) as company_name,
        coalesce(r.company_country, e.company_country) as company_country,
        r.company_city,
        r.company_founded_year,
        r.company_sectors,
        coalesce(r.company_url, e.company_url) as company_url,
        r.company_id is not null as has_rounds,
        e.company_id is not null as has_exit
    from companies_from_rounds as r
    full outer join companies_from_exits as e
        on r.company_id = e.company_id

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
