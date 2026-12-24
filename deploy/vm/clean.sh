#!/usr/bin/env bash
# Deletes old releases and uploads. Never the running version or the previous one.
# Run alone:  sudo bash vm/clean.sh
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/lib_release.sh"

DRY_RUN=${DRY_RUN:-no}
KEEP_RELEASES=${KEEP_RELEASES:-3}
[[ $KEEP_RELEASES =~ ^[1-9][0-9]*$ ]] || die "KEEP_RELEASES must be 1 or more"

names() { find "$1" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2> /dev/null || true; }

current=$(basename "$(readlink "$APP_DIR/current" 2> /dev/null || echo none)")
previous=$(cat "$APP_DIR/previous" 2> /dev/null || echo none)
mapfile -t old < <(names "$APP_DIR/releases" | releases_to_delete "$KEEP_RELEASES" "$current" "$previous")
# the newest upload may not be installed yet: it is always among the ones kept
mapfile -t sent < <(names "$UPLOAD_DIR" | releases_to_delete "$KEEP_RELEASES" "$current" "$previous")

remove_old() {
  local version
  for version in "${old[@]}"; do
    change "delete release $version" rm -rf "${APP_DIR:?}/releases/$version" "${WEB_DIR:?}/releases/$version"
  done
  for version in "${sent[@]}"; do
    change "delete upload $version" rm -rf "${UPLOAD_DIR:?}/$version"
  done
}

step "Clean"
info "Keeping the running and previous versions, and the $KEEP_RELEASES newest"
if [ $((${#old[@]} + ${#sent[@]})) -eq 0 ]; then
  ok "Nothing to delete"
  exit 0
fi
if [ "$DRY_RUN" = yes ]; then
  remove_old
  finish "Dry run: nothing was changed."
  exit 0
fi
(DRY_RUN=yes; remove_old)
confirm_typed yes "Delete these?"
remove_old
finish "Old releases deleted."
