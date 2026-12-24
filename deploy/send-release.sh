#!/usr/bin/env bash
# =============================================================================
#  Runs on YOUR machine (Linux or Git Bash): calls the scripts of local/ in order.
#  It never installs anything: that is install-vm.sh, on the VM.
#
#  Usage:  bash deploy/send-release.sh [server settings file, default deploy/deploy.env]
# =============================================================================
# -e: a failing build or test stops everything, nothing is sent
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)

if [ $# -gt 0 ]; then export SERVER_CONF=$1; fi
# fail before the long build when the server settings are missing
[ -f "${SERVER_CONF:-$dir/deploy.env}" ] || { echo "ERROR: copy deploy.env.example to deploy.env and fill it in" >&2; exit 1; }

. "$dir/messages.sh"
intro "1. Build the jar (with tests)" "2. Build the web application (lint, tests)" "3. Copy both to the server" \
  "The first error stops everything: nothing incomplete is sent."
export RUN_ALL=1
choose_mode
for script in "$dir"/local/[0-9]_*.sh; do bash "$script"; done
