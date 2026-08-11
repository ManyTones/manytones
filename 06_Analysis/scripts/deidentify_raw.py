"""Blank Prolific-linked identifier fields in the deposited data files.

Run once before public release (2026-08). Keeps every file's schema intact
(same columns, same rows) and blanks only the VALUES of fields that contain
Prolific identifiers, so downstream scripts are unaffected:

- raw session exports (../data/raw/dat_260601/*.csv):
  * fully blanked: PROLIFIC_PID, STUDY_ID, SESSION_ID, participant
    (all hold Prolific identifiers by design)
  * pattern-blanked: input_id.text, nickname_raw, publicID
    (participant-chosen leaderboard names, public by design and kept,
    EXCEPT cells where a participant entered their Prolific ID as their
    nickname)
- merged dataset (../data/raw/merged_260601.csv):
  fully blanked: prolific_pid, study_id, session_id

The analysis pipeline keys on participantID (the anonymous Pavlovia session
UUID), which is untouched. Raw-file BOM and CRLF line endings are preserved.

Usage:  python deidentify_raw.py
"""

import csv
import glob
import re
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data"

PROLIFIC_ID = re.compile(r"\b[0-9a-f]{24}\b")

RAW_BLANK = {
    "PROLIFIC_PID",
    "STUDY_ID",
    "SESSION_ID",
    "participant",
}
RAW_PATTERN_BLANK = {"input_id.text", "nickname_raw", "publicID"}
MERGED_BLANK = {"prolific_pid", "study_id", "session_id"}


def blank_columns(path, columns, pattern_columns, encoding, lineterminator):
    with open(path, newline="", encoding=encoding) as f:
        rows = list(csv.reader(f))
    if not rows:
        return 0
    idx = [i for i, name in enumerate(rows[0]) if name in columns]
    pidx = [i for i, name in enumerate(rows[0]) if name in pattern_columns]
    for row in rows[1:]:
        for i in idx:
            if i < len(row):
                row[i] = ""
        for i in pidx:
            if i < len(row) and PROLIFIC_ID.search(row[i]):
                row[i] = ""
    with open(path, "w", newline="", encoding=encoding) as f:
        csv.writer(f, lineterminator=lineterminator).writerows(rows)
    return len(idx) + len(pidx)


n_files = 0
for fp in sorted(glob.glob(str(DATA / "raw" / "dat_260601" / "*.csv"))):
    blank_columns(fp, RAW_BLANK, RAW_PATTERN_BLANK, "utf-8-sig", "\r\n")
    n_files += 1
print(f"raw files processed: {n_files}")

n_cols = blank_columns(
    DATA / "raw" / "merged_260601.csv", MERGED_BLANK, set(), "utf-8", "\n"
)
print(f"merged: blanked {n_cols} columns")
