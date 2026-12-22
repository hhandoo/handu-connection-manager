#!/usr/bin/env bash
# Takes the screenshots in docs/screenshots, for the README. Runs on Linux.
#
# The app runs against a real SSH server on this machine
# (test/integration/screenshots_test.dart), so it needs the OpenSSH server
# binaries: install openssh-server, or run tool/setup_test_sshd.sh first.
#
# SHOTS_QUICK=1 skips most of the 12-minute wait that fills the server
# monitor's chart: for checking a design change, not for the README.
set -euo pipefail
cd "$(dirname "$0")/.."
out=docs/screenshots
mkdir -p "$out"
SHOTS_DIR=$PWD/$out flutter test test/integration/screenshots_test.dart
ls -l "$out"
