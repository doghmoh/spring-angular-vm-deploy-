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

# Reads release names on standard input, prints those that can be deleted:
# never the current one, the previous one, or the newest ones
releases_to_delete() { # number of newest to keep, current, previous
  sort -r | awk -v keep="$1" -v cur="$2" -v prev="$3" 'NR > keep && $0 != cur && $0 != prev'
}

# Replaces secret values in a text read on standard input
mask_secrets() { # [environment file]
  local text name value
  text=$(cat)
  if [ -n "${1:-}" ] && [ -f "$1" ]; then
    while IFS='=' read -r name value; do
      case $name in *PASSWORD* | *SECRET* | *TOKEN* | *KEY*) ;; *) continue ;; esac
      value=${value%$'\r'}
      value=${value#\'}
      value=${value%\'}
      if [ ${#value} -ge 4 ]; then text=${text//"$value"/***}; fi
    done < "$1"
  fi
  printf '%s\n' "$text" \
    | sed -E 's/(Bearer )[A-Za-z0-9._~+\/=-]+/\1***/g; s/(([Pp]assword|[Ss]ecret|[Tt]oken)["'\'']?[[:space:]]*[=:][[:space:]]*["'\'']?)[^[:space:]"'\'',;}]+/\1***/g'
}
