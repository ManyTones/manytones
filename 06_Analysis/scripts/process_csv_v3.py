"""Merge raw PsychoPy/Pavlovia session exports into one trial-level CSV.

Reads every per-session export in ../data/raw/dat_260601/ (one CSV per
participant), keeps the survey and main-task columns, derives per-trial
variables, and writes ../data/raw/merged_260601.csv — the input to
00_data_cleaning.qmd (and documented column-by-column in
../metadata/code_book_raw.txt).

Derived columns:
  delta_f, stimuli_direction, delta_t  stimulus parameters parsed from the
                                       audio filename (ΔF in Hz; 'p'/'n'/'0';
                                       ΔT in ms)
  response_f                           slider rating (1–21) converted to Hz
  met_score                            Musical Ear Test items correct, per
                                       session
  catch_*                              catch-trial responses/answers/accuracy

Usage (paths resolve relative to this script, so it runs from anywhere):
    python process_csv_v3.py
    python process_csv_v3.py --input <raw_dir> --output <merged_csv>

Requires Python >= 3.9 and pandas >= 2.0.

Verified 2026-08: running this script on ../data/raw/dat_260601/ reproduces
the committed merged_260601.csv (n = 40) exactly — same 61 columns, same
5040 rows. Remaining surface differences only: the committed copy was
round-tripped through R (booleans as TRUE/FALSE, different float formatting,
different row/column order). Input files are processed in sorted name order
so row order is machine-independent. Two optional RT derivations (slider_rt,
mouse_time) are present in the trial loop but commented out to keep the
output identical to the committed file.

Written by Chenzi Xu for the ManyTones project.
"""

import argparse
import ast
import glob
import os
import re
from pathlib import Path

import pandas as pd

SCRIPT_DIR = Path(__file__).resolve().parent

parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
parser.add_argument(
    "--input",
    default=SCRIPT_DIR / ".." / "data" / "raw" / "dat_260601",
    help="folder of raw per-session CSV exports (default: ../data/raw/dat_260601)",
)
parser.add_argument(
    "--output",
    default=SCRIPT_DIR / ".." / "data" / "raw" / "merged_260601.csv",
    help="path of the merged CSV to write (default: ../data/raw/merged_260601.csv)",
)
args = parser.parse_args()
folder_path = str(args.input)

# Specify the columns you want to keep
columns_to_keep = [
    "labID",
    "participantID",
    "date",
    "PROLIFIC_PID",
    "STUDY_ID",
    "SESSION_ID",
    "participant_survey.block_1/question3",
    "participant_survey.block_1/question4",
    "participant_survey.block_1/question13",
    "participant_survey.block_1/question14",
    "participant_survey.block_1/question15",
    "participant_survey.block_1/question16",
    "participant_survey.block_1/question17",
    "participant_survey.block_1/question19",
    "participant_survey.block_1/question18",
    "participant_survey.block_1/question20",
    "participant_survey.block_1/question21",
    "participant_survey.block_1/question22",
    "participant_survey.block_1/question23",
    "participant_survey.block_1/question24",
    "final_rating",
    "final_moves",
    "response_list",
    "tone_slider.rt",
    # "vowel_slider.rt",
    "cv_slider.rt",
    # "tone_slider.response",
    "trial_tone_list",
    "trial_i_list",
    "trial_di_list",
    "tone_trials.thisN",
    "cv_trials.thisN",
    "corr_dir_di",
    "response_dir",
    "is_correct",
    "is_catch",
    "tone_slider.response",
    "cv_slider.response",
    "tone_mouse.time",
    "cv_mouse.time",
    "tone_slider_2.response",
    "tone_slider_3.response",
    "response_time",
    "met_correct",
    "headphone_input.text",
    "goodbye.stopped",
]

# Survey question numbers -> analysis variable names (see the LBQ instrument
# in 02_Materials/survey/ for the question wording)
rename_map = {
    "participant_survey.block_1/question3": "birthyear",
    "participant_survey.block_1/question4": "sex",
    "participant_survey.block_1/question13": "residence_country",
    "participant_survey.block_1/question14": "country_of_origin",
    "participant_survey.block_1/question15": "language",
    "participant_survey.block_1/question16": "instrument",
    "participant_survey.block_1/question17": "instrument_training",
    "participant_survey.block_1/question19": "musical_level",
    "participant_survey.block_1/question18": "musical_training_year",
    "participant_survey.block_1/question20": "group_singing",
    "participant_survey.block_1/question21": "group_singing_year",
    "participant_survey.block_1/question22": "solo_vocal",
    "participant_survey.block_1/question23": "solo_vocal_year",
    "participant_survey.block_1/question24": "music_hour",
    "PROLIFIC_PID": "prolific_pid",
    "STUDY_ID": "study_id",
    "SESSION_ID": "session_id",
    "headphone_input.text": "headphone",
    "tone_slider_2.response": "catch1_res",
    "tone_slider_3.response": "catch2_res",
}

# Stimulus filename -> parameters, e.g. ..._-20p-120.wav = ΔF 20 Hz, rising,
# ΔT 120 ms; '-000-' marks the flat control (see 02_Materials/README.md,
# "Naming")
pattern = re.compile(r"main_files/trial_di/.*?-(\d+)([pn]?)?-(\d+)\.wav")
CATCH_RESPONSE_TOLERANCE = 1


def extract_info(path: str) -> pd.Series:
    """
    Returns: pd.Series([delta_f:int, direction:str, delta_t:int])
             direction is 'p', 'n', or '0' if missing.
             Special case: if delta_f == "000" -> [0, '0', 0]
    """
    if not isinstance(path, str) or path.strip() == "":
        return pd.Series([None, None, None])

    match = pattern.search(path)
    if match:
        delta_f = match.group(1)  # e.g., '10', '20', '000'
        stimuli_direction = match.group(2) or "0"  # 'p', 'n', or '0' if missing
        delta_t = match.group(3)  # e.g., '120', '000'

        # Special case: if '-000-' appears, set all to 0
        if delta_f == "000":
            return pd.Series([0, "0", 0])
        else:
            return pd.Series([int(delta_f), stimuli_direction, int(delta_t)])
    else:
        return pd.Series([None, None, None])


def last_click_time(val):
    """Parse a PsychoPy mouse '.time' cell and return the participant's submit
    click time, in seconds, as a float.

    The cell is a stringified Python list of click timestamps recorded by the
    mouse component's own clock (which is reset to 0 when the report button /
    mouse become active, ~1.3 s after the trial's audio onset). In the main task
    there is exactly one click per trial, so we return the LAST value. Returns
    None for blank or unparseable cells (e.g. the opposite block's column).
    """
    if not isinstance(val, str) or val.strip() == "":
        return None
    try:
        parsed = ast.literal_eval(val)
    except (ValueError, SyntaxError):
        return None
    if isinstance(parsed, (int, float)):
        return float(parsed)
    if isinstance(parsed, list) and parsed:
        try:
            return float(parsed[-1])
        except (TypeError, ValueError):
            return None
    return None


def first_non_empty(row: pd.Series, fields: list[str]):
    for field in fields:
        if field in row and pd.notna(row[field]) and str(row[field]).strip() != "":
            return row[field]
    return None


def get_ordered_catch_values(df: pd.DataFrame) -> dict[str, object]:
    """
    Main-task catch order in the newer exports:
    tone loop, tone loop end, CV loop, CV loop end.
    """
    # is_catch is numeric in the export (float, because blank rows read as
    # NaN) — compare numerically; a string comparison against "1" would see
    # "1.0" and silently miss the end-of-block catches
    is_catch = pd.to_numeric(df["is_catch"], errors="coerce").eq(1)
    is_catch = is_catch | df["trial_di_list"].astype(str).str.strip().eq("catch_stim")
    catch_rows = df.loc[is_catch].sort_index()

    catch_specs = [
        ("catch_tone_loop_res", ["final_rating", "tone_slider.response"]),
        ("catch_tone_end_res", ["tone_slider_2.response", "final_rating"]),
        ("catch_cv_loop_res", ["final_rating", "cv_slider.response"]),
        ("catch_cv_end_res", ["tone_slider_3.response", "final_rating"]),
    ]

    values = {"catch_n_found": len(catch_rows)}
    for idx, (name, fields) in enumerate(catch_specs):
        values[name] = (
            first_non_empty(catch_rows.iloc[idx], fields)
            if idx < len(catch_rows)
            else None
        )
    return values


def add_catch_columns(df: pd.DataFrame) -> pd.DataFrame:
    catch_values = get_ordered_catch_values(df)
    catch_answers = {
        "catch_tone_loop": 1,
        "catch_tone_end": 21,
        "catch_cv_loop": 1,
        "catch_cv_end": 1,
    }

    for col, value in catch_values.items():
        df[col] = value

    for prefix, answer in catch_answers.items():
        response_col = f"{prefix}_res"
        answer_col = f"{prefix}_ans"
        correct_col = f"{prefix}_correct"
        df[answer_col] = answer
        response = pd.to_numeric(df[response_col], errors="coerce")
        df[correct_col] = response.sub(answer).abs().le(CATCH_RESPONSE_TOLERANCE).fillna(False)

    # Keep the previous two catch columns as aliases for downstream scripts.
    df["tone_slider_2.response"] = df["catch_tone_end_res"]
    df["tone_slider_3.response"] = df["catch_cv_end_res"]
    df["catch1_ans"] = df["catch_tone_end_ans"]
    df["catch2_ans"] = df["catch_cv_end_ans"]
    df["catch1_correct"] = df["catch_tone_end_correct"]
    df["catch2_correct"] = df["catch_cv_end_correct"]
    return df


# Collect all CSV file paths in the folder, in sorted name order so the merged
# row order is the same on every machine (glob order is filesystem-dependent)
csv_files = sorted(glob.glob(os.path.join(folder_path, "*.csv")))
if not csv_files:
    raise SystemExit(f"No CSV files found in {folder_path}")

# Initialize an empty list to store DataFrames
dataframes = []

# Load and filter each CSV file
for csv_file in csv_files:
    df = pd.read_csv(
        csv_file, low_memory=False, encoding="utf-8-sig"
    )  # usecols=columns_to_keep, survey questions may not exist

    existing_cols = [c for c in columns_to_keep if c in df.columns]
    df = df[existing_cols]
    for col in columns_to_keep:
        if col not in df.columns:
            df[col] = pd.NA

    # met_score: number of Musical Ear Test items answered correctly in this
    # session, broadcast to every row
    df["met_correct"] = pd.to_numeric(df["met_correct"], errors="coerce")
    met_score = df["met_correct"].sum(skipna=True)
    df["met_score"] = met_score

    # Survey answers and session metadata appear on single rows in the export;
    # spread them to all rows of the session
    participant_cols = [
        c for c in df.columns if c.startswith("participant_survey.block_1/")
    ]
    df[participant_cols] = df[participant_cols].ffill().bfill()
    df[participant_cols] = df[participant_cols].infer_objects(copy=False)  # dtypes

    metadata_cols = [
        "headphone_input.text",
        "participantID",
        "labID",
        "date",
        "PROLIFIC_PID",
        "STUDY_ID",
        "SESSION_ID",
        "goodbye.stopped",
    ]
    for col in metadata_cols:
        df[col] = df[col].ffill().bfill()

    # Recode categorical item responses to explicit labels
    if "participant_survey.block_1/question4" in df.columns:
        sex_map = {
            "Item 1": "female",
            "Item 2": "male",
            "Item 3": "other",
            "Item 4": "not_to_say",
        }
        df["participant_survey.block_1/question4"] = df[
            "participant_survey.block_1/question4"
        ].replace(sex_map)

    if "participant_survey.block_1/question19" in df.columns:
        musical_level_map = {
            "Item 1": "beginner",
            "Item 2": "intermediate",
            "Item 3": "advanced",
            "Item 4": "semi-professional",
            "Item 5": "professional",
        }
        df["participant_survey.block_1/question19"] = df[
            "participant_survey.block_1/question19"
        ].replace(musical_level_map)

    df = add_catch_columns(df)

    # Keep only main-task /ti/ trials; instruction, screening, and catch rows
    # are dropped here (catch responses were already lifted into the catch_*
    # columns above)
    df = df[
        df["trial_di_list"].notna()
        & df["trial_di_list"].astype(str).str.startswith("main_files/trial_di/")
    ]

    df[["delta_f", "stimuli_direction", "delta_t"]] = df["trial_di_list"].apply(
        extract_info
    )

    # Two further RT columns can be derived here; they are commented out so the
    # output matches the committed merged_260601.csv column-for-column.
    # Uncomment to add them:
    #
    # slider_rt (seconds): time of the participant's FINAL slider movement,
    # measured from trial onset (t=0). Native PsychoPy slider RT - the tone block
    # stores it in tone_slider.rt and the CV block in cv_slider.rt; combined here
    # into one per-trial column.
    # df["slider_rt"] = pd.to_numeric(
    #     df["tone_slider.rt"], errors="coerce"
    # ).combine_first(pd.to_numeric(df["cv_slider.rt"], errors="coerce"))
    #
    # mouse_time (seconds): the report-button click time, parsed from the
    # one-element list stored in tone_mouse.time / cv_mouse.time. NOTE its clock
    # starts at the FIRST slider move (when the button appears), so this measures
    # first-move -> submit, NOT from trial onset.
    # tone_click = pd.to_numeric(
    #     df["tone_mouse.time"].apply(last_click_time), errors="coerce"
    # )
    # cv_click = pd.to_numeric(df["cv_mouse.time"].apply(last_click_time), errors="coerce")
    # df["mouse_time"] = tone_click.combine_first(cv_click)

    # Drop the raw per-block RT source columns (not part of the merged output).
    df.drop(
        columns=["tone_slider.rt", "cv_slider.rt", "tone_mouse.time", "cv_mouse.time"],
        inplace=True,
    )

    df.drop(columns=["met_correct"], inplace=True)

    # response_f (Hz): slider position 1..21 mapped to 100..200 Hz in 5 Hz
    # steps. A missing final_rating is imputed as 11, the slider midpoint
    # (= 150 Hz, the baseline).
    df["final_rating"] = pd.to_numeric(df["final_rating"], errors="coerce").fillna(11)
    df["response_f"] = df["final_rating"].apply(lambda x: 100 + (x - 1) * 5)
    dataframes.append(df)

# Concatenate all DataFrames
merged_df = pd.concat(dataframes, ignore_index=True)
# Rename columns
merged_df.rename(columns=rename_map, inplace=True)

# Save the merged CSV file
output_csv = str(args.output)
merged_df.to_csv(output_csv, index=False)

print(f"Merged CSV file saved at: {output_csv}")
