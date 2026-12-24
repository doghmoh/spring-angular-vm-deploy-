#!/usr/bin/env bash
# Lists the installed releases. Changes nothing.
# Run alone:  sudo bash vm/versions.sh
. "$(dirname "$0")/lib.sh"

step "Installed versions of $APP_NAME"
[ -d "$APP_DIR/releases" ] || die "nothing is installed"
current=$(basename "$(readlink "$APP_DIR/current" 2> /dev/null || echo none)")
previous=$(cat "$APP_DIR/previous" 2> /dev/null || echo none)
while read -r version; do
  mark=""
  if [ "$version" = "$previous" ]; then mark="  <- previous"; fi
  if [ "$version" = "$current" ]; then mark="  <- running"; fi
  info "$version$mark"
done < <(find "$APP_DIR/releases" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort -r)
info "Go back:  sudo bash $DEPLOY_DIR/install-vm.sh rollback <version>"
