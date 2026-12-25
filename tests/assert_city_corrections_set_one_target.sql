{# Each correction must resolve to exactly one kind of place, as its seed
   description states; int_cities_geocoded relies on it to pick match_method.
   Returns the rows that set none or several. #}

select *
from {{ ref('city_corrections') }}
where (commune_code is not null)::int
    + (department_code is not null)::int
    + (region_code is not null)::int
    + coalesce(is_foreign, false)::int
    + coalesce(is_unreliable, false)::int != 1
