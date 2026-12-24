#!/usr/bin/env bash
# Removes what the installation added. Keeps the data unless PURGE=yes. DRY_RUN=yes only lists.
# Never removes packages, PostgreSQL, Nginx, SELinux settings or SSH hardening.
# Run alone:  sudo bash vm/uninstall.sh
. "$(dirname "$0")/lib.sh"

PURGE=${PURGE:-no}
DRY_RUN=${DRY_RUN:-no}
UNIT=/etc/systemd/system/$APP_NAME.service
SITE=/etc/nginx/conf.d/$APP_NAME.conf
SNIPPET=/etc/nginx/snippets/$APP_NAME-proxy.conf
CRON=/etc/cron.d/$APP_NAME-backup
FINAL_DIR=/root/$APP_NAME-final-backup-$RUN_ID

# A folder is removed only when it looks like the one the installation made
app_folder()  { [ -d "$APP_DIR/releases" ]; }
web_folder()  { [ -d "$WEB_DIR/releases" ]; }
data_folder() { [ -d "$DATA_DIR" ] && [ "$(stat -c %U "$DATA_DIR")" = "$APP_NAME" ]; }
conf_folder() { [ -f "$CONF" ] || [ -f "$ENV_FILE" ] || [ -f "$RECORD" ]; }

# Read before anything is removed: the record is in the configuration folder
had_record=no
if [ -f "$RECORD" ]; then had_record=yes; fi
port="" database=no dbuser=no account=no
if recorded port; then port=$(awk -F'|' '$3 == "port" {print $4}' "$RECORD" | tail -n 1); fi
if recorded database "$DB_NAME"; then database=yes; fi
if recorded dbuser "$DB_USER"; then dbuser=yes; fi
if recorded account "$APP_NAME" || [ "$had_record" = no ]; then account=yes; fi

manual=()
if [ -z "$port" ] && [ -n "$WEB_PORT" ]; then manual+=("firewall port $WEB_PORT/tcp, if it was opened for this application"); fi
if [ "$SHARED_SERVER" != yes ]; then manual+=("firewall services http and https"); fi
if [ "$PURGE" = yes ]; then
  if [ "$database" = no ]; then manual+=("database $DB_NAME (not recorded as created by the installation)"); fi
  if [ "$dbuser" = no ]; then manual+=("database user $DB_USER (not recorded)"); fi
  if [ "$account" = no ]; then manual+=("Linux account $APP_NAME (not recorded)"); fi
fi

remove_service() {
  systemctl disable --now "$APP_NAME" 2> /dev/null || true
  rm -f "$UNIT"
  systemctl daemon-reload
  systemctl reset-failed "$APP_NAME" 2> /dev/null || true
}

remove_site() {
  rm -f "$SITE" "$SITE.disabled" "$SNIPPET"
  if command -v nginx > /dev/null; then
    if nginx -t 2> /dev/null; then
      systemctl reload nginx 2> /dev/null || true
    else
      warn "nginx -t fails: Nginx was not reloaded. Run 'nginx -t' to see why."
    fi
  fi
}

close_port() {
  firewall-cmd --remove-port="$port/tcp" 2> /dev/null || true
  firewall-cmd --permanent --remove-port="$port/tcp" || warn "could not close port $port"
  forget port
}

drop_database() {
  sudo -u postgres dropdb "$DB_NAME"
  forget database
}

drop_user() {
  sudo -u postgres dropuser "$DB_USER" || warn "user $DB_USER still owns something: left in place"
}

# The same list is used for the dry run and for the real removal
remove_all() {
  if [ -f "$UNIT" ]; then change "remove the service $APP_NAME" remove_service; fi
  if [ -f "$SITE" ] || [ -f "$SITE.disabled" ] || [ -f "$SNIPPET" ]; then change "remove the Nginx site" remove_site; fi
  if [ -f "$CRON" ] || [ -f "$BACKUP_SCRIPT" ]; then change "remove the nightly backup job" rm -f "$CRON" "$BACKUP_SCRIPT"; fi
  if [ -n "$port" ]; then change "close the firewall port $port" close_port; fi
  if app_folder; then change "delete $APP_DIR (the installed versions)" rm -rf "$APP_DIR"; fi
  if web_folder; then change "delete $WEB_DIR (the web pages)" rm -rf "$WEB_DIR"; fi
  if [ -d "$UPLOAD_DIR" ]; then change "delete $UPLOAD_DIR (the uploaded releases)" rm -rf "$UPLOAD_DIR"; fi
  if [ "$PURGE" != yes ]; then return 0; fi

  if [ "$database" = yes ] && database_exists "$DB_NAME"; then change "DELETE the database $DB_NAME" drop_database; fi
  if [ "$dbuser" = yes ] && role_exists "$DB_USER"; then change "delete the database user $DB_USER" drop_user; fi
  if data_folder; then change "DELETE $DATA_DIR (uploaded files)" rm -rf "$DATA_DIR"; fi
  if [ -d "$BACKUP_DIR" ]; then change "DELETE $BACKUP_DIR (old backups)" rm -rf "$BACKUP_DIR"; fi
  if [ -d "$CERT_DIR" ]; then change "delete the certificate copy $CERT_DIR" rm -rf "$CERT_DIR"; fi
  if conf_folder; then change "DELETE $CONF_DIR (settings and secrets)" rm -rf "$CONF_DIR"; fi
  if [ "$account" = yes ] && id "$APP_NAME" &> /dev/null; then change "delete the Linux account $APP_NAME" userdel "$APP_NAME"; fi
}

# Looks again at the VM and says what is gone and what is left
verify_removal() {
  step "Verification"
  local left=0 path
  local gone=("$UNIT" "$SITE" "$SNIPPET" "$CRON" "$BACKUP_SCRIPT" "$APP_DIR" "$WEB_DIR")
  if [ "$PURGE" = yes ]; then gone+=("$DATA_DIR" "$CONF_DIR" "$BACKUP_DIR"); fi
  for path in "${gone[@]}"; do
    if [ -e "$path" ]; then warn "still there: $path"; left=$((left + 1)); else ok "gone: $path"; fi
  done
  if systemctl is-active --quiet "$APP_NAME"; then warn "the service still runs"; left=$((left + 1)); fi
  if [ "$PURGE" != yes ]; then
    info "Kept: database $DB_NAME, $DATA_DIR, $BACKUP_DIR, $CONF_DIR"
  fi
  [ "$left" -eq 0 ] || die "$left item(s) left: they were not made by the installation, or could not be removed"
}

# --- Run ----------------------------------------------------------------------
if [ "$PURGE" = yes ]; then
  intro "Removes the application AND its data: database, files, backups, secrets."
else
  intro "Removes the application. The database, files, backups and secrets are kept."
fi
if [ "$had_record" = no ]; then
  warn "No installation record (installed before this feature): only what carries the application name is removed."
fi

step "What will be removed"
(DRY_RUN=yes; remove_all)
for item in "${manual[@]}"; do info "NOT removed, check by hand: $item"; done
if [ "$DRY_RUN" = yes ]; then
  finish "Dry run: nothing was changed."
  exit 0
fi

confirm_typed "$APP_NAME" "Remove the application from this VM?"
if [ "$PURGE" = yes ]; then confirm_typed "delete data" "All data of $APP_NAME will be deleted"; fi

# Nothing is removed without a fresh backup
if database_is_local && command -v psql > /dev/null && [ -f "$ENV_FILE" ]; then
  pg_reachable || die "PostgreSQL does not answer: start it first, so that the data can be saved"
fi
step "Backup"
systemctl stop "$APP_NAME" 2> /dev/null || true
if pg_reachable || [ -d "$DATA_DIR/uploads" ]; then
  if [ "$PURGE" = yes ]; then backup_to "$FINAL_DIR"; else backup_to "$BACKUP_DIR"; fi
fi

step "Removal"
remove_all
verify_removal
if [ "$PURGE" = yes ] && [ -d "$FINAL_DIR" ]; then
  warn "A last backup is in $FINAL_DIR: copy it away, then delete it."
fi
finish "$APP_NAME was removed."
