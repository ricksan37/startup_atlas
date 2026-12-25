{# One row per exit, attached to the record kept when the source holds the
   company under two. Company attributes are left out, as in
   int_rounds_consolidated. #}

with exits as (

    select * from {{ ref('stg_funding__exits') }}

),

company_merges as (

    select
        cast(company_id as uuid) as company_id,
        cast(kept_company_id as uuid) as kept_company_id
    from {{ ref('company_merges') }}

),

final as (

    select
        exits.exit_id,
        coalesce(company_merges.kept_company_id, exits.company_id) as company_id,
        exits.exit_date,
        exits.exit_type,
        exits.exit_value_eur,
        exits.acquirers
    from exits
    left join company_merges
        on exits.company_id = company_merges.company_id

)

select * from final
