#!/usr/bin/env bash
# =============================================================================
#  Runs on the VM: calls the scripts of vm/ in order. Each one can also run alone.
#
#    sudo bash install-vm.sh              install everything (safe to run again)
#    sudo bash install-vm.sh release      new version: install it, then check
#    sudo bash install-vm.sh check        checks only
#    sudo bash install-vm.sh status       how far the installation is (changes nothing)
#    sudo bash install-vm.sh versions     installed versions
#    sudo bash install-vm.sh rollback [version]
#    sudo bash install-vm.sh restore [backup file]
#    sudo bash install-vm.sh logs [-f]
#    sudo bash install-vm.sh clean        delete old releases
#    sudo bash install-vm.sh report       state and logs in a file
#    sudo bash install-vm.sh uninstall [--purge]
#    --dry-run works with uninstall, restore, rollback and clean
#    sudo bash install-vm.sh harden-ssh   no SSH passwords, no root login (do this last)
# =============================================================================
# -e: the first script that fails stops the whole run
set -euo pipefail
vm=$(dirname "$(readlink -f "$0")")/vm

. "$(dirname "$vm")/messages.sh"
run() { bash "$vm/$1"; }
# The scripts must not each print their own "Next:" line
export RUN_ALL=1

command=${1:-install}
if [ $# -gt 0 ]; then shift; fi
argument="" purge=no dry=no
for option in "$@"; do
  case $option in
    --purge) purge=yes ;;
    --dry-run) dry=yes ;;
    -*) [ "$command" = logs ] && [ "$option" = -f ] && argument=-f || die "unknown option: $option" ;;
    *) argument=$option ;;
  esac
done
# An option that would be ignored must stop the command: "install --dry-run" would install
if [ "$dry" = yes ]; then
  case $command in uninstall | restore | rollback | clean) ;; *) die "--dry-run does not work with $command" ;; esac
fi
[ "$purge" = no ] || [ "$command" = uninstall ] || die "--purge only works with uninstall"
export DRY_RUN=$dry PURGE=$purge

# The read-only commands ask nothing
case $command in install | release | rollback) if [ "$dry" = no ]; then choose_mode; fi ;; esac

case $command in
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
  status) run status.sh ;;
  versions) run versions.sh ;;
  rollback) bash "$vm/rollback_release.sh" ${argument:+"$argument"} ;;
  restore) bash "$vm/restore.sh" ${argument:+"$argument"} ;;
  clean) run clean.sh ;;
  report) run report.sh ;;
  uninstall) run uninstall.sh ;;
  logs)
    . <(tr -d '\r' < "$(dirname "$vm")/project.conf")
    if [ "$argument" = -f ]; then exec journalctl -u "$APP_NAME" -f; fi
    journalctl -u "$APP_NAME" -n "${argument:-200}" --no-pager
    ;;
  harden-ssh) run harden_ssh.sh ;;
  *) die "unknown command: $command (install, release, check, status, versions, rollback, restore, logs, clean, report, uninstall, harden-ssh)" ;;
esac
