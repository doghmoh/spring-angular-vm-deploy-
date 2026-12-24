#!/usr/bin/env bash
# Sets up the SSH key login, so that the password of the VM is typed one last time.
# Run alone:  bash deploy/local/setup_ssh.sh
. "$(dirname "$0")/lib.sh"

intro "Creates an SSH key if you have none, and adds its public part to the VM." \
  "An existing key is never replaced."
[ -f "$server_conf" ] || die "$server_conf not found: copy deploy.env.example to deploy.env and fill it in"
ssh_setup
key=${SSH_KEY:-$HOME/.ssh/id_ed25519}
if [ -n "$SSH_KEY" ]; then :; else ssh_opts+=(-i "$key"); fi

if [ ! -f "$key" ]; then
  step "Create the key $key"
  info "A passphrase protects the key if your machine is lost. Empty is possible."
  mkdir -p "$(dirname "$key")"
  ssh-keygen -t ed25519 -f "$key"
fi
if [ ! -f "$key.pub" ]; then ssh-keygen -y -f "$key" > "$key.pub"; fi

if key_login_works; then
  finish "The key already works for $target: no password is needed."
  exit 0
fi

step "Add the public key to $target"
info "The VM asks for its password once. A first connection also asks to trust the VM."
# The key is read from standard input; it is added only if absent
ssh "${ssh_opts[@]}" "$target" '
  set -e
  umask 077
  mkdir -p .ssh
  touch .ssh/authorized_keys
  IFS= read -r key
  if ! grep -qxF "$key" .ssh/authorized_keys; then
    if [ -n "$(tail -c 1 .ssh/authorized_keys)" ]; then echo >> .ssh/authorized_keys; fi
    printf "%s\n" "$key" >> .ssh/authorized_keys
  fi
  restorecon -R .ssh 2> /dev/null || true
' < <(tr -d '\r' < "$key.pub") || die "the key could not be added"

step "Test"
if key_login_works; then
  finish "Key login works."
  if [ -n "$DEPLOY_PASSWORD" ]; then warn "Now empty DEPLOY_PASSWORD in $server_conf."; fi
else
  die "the key is on the VM but the login still asks something. With a passphrase, load it first: eval \"\$(ssh-agent -s)\"; ssh-add $key"
fi
