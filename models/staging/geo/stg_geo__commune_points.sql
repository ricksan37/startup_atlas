{# One row per French commune with its point on the map, from the most recent
   dump only. #}

with source as (

    select
        *,
        cast(regexp_extract(filename, '(\d{4}-\d{2}-\d{2})', 1) as date) as dump_date
    from {{ source('geo', 'commune_points') }}

),

latest_dump as (

    select * from source
    where dump_date = (select max(dump_date) from source)

),

renamed as (

    select
        code as commune_code,
        longitude,
        latitude,
        dump_date

    from latest_dump

)

select * from renamed
