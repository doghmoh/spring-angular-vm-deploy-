#!/usr/bin/env bash
# Puts a database backup (and the uploaded files saved with it) back.
# The data being replaced is kept aside, nothing is deleted.
# Run alone:  sudo bash vm/restore.sh [db-YYYYMMDD-HHMMSS.dump]
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/lib_release.sh"

DRY_RUN=${DRY_RUN:-no}
name=${1:-}

step "Restore"
database_is_local || die "the database is on another server: restore it there"
[ -d "$BACKUP_DIR" ] || die "no backup folder"
if [ -z "$name" ]; then
  info "Backups in $BACKUP_DIR, newest first:"
  find "$BACKUP_DIR" -maxdepth 1 -name 'db-*.dump' -printf '    %f  %s bytes\n' | sort -r
  info "Restore one:  sudo bash $DEPLOY_DIR/install-vm.sh restore <file>"
  exit 0
fi
[[ $name =~ ^db-[0-9]{8}-[0-9]{6}\.dump$ ]] || die "give the file name of a backup, for example db-20260131-013000.dump"
dump=$BACKUP_DIR/$name
[ -s "$dump" ] || die "no such backup: $dump"
pg_reachable || die "PostgreSQL does not answer"

stamp=${RUN_ID//-/_}
temporary=${DB_NAME}_restore_$stamp
kept=${DB_NAME}_before_$stamp
uploads=$BACKUP_DIR/uploads-${name#db-}
uploads=${uploads%.dump}.tar.gz
# pg_restore must match the server, like pg_dump
PG_RESTORE=${PG_DUMP%pg_dump}pg_restore

info "Database $DB_NAME will be replaced by $name"
if [ -f "$uploads" ]; then
  info "Uploaded files will be replaced by $(basename "$uploads")"
else
  warn "No file archive with the same date: uploaded files are not changed."
fi
info "The present data is kept as database $kept"
if [ "$DRY_RUN" = yes ]; then
  finish "Dry run: nothing was changed."
  exit 0
fi
confirm_typed "$APP_NAME" "Everything written after that backup will no longer be visible"

# Restore next to the live database first: a broken file changes nothing
sudo -u postgres createdb --owner="$DB_USER" --encoding=UTF8 "$temporary"
if ! cat "$dump" | sudo -u postgres "$PG_RESTORE" --exit-on-error --no-owner --role="$DB_USER" -d "$temporary"; then
  sudo -u postgres dropdb "$temporary"
  die "the backup could not be restored: nothing changed"
fi

systemctl stop "$APP_NAME"
backup_to "$BACKUP_DIR"
if ! pg "ALTER DATABASE $DB_NAME RENAME TO $kept"; then
  systemctl start "$APP_NAME"
  die "$DB_NAME is in use by another program: close it and try again (the copy is $temporary)"
fi
if ! pg "ALTER DATABASE $temporary RENAME TO $DB_NAME"; then
  pg "ALTER DATABASE $kept RENAME TO $DB_NAME"
  systemctl start "$APP_NAME"
  die "could not switch the databases: the old one is back"
fi
if [ -f "$uploads" ]; then
  if [ -d "$DATA_DIR/uploads" ]; then mv "$DATA_DIR/uploads" "$DATA_DIR/uploads.before-$RUN_ID"; fi
  tar -C "$DATA_DIR" -xzf "$uploads"
  chown -R "$APP_NAME:$APP_NAME" "$DATA_DIR/uploads"
  restorecon -R "$DATA_DIR" 2> /dev/null || true
fi
systemctl start "$APP_NAME"
wait_ready || die "the application does not start with this data. The previous database is $kept"

warn "When everything is verified, delete the old data: sudo -u postgres dropdb $kept"
finish "Backup $name restored."
