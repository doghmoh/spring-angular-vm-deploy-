#!/usr/bin/env bash
# Installs the newest upload and starts it (backup first on an upgrade).
# Run it again for every new version.
# Run alone:  sudo bash vm/11_install_release.sh
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/lib_release.sh"

release() {
  # Version names start with the date, so the last one in sorted order is the newest
  step "Find the newest upload"
  local version src previous=""
  version=$(find "$UPLOAD_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2> /dev/null | sort | tail -n 1 || true)
  [ -n "$version" ] || die "nothing in $UPLOAD_DIR: run send-release.sh on your machine first"
  src=$UPLOAD_DIR/$version
  [ -s "$src/app.jar" ] && [ -f "$src/web/$FRONTEND_INDEX" ] || die "incomplete upload in $src: send it again"
  echo "Version: $version"

  # Never upgrade without a way back
  if [ -L "$APP_DIR/current" ]; then
    previous=$(basename "$(readlink "$APP_DIR/current")")
    step "Backup before the upgrade"
    if explain "Back up before the upgrade" \
        "the only way back if the new version changes the database: do not skip it on real data" \
        "$BACKUP_SCRIPT"; then
      "$BACKUP_SCRIPT"
    fi
  fi

  # Copy into a new folder: the running version is not touched until the links switch
  step "Install $version"
  if explain "Install version $version and restart the application" \
      "files go to a new folder, then the current link switches to it: rollback stays possible" \
      "install, rsync, ln -sfn, systemctl restart $APP_NAME"; then
    install -d "$APP_DIR/releases/$version" "$WEB_DIR/releases/$version"
    install -o root -g root -m 644 "$src/app.jar" "$APP_DIR/releases/$version/"
    rsync -r --delete --chmod=D755,F644 "$src/web/" "$WEB_DIR/releases/$version/"
    if [ -n "$previous" ] && [ "$previous" != "$version" ]; then echo "$previous" > "$APP_DIR/previous"; fi

    step "Start $version"
    activate "$version"
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Installs the newest version found in $UPLOAD_DIR and restarts the application." \
  "On an upgrade a backup is made first. The application is unavailable while it restarts."
release
finish "The new version is running." "sudo bash vm/12_check_install.sh"
