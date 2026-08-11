# run_all.praat
# Regenerates the entire ManyTones v4 stimulus set from the single baseline
# recording in this folder. Run from anywhere:
#
#   /Applications/Praat.app/Contents/MacOS/Praat --run run_all.praat
#
# then verify from the archive root with:
#
#   shasum -c checksums.sha256
#
# Writes 84 files to ../targets/ and ../response/, and 6 to ../practice/.
# Paths are relative to THIS SCRIPT's directory, so the working directory
# does not matter.
#
# Written by Chenzi XU for the ManyTones project. GNU GPL v3 or later.

appendInfoLine: "Praat ", praatVersion$, " (archive pinned to 6.4.13)"
appendInfoLine: ""

appendInfoLine: "--- main task: targets + response tokens ---"
runScript: "create_stimuli_v4.praat"
appendInfoLine: ""

appendInfoLine: "--- practice ---"
runScript: "create_practice_v4.praat"
appendInfoLine: ""

appendInfoLine: "run_all complete: 90 files (63 targets, 21 response, 6 practice)."
