#!/bin/sh
set -eu

fixture=spec/fixtures/CHANGELOG.md

fail() {
  printf 'Release tests: %s\n' "$1" >&2
  exit 1
}

# Keep a sentinel so command substitution cannot hide extra trailing blank lines.
notes=$(scripts/release-notes.sh 1.2.3 "$fixture" && printf '.') ||
  fail 'could not extract 1.2.3'
expected_notes='### Added

- Tracker packaging.
  - Nested release note.
.'
[ "$notes" = "$expected_notes" ] ||
  fail 'expected the trimmed body of 1.2.3, ending before 1.2.2'
printf '%s\n' 'ok - release notes are trimmed and stop at the next version'

for version in 1.2 1.2.2; do
  if error=$(scripts/release-notes.sh "$version" "$fixture" 2>&1); then
    fail "expected 1 for missing or empty version $version"
  else
    status=$?
  fi
  [ "$status" -eq 1 ] || fail "expected 1 for $version, got $status"
  case "$error" in
    *"$version"*) ;;
    *) fail "expected a diagnostic naming $version" ;;
  esac
done
printf '%s\n' 'ok - missing and empty versions exit 1 with diagnostics'

changelog=$(mktemp)
trap 'rm -f "$changelog"' EXIT
printf '%s' '## [1.2.3]
- Previous release.

## [1.2.2]

- Last release.' > "$changelog"
notes=$(scripts/release-notes.sh 1.2.2 "$changelog" && printf '.') ||
  fail 'could not extract the last section of a changelog without a final newline'
[ "$notes" = '- Last release.
.' ] || fail 'expected the last release note with a final newline'
printf '%s\n' 'ok - release notes include the last section without a final newline'

version=$(scripts/release-version.sh v0.12.3) || fail 'could not validate v0.12.3'
[ "$version" = 0.12.3 ] || fail 'expected version 0.12.3 from tag v0.12.3'
printf '%s\n' 'ok - stable tag v0.12.3 yields version 0.12.3'
for tag in v0.2.0-rc.1 v0.2.0+b.1 v01.2.3 v1.02.3 v1.2.03; do
  if error=$(scripts/release-version.sh "$tag" 2>&1); then
    fail "expected rejection of tag $tag"
  else
    status=$?
  fi
  [ "$status" -eq 1 ] || fail "expected 1 for $tag, got $status"
  case "$error" in
    *"$tag"*) ;;
    *) fail "expected a diagnostic naming $tag" ;;
  esac
  printf 'ok - rejected tag %s\n' "$tag"
done

version=1.2.3
sha=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
formula=$(scripts/formula.sh "$version" "$sha") || fail 'could not generate formula'
if command -v ruby >/dev/null 2>&1; then
  printf '%s\n' "$formula" | ruby -c || fail 'generated formula is not valid Ruby'
else
  printf '%s\n' 'skip - Ruby is unavailable, skipping formula syntax check'
fi

assert_formula_line() {
  printf '%s\n' "$formula" | grep -Fxq "$1" || fail "formula is missing: $1"
}

assert_formula_line "  url \"https://github.com/nicolaair/rex-presets/archive/refs/tags/v$version.tar.gz\""
assert_formula_line "  sha256 \"$sha\""
assert_formula_line '    pkgshare.install "rex_presets"'
assert_formula_line '    pkgshare.install "rex_presets.lua"'
assert_formula_line '    bin.install "bin/rex-presets-tracker"'
assert_formula_line '    bin.install "bin/rex-presets"'
assert_formula_line '    assert_path_exists pkgshare/"rex_presets.lua"'
assert_formula_line '    assert_path_exists pkgshare/"rex_presets/lib/client.lua"'
assert_formula_line '    assert_path_exists pkgshare/"rex_presets/scripts/attention_tracker.lua"'
assert_formula_line '    assert_predicate bin/"rex-presets-tracker", :executable?'
assert_formula_line '    assert_predicate bin/"rex-presets", :executable?'
assert_formula_line '    system bin/"rex-presets", "list"'
printf '%s\n' 'ok - formula has the release archive, checksum, install and test paths'

service=$(printf '%s\n' "$formula" | awk '
  /^  service do$/ { in_service = 1; next }
  /^  end$/ { in_service = 0 }
  in_service { print }
')
expected_service='    run [opt_bin/"rex-presets-tracker"]
    keep_alive true
    log_path var/"log/rex-presets-tracker.log"
    error_log_path var/"log/rex-presets-tracker.log"'
[ "$service" = "$expected_service" ] || fail 'expected exactly the four portable service settings'
printf '%s\n' 'ok - service block has exactly run, keep_alive, log_path and error_log_path'

assert_formula_line '      Enable presets with `rex-presets add agents typography`.'
assert_formula_line '      Run `rex-presets list` to see available presets and groups.'
assert_formula_line '      For unseen-first `alt+cmd+.`, run: brew services start rex-presets'
assert_formula_line '      Run the tracker on the same machine and as the same user as the Rex server'
linux_caveat='On Linux the service is a systemd user unit; to keep it running while you are logged out, run: loginctl enable-linger $USER'
printf '%s\n' "$formula" | awk -v caveat="$linux_caveat" '
  /^    if OS[.]linux[?]$/ { in_linux = 1 }
  /^    (else|elsif|end)([[:space:]]|$)/ { in_linux = 0 }
  index($0, caveat) {
    if (!in_linux) outside_linux = 1
    count++
  }
  END { if (outside_linux || count != 1) exit 1 }
' || fail 'expected the Linux caveat only inside if OS.linux?'
printf '%s\n' 'ok - formula has the setup caveats and guards the Linux hint with OS.linux?'
