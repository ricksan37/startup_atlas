{# One row per funding round, from the most recent dump only: older dumps are
   kept on disk for history but must not duplicate rounds here. #}

with source as (

    select
        *,
        cast(regexp_extract(filename, '(\d{4}-\d{2}-\d{2})', 1) as date) as dump_date
    from {{ source('funding', 'rounds') }}

),

latest_dump as (

    select * from source
    where dump_date = (select max(dump_date) from source)

),

renamed as (

    select
        id as round_id,
        company.id as company_id,

        date as round_date,
        stage,
        rawRoundType as raw_round_type,

        -- The API stores 0 when the amount was not disclosed.
        case when amountEur > 0 then amountEur end as amount_eur,
        case when amountNative > 0 then amountNative end as amount_native,
        nullif(trim(currency), '') as currency,
        fx.rate as fx_rate_to_eur,

        {{ repair_mojibake("company.name") }} as company_name,
        company.country as company_country,
        nullif(trim({{ repair_mojibake("company.city") }}), '') as company_city,
        company.founded as company_founded_year,
        company.sectors as company_sectors,
        list_transform(investors, lambda i: {{ repair_mojibake("i") }}) as investors,

        source.domain as source_domain,
        source.tier as source_tier,
        confidence,

        pageUrl as round_url,
        company.pageurl as company_url,
        dump_date

    from latest_dump

)

select * from renamed
