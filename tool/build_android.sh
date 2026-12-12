#!/usr/bin/env bash
# Builds the release APK. When a download server refuses or drops a request,
# waits and tries again; any other failure stops at once. Gradle keeps what it
# has already downloaded, so each try needs less.
set -euo pipefail
cd "$(dirname "$0")/.."

log=$(mktemp)
trap 'rm -f "$log"' EXIT
for wait in ${RETRY_WAITS:-30 60 120 240} 0; do
  if flutter build apk --release 2>&1 | tee "$log"; then exit 0; fi
  grep -qE 'downloading artifacts from the network|status code (429|5[0-9][0-9])|Could not (GET|HEAD) ' "$log" || exit 1
  [ "$wait" != 0 ] || break
  echo "A download failed. Trying again in $wait seconds." >&2
  sleep "$wait"
done
echo "The downloads kept failing. Try again later." >&2
exit 1
