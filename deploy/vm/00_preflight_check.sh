#!/usr/bin/env bash
# Stops BEFORE any change when the installation would disturb something already on the VM.
# Changes nothing.
# Run alone:  sudo bash vm/00_preflight_check.sh
. "$(dirname "$0")/lib.sh"

# Name of the program listening on a port, empty when the port is free
listener() { ss -Hltnp "sport = :$1" | sed -n 's/.*users:(("\([^"]*\)".*/\1/p' | head -n 1; }

preflight() {
  step "Pre-check"
  tip "ss lists who listens on a port and grep reads the Nginx files: stop before changing anything if a place is taken."
  local owner others
  owner=$(listener "$APP_PORT")
  if [ -n "$owner" ] && ! systemctl is-active --quiet "$APP_NAME"; then
    die "port $APP_PORT is used by '$owner': choose another APP_PORT in project.conf"
  fi
  if [ -n "$WEB_PORT" ]; then
    owner=$(listener "$WEB_PORT")
    [ -z "$owner" ] || [ "$owner" = nginx ] || die "port $WEB_PORT is used by '$owner': choose another WEB_PORT"
    if grep -rEqs "listen[^;#]*[ :]$WEB_PORT([ ;])" /etc/nginx --include='*.conf' --exclude="$APP_NAME.conf"; then
      die "another Nginx site already listens on port $WEB_PORT: choose another WEB_PORT"
    fi
  fi
  if [ "$SHARED_SERVER" != yes ] && [ ! -f "$CONF" ]; then
    # first installation on a VM declared dedicated: check that it really is empty
    others=$(find /etc/nginx/conf.d -name '*.conf' ! -name "$APP_NAME.conf" 2> /dev/null || true)
    if [ -n "$others" ] || [ "$PG_SERVICE" != postgresql ] || [ -n "$(listener 80)" ]; then
      die "this VM already runs something (web site or database): set SHARED_SERVER=yes in project.conf"
    fi
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Checks that the ports are free and that nothing existing would be overwritten."
preflight
finish "No conflict found." "sudo bash vm/01_create_project_folders.sh"
