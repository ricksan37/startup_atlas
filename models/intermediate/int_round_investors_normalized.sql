{# One row per round and investor, after merging spelling variants: first an
   automatic key (case, accents, spaces and punctuation removed), then the
   manual merges of the investor_aliases seed. A name that joins several
   investors ("Omnes Capital et Axeleo Capital") gives one row for each, listed
   in the investor_splits seed. An investor cited twice in the same round under
   two spellings counts once. #}

with rounds as (

    select round_id, investors from {{ ref('int_rounds_consolidated') }}

),

aliases as (

    select * from {{ ref('investor_aliases') }}

),

splits as (

    select * from {{ ref('investor_splits') }}

),

display_names as (

    select * from {{ ref('investor_display_names') }}

),

exploded as (

    select
        round_id,
        unnest(investors) as investor_name_raw
    from rounds

),

keyed as (

    select
        round_id,
        investor_name_raw,
        regexp_replace(lower(strip_accents(investor_name_raw)), '[^a-z0-9]', '', 'g') as raw_key
    from exploded

),

aliased as (

    select
        keyed.round_id,
        keyed.investor_name_raw,
        coalesce(splits.investor_key, aliases.canonical_key, keyed.raw_key) as investor_key,
        splits.investor_key is not null as is_split
    from keyed
    -- One row per investor of a joined name: this join is meant to multiply rows.
    left join splits
        on keyed.raw_key = splits.joined_key
    left join aliases
        on keyed.raw_key = aliases.alias_key
    -- A name made only of punctuation leaves an empty key: it names nobody.
    where keyed.raw_key != ''

),

spelling_counts as (

    select
        investor_key,
        investor_name_raw,
        count(*) as mentions
    from aliased
    -- A joined name must never become the display name of one of its investors.
    where not is_split
    group by 1, 2

),

{# Ties on mentions are broken alphabetically so the chosen name is stable
   from one build to the next. #}
most_frequent_spelling as (

    select
        investor_key,
        first(investor_name_raw order by mentions desc, investor_name_raw asc) as frequent_name
    from spelling_counts
    group by 1

),

deduplicated as (

    select distinct round_id, investor_key
    from aliased

),

final as (

    select
        cast(deduplicated.round_id as varchar) || '|' || deduplicated.investor_key as round_investor_id,
        deduplicated.round_id,
        deduplicated.investor_key,
        coalesce(display_names.display_name, most_frequent_spelling.frequent_name) as investor_name
    from deduplicated
    -- An investor cited only in a joined name has no spelling of its own: its
    -- name comes from the display names seed, and a test fails when it is missing.
    left join most_frequent_spelling
        on deduplicated.investor_key = most_frequent_spelling.investor_key
    left join display_names
        on deduplicated.investor_key = display_names.investor_key

)

select * from final
