#!/usr/bin/env bash
set -eu

script=$(cd "$(dirname "$0")/.." && pwd)/batch-set-folder-icons.sh
fixture=$(mktemp -d "${TMPDIR:-/tmp}/folder-icons.XXXXXX")
fixture=$(cd "$fixture" && pwd -P)
trap 'rm -rf "$fixture"' EXIT

fail() { printf 'FAIL: %s\n%s\n' "$1" "$output" >&2; exit 1; }
run() {
  local expected=$1 status=0
  shift
  output=$(bash "$script" "$@" 2>&1) || status=$?
  [[ $status == "$expected" ]] || fail "Expected status $expected, got $status"
}
expect() { [[ $output == *"$1"* ]] || fail "Missing: $1"; }

run 0 --help
run 2 --path "$fixture/missing"
run 2 --path "$fixture" --exclude-name bad/path
run 2 --path "$fixture" --exclude-name --apply
run 2 --path "$fixture" --unknown

# Exercise the real Finder backend only on disposable macOS directories.
if [[ $(uname -s) == Darwin ]]; then
  root="$fixture/Album [天空]"
  child="$root/"$'nested\nfolder'
  mkdir -p "$child"
  # One 16x16 BGRA bitmap, doubled DIB height for the 1-bit AND mask.
  {
    printf '\000\000\001\000\001\000\020\020\000\000\001\000\040\000\150\004\000\000\026\000\000\000'
    printf '\050\000\000\000\020\000\000\000\040\000\000\000\001\000\040\000'
    for ((i=0; i<24; i++)); do printf '\000'; done
    for ((i=0; i<256; i++)); do printf '\000\000\377\377'; done
    for ((i=0; i<64; i++)); do printf '\000'; done
  } > "$root/icon.ico"
  cp "$root/icon.ico" "$child/ICON.ICO"
  printf 'keep' > "$root/Desktop.ini"
  hashes() { shasum -a 256 "$root/icon.ico" "$child/ICON.ICO" "$root/Desktop.ini"; }
  original=$(hashes)
  resource=$'Icon\r'
  run 0 --path "$root" --overwrite
  expect 'Would update 2 folder(s). Skipped: 0. Failed: 0.'
  [[ ! -e $root/$resource && ! -e $child/$resource ]] || fail 'Preview set a custom icon'
  run 0 --path "$root" --apply
  expect 'Updated 2 folder(s). Skipped: 0. Failed: 0.'
  run 0 --path "$root" --apply
  expect 'Updated 0 folder(s). Skipped: 2. Failed: 0.'
  expect 'Existing custom icon'
  run 0 --path "$root" --apply --overwrite
  expect 'Updated 2 folder(s). Skipped: 0. Failed: 0.'
  [[ $(hashes) == "$original" ]] || fail 'Source content changed'
  mkdir "$root/invalid"
  printf 'not an image' > "$root/invalid/icon.ico"
  run 1 --path "$root"
  expect 'Cannot decode icon.ico'
  expect 'Skipped: 2. Failed: 1.'
  # NSImage also decodes a mislabeled PNG. It must not replace a Finder icon.
  printf '%s' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC' |
    base64 -D > "$root/invalid/icon.ico"
  run 1 --path "$root/invalid" --apply
  expect 'Expected ICO'
  [[ ! -e $root/invalid/$resource ]] || fail 'Applied a mislabeled PNG'
  echo 'PASS: native AppKit preview, apply, repeat, overwrite and invalid image.'
else
  echo 'SKIP: native AppKit requires macOS.'
fi

# Controlled backend for traversal and per-folder failures.
bin="$fixture/bin"
mkdir "$bin"
printf '%s\n' '#!/bin/bash' 'echo Darwin' > "$bin/uname"
printf '%s\n' '#!/bin/bash' '[[ $PWD == "$caller" ]] || exit 1' \
  'case $5 in */bad) exit 1 ;; *) echo PREVIEW ;; esac' > "$bin/osascript"
printf '%s\n' '#!/bin/bash' 'exit 1' > "$bin/xattr"
chmod +x "$bin/uname" "$bin/osascript" "$bin/xattr"
export PATH="$bin:$PATH"
export caller=$PWD
root="$fixture/scan"
for name in .git .PHOTO-DATES 'Keep[1]' Keep1 custom bad good; do
  mkdir -p "$root/$name"
  touch "$root/$name/Icon.ico"
done
ln -s "$root/good" "$root/link"
ln -s "$root/good/Icon.ico" "$root/icon.ico"
touch "$root/good/icon.ico.bak"
run 2 --path "$root/link/"
run 2 --path "$root/link/."
run 2 --path "$root/.git"
run 1 --path="$root" --exclude-name 'Keep[1]' --exclude-name CUSTOM
expect 'Would update 2 folder(s). Skipped: 1. Failed: 1.'
expect '/good'
expect '/Keep1'
mkdir "$root/"$'trailing\n'
touch "$root/"$'trailing\n/icon.ico'
run 0 --path "$root/"$'trailing\n'
expect 'Would update 1 folder(s).'
run 1 --path "$root" --no-default-exclusions --exclude-name custom
expect 'Would update 6 folder(s). Skipped: 1. Failed: 1.'
mkdir "$root/ambiguous"
touch "$root/ambiguous/icon.ico"
if [[ ! -e $root/ambiguous/ICON.ICO ]]; then
  touch "$root/ambiguous/ICON.ICO"
  run 0 --path "$root/ambiguous"
  expect 'Ambiguous icon.ico names'
else
  # Feed the two candidate spellings directly on case-insensitive volumes.
  mkdir "$fixture/empty"
  output=$(
    source "$script" --path "$fixture/empty"
    process_folder "$fixture/scan/ambiguous" icon.ico ICON.ICO
  )
  expect 'Ambiguous icon.ico names'
  echo 'PASS: simulated case variants on a case-insensitive volume.'
fi
touch "$root/good/"$'Icon\r'
run 0 --path "$root/good" --overwrite --apply
expect 'Unsafe Finder icon resource'
printf '%s\n' '#!/bin/bash' 'exit 1' > "$bin/find"
chmod +x "$bin/find"
run 1 --path "$root"
expect 'Incomplete directory scan.'
echo 'PASS: folder icon traversal, exclusions, symlinks and failure handling.'
