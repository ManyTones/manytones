<p align="center">
  <img src="assets/logo.png" alt="ManyTones logo" width="220">
</p>

# ManyTones

### Perception of F0 perturbation across many languages

![](https://img.shields.io/badge/Status-Active-success)
![](https://img.shields.io/badge/Praat-6.4.13-blue)
![](https://img.shields.io/badge/R-4.3%2B-blue)
![](https://img.shields.io/badge/Python-3.9%2B-blue)
![](https://img.shields.io/badge/Audio-Research%20use%20only-orange)
<!-- Zenodo DOI badge — replace once this release is archived on Zenodo:
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.XXXXXXX.svg)](https://doi.org/10.5281/zenodo.XXXXXXX)
-->

ManyTones studies how listeners perceive fundamental-frequency (f0)
perturbations in speech: a /ti/ syllable whose onset f0 is shifted by ±ΔF Hz
over ΔT ms. Participants judge the pitch direction and match the pitch on a
21-step slider (100–200 Hz). The current version of the experiment is built
in jsPsych (earlier versions used PsychoPy/PsychoJS), with participants
recruited via Prolific, and the study will run across many language
communities.

# Repository Architecture

For information about individual files, see the README.md within each folder.

`01_Ethics`: ethics approvals, consent forms, and recruitment materials. *(to be added)*

`02_Materials`: stimulus materials — the checksummed v4 stimulus set
(targets, response tokens, practice, screening audio), the Praat generation
scripts, and per-file manifests.

`03_Translations`: the participant-facing survey (information sheet,
consent, background questionnaire) in every language, one subfolder per
language community, with English as the reference.

`04_Procedure`: the experiment itself — the current jsPsych implementation
and archived PsychoPy/PsychoJS versions, with deployment notes. *(to be added)*

`05_Data`: raw and processed participant data, codebooks, and the data
processing pipeline. *(to be added after de-identification)*

`06_Analysis`: analysis and visualization scripts (R / Python). *(to be added)*

`07_Manuscript`: manuscript drafts. *(to be added)*

`08_Credit`: author list and contribution tracking. *(to be added)*

`09_Proposal`: the original study proposal and proposal figures. *(to be added)*

`10_Presentations`: conference talks and presentation materials. *(to be added)*

# Licensing

No repository-wide license yet — the parts carry different terms:

- Scripts and metadata: GNU GPL v3 or later
  ([02_Materials/LICENSE-scripts.md](02_Materials/LICENSE-scripts.md))
- ManyTones audio: restricted use, no redistribution
  ([02_Materials/TERMS-stimuli.md](02_Materials/TERMS-stimuli.md))
- Headphone-check and Musical Ear Test audio: third-party instruments — see
  the licensing section of
  [02_Materials/README.md](02_Materials/README.md)

A repo-wide license should be decided before the repository goes public.

# Citation

See [CITATION.cff](CITATION.cff), generated from the contributor list in
[08_Credit](08_Credit) — regenerate it with
`python 08_Credit/generate_citation_cff.py` after any author change. A
paper/preprint reference will be added once available.

