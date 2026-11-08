{# The model applies investor_aliases once: an alias whose target is itself an
   alias would leave rows on an intermediate key. Returns the offending rows. #}

select a.alias_key, a.canonical_key, b.canonical_key as next_key
from {{ ref('investor_aliases') }} as a
inner join {{ ref('investor_aliases') }} as b
    on a.canonical_key = b.alias_key
