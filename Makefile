# Common commands. dbt reads its DuckDB profile from the repository root.
DBT := .venv/bin/dbt --profiles-dir .

# dbt 2 runs unit tests locally on DuckDB only behind this experimental flag.
export DBT_ENGINE_EXPERIMENTAL_LOCAL_UNIT_TESTS := true

.PHONY: collect debug build export map publish sirene

collect:
	python3 extract/fetch_funding.py
	python3 extract/fetch_communes.py
	python3 extract/fetch_commune_points.py
	python3 extract/fetch_department_contours.py

debug:
	$(DBT) debug

# Build one part of the project with `make build SELECT=staging`; without
# SELECT the whole project is built. A selector that matches nothing fails, and
# `cautious` skips the tests that also need a model left out.
build:
	$(DBT) build $(if $(SELECT),--select $(SELECT) --indirect-selection cautious) \
		--warn-error-options '{"error": ["NoNodesForSelectionCriteria"]}'

# JSON files for the map, read from the marts built by `make build`.
export:
	.venv/bin/python scripts/export_marts.py

# The map page, one file in site/, from the files of `make export`.
map:
	python3 scripts/build_map.py

# Copy the checked page to docs/, which GitHub Pages serves after a push.
publish:
	mkdir -p docs
	cp site/index.html docs/index.html

# Search every company in SIRENE (about 25 minutes, resumes if stopped).
sirene:
	.venv/bin/python extract/fetch_sirene.py
