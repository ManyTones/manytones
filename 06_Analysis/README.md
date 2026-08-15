# ManyTones preregistered analyses

![](https://img.shields.io/badge/R-v4.3%2B-blue)
![](https://img.shields.io/badge/Status-Active-success)
![](https://img.shields.io/badge/License-MIT-lightgrey)

Welcome to the data and modeling repository for the [ManyTones](https://chenchenzi.github.io/manytones/) project. 
This project hosts a structured pipeline to demonstrate the planned analytical pipeline for the ManyTones project, demonstrated on pilot data (n = 40).

## 📁 Repository Architecture

To ensure computational reproducibility and structural integrity, this work space is organized into the following modules:

```text
.
├── data/
│   ├── raw/                  # Immutable raw data, never edited by scripts
│   │   ├── dat_260601/       # 40 raw PsychoPy session exports (one CSV per participant)
│   │   └── merged_260601.csv # Trial-level merged dataset (n = 40), produced by scripts/process_csv_v3.py
│   └── derived/              # Derived data frames including, cleaned data set, sample size simulation, participant mapping etc.
│   │   ├── data_after_exclusions.csv         # data frame after data cleaning
│   │   ├── hombert.csv                       # visually extracted data of original study by Hombert
│   │   ├── language_tone.csv                 # data from WALS on tonal categorization of languages
│   │   ├── language_cf0_effects.csv          # production summary data from Ting et al. (2025)
│   │   ├── participant_mapping.csv           # list of arbitrary generated unique IDs for participants
│   │   ├── participant_estimated_forRF.csv   # estimated Prec for each participant to be used for Random Forest analysis
│   │   ├── BF_sample_size_calculation.csv    # simulation results of sample size calculation
│   │   └── language_variance_analysis.csv    # simulation results of language variance SESOI analysis
├── metadata/                 
│   └── code_book_raw.txt     # Codebook for the raw data file in data/raw/merged_260601.csv
├── models/
│   └── ...                   # Stored models for sample size justification
├── plots/                    # High-resolution graphics derived in scripts
└── scripts/
    ├── deidentify_raw.py                  # De-identification applied to the deposited data (Prolific ID fields blanked)
    ├── process_csv_v3.py                  # Merge raw session exports into data/raw/merged_260601.csv (see below)
    ├── 00_data_cleaning.qmd               # Data preparation, grouping filters, and distinct-row structuring
    ├── 01_descriptive_exploration.qmd     # Descriptive exploration and visualization of cleaned data
    ├── 02_inferential_estimates.qmd       # Model to estimate effect magnitude for sample size justification
    ├── 03_sample_size_estimation.qmd      # Simulation to estimate sample size
    ├── 04_model_comparison.qmd            # Comparing models for model assumption assessment
    ├── 05_language_variance_analysis.qmd  # SESOI analysis for between-language variation
    ├── 06_random_forest.qmd               # Proof of concept of random forest analysis
    └── hombert_estimates.qmd              # Extraction and projection of original descriptive values from Hombert (1975)
```

## ⚙️ Processing Raw Experiment Outputs

The raw pilot data live in `data/raw/dat_260601/`: one CSV per session, as
exported by PsychoPy/Pavlovia and de-identified for public release (Prolific
ID fields blanked; the analysis key `participantID` is an anonymous session
UUID and is untouched, see `scripts/deidentify_raw.py`). `scripts/process_csv_v3.py` merges them into
the trial-level dataset `data/raw/merged_260601.csv`, which is the input to
`00_data_cleaning.qmd`:

```bash
python scripts/process_csv_v3.py
```

- Requires Python ≥ 3.9 with pandas ≥ 2.0. Paths resolve relative to the
  script itself, so it can be run from any directory; custom locations are
  available via `--input <raw_dir>` and `--output <merged_csv>`.
- Per session, the script keeps the survey and main-task columns, spreads the
  one-row survey answers and session metadata to every row, scores the Musical
  Ear Test and the four catch trials, parses the stimulus parameters (ΔF,
  direction, ΔT) from the audio filenames, and converts slider ratings (1–21)
  to Hz (100–200). See the script header for the full column glossary, and
  `metadata/code_book_raw.txt` for column-by-column documentation.
- The script has been verified to reproduce the committed
  `merged_260601.csv` exactly (same 61 columns, same 5040 rows).
