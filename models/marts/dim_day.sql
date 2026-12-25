{# Calendar of the semantic layer (its time spine), one row per day. The bounds
   follow the rounds, so no end date has to be extended by hand. #}

with bounds as (

    select
        min(round_date) as first_day,
        max(round_date) as last_day
    from {{ ref('int_rounds_consolidated') }}

)

select cast(unnest(generate_series(first_day, last_day, interval 1 day)) as date) as day
from bounds
