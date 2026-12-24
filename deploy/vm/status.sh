#!/usr/bin/env bash
# How far the installation is, checked on the real files and services. Changes nothing.
# Run alone:  sudo bash vm/status.sh
. "$(dirname "$0")/lib.sh"

total=0
complete=0
next=""

# A step is OK when all its parts are there, MISSING when none is, PARTIAL otherwise.
# Each part is "label::command".
check_step() { # title, how to finish it, part...
  local title=$1 hint=$2 part label command found=0 count=0 absent=()
  shift 2
  for part in "$@"; do
    label=${part%%::*}
    command=${part#*::}
    count=$((count + 1))
    if eval "$command" &> /dev/null; then found=$((found + 1)); else absent+=("$label"); fi
  done
  total=$((total + 1))
  if [ "$found" -eq "$count" ]; then
    complete=$((complete + 1))
    ok "$title"
    return 0
  fi
  local state=PARTIAL list
  if [ "$found" -eq 0 ]; then state=MISSING; fi
  list=$(printf '%s, ' "${absent[@]}")
  printf '%s[%s]%s %s: no %s\n' "$C_WARN" "$state" "$C_END" "$title" "${list%, }"
  if [ -z "$next" ]; then next=$hint; fi
}

not_applicable() { info "[--]      $1: $2"; }

status() {
  local install="sudo bash $DEPLOY_DIR/install-vm.sh"
  step "Installation of $APP_NAME"

  check_step "Account and folders" "$install" \
    "account::id $APP_NAME" "program folder::[ -d $APP_DIR/releases ]" "web folder::[ -d $WEB_DIR/releases ]" \
    "data folder::[ -d $DATA_DIR/uploads ]" "configuration folder::[ -d $CONF_DIR ]" "backup folder::[ -d $BACKUP_DIR ]"
  check_step "Server settings" "$install" "answers saved::[ -f $CONF ]"
  check_step "Packages" "$install" \
    "Java $JAVA_VERSION::rpm -q java-$JAVA_VERSION-openjdk-headless" "Nginx::rpm -q nginx" \
    "PostgreSQL client::command -v psql" "cron::rpm -q cronie" "openssl::rpm -q openssl"

  if [ "$SHARED_SERVER" = yes ]; then
    not_applicable "System security" "left to the administrator of the shared server"
    if systemctl is-active --quiet firewalld; then
      check_step "Firewall" "$install" "open port $WEB_PORT::firewall-cmd --query-port=$WEB_PORT/tcp"
    else
      not_applicable "Firewall" "firewalld is not running"
    fi
  else
    check_step "System security" "$install" \
      "automatic updates::systemctl is-enabled dnf-automatic.timer" "fail2ban::systemctl is-active fail2ban"
    check_step "Firewall" "$install" \
      "http::firewall-cmd --query-service=http" "https::firewall-cmd --query-service=https"
  fi

  check_step "Configuration and secrets" "$install" \
    "environment file::[ -f $ENV_FILE ]" "database password::grep -q ^DB_PASSWORD= $ENV_FILE"
  if database_is_local; then
    check_step "Database" "$install" \
      "running PostgreSQL::pg_reachable" "user $DB_USER::role_exists $DB_USER" "database $DB_NAME::database_exists $DB_NAME"
  else
    not_applicable "Database" "on another server"
  fi
  check_step "Service" "$install" \
    "service file::[ -f /etc/systemd/system/$APP_NAME.service ]" "start at boot::systemctl is-enabled $APP_NAME" \
    "running process::systemctl is-active $APP_NAME"
  check_step "Nginx site" "$install" \
    "site file::[ -f /etc/nginx/conf.d/$APP_NAME.conf ]" "running Nginx::systemctl is-active nginx" \
    "valid configuration::nginx -t"
  check_step "Nightly backup" "$install" \
    "backup script::[ -x $BACKUP_SCRIPT ]" "schedule::[ -f /etc/cron.d/$APP_NAME-backup ]"
  check_step "Release" "$install release" \
    "jar::[ -s $APP_DIR/current/app.jar ]" "web pages::[ -f $WEB_DIR/current/$FRONTEND_INDEX ]" \
    "healthy application::curl -fs --max-time 5 http://127.0.0.1:$APP_PORT$HEALTH_PATH"

  echo
  info "Installation: $((complete * 100 / total))% ($complete of $total steps)"
  if [ -n "$next" ]; then info "Next: $next"; fi
}

status
