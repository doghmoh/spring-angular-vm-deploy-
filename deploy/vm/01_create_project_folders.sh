#!/usr/bin/env bash
# Creates the service account, the project folders and their access rights.
# The application gets its own user without login; it can write to its data folder only.
# Run alone:  sudo bash vm/01_create_project_folders.sh
. "$(dirname "$0")/lib.sh"

setup_folders() {
  step "Service account and folders"
  local had_account=yes
  id "$APP_NAME" &> /dev/null || had_account=no
  if explain "Create the service account '$APP_NAME'" \
      "the application runs without root and nobody can log in with it, which limits damage" \
      "useradd --system --shell /sbin/nologin $APP_NAME"; then
    id "$APP_NAME" &> /dev/null || useradd --system --home-dir "$DATA_DIR" --shell /sbin/nologin "$APP_NAME"
  fi
  if explain "Create the project folders" \
      "install -d sets owner and rights at once: the application can write its data but not its code" \
      "install -d -o OWNER -g GROUP -m MODE ..."; then
    install -d -o root -g root -m 755 "$APP_DIR/releases" "$WEB_DIR/releases"   # the application cannot change its code
    install -d -o "$APP_NAME" -g "$APP_NAME" -m 750 "$DATA_DIR" "$DATA_DIR/uploads"
    install -d -o root -g "$APP_NAME" -m 750 "$CONF_DIR"
    install -d -o root -g root -m 700 "$BACKUP_DIR"
  fi
  if [ "$had_account" = no ] && id "$APP_NAME" &> /dev/null; then record account "$APP_NAME"; fi
}

# --- Run ----------------------------------------------------------------------
intro "Creates the user '$APP_NAME' (no login) that runs the application." \
  "Creates its folders in /opt, /var/www, /var/lib, /etc and /var/backups."
setup_folders
finish "Account and folders are ready." "sudo bash vm/02_ask_server_settings.sh"
