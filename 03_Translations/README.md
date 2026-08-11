# 03_Translations

The participant-facing survey in every language the study runs in: task
instructions, information sheet, consent, and the background questionnaire
(based on LHQ3, blclab.org/lhq3, modified for ManyTones).

## Layout

One subfolder per language community, named with a BCP-47-style code, with
`en/` as the reference:

```text
en/        English: the deployed reference instrument
├── supplementary_participant_survey.pdf   # verbatim record of the deployed
│                                          # SurveyJS instrument: info sheet,
│                                          # consent, flow, Q1–Q14
└── ManyTones_LBQ_English.md               # editable text source of the
                                           # background questionnaire
zh-cmn/    Mandarin Chinese      (example: add as produced)
uk/        Ukrainian             (example: add as produced)
bn/        Bengali               (example: add as produced)
```

Each language folder should contain:

- the translated instruments (same filenames as `en/`, so folders stay
  parallel), and
- a `TRANSLATORS.md` crediting who translated and who back-checked; this
  feeds the contribution records in `../08_Credit/`.

## Workflow

1. Copy the current English sources from `en/` into the new language folder.
2. Translate; have a second speaker back-check against the English.
3. Record both contributors in `TRANSLATORS.md`.

If the English instrument changes, update `en/` and flag every existing
translation for review.
