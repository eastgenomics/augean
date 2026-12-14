#!/usr/bin/env bash
# Generate release artefacts for filing in the CRMF.
#
# Produces:
#   requirements-hashed.txt  — the production lock (requirements.txt) with hashes added,
#                              same pins (DCB §7.1.3)
#   sbom.json                — CycloneDX SBOM of the PRODUCTION install (requirements-hashed.txt
#                              + augean), not of the dev environment (DSPT A4.a)
#
# Run from the repo root with the dev venv active (needs pip-tools and cyclonedx-bom):
#   source .venv/bin/activate
#   bash scripts/generate_release_artefacts.sh
#
# Both output files are gitignored. Download the relevant GitHub Actions
# artefact (release-artefacts-<sha>) from the CI run for the release commit
# and file alongside the CSCR in CRMF/evidence/release_configs/.

set -euo pipefail

pins() {
    # name==version for every pinned requirement, normalised and sorted
    sed -n 's/^\([A-Za-z0-9_.-]\+==[^ \\;]*\).*/\1/p' "$1" | tr 'A-Z_' 'a-z-' | sort
}

echo "Generating hashed requirements from requirements.txt..."
# Seed the output with the production lock: pip-compile keeps the pins already in its
# output file, so only hashes are added and nothing is re-resolved from version ranges.
cp requirements.txt requirements-hashed.txt
pip-compile pyproject.toml --no-strip-extras --generate-hashes --output-file requirements-hashed.txt

if ! diff <(pins requirements.txt) <(pins requirements-hashed.txt); then
    echo "ERROR: requirements-hashed.txt pins differ from requirements.txt (diff above)." >&2
    echo "       Regenerate requirements.txt first (see README, 'Updating dependencies')." >&2
    exit 1
fi
echo "  -> requirements-hashed.txt ($(pins requirements-hashed.txt | wc -l) pins, identical to requirements.txt)"

echo "Generating SBOM of the production install..."
prod_venv="$(mktemp -d)"
trap 'rm -rf "$prod_venv"' EXIT
python -m venv "$prod_venv"
# Match the documented production install (README: "pip install --upgrade pip" first), so the
# SBOM records the pip a deployment gets rather than the one bundled with the venv.
"$prod_venv/bin/python" -m pip install --quiet --upgrade pip
"$prod_venv/bin/python" -m pip install --quiet --require-hashes --no-deps -r requirements-hashed.txt
"$prod_venv/bin/python" -m pip install --quiet --no-deps .
cyclonedx-py environment --output-format json --output-file sbom.json "$prod_venv/bin/python"
echo "  -> sbom.json"

echo ""
echo "Done. File these in CRMF/evidence/release_configs/ alongside the CSCR for this release."
