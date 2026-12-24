#!/usr/bin/env bash
# Used by the release and rollback scripts: not run on its own.

# Waits until the application answers its health URL, shows the log if it does not
wait_ready() {
  echo "Waiting for the application (up to 3 minutes)..."
  local i
  for i in $(seq 1 60); do
    if curl -fs "http://127.0.0.1:$APP_PORT$HEALTH_PATH" > /dev/null; then
      echo "Application is UP"
      return 0
    fi
    sleep 3
  done
  journalctl -u "$APP_NAME" -n 40 --no-pager
  return 1
}

# Points the "current" links to a version and restarts the application
activate() { # version
  ln -sfn "$APP_DIR/releases/$1" "$APP_DIR/current"
  ln -sfn "$WEB_DIR/releases/$1" "$WEB_DIR/current"
  restorecon -R "$WEB_DIR"              # SELinux labels, so that Nginx may read the files
  systemctl restart "$APP_NAME"
  wait_ready || die "version $1 does not start, see the log above. Previous version: sudo bash $DEPLOY_DIR/install-vm.sh rollback"
}
