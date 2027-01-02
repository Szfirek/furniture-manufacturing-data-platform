.DEFAULT_GOAL := help
.NOTPARALLEL:

ifeq ($(OS),Windows_NT)
PYTHON ?= python
else
PYTHON ?= python3
endif

HISTORY_DAYS ?= 180
HISTORY_THROUGH ?=
DOCS_PORT ?= 8081
export HISTORY_DAYS HISTORY_THROUGH DOCS_PORT

INFRA := up down build status logs dashboard
PIPELINE := backfill-check backfill elt snapshot dbt-run
QUALITY := test check-bi dbt-docs
TASKS := help $(INFRA) $(PIPELINE) $(QUALITY)

.PHONY: $(TASKS)
$(TASKS):
	@$(PYTHON) scripts/project.py $@
