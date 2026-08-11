# 08_Credit

Author list and contribution tracking (CRediT taxonomy; SPAML used
[tenzing](https://tenzing.club/) for this).

**Contents:**
- `author_list.xlsx` — the tenzing contributor spreadsheet (name,
  affiliation, ORCID, CRediT categories, corresponding-author flag). Each
  contributor answers "Author" in the `Author/Acknowledgee` column to be
  listed as an author; other answers (e.g. "Don't agree to be named") exclude
  them from the generated citation.
- `generate_citation_cff.py` — regenerates the repo-root `CITATION.cff` from
  `author_list.xlsx`, so Zenodo picks up the correct author names,
  affiliations, and ORCIDs when a GitHub release is archived.
- `requirements.txt` — Python dependencies for `generate_citation_cff.py`.
- Translator credits, aggregated from the `TRANSLATORS.md` files in
  `../03_Translations/` *(to be added)*.

**Updating the citation for a release:**

```bash
pip install -r 08_Credit/requirements.txt
python 08_Credit/generate_citation_cff.py --version 1.0.0 --date 2026-08-11
```

Edit `author_list.xlsx` first (add/remove contributors, fix an ORCID, change
order), then re-run the script and commit the updated `CITATION.cff` before
tagging the release.

The generated `license: GPL-3.0-or-later` in `CITATION.cff` matches the
scripts/metadata license in
[02_Materials/LICENSE-scripts.md](../02_Materials/LICENSE-scripts.md); update
`LICENSE` in `generate_citation_cff.py` if the repo-wide license decision
changes. Anyone marked `TRUE` in the `Corresponding author?` column is added
to a `contact:` block automatically.
