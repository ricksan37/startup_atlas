{# One row per French commune, from the most recent dump only. #}

with source as (

    select
        *,
        cast(regexp_extract(filename, '(\d{4}-\d{2}-\d{2})', 1) as date) as dump_date
    from {{ source('geo', 'communes') }}

),

latest_dump as (

    select * from source
    where dump_date = (select max(dump_date) from source)

),

renamed as (

    select
        code as commune_code,
        nom as commune_name,
        {{ city_key('nom') }} as city_key,
        codeDepartement as department_code,
        departement.nom as department_name,
        codeRegion as region_code,
        region.nom as region_name,
        population,
        -- GeoJSON stores a point as [longitude, latitude].
        centre.coordinates[1] as longitude,
        centre.coordinates[2] as latitude,
        dump_date

    from latest_dump

)

select * from renamed
