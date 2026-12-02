#!/bin/sh
set -eu

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  printf 'Usage: %s VERSION [CHANGELOG]\n' "$0" >&2
  exit 1
fi

version=$1
changelog=${2:-CHANGELOG.md}
if ! awk -v heading="## [$version]" '
  { sub(/\r$/, "") }
  /^## \[/ {
    if (in_section) exit
    in_section = index($0, heading) == 1
    next
  }
  in_section && /^[[:space:]]*$/ {
    if (has_body) blank_lines = blank_lines $0 "\n"
    next
  }
  in_section {
    printf "%s%s\n", blank_lines, $0
    blank_lines = ""
    has_body = 1
  }
  END { if (!has_body) exit 1 }
' "$changelog"; then
  printf 'Missing or empty release notes for %s in %s\n' "$version" "$changelog" >&2
  exit 1
fi
