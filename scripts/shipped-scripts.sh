#!/bin/bash
# Fails when a script in DIR loads one of scripts/ that is not in DIR: what a release (package-release.sh) or the image
# (docker-build.sh) leaves out is missed only in an installed copy. 0.60.0 left out subsystem-audit.py, and every
# crawl.py --keep-data walk failed there.
#
# Usage: scripts/shipped-scripts.sh DIR [NAME...]    (NAME: a script that is left out on purpose)
#
# A heuristic: `import NAME` of a sibling, sibling("NAME"), a quoted "NAME.py" / "NAME.sh", and "$ROOT/scripts/NAME" in
# the launcher. Names built at run time (importlib with a variable, a path joined with a separator) are not seen.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$1"; shift
LEFT_OUT=" $* "
MISSING=0
for f in "$DIR"/*.py "$ROOT/apksim"; do
  [[ -e "$f" ]] || continue
  for n in $( if [[ "$f" == "$ROOT/apksim" ]]; then
                grep -oE '\$ROOT/scripts/[A-Za-z0-9_-]+\.(py|sh)' "$f" | sed 's#.*/##' || true
              else
                (grep -E "^[[:space:]]*(import|from)[[:space:]]+[A-Za-z0-9_]" "$f" \
                   | sed -E 's/^[[:space:]]*(import|from)[[:space:]]+//; s/[[:space:]]+(import|as)[[:space:]].*//' \
                   | tr ',' '\n' | awk '{print $1 ".py"}') || true
                (grep -oE "sibling\([\"'][A-Za-z0-9_-]+[\"']\)" "$f" | sed -E "s/.*[\"']([^\"']+)[\"'].*/\1.py/") || true
                (grep -oE "[\"'][A-Za-z0-9_-]+\.(py|sh)[\"']" "$f" | tr -d "\"'") || true
              fi | sort -u); do
    if [[ -e "$ROOT/scripts/$n" && ! -e "$DIR/$n" && "$LEFT_OUT" != *" $n "* ]]; then
      echo "shipped-scripts.sh: $(basename "$f") loads scripts/$n, which does not ship" >&2
      MISSING=1
    fi
  done
done
exit "$MISSING"
