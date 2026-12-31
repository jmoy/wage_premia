.NOTPARALLEL:
.DELETE_ON_ERROR:
.DEFAULT_GOAL := all
-include config.mk
export CPHS_RAW
export DRAFT_DIR ?= draft
LATEX_DIR := $(abspath $(DRAFT_DIR)/../build/latex)
export LC_TIME := C
export PYTHONDONTWRITEBYTECODE := 1
export TMPDIR := $(CURDIR)/build/tmp
export UV_CACHE_DIR := $(CURDIR)/build/uv-cache
export UV_PYTHON_INSTALL_DIR := $(CURDIR)/build/python-runtime
SCOPE ?= systemd-run --user --scope -q -p MemoryMax=15G -p MemorySwapMax=0
R_LIBS_SITE ?= %S
RUN := $(SCOPE) env OPENBLAS_NUM_THREADS=12 OMP_NUM_THREADS=12
R := $(RUN) R_LIBS_SITE="$(R_LIBS_SITE)" Rscript --vanilla
PY := $(RUN) MPLCONFIGDIR="$(TMPDIR)/matplotlib" build/python/bin/python
LIB := R/params.R R/lib.R
INPUTS := python/inputs.py data/raw_manifest.csv data/inputs.sha256 data/cpi/cpi_state_urban.csv data/labels.csv
B_REFIT := $(shell awk '/^B_REFIT / {print $$3}' R/params.R)
IMPORT := build/poi.parquet build/member_income.parquet build/household_income.parquet
DESIGN := build/sample.parquet build/below10.parquet build/10to12.parquet build/above12.parquet \
          build/multipliers.parquet build/design.json
FIT := build/estimates
MODELS := sample below10 10to12 above12
FITS := $(FIT)/fit.csv $(foreach m,$(MODELS),$(FIT)/$(m).csv $(FIT)/$(m)_moments.csv $(FIT)/$(m)_totals.csv)
EFFECTS := $(addprefix $(FIT)/effects,$(addsuffix .parquet,$(shell seq 0 $(B_REFIT))))
CHECKS := $(addprefix $(FIT)/,broad.csv comparisons.csv residual.csv)

all: exhibits pdf

build/tmp:
	mkdir -p $@
verify: | build/tmp
	$(RUN) python3 python/inputs.py

# Verify external inputs even when Make reuses the imported data.
import: $(IMPORT)
$(IMPORT) &: R/01_import.R $(LIB) $(INPUTS) | verify
	$(R) $<
build/employed.parquet: R/02_sample.R $(IMPORT) data/cpi/cpi_state_urban.csv $(LIB)
	$(R) $<
$(DESIGN) &: R/03_design.R build/employed.parquet $(LIB)
	$(R) $<
build/python/.ready: requirements.txt | build/tmp
	$(SCOPE) uv venv --allow-existing --managed-python --python 3.11 build/python
	$(SCOPE) uv pip install --python build/python/bin/python -r $<
	touch $@
$(FITS) $(EFFECTS) &: python/fit.py python/akm.py $(DESIGN) build/python/.ready
	mkdir -p $(FIT)
	$(PY) $<
$(CHECKS) &: python/comparisons.py python/akm.py python/fit.py $(DESIGN) build/python/.ready
	mkdir -p $(FIT)
	$(PY) $<

POINT := $(addprefix results/tuple_,$(addsuffix .csv,spread cells edu_cells categories transitions fit_summary premia_anatomy sensitivity))
INFERENCE := $(addprefix results/tuple_,$(addsuffix .csv,states variance workers windows window_tests))
SUMMARY := R/decomposition.R R/movers.R $(LIB)
TABLES := $(addprefix $(DRAFT_DIR)/tables/tuple_,$(addsuffix .tex,top_jobs categories fit variance major_jobs groups))
FIGURES := $(addprefix $(DRAFT_DIR)/figures/fig_tuple_,$(addsuffix .pdf,network hierarchy movers))
EXHIBITS := $(DRAFT_DIR)/numbers.tex results/numbers.csv $(TABLES) $(FIGURES)

$(POINT) &: R/04_results.R $(SUMMARY) $(FITS) $(FIT)/effects0.parquet $(CHECKS)
	mkdir -p results
	$(R) $<
$(INFERENCE) &: R/05_inference.R $(SUMMARY) $(FITS) $(EFFECTS) $(CHECKS) results/tuple_cells.csv
	$(R) $<
$(EXHIBITS) &: R/09_exhibits.R R/figures.R $(LIB) data/labels.csv $(POINT) $(INFERENCE)
	mkdir -p $(DRAFT_DIR)/tables $(DRAFT_DIR)/figures
	$(R) $<

exhibits: $(EXHIBITS)

# The PDF can use the supplied exhibits without access to CPHS.
draft pdf: $(DRAFT_DIR)/draft.pdf
$(DRAFT_DIR)/draft.pdf: $(DRAFT_DIR)/draft.tex $(DRAFT_DIR)/references.bib FORCE | build/tmp
	mkdir -p "$(LATEX_DIR)"
	cd "$(DRAFT_DIR)" && $(SCOPE) latexmk -g -pdf -bibtex -halt-on-error -interaction=nonstopmode \
		-outdir="$(LATEX_DIR)" draft.tex >"$(LATEX_DIR)/build.log"
	! grep -E '^(LaTeX|Package natbib) Warning: .*undefined' "$(LATEX_DIR)/draft.log"
	@set -eu; name="draft-$$(date -u +%Y%m%dT%H%M%SZ).pdf"; \
		test ! -e "$(DRAFT_DIR)/$$name"; cp "$(LATEX_DIR)/draft.pdf" "$(DRAFT_DIR)/$$name"; \
		ln -sfn "$$name" $(DRAFT_DIR)/draft.pdf; echo "Built $(DRAFT_DIR)/$$name"
FORCE:

clean:
	rm -f $(IMPORT) build/employed.parquet $(DESIGN) $(FITS) $(EFFECTS) $(CHECKS) $(POINT) $(INFERENCE) $(EXHIBITS)
	cd "$(DRAFT_DIR)" && $(SCOPE) latexmk -C -outdir="$(LATEX_DIR)" draft.tex >/dev/null

.PHONY: all exhibits draft pdf FORCE import verify clean
