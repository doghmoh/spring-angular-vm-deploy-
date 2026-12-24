#!/usr/bin/env bash
# Goes back to the previous release, or to the one given.
# Database migrations are not undone: restore a backup if a newer version added one.
# Run alone:  sudo bash vm/rollback_release.sh [version]
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/lib_release.sh"

rollback() { # [version]
  step "Rollback"
  local target=${1:-} current
  if [ -z "$target" ]; then
    [ -f "$APP_DIR/previous" ] || die "no previous release recorded: give a version (see 'versions')"
    target=$(cat "$APP_DIR/previous")
  fi
  [[ $target =~ ^[A-Za-z0-9._-]+$ ]] || die "invalid version: $target"
  [ -f "$APP_DIR/releases/$target/app.jar" ] && [ -d "$WEB_DIR/releases/$target" ] \
    || die "release $target is not installed (see 'versions')"
  current=$(basename "$(readlink "$APP_DIR/current" 2> /dev/null || echo none)")
  [ "$target" != "$current" ] || die "$target is already running"
  echo "Going from $current to $target"
  if [ "${DRY_RUN:-no}" = yes ]; then
    info "would restart the application with $target; the database is not changed"
    return 0
  fi
  if explain "Restart with version $target" \
      "the current link goes back to that folder; the database is not changed" \
      "ln -sfn; systemctl restart $APP_NAME"; then
    # recorded so that the next rollback can come back
    echo "$current" > "$APP_DIR/previous"
    activate "$target"
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Restarts the application with an earlier version."
rollback "${1:-}"
warn "The database was not changed. If a newer version added a migration, restore a backup."
finish "Done." "sudo bash vm/12_check_install.sh"
