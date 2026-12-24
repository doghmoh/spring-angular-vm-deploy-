#!/usr/bin/env bash
# Installs the nightly backup of the database and uploaded files.
# Copying the backups off the VM stays your task.
# Run alone:  sudo bash vm/10_backup_config.sh
. "$(dirname "$0")/lib.sh"

setup_backup() {
  step "Nightly backup"
  if explain "Install the nightly backup" \
      "pg_dump saves the database and tar the uploaded files; cron runs it every night" \
      "$BACKUP_SCRIPT and /etc/cron.d/$APP_NAME-backup"; then
    cat > "$BACKUP_SCRIPT" <<EOF
#!/usr/bin/env bash
set -euo pipefail
umask 077
stamp=\$(date +%Y%m%d-%H%M%S)
cd /tmp
sudo -u postgres $PG_DUMP -Fc $DB_NAME > "$BACKUP_DIR/db-\$stamp.dump"
tar -C $DATA_DIR -czf "$BACKUP_DIR/uploads-\$stamp.tar.gz" uploads
find $BACKUP_DIR -type f -mtime +$BACKUP_KEEP_DAYS -delete
EOF
    chmod 700 "$BACKUP_SCRIPT"
    echo "$BACKUP_SCHEDULE root $BACKUP_SCRIPT" > "/etc/cron.d/$APP_NAME-backup"
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Schedules a backup of the database and uploaded files ($BACKUP_SCHEDULE)." \
  "Backups go to $BACKUP_DIR and are kept $BACKUP_KEEP_DAYS days."
setup_backup
warn "These backups are on the same disk as the application: copy them to another machine."
finish "Nightly backup scheduled." "sudo bash vm/11_install_release.sh"
