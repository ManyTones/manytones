# 03_Translations

Translated participant-facing materials for each language community the study
runs in: task instructions, consent text, and the language background
questionnaire (LBQ).

## Layout

One subfolder per language community, named with a BCP-47-style code:

```
en/        English — reference versions (the source of all translations)
zh-cmn/    Mandarin Chinese      (example — add as produced)
uk/        Ukrainian             (example — add as produced)
bn/        Bengali               (example — add as produced)
...
```

Each language folder should contain:

- the translated instruments (same filenames as `en/`, so folders stay
  parallel), and
- a `TRANSLATORS.md` crediting who translated and who back-checked — this
  feeds the contribution records in `../08_Credit/`.

## Workflow

1. Copy the current English sources from `en/` into the new language folder.
2. Translate; have a second speaker back-check against the English.
3. Record both contributors in `TRANSLATORS.md`.

The English sources here mirror `../02_Materials/survey/` — if the English
instrument changes, update `en/` and flag every existing translation for
review.
