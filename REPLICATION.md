# Job-type premia, worker heterogeneity and income inequality: panel evidence on Indian men

Jyotirmoy Bhattacharya · Dr. B. R. Ambedkar University Delhi

The [paper](draft/draft.pdf) and its [LaTeX source](draft/draft.tex) come with six tables, three figures and 48 values used in the text. Rebuilding the estimates requires a licence for CMIE’s Consumer Pyramids Household Survey (CPHS).

## Build the paper from the supplied exhibits

Run `make pdf` from the repository root. This needs GNU Make 4.3 or newer, `latexmk`, pdfLaTeX and BibTeX with the New TX fonts, `natbib` and the Chicago bibliography style. The build writes a timestamped PDF and updates the relative link `draft/draft.pdf`.

On systems without a systemd user session, use `make SCOPE= pdf` or set `SCOPE :=` in a local `config.mk` for all targets. This disables the 15 GiB memory limit and swap restriction.

## Replicate the estimates

1. Obtain the [45 files in the manifest](data/raw_manifest.csv) from [CMIE](https://consumerpyramidsdx.cmie.com/). People of India waves 34–38 cover January 2025 to August 2026. The member and household income files each cover September 2024 to April 2026.
2. Keep the files outside this repository. Under one directory, supply each case-sensitive CSV filename exactly once, as a loose CSV, a `.csv.zst` file or a CSV inside a ZIP. Subdirectories and ZIP names can vary.
3. Install the software below, then run these commands from the repository root.

```sh
export CPHS_RAW='/path/to/licensed data'
make verify
make
```

`make verify` checks SHA-256 hashes of the uncompressed CSV bytes, including line endings, and the [bundled inputs](data/inputs.sha256). Missing, duplicate or changed inputs stop the build. The [state urban CPI](data/cpi/README.md) and [job labels](data/labels.csv) are included.

`make` verifies the inputs, estimates the models, regenerates the exhibits and compiles the paper. `make exhibits` stops before compilation. Keep `build/` private because it contains survey records and fitted effects. `make clean` also removes the supplied exhibits, which require licensed data to regenerate.

### Software and resources

Install Python 3.9 or newer, `zstd`, `uv` and R with Cairo support. On first use, `uv` installs Python 3.11 and the [pinned Python packages](requirements.txt) under `build/`. This requires network access unless cached.

The analysis used R 4.6.2 with DBI 1.4.0, duckdb 1.5.1, arrow 26.0.0, dplyr 1.2.1, jsonlite 2.0.0, fixest 0.14.2, igraph 2.2.2, ggplot2 4.0.3, ggrepel 0.9.8, scales 1.4.0, patchwork 1.3.2 and knitr 1.51.

```r
install.packages(c("DBI", "duckdb", "arrow", "dplyr", "jsonlite", "fixest", "igraph",
                   "ggplot2", "ggrepel", "scales", "patchwork", "knitr"))
```

Allow several GB of disk space beyond the raw files. The build runs one stage at a time with 12 threads and an 8 GB DuckDB buffer. [R/params.R](R/params.R) sets the sample definitions, seed and 200 town bootstrap draws.

### Results

The pooled sample has 331,942 observations on 85,868 men in 327 towns and 240 job types. The scripts in [R](R/) prepare the data and produce the exhibits. The [Python scripts](python/) fit the models with PyTwoWay. Parallel calculations can differ in the last decimal places.

[The exhibit script](R/09_exhibits.R) reads the summaries under `results/`. The files `tuple_premia_anatomy.csv`, `tuple_window_tests.csv` and `tuple_sensitivity.csv` supply the occupation and industry comparisons, joint mover tests and robustness checks discussed in the text. `numbers.csv` lists the values in [numbers.tex](draft/numbers.tex).

## Licence

[CC BY 4.0](LICENSE) covers the original material in this package. Please credit Jyotirmoy Bhattacharya and cite the paper. The licence excludes CMIE-CPHS. Third-party material retains its own terms.
