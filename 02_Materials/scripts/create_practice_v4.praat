# create_practice_v4.praat
# Companion to create_stimuli_v4.praat: generates ALL SIX practice stimuli
# with the SAME unified pipeline (no onset fade-in, Scale intensity 75, same
# trim/pad/stereo).
#
#   -50p-120, -50n-120   practice-only (+/-50 Hz is outside the main-task grid)
#   -40p-140, -40n-140   also main-task targets
#   -30n-120             also main-task target
#   (flat)               0-shift render, saved under the bare source name
#
# The five slope tokens are produced by the same dtime walk as the main
# script, so the pitch-tier state at each dtime is identical; the four that
# are also main-task targets come out byte-identical to their targets/
# counterparts. In the working repo these four were copied by hand; here they
# are re-rendered so that practice/ is fully reproducible on its own.
#
# The flat token is the same 0-shift render that create_stimuli_v4.praat
# writes as targets/*-000-*.wav and response/di_150hz_75db_250ff.wav; the
# experiment refers to it under this bare name.
#
# Paths are relative to THIS SCRIPT's directory, not the working directory.
#
# Written by Chenzi XU for the ManyTones project. GNU GPL v3 or later.

# ---------- Praat version pin ----------
# See create_stimuli_v4.praat. Warning only; verify with checksums.sha256.
pinnedVersion$ = "6.4.13"
if praatVersion$ <> pinnedVersion$
    appendInfoLine: "WARNING: this archive was generated with Praat ", pinnedVersion$,
    ... "; you are running ", praatVersion$, "."
    appendInfoLine: "         Output may not match checksums.sha256 byte for byte."
endif

source$ = "07_di_150hz_75db_250ff"
outdir$ = "../practice/"

createDirectory: outdir$

dtimes# = { 20, 40, 60, 80, 100, 120, 140 }

sil1 = Create Sound from formula: "sil", 1, 0, 0.05, 44100, "0"
base = Read from file: source$ + ".wav"
nSaved = 0

procedure finalize: .snd, .outpath$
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
    removeObject: .snd, .part, .sil2, .chain, .mono, .stereo
endproc

procedure render: .manip, .ptier
    selectObject: .manip
    plusObject: .ptier
    Replace pitch tier
    selectObject: .manip
    .result = Get resynthesis (overlap-add)
endproc

# Shift the onset by .sign * .dfreq Hz, render, save, then undo the shift.
procedure onset: .dfreq, .sign, .dir$, .dtime
    selectObject: ptier
    Shift frequencies: 0, t, .sign * .dfreq, "Hertz"
    @render: manip, ptier
    @finalize: render.result, outdir$ + source$ + "-" + string$(.dfreq) + .dir$ + "-" + string$(.dtime) + ".wav"
    selectObject: ptier
    Shift frequencies: 0, t, 0 - .sign * .dfreq, "Hertz"
endproc

# ---------- The five onset-slope practice tokens ----------
selectObject: base
manip = To Manipulation: 0.01, 75, 300
selectObject: manip
ptier = Extract pitch tier
selectObject: ptier
t = Get time from index: 1
Remove point: 2

for i from 1 to size (dtimes#)
    dtime = dtimes# [i]
    if dtime == 120
        @onset: 50, 1, "p", dtime
        @onset: 50, -1, "n", dtime
        @onset: 30, -1, "n", dtime
    endif
    if dtime == 140
        @onset: 40, 1, "p", dtime
        @onset: 40, -1, "n", dtime
    endif
    selectObject: ptier
    Remove point: 2
    Remove point: 2
endfor

removeObject: manip, ptier

# ---------- The flat practice token (0-shift whole-contour render) ----------
selectObject: base
fmanip = To Manipulation: 0.01, 75, 300
selectObject: fmanip
ftier = Extract pitch tier
selectObject: ftier
Shift frequencies: 0, 1000, 0, "Hertz"
@render: fmanip, ftier
@finalize: render.result, outdir$ + source$ + ".wav"
removeObject: fmanip, ftier

removeObject: sil1, base
appendInfoLine: "Saved ", nSaved, " files (expect 6: 5 onset-slope + 1 flat)."
appendInfoLine: "All finished!"
