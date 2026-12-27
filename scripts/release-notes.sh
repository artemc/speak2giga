#!/bin/bash
# Prints the CHANGELOG.md section of one version. Fails if there is none.
set -euo pipefail
awk -v version="${1:?usage: release-notes.sh <version>}" '
  /^## / { found = ($2 == version); next }
  found && (NF || text) { text = text $0 "\n"; if (NF) full = text }
  END { if (full == "") exit 1; printf "%s", full }
' "$(dirname "$0")/../CHANGELOG.md" || { echo "::error::CHANGELOG.md has no section for $1" >&2; exit 1; }
