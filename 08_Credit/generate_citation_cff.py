#!/usr/bin/env python3
"""Regenerate CITATION.cff from 08_Credit/author_list.xlsx.

Reads the tenzing-style contributor spreadsheet, keeps only rows marked
"Author" in the Author/Acknowledgee column (in "Order in publication"),
and writes the authors list into the repo-root CITATION.cff so Zenodo
picks up the right names/ORCIDs/affiliations on release.

Usage:
    python 08_Credit/generate_citation_cff.py [--version X.Y.Z] [--date YYYY-MM-DD]

Requires: openpyxl, pyyaml (pip install openpyxl pyyaml)
"""

import argparse
import datetime
import sys
from pathlib import Path

try:
    import openpyxl
except ImportError:
    sys.exit("Missing dependency: pip install openpyxl pyyaml")
try:
    import yaml
except ImportError:
    sys.exit("Missing dependency: pip install openpyxl pyyaml")

REPO_ROOT = Path(__file__).resolve().parent.parent
XLSX_PATH = REPO_ROOT / "08_Credit" / "author_list.xlsx"
CFF_PATH = REPO_ROOT / "CITATION.cff"

REPO_URL = "https://github.com/ManyTones/manytones"

TITLE = "ManyTones"
ABSTRACT = (
    "ManyTones studies how listeners perceive fundamental-frequency (f0) "
    "perturbations in speech across many language communities."
)
KEYWORDS = ["speech perception", "f0 perturbation", "pitch", "psycholinguistics"]
LICENSE = "GPL-3.0-or-later"

# Zenodo "concept DOI" — stable across releases, always resolves to the
# latest version. Set once after the first GitHub release is archived
# (zenodo.org/account/settings/github, or https://zenodo.org/badge/latestdoi/<repo-id>).
CONCEPT_DOI = "10.5281/zenodo.21889526"


def load_authors(xlsx_path):
    wb = openpyxl.load_workbook(xlsx_path, data_only=True)
    ws = wb["Sheet1"]
    rows = list(ws.iter_rows(values_only=True))
    header, data_rows = rows[0], rows[1:]
    col = {name: i for i, name in enumerate(header) if name is not None}

    authors = []
    contacts = []
    for row in data_rows:
        role = row[col["Author/Acknowledgee"]]
        surname = row[col["Surname"]]
        if role != "Author" or not surname:
            continue  # skip acknowledgees, declines, and blank template rows

        order = row[col["Order in publication"]]
        given = " ".join(
            part
            for part in (row[col["Firstname"]], row[col["Middle name"]])
            if part
        )
        affiliations = [
            row[col[key]]
            for key in ("Affiliation 1", "Affiliation 2", "Affiliation 3")
            if key in col and row[col[key]]
        ]
        orcid = row[col["ORCID iD"]]
        email = row[col["Email address"]] if "Email address" in col else None

        person = {
            "family-names": surname,
            "given-names": given,
        }
        if affiliations:
            person["affiliation"] = "; ".join(affiliations)
        if orcid:
            person["orcid"] = f"https://orcid.org/{orcid}"

        authors.append((order if order is not None else float("inf"), person))

        is_corresponding = "Corresponding author?" in col and row[col["Corresponding author?"]]
        if is_corresponding:
            contact = dict(person)
            if email:
                contact["email"] = email
            contacts.append(contact)

    authors.sort(key=lambda pair: pair[0])
    return [person for _, person in authors], contacts


def build_cff(authors, contacts, version, date_released, version_doi):
    cff = {
        "cff-version": "1.2.0",
        "message": "If you use this software, please cite it as below.",
        "type": "software",
        "title": TITLE,
        "abstract": ABSTRACT,
        "authors": authors,
        "repository-code": REPO_URL,
        "url": REPO_URL,
        "license": LICENSE,
        "keywords": KEYWORDS,
        "version": version,
        "date-released": date_released,
    }
    if contacts:
        cff["contact"] = contacts
    if version_doi:
        cff["doi"] = version_doi
    if CONCEPT_DOI:
        cff["identifiers"] = [
            {
                "type": "doi",
                "value": CONCEPT_DOI,
                "description": "Concept DOI — always resolves to the latest version",
            }
        ]
    return cff


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--version",
        default="0.0.0-unreleased",
        help="Release version to stamp into CITATION.cff (e.g. 1.0.0)",
    )
    parser.add_argument(
        "--date",
        default=datetime.date.today().isoformat(),
        help="Release date, YYYY-MM-DD (default: today)",
    )
    parser.add_argument(
        "--doi",
        default=None,
        help="This release's version-specific Zenodo DOI (e.g. 10.5281/zenodo.21889527), "
        "found on the release's Zenodo record page after archiving",
    )
    args = parser.parse_args()

    if not XLSX_PATH.exists():
        sys.exit(f"Not found: {XLSX_PATH}")

    authors, contacts = load_authors(XLSX_PATH)
    if not authors:
        sys.exit("No authors found — check author_list.xlsx contents/column names.")

    cff = build_cff(authors, contacts, args.version, args.date, args.doi)

    with open(CFF_PATH, "w") as f:
        f.write("# Generated by 08_Credit/generate_citation_cff.py — do not edit by hand.\n")
        f.write("# To update: edit author_list.xlsx, then re-run the script.\n")
        yaml.dump(cff, f, sort_keys=False, allow_unicode=True, default_flow_style=False)

    print(f"Wrote {CFF_PATH} with {len(authors)} author(s):")
    for a in authors:
        print(f"  - {a['given-names']} {a['family-names']}")


if __name__ == "__main__":
    main()
