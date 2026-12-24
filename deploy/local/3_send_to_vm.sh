#!/usr/bin/env bash
# Copies the jar, the web files and the VM scripts to the server.
# Run alone:  bash deploy/local/3_send_to_vm.sh
. "$(dirname "$0")/lib.sh"

intro "Copies the jar, the web files and the install scripts to the server." \
  "Nothing is installed or restarted on the server."

[ -f "$server_conf" ] || die "$server_conf not found: copy deploy.env.example to deploy.env and fill it in"
: "${DEPLOY_HOST:?set DEPLOY_HOST in $server_conf}"
: "${DEPLOY_USER:?set DEPLOY_USER in $server_conf}"
DEPLOY_PORT=${DEPLOY_PORT:-22}
DEPLOY_PASSWORD=${DEPLOY_PASSWORD:-}
SSH_KEY=${SSH_KEY:-}

# What to send: the results of scripts 1 and 2
jars=("$BACKEND_DIR"/target/*.jar)
[ ${#jars[@]} -eq 1 ] && [ -f "${jars[0]}" ] || die "no jar: run 1_build_backend.sh first"
[ -f "$FRONTEND_DIR/$FRONTEND_DIST/$FRONTEND_INDEX" ] || die "no web build: run 2_build_frontend.sh first"

# A release should match a commit: warn when it does not
for repo in "$BACKEND_DIR" "$FRONTEND_DIR"; do
  if [ -n "$(git -C "$repo" status --porcelain)" ]; then
    warn "Uncommitted changes in $repo: they may be part of this release."
  fi
done

# Version = date + commit: sortable (the VM installs the newest) and traceable
version=$(date +%Y%m%d-%H%M)-$(git -C "$BACKEND_DIR" rev-parse --short HEAD)

# -----------------------------------------------------------------------------
# SSH options. Best practice: a key. A password is used only when one is set
# -----------------------------------------------------------------------------
ssh_opts=(-o ConnectTimeout=15)
[ -z "$SSH_KEY" ] || ssh_opts+=(-i "$SSH_KEY")

if [ -n "$DEPLOY_PASSWORD" ]; then
  # The password stays in memory: this temporary helper reads it from the environment
  askpass=$(mktemp)
  trap 'rm -f "$askpass"' EXIT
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
  warn "Using the password of deploy.env. An SSH key is safer (ssh-keygen -t ed25519)."
fi

# -----------------------------------------------------------------------------
# Copy to the VM, in the home of DEPLOY_USER (no root needed to upload)
# -----------------------------------------------------------------------------
target=$DEPLOY_USER@$DEPLOY_HOST
remote=upload/$APP_NAME/$version
tools=deploy-$APP_NAME

step "Sending release $version to $target"
if explain "Copy the jar and the web files to $target" \
    "each version gets its own folder, the running application is not touched" \
    "ssh mkdir, then scp to $remote"; then
  ssh "${ssh_opts[@]}" -p "$DEPLOY_PORT" "$target" "mkdir -p '$remote/web' '$tools/vm'" \
    || die "cannot connect. First time: run 'ssh -p $DEPLOY_PORT $target' once to accept the VM fingerprint"
  # Relative paths: scp would read "C:/..." as a host named C
  cd "$(dirname "${jars[0]}")"
  scp "${ssh_opts[@]}" -P "$DEPLOY_PORT" "$(basename "${jars[0]}")" "$target:$remote/app.jar"
  cd "$FRONTEND_DIR/$FRONTEND_DIST"
  scp -r "${ssh_opts[@]}" -P "$DEPLOY_PORT" . "$target:$remote/web/"
fi
if explain "Copy the install scripts to the server" \
    "the server then runs the same version of the scripts as this repository" \
    "scp install-vm.sh vm/ ... to $tools"; then
  # The install script and the project variables travel with the release
  cd "$script_dir"
  scp "${ssh_opts[@]}" -P "$DEPLOY_PORT" install-vm.sh project.conf messages.sh "$target:$tools/"
  scp -r "${ssh_opts[@]}" -P "$DEPLOY_PORT" vm/. "$target:$tools/vm/"
fi

finish "Release $version is on the VM."
info "Next, on the VM (ssh -p $DEPLOY_PORT $target):"
info "  first installation:  sudo bash $tools/install-vm.sh"
info "  new version:         sudo bash $tools/install-vm.sh release"
