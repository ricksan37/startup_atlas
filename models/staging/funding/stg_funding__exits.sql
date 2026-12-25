{# One row per exit, from the most recent dump only (same reason as rounds). #}

with source as (

    select
        *,
        cast(regexp_extract(filename, '(\d{4}-\d{2}-\d{2})', 1) as date) as dump_date
    from {{ source('funding', 'exits') }}

),

latest_dump as (

    select * from source
    where dump_date = (select max(dump_date) from source)

),

renamed as (

    select
        id as exit_id,
        company.id as company_id,

        date as exit_date,
        -- The API uses both spellings for the same exit type.
        case when type = 'mergers' then 'merger' else type end as exit_type,
        -- The API stores 0 when the value was not disclosed, as for rounds.
        case when valueEur > 0 then valueEur end as exit_value_eur,
        nullif(trim(currency), '') as currency,
        nullif(trim({{ repair_mojibake("acquirors") }}), '') as acquirers,
        nullif(trim(acquirorHqCountry), '') as acquirer_hq_country,

        {{ repair_mojibake("company.name") }} as company_name,
        company.country as company_country,
        company.pageurl as company_url,
        dump_date

    from latest_dump

)

select * from renamed
