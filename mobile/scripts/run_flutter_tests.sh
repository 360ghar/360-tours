#!/usr/bin/env bash
# Run in mobile/app. Flutter builds OpenCV before starting the test runner.
set -euo pipefail
log=$(mktemp)
trap 'rm -f "$log"' EXIT

for delay in 60 120 0; do
  if flutter test --no-pub -j 2 "$@" 2>&1 | tee "$log"; then
    exit 0
  else
    status=("${PIPESTATUS[@]}")
  fi
  if (( status[1] != 0 )); then exit "${status[1]}"; fi
  # Retry only the native hook's rate-limited source fetch. Never retry a
  # test failure, a different dependency, or an interrupted process.
  if (( delay == 0 || status[0] != 1 )) ||
     ! grep -Eq "error: downloading 'https://github\.com/opencv/opencv/archive/refs/tags/[0-9.]+\.tar\.gz' failed" "$log" ||
     ! grep -Fq 'The requested URL returned error: 429' "$log" ||
     ! grep -Fq 'Building native assets failed.' "$log" ||
     grep -Eq 'Some tests failed|\[E\]$|[0-9]+:[0-9]+ \+[0-9]+:' "$log"; then
    exit "${status[0]}"
  fi
  echo "OpenCV archive returned HTTP 429. Retrying in ${delay}s." >&2
  sleep "$delay"
done
