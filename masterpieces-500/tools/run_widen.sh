#!/bin/bash
# Re-run the candidate pipeline with a wider net (works with >= 6 sitelinks), then select again.
set -u
cd "$(dirname "$0")/.."
step() { echo "=== $1 $(date +%H:%M:%S)"; shift; "$@" || { echo "STEP FAILED: $*"; exit 1; }; }
step 01 python3 -u tools/01_candidates.py
step 01b python3 -u tools/01b_series.py
step 02 python3 -u tools/02_enrich.py
step 03 python3 -u tools/03_resolve.py 4500
step 03b python3 -u tools/03b_commons_plan.py
step 04a python3 -u tools/04a_labels.py
step 04 python3 -u tools/04_select.py 500 14
step 04c python3 -u tools/04c_dates.py
step 04b python3 -u tools/04b_names.py
echo "WIDEN DONE $(date +%H:%M:%S)"
