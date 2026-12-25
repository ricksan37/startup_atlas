{# One row per distinct city key found in funding rounds, resolved to a
   commune, a department, a region, a foreign place, or nothing. Order of
   precedence: a manual correction from the city_corrections seed, then the
   exact name match; among communes sharing a name, the most populous wins. #}

with rounds as (

    select * from {{ ref('stg_funding__rounds') }}

),

communes as (

    select * from {{ ref('stg_geo__communes') }}

),

commune_points as (

    select * from {{ ref('stg_geo__commune_points') }}

),

corrections as (

    select * from {{ ref('city_corrections') }}

),

cities as (

    select distinct {{ city_key('company_city') }} as city_key
    from rounds
    where company_city is not null

),

most_populous_by_name as (

    select
        city_key,
        first(commune_code order by population desc nulls last, commune_code) as commune_code,
        count(*) as communes_with_this_name
    from communes
    group by 1

),

departments as (

    select distinct department_code, department_name, region_code, region_name
    from communes

),

regions as (

    select distinct region_code, region_name
    from communes

),

resolved as (

    select
        cities.city_key,
        coalesce(corrections.commune_code, most_populous_by_name.commune_code) as commune_code,
        corrections.department_code as corrected_department_code,
        corrections.region_code as corrected_region_code,
        coalesce(corrections.is_foreign, false) as is_foreign,
        case
            when corrections.commune_code is not null then 'correction'
            when corrections.department_code is not null then 'department_only'
            when corrections.region_code is not null then 'region_only'
            when corrections.is_foreign then 'foreign'
            when corrections.is_unreliable then 'unreliable'
            when most_populous_by_name.communes_with_this_name = 1 then 'exact'
            when most_populous_by_name.communes_with_this_name > 1 then 'most_populous_homonym'
            else 'unmatched'
        end as match_method
    from cities
    left join corrections
        on cities.city_key = corrections.city_key
    left join most_populous_by_name
        on cities.city_key = most_populous_by_name.city_key

),

final as (

    select
        resolved.city_key,
        resolved.match_method,
        resolved.is_foreign,
        communes.commune_code,
        communes.commune_name,
        coalesce(communes.department_code, departments.department_code) as department_code,
        coalesce(communes.department_name, departments.department_name) as department_name,
        coalesce(communes.region_code, departments.region_code, regions.region_code) as region_code,
        coalesce(communes.region_name, departments.region_name, regions.region_name) as region_name,
        commune_points.latitude,
        commune_points.longitude
    from resolved
    -- Foreign, unreliable, department-only and region-only corrections carry no commune:
    -- this join leaves them null.
    left join communes
        on resolved.match_method in ('correction', 'exact', 'most_populous_homonym')
        and resolved.commune_code = communes.commune_code
    left join commune_points
        on communes.commune_code = commune_points.commune_code
    left join departments
        on resolved.corrected_department_code = departments.department_code
    left join regions
        on resolved.corrected_region_code = regions.region_code

)

select * from final
