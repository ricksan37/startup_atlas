{# The model applies investor_splits without looking its keys up again: a split
   towards an alias would leave rows on an intermediate key, and a joined name
   that is also an alias would make that alias useless. Returns the offending
   rows, and any pair listed twice. #}

select splits.joined_key, splits.investor_key
from {{ ref('investor_splits') }} as splits
inner join {{ ref('investor_aliases') }} as aliases
    on aliases.alias_key in (splits.investor_key, splits.joined_key)

union all

select joined_key, investor_key
from {{ ref('investor_splits') }}
group by 1, 2
having count(*) > 1
