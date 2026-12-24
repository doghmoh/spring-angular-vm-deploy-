#!/usr/bin/env bash
# =============================================================================
#  Runs on the VM: calls the scripts of vm/ in order. Each one can also run alone.
#
#    sudo bash install-vm.sh              install everything (safe to run again)
#    sudo bash install-vm.sh release      new version: install it, then check
#    sudo bash install-vm.sh check        checks only
#    sudo bash install-vm.sh rollback     previous version
#    sudo bash install-vm.sh harden-ssh   no SSH passwords, no root login (do this last)
# =============================================================================
# -e: the first script that fails stops the whole run
set -euo pipefail
vm=$(dirname "$(readlink -f "$0")")/vm

. "$(dirname "$vm")/messages.sh"
run() { bash "$vm/$1"; }
# The scripts must not each print their own "Next:" line
export RUN_ALL=1

# The read-only commands ask nothing
case ${1:-install} in install | release | rollback) choose_mode ;; esac

case ${1:-install} in
  install)
    intro "Runs the scripts of vm/ from 00 to 12: accounts, packages, security, database," \
      "service, Nginx, backup, newest release, checks." "Safe to run again after an error."
    for script in "$vm"/[0-9][0-9]_*.sh; do bash "$script"; done
    step "Installation finished"
    ok "Open the application and sign in with the first administrator."
    info "Then read the TODO warnings above."
    info "Last, once your SSH key works:  sudo bash $(dirname "$vm")/install-vm.sh harden-ssh"
    ;;
  release) run 11_install_release.sh; run 12_check_install.sh ;;
  check) run 12_check_install.sh ;;
  rollback) run rollback_release.sh ;;
  harden-ssh) run harden_ssh.sh ;;
  *) die "unknown command: $1 (use: install, release, check, rollback, harden-ssh)" ;;
esac
