{# Repair text the API stores as UTF-8 bytes read back as Mac Roman ("√©" for
   "é"). The double-encoded "√É¬©" must be replaced before the single forms,
   or it would leave a stray "Ã". Only the sequences found in the dumps are
   listed; a new one shows up as a "√" left in the text. #}
{% macro repair_mojibake(column) -%}
    replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(
        {{ column }},
        '√É¬©', 'é'),
        '√©', 'é'),
        '√®', 'è'),
        '√â', 'É'),
        '√ß', 'ç'),
        '√™', 'ê'),
        '√†', 'à'),
        '√¥', 'ô'),
        '√¢', 'â'),
        '√à', 'È'),
        '√É', 'Ã')
{%- endmacro %}

{# Key used to match a city typed in a funding round with a commune name:
   lower case, no accents, any run of non-alphanumerics as one space,
   "st" as "saint", and the postal "Cedex" suffix dropped. #}
{% macro city_key(column) -%}
    trim(regexp_replace(regexp_replace(regexp_replace(
        lower(strip_accents({{ column }})),
        '[^a-z0-9]+', ' ', 'g'),
        ' cedex.*$', ''),
        '(^| )st( |$)', '\1saint\2', 'g'))
{%- endmacro %}

{# Key used to compare a brand name from the funding source with the names
   SIRENE holds for a company: lower case, no accents or punctuation, and
   without legal forms or generic words that brands drop ("SAS", "Group"). #}
{% macro company_name_key(column) -%}
    regexp_replace(regexp_replace(regexp_replace(
        lower(strip_accents({{ column }})),
        '[^a-z0-9]+', ' ', 'g'),
        '\b(sas|sasu|sa|sarl|eurl|sca|scs|se|inc|ltd|gmbh|france|groupe|group)\b', '', 'g'),
        '\s+', '', 'g')
{%- endmacro %}
