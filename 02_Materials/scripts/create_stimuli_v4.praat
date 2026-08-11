# create_stimuli_v4.praat
# Unified generation of ALL ManyTones v4 main-task stimuli from one pipeline:
#   - 56 perturbed targets  (onset slope: df x dt), same pitch logic as cv_v3
#   - 7 flat baseline targets (-000-*), a true 0-shift PSOLA render,
#     byte-identical to the 150 Hz response token
#   - 21 response tokens (whole contour shifted to 100..200 Hz in 5 Hz steps)
#
# Changes vs the v3 target / v2 response scripts, agreed 2026-07-20:
#   - NO onset fade-in: the [t] closure provides a natural fade; the fade line
#     was inherited from the vowel pipeline where it was needed.
#   - Scale intensity: 75 (whole file) for EVERY token, targets and responses
#     alike (previously 74 for targets, 75 for responses).
#   - The flat baseline goes through the same resynthesis as everything else
#     (previously it was the raw source duplicated to stereo).
#
# Paths are relative to THIS SCRIPT's directory, not the working directory,
# so the archive regenerates correctly wherever it is unpacked.
#
# Written by Chenzi XU for the ManyTones project.
# This script is free software under the GNU GPL v3 or later:
# <http://www.gnu.org/licenses/>. Please cite this source if you use it.

# ---------- Praat version pin ----------
# The published stimuli were generated with Praat 6.4.13 (June 10 2024).
# PSOLA resynthesis is not guaranteed bit-stable across Praat releases, so a
# different version may produce audibly identical but byte-different output.
# This is a warning, not a hard stop: run anyway, then verify with
# `shasum -c checksums.sha256` from the archive root.
pinnedVersion$ = "6.4.13"
if praatVersion$ <> pinnedVersion$
    appendInfoLine: "WARNING: this archive was generated with Praat ", pinnedVersion$,
    ... "; you are running ", praatVersion$, "."
    appendInfoLine: "         Output may not match checksums.sha256 byte for byte."
endif

source$ = "07_di_150hz_75db_250ff"
targetdir$ = "../targets/"
responsedir$ = "../response/"

createDirectory: targetdir$
createDirectory: responsedir$

dtimes# = { 20, 40, 60, 80, 100, 120, 140 }
dfreqs# = { 10, 20, 30, 40 }
responseLow = 100
responseHigh = 200
responseStep = 5

# "Sound sil" must be the FIRST object so Concatenate orders sil-part-sil2.
sil1 = Create Sound from formula: "sil", 1, 0, 0.05, 44100, "0"
base = Read from file: source$ + ".wav"
nSaved = 0

# Trim the resynthesised sound, scale, pad, make dual-mono stereo, save.
# If .alsoFlat, additionally save as the seven -000-* flat target names.
procedure finalize: .snd, .outpath$, .alsoFlat
    selectObject: .snd
    .dur = Get total duration
    .part = Extract part: 0.05, .dur - 0.05, "rectangular", 1, "no"
    selectObject: .part
    Scale intensity: 75
    .sil2 = Create Sound from formula: "sil2", 1, 0, 0.05, 44100, "0"
    selectObject: sil1
    plusObject: .part
    plusObject: .sil2
    .chain = Concatenate
    selectObject: .chain
    .mono = Extract one channel: 1
    selectObject: .chain
    plusObject: .mono
    .stereo = Combine to stereo
    Save as WAV file: .outpath$
    nSaved = nSaved + 1
    if .alsoFlat
        for .k from 1 to size (dtimes#)
            Save as WAV file: targetdir$ + source$ + "-000-" + string$(dtimes# [.k]) + ".wav"
            nSaved = nSaved + 1
        endfor
    endif
    removeObject: .snd, .part, .sil2, .chain, .mono, .stereo
endproc

procedure render: .manip, .ptier
    selectObject: .manip
    plusObject: .ptier
    Replace pitch tier
    selectObject: .manip
    .result = Get resynthesis (overlap-add)
endproc

# ---------- Part 1: 56 perturbed targets (onset-slope logic from cv_v3) ----------
selectObject: base
manip = To Manipulation: 0.01, 75, 300
selectObject: manip
ptier = Extract pitch tier
selectObject: ptier
t = Get time from index: 1
Remove point: 2

for i from 1 to size (dtimes#)
    dtime = dtimes# [i]
    for j from 1 to size (dfreqs#)
        dfreq = dfreqs# [j]
        # rising onset (p)
        selectObject: ptier
        Shift frequencies: 0, t, dfreq, "Hertz"
        @render: manip, ptier
        @finalize: render.result, targetdir$ + source$ + "-" + string$(dfreq) + "p-" + string$(dtime) + ".wav", 0
        selectObject: ptier
        Shift frequencies: 0, t, -dfreq, "Hertz"
        # falling onset (n)
        selectObject: ptier
        Shift frequencies: 0, t, -dfreq, "Hertz"
        @render: manip, ptier
        @finalize: render.result, targetdir$ + source$ + "-" + string$(dfreq) + "n-" + string$(dtime) + ".wav", 0
        selectObject: ptier
        Shift frequencies: 0, t, dfreq, "Hertz"
    endfor
    selectObject: ptier
    Remove point: 2
    Remove point: 2
endfor

removeObject: manip, ptier

# ---------- Part 2: 21 response tokens + flat baseline (whole-contour shift) ----------
n = ((responseHigh - responseLow) / responseStep) + 1
for i from 1 to n
    freq = responseLow + (i - 1) * responseStep
    selectObject: base
    rmanip = To Manipulation: 0.01, 75, 300
    selectObject: rmanip
    rtier = Extract pitch tier
    selectObject: rtier
    df = freq - 150
    Shift frequencies: 0, 1000, df, "Hertz"
    @render: rmanip, rtier
    if freq == 150
        @finalize: render.result, responsedir$ + "di_" + string$(freq) + "hz_75db_250ff.wav", 1
    else
        @finalize: render.result, responsedir$ + "di_" + string$(freq) + "hz_75db_250ff.wav", 0
    endif
    removeObject: rmanip, rtier
endfor

removeObject: sil1, base
appendInfoLine: "Saved ", nSaved, " files (expect 84: 56 perturbed + 7 flat + 21 response)."
appendInfoLine: "All finished!"
