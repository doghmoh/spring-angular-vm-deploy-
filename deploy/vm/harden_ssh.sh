#!/usr/bin/env bash
# Refuses SSH passwords and root login.
# Not part of the installation: run it last, once your SSH key works.
# Run alone:  sudo bash vm/harden_ssh.sh
. "$(dirname "$0")/lib.sh"

harden_ssh() {
  step "SSH hardening"
  [ "$login_user" != root ] || die "log in as your sudo user, not root: root login is about to be refused"
  [ -s "$(getent passwd "$login_user" | cut -d: -f6)/.ssh/authorized_keys" ] \
    || die "$login_user has no SSH key on this VM: add one first, or you lock yourself out"
  echo "Open a second terminal and check that 'ssh $login_user@<VM>' logs in WITHOUT asking the account password."
  local answer
  read -r -p "Does the key login work? Type yes: " answer
  [ "$answer" = yes ] || die "nothing changed"
  if explain "Refuse SSH passwords and root login" \
      "keys cannot be guessed like passwords; sshd -t checks the file before it is applied" \
      "sshd_config.d; sshd -t; systemctl reload sshd"; then
    printf 'PasswordAuthentication no\nPermitRootLogin no\n' > /etc/ssh/sshd_config.d/00-hardening.conf
    sshd -t
    systemctl reload sshd
  fi
  echo "Done. Passwords and root login are refused: empty DEPLOY_PASSWORD in deploy.env."
}

# --- Run ----------------------------------------------------------------------
intro "Refuses SSH password logins and root logins." \
  "Do it only after logging in with your SSH key worked."
harden_ssh
warn "Keep this session open and test a new login before closing it."
finish "SSH is hardened."
