{# One row per round and investor: what the investor filter of the map reads. #}

select
    round_investor_id,
    round_id,
    investor_key
from {{ ref('int_round_investors_normalized') }}
