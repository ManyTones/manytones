# ManyTones Materials

![](https://img.shields.io/badge/Status-Active-success)
![](https://img.shields.io/badge/Praat-6.4.13-blue)
![](https://img.shields.io/badge/Scripts-GPL%20v3-lightgrey)
![](https://img.shields.io/badge/Audio-Restricted-orange)

Praat scripts and generated audio for the ManyTones v4 pitch-matching
experiment, plus the language background questionnaire. Every stimulus heard by a participant in the main task and the
practice phase is derived from a **single baseline recording** by a
deterministic PSOLA pipeline, so the whole set regenerates from one command.

- **90 audio files** — 63 targets, 21 response tokens, 6 practice
- **74 screening files** — headphone check and Musical Ear Test (third-party, see below)
- **1 baseline recording** — `scripts/07_di_150hz_75db_250ff.wav`
- **3 Praat scripts** — pinned to Praat 6.4.13

All 90 ManyTones files in this archive are byte-identical to the files served
by the experiment, and so are 72 of the 74 screening files (the two MET
examples were re-levelled after the pilot; see "What was changed").

## Contents

```text
.
├── scripts/
│   ├── 07_di_150hz_75db_250ff.wav   # baseline recording ([ti], flat f0 150 Hz, 250 ms)
│   ├── create_stimuli_v4.praat      # → targets/ (63) + response/ (21)
│   ├── create_practice_v4.praat     # → practice/ (6)
│   └── run_all.praat                # runs both
├── targets/                         # 63 wav — main-task target stimuli
├── response/                        # 21 wav — pitch-matching slider tokens
├── practice/                        # 6 wav — practice-phase stimuli
├── headphones/                      # 20 flac — Huggins-pitch screening (third-party)
├── met/                             # 54 flac — Musical Ear Test (third-party)
├── survey/
│   └── ManyTones_LBQ_English.md     # language background questionnaire (LBQ)
├── stimulus_manifest.csv            # one row per ManyTones file: parameters, deployed path, SHA-256
├── headphone_check_manifest.csv     # one row per headphone-check file: levels, gains, upstream names, SHA-256
├── met_manifest.csv                 # one row per Musical Ear Test file: levels, gains, upstream names, SHA-256
├── checksums.sha256                 # SHA-256 of every stimulus-set file
├── LICENSE-scripts.md               # GPL v3 — scripts and metadata
├── TERMS-stimuli.md                 # restricted use — ManyTones audio
└── README.md
```

## Regenerating

Requires **Praat 6.4.13 (June 10 2024)** — the version the published stimuli
were generated with. The scripts warn if you run a different one.

```bash
/Applications/Praat.app/Contents/MacOS/Praat --run scripts/run_all.praat
```

Then verify from the archive root:

```bash
shasum -c checksums.sha256
```

Paths inside the scripts are relative to the script's own directory, not the
working directory, so the archive works wherever it is unpacked and the command
can be run from anywhere. Output overwrites `targets/`, `response/` and
`practice/` in place.

PSOLA resynthesis is not guaranteed bit-stable across Praat releases. On a
different version the audio should be perceptually identical but checksums may
not match; that is expected, and the mismatch is the reason the version is
pinned rather than a sign of a broken archive.

## The pipeline

One baseline, `07_di_150hz_75db_250ff.wav`: the syllable [ti] resynthesised to
a flat 150 Hz f0 over a 250 ms vowel. Every stimulus is a pitch-tier
manipulation of it, resynthesised by overlap-add.

**Targets** (`targets/`, 63) manipulate the *onset* only. The first pitch point
is shifted by ±*df* Hz and the following points are removed so that the
contour interpolates back to 150 Hz over *dt* ms — a rising or falling onset
glide settling onto the flat baseline.

- *df* ∈ {10, 20, 30, 40} Hz, rising (`p`) or falling (`n`)
- *dt* ∈ {20, 40, 60, 80, 100, 120, 140} ms
- 4 × 2 × 7 = 56 perturbed, plus 7 flat controls (`-000-`, one per *dt*, all
  identical) = 63

**Response tokens** (`response/`, 21) shift the *whole* contour, giving flat
tones from 100 to 200 Hz in 5 Hz steps — the 21 positions of the response
slider.

**Practice** (`practice/`, 6) uses the same onset manipulation. Two are
practice-only (±50 Hz at 120 ms, outside the main-task grid); three are also
main-task targets (`40p-140`, `40n-140`, `30n-120`); one is the flat token,
saved under the bare baseline name.

Every token then goes through an identical finish: trim 50 ms from each end,
`Scale intensity: 75` over the whole file, pad with 50 ms of silence at each
end, and duplicate to dual-mono stereo. Final duration 374.7 ms, 44.1 kHz,
16-bit. There is **no onset fade-in** — the [t] closure of [ti] provides a
natural one.

Because the flat control, the 150 Hz response token and the flat practice token
are the same 0-shift render, those files are byte-identical to one another.

## Naming

```
07_di_150hz_75db_250ff-<df><p|n>-<dt>.wav   onset shifted +df (p) or -df (n) Hz over dt ms
07_di_150hz_75db_250ff-000-<dt>.wav         flat control
07_di_150hz_75db_250ff.wav                  flat, bare name (practice)
di_<f>hz_75db_250ff.wav                     response token at f Hz
```

`75db` and `250ff` record the baseline's intensity and its 250 ms flat-f0
vowel; they are inherited from the baseline filename and are constant across
the set.

## Manifest

`stimulus_manifest.csv`, one row per file:

| column | meaning |
| --- | --- |
| `path` | path within this archive |
| `role` | `target`, `response`, `practice` |
| `direction` | `rising`, `falling`, `flat` |
| `df_hz` | onset shift magnitude (0 for flat) |
| `dt_ms` | slope duration; empty for response tokens |
| `onset_f0_hz` | f0 at vowel onset |
| `steady_f0_hz` | f0 of the steady portion |
| `deployed_path` | path in the experiment, for joining to the data files |
| `sha256` | checksum |

Use `deployed_path` to link stimuli to the `file` column of the trial-level
data: the experiment serves `targets/` as `assets/audio/trial_di/`, `response/`
as `assets/audio/response_di/`, and `practice/` as `assets/audio/practice/`.

## Scope — what is not here

- **Catch trials.** The trial list contains two catch entries
  (`catch_stim`, `catch_stim_right`). These are sentinel names handled by the
  experiment code, not audio files, and have no counterpart in this archive.
- **Survey materials.** Separately sourced; not part of this stimulus set.

## Screening instruments — `headphones/` and `met/`

> **Neither set is ManyTones material.** Both are standardised instruments from
> published studies, and both were **modified** (re-levelled) for this
> experiment — so cite the source studies and record their licences before
> publishing. See "Licences" below. Deleting these two folders leaves the rest
> of the archive intact.

The versions here are the ones the experiment served (with the single
exception of `exA`/`exB`, re-levelled after the pilot; see "What was
changed"), so reported screening results can be tied to the audio
participants actually heard.
`headphone_check_manifest.csv` and `met_manifest.csv` list every file with
duration, channels, sample rate, measured RMS and peak, the gain applied
relative to the upstream original, the upstream filename, and a SHA-256 —
enough for someone who legitimately obtains the originals to verify these
versions without them being republished.

**`headphones/` (20 files)** — dichotic-pitch headphone check: three noise
intervals, one containing a Huggins pitch audible only over headphones. The
experiment used 6 test trials, pass threshold 4, plus a calibration noise and
one worked example. Method: Milne, A. E., Bianco, R., Poole, K. C., Zhao, S.,
Oxenham, A. J., Billig, A. J., & Chait, M. (2021). An online headphone
screening test based on dichotic pitch. *Behavior Research Methods*, 53,
1551–1562. Audio from the Chait Lab (UCL) `HeadphoneCheck_Test` repository,
<https://github.com/ChaitLabUCL/HeadphoneCheck_Test>, reaching this project via
Aaron Braver's PsychoPy port. Stereo is essential — the effect does not survive
a mono downmix.

**`met/` (54 files)** — Musical Ear Test: two short phrases, same or different,
1.5 s response window. Items `1a`–`52a` plus examples `exA`, `exB`; the
upstream set also contains `53a`–`56a` and a reversed counterpart for every
item (`*ar.wav`), none of which were used. Instrument: Wallentin, M.,
Nielsen, A. H., Friis-Olivarius, M., Vuust, C., & Vuust, P. (2010). The Musical
Ear Test, a new reliable test for measuring musical competence. *Learning and
Individual Differences*, 20(3), 188–196.

### What was changed

All modifications serve one goal: bringing the third-party audio to the same
presentation level as the ManyTones stimuli, whose intensity is scaled to
75 dB in Praat, so that loudness is consistent throughout the experiment.

| files | modification |
| --- | --- |
| 18 Huggins test files + example | scaled to uniform RMS 2995.6 (−20.8 dBFS); gain ≈ 0.50 throughout |
| Huggins calibration noise | scaled to RMS 3685.4 (−19.0 dBFS), 1.8 dB louder |
| MET items `1a`–`52a` | scaled to uniform RMS 3685.4; WAV → FLAC |
| MET examples `exA`, `exB` | scaled to uniform RMS 3685.4 (re-levelled 2026-08, after the pilot; see note) |

FLAC conversion is lossless (decoded PCM is bit-exact), so level is the only
change. No resampling, truncation or re-timing.

> **Note on `exA`/`exB`:** these two worked examples were missed in the
> original re-levelling and sat **+3.36 dB** and **+2.23 dB** above the 52
> test items during the pilot (n = 40). They were brought to the uniform RMS
> in 2026-08, so the versions here differ from the ones pilot participants
> heard; the pilot-served versions and their checksums are preserved in the
> git history of this folder.

The ManyTones stimuli sit at −20.3 dBFS, between the Huggins test files
(−20.8) and the MET items (−19.0), so the session is roughly level-matched end
to end. The three figures are not directly comparable without accounting for
the 100 ms of padding silence in the ManyTones files.

## Licences

The archive holds three kinds of content under three different terms:

| Content | Terms | Where |
| --- | --- | --- |
| Praat scripts, manifests, checksums, documentation | GNU GPL v3 or later | `LICENSE-scripts.md` |
| ManyTones audio, including the baseline | Restricted use, no redistribution | `TERMS-stimuli.md` |
| `headphones/` audio | GPL v3 (upstream Chait Lab repository) | see below |
| `met/` audio | Non-commercial research use only; cite Wallentin et al. (2010) | see below |

**ManyTones audio.** All rights reserved; use outside this project is not
permitted. `TERMS-stimuli.md` is the operative licence: it grants one narrow
permission (inspecting, measuring and regenerating the stimuli to verify the
published results) and explicitly prohibits redistribution, use in other
studies, machine-learning training, derivative audio and commercial use.

**Screening audio.** The two instruments have different terms (checked
2026-08):

- `headphones/` (Milne et al. 2021): the upstream Chait Lab
  `HeadphoneCheck_Test` repository, stimuli included, is licensed under
  **GPL v3**, which permits re-hosting modified copies provided the licence
  and copyright notice accompany them and the changes are stated. Attribute
  as: "Huggins-pitch stimuli from Milne et al. (2021), via the Chait Lab
  `HeadphoneCheck_Test` repository (GPL v3), re-levelled for this
  experiment."
- `met/` (Wallentin et al. 2010): no formal upstream licence exists; the
  authors distribute the test freely for research use, and public re-hosting
  of adapted versions is established practice (e.g., the Gorilla Open
  Materials adaptation of Correia et al. 2022). Following that precedent,
  the `met/` audio here is shared for **non-commercial research use only**:
  cite Wallentin et al. (2010), and do not redistribute or reuse the files
  outside research contexts. The re-levelling applied for this experiment is
  documented in `met_manifest.csv`.
