# Raw PsychoPy session exports — dat_260601

One CSV per session, as exported by the experiment, with one exception:
the files were de-identified for public release. Prolific ID fields
(`PROLIFIC_PID`, `STUDY_ID`, `SESSION_ID`, `participant`) are blanked and
two filenames were renamed; participant-chosen leaderboard nicknames
(`input_id.text`, `nickname_raw`, `publicID`) are kept, except cells where
a participant entered their Prolific ID as their nickname. See
`../../scripts/deidentify_raw.py` for the exact procedure. All other
content, structure, and line endings are unmodified (see `.gitattributes`).
The analysis key `participantID` is the anonymous Pavlovia session UUID and
is untouched.

These 40 sessions are the participants in `../merged_260601.csv` (n = 40),
which is regenerated from this folder by `../../scripts/process_csv_v3.py`.
