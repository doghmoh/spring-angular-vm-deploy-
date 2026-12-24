#!/usr/bin/env bash
# Writes the state of the installation and recent log lines to a file, to send to a colleague.
# Secret values are masked. Nothing is sent anywhere.
# Run alone:  sudo bash vm/report.sh
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/lib_release.sh"

vm=$(dirname "$(readlink -f "$0")")
home=$(getent passwd "$login_user" | cut -d: -f6)
file=$home/report-$APP_NAME-$RUN_ID.txt

collect() {
  echo "Report of $APP_NAME, $(date)"
  echo "AlmaLinux $VERSION_ID, shared server: $SHARED_SERVER"
  bash "$vm/status.sh" 2>&1 || true
  bash "$vm/versions.sh" 2>&1 || true
  printf '\n==> Service\n'
  systemctl status "$APP_NAME" --no-pager 2>&1 || true
  printf '\n==> Last log lines\n'
  journalctl -u "$APP_NAME" -n 200 --no-pager 2>&1 || true
}

step "Report"
install -o "$login_user" -m 600 /dev/null "$file"
collect | mask_secrets "$ENV_FILE" > "$file"
warn "Logs can contain personal data: read the file before sending it."
finish "Report written to $file"
