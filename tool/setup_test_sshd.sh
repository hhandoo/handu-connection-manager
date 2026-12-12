#!/usr/bin/env bash
# Unpacks OpenSSH server binaries into .test-tools/root (no root needed,
# nothing is installed) so the integration tests can run on Debian/Ubuntu.
# Other systems: install openssh-server, or set SSHD_ROOT.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v apt-get >/dev/null || { echo "This helper needs apt. Install openssh-server instead." >&2; exit 1; }
mkdir -p .test-tools/debs .test-tools/root
(cd .test-tools/debs && apt-get download openssh-server openssh-sftp-server)
for deb in .test-tools/debs/openssh-*.deb; do dpkg -x "$deb" .test-tools/root; done
echo "Ready: .test-tools/root/usr/sbin/sshd"
