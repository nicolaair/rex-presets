#!/usr/bin/env bash
set -eu

export LC_ALL=C
tag=${1:-}
number='(0|[1-9][0-9]*)'
stable_tag="^v${number}\.${number}\.${number}$"
if [[ ! "$tag" =~ $stable_tag ]]; then
  printf 'Expected a vMAJOR.MINOR.PATCH tag without leading zeros, got %s\n' "$tag" >&2
  exit 1
fi

printf '%s\n' "${tag#v}"
