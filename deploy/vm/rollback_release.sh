#!/usr/bin/env bash
# Goes back to the previous release.
# Database migrations are not undone: restore the backup if the new version added one.
# Run alone:  sudo bash vm/rollback_release.sh
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/lib_release.sh"

# "previous" was recorded by the last upgrade (11_install_release.sh)
rollback() {
  step "Rollback"
  [ -f "$APP_DIR/previous" ] || die "no previous release recorded"
  local previous
  previous=$(cat "$APP_DIR/previous")
  [ -f "$APP_DIR/releases/$previous/app.jar" ] || die "release $previous is missing"
  echo "Going back to $previous"
  echo "If the newer version added a database migration, also restore the backup: migrations have no way down."
  if explain "Restart with the previous version" \
      "the current link goes back to the old folder; the database is not changed" \
      "ln -sfn; systemctl restart $APP_NAME"; then
    activate "$previous"
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Restarts the application with the previous version."
rollback
warn "The database was not changed. If the newer version added a migration, restore its backup."
finish "Previous version is running." "sudo bash vm/12_check_install.sh"
