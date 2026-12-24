#!/usr/bin/env bash
# Shared by the scripts of this folder: not run on its own.
set -euo pipefail

. "$(dirname "${BASH_SOURCE[0]}")/../messages.sh"

# -----------------------------------------------------------------------------
# Settings
# -----------------------------------------------------------------------------
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
server_conf=${SERVER_CONF:-$script_dir/deploy.env}
# tr: files saved with Windows line endings must still work
# shellcheck disable=SC1090
. <(tr -d '\r' < "$script_dir/project.conf")
# shellcheck disable=SC1090
if [ -f "$server_conf" ]; then . <(tr -d '\r' < "$server_conf"); fi

: "${APP_NAME:?set APP_NAME in project.conf}"
BACKEND_DIR=${BACKEND_DIR:-$script_dir/..}
FRONTEND_DIR=${FRONTEND_DIR:-$BACKEND_DIR/$FRONTEND_DIR_DEFAULT}
# Absolute paths: the scripts change folder
[ -d "$BACKEND_DIR" ] || die "no such folder: BACKEND_DIR=$BACKEND_DIR. Leave BACKEND_DIR= empty in $server_conf"
[ -d "$FRONTEND_DIR" ] || die "no such folder: FRONTEND_DIR=$FRONTEND_DIR. Leave FRONTEND_DIR= empty in $server_conf"
BACKEND_DIR=$(cd "$BACKEND_DIR" && pwd)
FRONTEND_DIR=$(cd "$FRONTEND_DIR" && pwd)

# Builds and tests on this machine must never reach a shared service
for name in ${LOCAL_BUILD_BLANK_VARS:-}; do export "$name="; done
