#!/usr/bin/env bash
# Shared by the scripts of this folder: not run on its own.
# Loads project.conf, checks the machine, defines the folders and the common functions.
# -E the ERR trap also works in functions, -e stop on error, -u no undefined variable
set -Eeuo pipefail

. "$(dirname "${BASH_SOURCE[0]}")/../messages.sh"
# On any failed command: say where, and what to do
trap 'printf "%s[FAILED]%s  step \"%s\", line %s. Read the message above, fix it, run the script again (it is safe).\n" "$C_ERR" "$C_END" "$CURRENT_STEP" "$LINENO" >&2' ERR

# -----------------------------------------------------------------------------
# Load and validate the project variables
# -----------------------------------------------------------------------------
DEPLOY_DIR=$(dirname "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")
PROJECT_CONF=$DEPLOY_DIR/project.conf
[ -f "$PROJECT_CONF" ] || die "project.conf not found in $DEPLOY_DIR"
# shellcheck disable=SC1090
. <(tr -d '\r' < "$PROJECT_CONF")

# These names end up in paths, SQL and configuration files: refuse anything unusual
[[ $APP_NAME =~ ^[a-z][a-z0-9-]*$ ]] || die "invalid APP_NAME: $APP_NAME"
[[ $DB_NAME =~ ^[a-z][a-z0-9_]*$ ]] || die "invalid DB_NAME: $DB_NAME"
[[ $DB_USER =~ ^[a-z][a-z0-9_]*$ ]] || die "invalid DB_USER: $DB_USER"

SHARED_SERVER=${SHARED_SERVER:-no}
WEB_PORT=${WEB_PORT:-}
[ "$SHARED_SERVER" != yes ] || [[ $WEB_PORT =~ ^[0-9]+$ && $WEB_PORT != 80 && $WEB_PORT != 443 ]] \
  || die "shared server: set WEB_PORT in project.conf to a free port other than 80 and 443"

[ "$(id -u)" -eq 0 ] || die "run it with sudo"
. /etc/os-release
[ "$ID" = almalinux ] || die "this script is for AlmaLinux, this is $ID"
ALMA=${VERSION_ID%%.*}

# -----------------------------------------------------------------------------
# Folders, all derived from APP_NAME
# -----------------------------------------------------------------------------
APP_DIR=/opt/$APP_NAME                  # the jars, one folder per release
WEB_DIR=/var/www/$APP_NAME              # the Angular files, one folder per release
DATA_DIR=/var/lib/$APP_NAME             # files written by the application
CONF_DIR=/etc/$APP_NAME                 # configuration and secrets
BACKUP_DIR=/var/backups/$APP_NAME
CONF=$CONF_DIR/install.conf             # your answers to the questions
ENV_FILE=$CONF_DIR/$APP_NAME.env        # environment of the application, with the secrets
CERT_DIR=/etc/pki/nginx/$APP_NAME
BACKUP_SCRIPT=/usr/local/sbin/$APP_NAME-backup.sh
PG_DATA=/var/lib/pgsql/data

# A PostgreSQL already running on this VM (for example postgresql-18) is reused, never replaced.
# Otherwise: the AlmaLinux one, service "postgresql".
PG_SERVICE=$(systemctl list-units --state=active --plain --no-legend 'postgresql*.service' | awk 'NR == 1 {sub(/\.service$/, "", $1); print $1}')
PG_SERVICE=${PG_SERVICE:-postgresql}
# pg_dump must not be older than the server it saves
PG_DUMP=pg_dump
if [[ $PG_SERVICE =~ ^postgresql-([0-9]+)$ ]]; then PG_DUMP=/usr/pgsql-${BASH_REMATCH[1]}/bin/pg_dump; fi

# sudo keeps the name of the real user: the upload is in that user's home
login_user=${SUDO_USER:-root}
UPLOAD_DIR=$(getent passwd "$login_user" | cut -d: -f6)/upload/$APP_NAME
START_DIR=$PWD
cd /tmp # the postgres user cannot enter every folder

# -----------------------------------------------------------------------------
# Common functions
# -----------------------------------------------------------------------------
# Answers given on the first run (02_ask_server_settings.sh)
require_settings() {
  [ -f "$CONF" ] || die "run 02_ask_server_settings.sh first"
  . "$CONF"
}

ask() { # variable, question
  local answer=""
  while [ -z "$answer" ]; do read -r -p "$2: " answer; done
  printf -v "$1" '%s' "$answer"
}

# Reads one value from the application environment file
env_value() { sed -n "s/^$1=//p" "$ENV_FILE" | sed "s/^'//; s/'\$//"; }
