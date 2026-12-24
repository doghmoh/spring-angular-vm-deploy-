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

# -----------------------------------------------------------------------------
# Installation record: what the installation really created, so that uninstall
# never removes something that was there before
# -----------------------------------------------------------------------------
case $APP_NAME in
  root | nginx | postgres | postgresql | sshd | systemd | java | pki | rpm | dnf | tomcat | docker)
    die "APP_NAME=$APP_NAME is the name of a system component: choose another one" ;;
esac

RECORD=$CONF_DIR/installed.list
RUN_ID=${RUN_ID:-$(date +%Y%m%d-%H%M%S)}
export RUN_ID

recorded() { # kind [value]
  [ -f "$RECORD" ] && awk -F'|' -v k="$1" -v v="${2:-}" '$3 == k && (v == "" || $4 == v) {found = 1} END {exit !found}' "$RECORD"
}

record() { # kind value
  [ -d "$CONF_DIR" ] || install -d -m 750 "$CONF_DIR"
  [ -f "$RECORD" ] || install -o root -g root -m 600 /dev/null "$RECORD"
  if ! recorded "$1" "$2"; then
    printf '%s|%s|%s|%s\n' "$(date '+%Y-%m-%d %H:%M')" "$RUN_ID" "$1" "$2" >> "$RECORD"
  fi
}

forget() { # kind
  if [ -f "$RECORD" ]; then sed -i "/^[^|]*|[^|]*|$1|/d" "$RECORD"; fi
}

# -----------------------------------------------------------------------------
# Database and backup helpers
# -----------------------------------------------------------------------------
pg() { sudo -u postgres psql -tAc "$1"; }
pg_reachable() { command -v psql > /dev/null && pg 'select 1' > /dev/null 2>&1; }
database_exists() { [ "$(pg "select 1 from pg_database where datname='$1'")" = 1 ]; }
role_exists() { [ "$(pg "select 1 from pg_roles where rolname='$1'")" = 1 ]; }
database_is_local() { [ ! -f "$ENV_FILE" ] || [[ $(env_value DB_URL) == *//127.0.0.1:* ]]; }

# Database and uploaded files into a folder. Unlike the nightly backup it deletes nothing.
backup_to() { # folder
  local stamp
  stamp=$(date +%Y%m%d-%H%M%S)
  install -d -o root -g root -m 700 "$1"
  if database_is_local && database_exists "$DB_NAME"; then
    (umask 077; sudo -u postgres "$PG_DUMP" -Fc "$DB_NAME" > "$1/db-$stamp.dump")
    echo "Database saved in $1/db-$stamp.dump"
  fi
  if [ -d "$DATA_DIR/uploads" ]; then
    (umask 077; tar -C "$DATA_DIR" -czf "$1/uploads-$stamp.tar.gz" uploads)
    echo "Files saved in $1/uploads-$stamp.tar.gz"
  fi
}

# Says what would be done in a dry run, does it otherwise
change() { # description, command...
  local label=$1
  shift
  if [ "${DRY_RUN:-no}" = yes ]; then
    info "would $label"
  else
    info "$label"
    "$@"
  fi
}

# Destructive commands: the person types the expected words
confirm_typed() { # expected words, question
  [ -t 0 ] || die "this command asks for a confirmation: run it in a terminal"
  local answer
  read -r -p "$2 (type: $1): " answer
  [ "$answer" = "$1" ] || die "not confirmed, nothing changed"
}
