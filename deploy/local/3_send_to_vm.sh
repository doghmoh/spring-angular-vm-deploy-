#!/usr/bin/env bash
# Copies the jar, the web files and the VM scripts to the server, over ONE connection:
# one password at most, none with an SSH key.
# Run alone:  bash deploy/local/3_send_to_vm.sh            release and scripts
#             bash deploy/local/3_send_to_vm.sh scripts    VM scripts only
. "$(dirname "$0")/lib.sh"

what=${1:-release}
intro "Packs the files and sends them to the server in one connection." \
  "Nothing is installed or restarted on the server."

[ -f "$server_conf" ] || die "$server_conf not found: copy deploy.env.example to deploy.env and fill it in"
ssh_setup

if [ "$what" = release ]; then
  jars=("$BACKEND_DIR"/target/*.jar)
  [ ${#jars[@]} -eq 1 ] && [ -f "${jars[0]}" ] || die "no jar: run 1_build_backend.sh first"
  [ -f "$FRONTEND_DIR/$FRONTEND_DIST/$FRONTEND_INDEX" ] || die "no web build: run 2_build_frontend.sh first"
  # A release should match a commit: warn when it does not
  for repo in "$BACKEND_DIR" "$FRONTEND_DIR"; do
    if [ -n "$(git -C "$repo" status --porcelain)" ]; then
      warn "Uncommitted changes in $repo: they may be part of this release."
    fi
  done
fi

stage=$(mktemp -d)
askpass=""
trap 'rm -rf "$stage"; if [ -n "$askpass" ]; then rm -f "$askpass"; fi' EXIT

if [ -n "$DEPLOY_PASSWORD" ]; then
  # The password stays in memory: this temporary helper reads it from the environment
  askpass=$(mktemp)
  # It answers password prompts only, never the "trust this host?" question
  cat > "$askpass" <<'EOF'
#!/bin/sh
case "$1" in
  *assword*) printf '%s\n' "$DEPLOY_PASSWORD" ;;
  *) exit 1 ;;
esac
EOF
  chmod 700 "$askpass"
  export DEPLOY_PASSWORD SSH_ASKPASS="$askpass" SSH_ASKPASS_REQUIRE=force
  ssh_opts+=(-o NumberOfPasswordPrompts=1)
  warn "Using the password of deploy.env. An SSH key is safer: bash deploy/deploy.sh setup-ssh"
fi

# Version = date + commit: sortable (the VM installs the newest) and traceable
version=$(date +%Y%m%d-%H%M)-$(git -C "$BACKEND_DIR" rev-parse --short HEAD)

step "Packing"
mkdir -p "$stage/tools/vm"
cp "$script_dir/install-vm.sh" "$script_dir/project.conf" "$script_dir/messages.sh" "$stage/tools/"
cp -r "$script_dir/vm/." "$stage/tools/vm/"
if [ "$what" = release ]; then
  mkdir -p "$stage/release/web"
  cp "${jars[0]}" "$stage/release/app.jar"
  cp -r "$FRONTEND_DIR/$FRONTEND_DIST/." "$stage/release/web/"
fi

# Unpacked aside, then moved: a connection that drops never leaves a half release to install.
# --no-same-owner: the files belong to the user on the VM, not to your Windows account
remote="set -e
cd \"\$HOME\"
incoming=\$(mktemp -d .incoming-XXXXXX)
trap 'rm -rf \"\$incoming\"' EXIT
tar -xzf - -C \"\$incoming\" --no-same-owner --no-same-permissions
mkdir -p deploy-$APP_NAME upload/$APP_NAME
cp -r \"\$incoming/tools/.\" deploy-$APP_NAME/
if [ -d \"\$incoming/release\" ]; then
  rm -rf upload/$APP_NAME/$version
  mv \"\$incoming/release\" upload/$APP_NAME/$version
fi"

step "Sending to $target"
if explain "Send the files to $target" \
    "one archive over one connection; the running application is not touched" \
    "tar | ssh"; then
  tar -C "$stage" -czf - . | ssh "${ssh_opts[@]}" "$target" "$remote" \
    || die "sending failed. Check the address, then the login: bash deploy/deploy.sh setup-ssh"
fi

if [ "$what" = release ]; then
  finish "Release $version is on the VM."
  info "Next, on the VM:  sudo bash deploy-$APP_NAME/install-vm.sh release   (first time: install)"
else
  finish "VM scripts are up to date."
fi
