#!/bin/bash
# Repo checks the compiler cannot make. `make check` runs them, locally and in CI.
# No exceptions exist. If one is needed, a human approves it on the offending line with a reason and an expiry date.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
failed=0
# fail <message> <offending lines>: an empty second argument means the check passed
fail() {
  [ -z "$2" ] && return
  printf 'error: %s\n%s\n' "$1" "$2" >&2
  failed=1
}

# This repo is public.
fail "real Bluetooth address: use AA-BB-CC-DD-EE-FF (or AA-BB-CC-DD-EE-xx)" \
  "$(git grep --untracked -noIE '([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}' | grep -viE ':AA[:-]BB[:-]CC[:-]DD[:-]EE[:-]')"

fail "IOBluetooth's isConnected() is also true while a connection is being tried: use Trackpad.connected" \
  "$(git grep --untracked -nE '\.isConnected\(' -- '*.swift')"
fail "only Trackpad.swift may import IOBluetooth: add what you need to struct Trackpad" \
  "$(git grep --untracked -nE '^import IOBluetooth' -- '*.swift' | grep -v '^Sources/tpad-auto-switch/Trackpad.swift:')"

exit $failed
