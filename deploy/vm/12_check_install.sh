#!/usr/bin/env bash
# Checks that everything runs and is closed to the outside. Also makes a backup.
# Changes no configuration. Prints OK or FAIL for each point.
# Run alone:  sudo bash vm/12_check_install.sh
. "$(dirname "$0")/lib.sh"

# Each check is silent and only reports OK or FAIL; all of them run even if one fails
failures=0
verify() { # description, command...
  local label=$1
  shift
  if "$@" &> /dev/null; then
    ok "$label"
  else
    printf '%s[FAIL]%s    %s\n' "$C_ERR" "$C_END" "$label"
    failures=$((failures + 1))
  fi
}

local_only() { # port: listening, and on the loopback address only
  local addresses
  addresses=$(ss -Hltn "sport = :$1" | awk '{print $4}')
  [ -n "$addresses" ] && ! grep -Evq '^(127\.0\.0\.1|\[::1\]|\[::ffff:127\.0\.0\.1\]):' <<< "$addresses"
}

# Calls Nginx on this VM with the real server name, without depending on DNS
http_status() { # expected code, path
  local scheme=https port=${WEB_PORT:-443}
  if [ "$TLS" = none ]; then scheme=http port=${WEB_PORT:-80}; fi
  [ "$(curl -sk -o /dev/null -w '%{http_code}' --resolve "$SERVER_NAME:$port:127.0.0.1" "$scheme://$SERVER_NAME:$port$2")" = "$1" ]
}

# Fails when the certificate expires within 14 days
certificate_valid() {
  echo | openssl s_client -connect "127.0.0.1:${WEB_PORT:-443}" -servername "$SERVER_NAME" 2> /dev/null | openssl x509 -noout -checkend $((14 * 86400))
}

check() {
  step "Checks"
  require_settings
  tip "systemctl tells if a service runs, ss who listens, curl what a user would receive. Nothing is modified."
  local service
  local services=("$PG_SERVICE" "$APP_NAME" nginx crond)
  if [ "$SHARED_SERVER" != yes ]; then services+=(firewalld fail2ban); fi
  for service in "${services[@]}"; do
    verify "service $service is running" systemctl is-active --quiet "$service"
    verify "service $service starts at boot" systemctl is-enabled --quiet "$service"
  done
  verify "SELinux is Enforcing" test "$(getenforce)" = Enforcing
  if [ "$SHARED_SERVER" != yes ]; then
    verify "firewall allows http" firewall-cmd --query-service=http
    verify "firewall allows https" firewall-cmd --query-service=https
  elif systemctl is-active --quiet firewalld; then
    verify "firewall allows port $WEB_PORT" firewall-cmd --query-port="$WEB_PORT/tcp"
  fi
  verify "application is healthy" curl -fs "http://127.0.0.1:$APP_PORT$HEALTH_PATH"
  verify "port $APP_PORT is local only" local_only "$APP_PORT"
  verify "port 5432 is local only" local_only 5432
  verify "profile is $SPRING_PROFILE" grep -qx "SPRING_PROFILES_ACTIVE=$SPRING_PROFILE" "$ENV_FILE"
  verify "$ENV_FILE is mode 640" test "$(stat -c %a "$ENV_FILE")" = 640
  verify "web pages answer 200" http_status 200 /
  if [ -n "$PROTECTED_PATH" ]; then verify "API without login answers 401" http_status 401 "$PROTECTED_PATH"; fi
  if [ "$TLS" != none ]; then verify "certificate is valid for 14 days or more" certificate_valid; fi
  verify "backup works" "$BACKUP_SCRIPT"

  if [ -n "$ADMIN_PASSWORD_VAR" ] && grep -q "^$ADMIN_PASSWORD_VAR=" "$ENV_FILE"; then
    warn "TODO: sign in, change the password, delete the two administrator lines in $ENV_FILE, then: sudo systemctl restart $APP_NAME"
  fi
  warn "TODO by hand: copy backups off the VM, test a restore, set up monitoring, reboot once and check again."
  [ "$failures" -eq 0 ] || die "$failures check(s) failed, look at: journalctl -u $APP_NAME"
}

# --- Run ----------------------------------------------------------------------
intro "Verifies services, firewall, ports, web pages, API, certificate and backup." \
  "Changes no configuration."
check
finish "The installation is healthy."
