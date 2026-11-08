{# One row per company searched and SIRENE candidate, from the most recent
   dump. Companies with no candidate have no row here. #}

with source as (

    select
        *,
        cast(regexp_extract(filename, '(\d{4}-\d{2}-\d{2})', 1) as date) as dump_date
    from {{ source('sirene', 'sirene_search') }}

),

latest_dump as (

    select * from source
    where dump_date = (select max(dump_date) from source)

),

exploded as (

    select
        company_id,
        search_scope,
        unnest(candidates) as candidate,
        -- Parallel unnest keeps each candidate's position in the API ranking.
        unnest(range(1, len(candidates) + 1)) as candidate_rank,
        dump_date
    from latest_dump

),

renamed as (

    select
        company_id,
        search_scope,
        candidate_rank,
        candidate.siren as siren,
        candidate.nom_raison_sociale as legal_name,
        candidate.sigle as acronym,
        candidate.siege.nom_commercial as trade_name,
        candidate.siege.liste_enseignes as shop_signs,
        cast(candidate.date_creation as date) as created_on,
        candidate.tranche_effectif_salarie as headcount_band_code,
        candidate.annee_tranche_effectif_salarie as headcount_band_year,
        candidate.etat_administratif = 'A' as is_active,
        cast(candidate.date_fermeture as date) as closed_on,
        candidate.activite_principale as activity_code,
        candidate.nature_juridique as legal_form_code,
        candidate.categorie_entreprise as company_size_category,
        candidate.siege.siret as head_office_siret,
        -- SIRENE writes '[NON-DIFFUSIBLE]' where the establishment opted out of
        -- publication: kept null, never shown.
        nullif(candidate.siege.adresse, '[NON-DIFFUSIBLE]') as head_office_address,
        nullif(candidate.siege.commune, '[NON-DIFFUSIBLE]') as head_office_commune_code,
        nullif(candidate.siege.departement, '[NON-DIFFUSIBLE]') as head_office_department_code,
        try_cast(nullif(candidate.siege.latitude, '[NON-DIFFUSIBLE]') as double) as head_office_latitude,
        try_cast(nullif(candidate.siege.longitude, '[NON-DIFFUSIBLE]') as double) as head_office_longitude,
        dump_date
    from exploded

)

select * from renamed
