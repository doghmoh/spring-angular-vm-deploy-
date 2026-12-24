#!/usr/bin/env bash
# =============================================================================
#  Interactive deployment, on YOUR machine (Git Bash or Linux):  bash deploy/deploy.sh
#  Menu to test, build, send and install. After each action it says what to do next
#  and comes back to the menu.
#  It only calls the scripts of local/ (build, send) and install-vm.sh (on the VM).
#
#  Without the menu:  bash deploy/deploy.sh <command>    ("help" lists the commands)
# =============================================================================
. "$(dirname "$0")/local/lib.sh"      # project.conf, deploy.env, folders, messages
export RUN_ALL=1                      # the menu says what comes next, not each script
# Tests and builds on your machine must never reach a shared service:
# the variables listed in LOCAL_BUILD_BLANK_VARS (project.conf) are emptied
for name in ${LOCAL_BUILD_BLANK_VARS:-}; do export "$name="; done
set +e                                # a failed action returns to the menu instead of closing it

build_backend()  { bash "$script_dir/local/1_build_backend.sh"; }
build_frontend() { bash "$script_dir/local/2_build_frontend.sh"; }
send()           { bash "$script_dir/local/3_send_to_vm.sh"; }

# Date of a build result, so you know how old it is before reusing it
built_on() { if [ -f "$1" ]; then date -r "$1" '+%Y-%m-%d %H:%M'; else echo "not built"; fi; }

# Runs a command of install-vm.sh on the VM. -t: so that it can ask for passwords and questions
on_vm() { # command and options of install-vm.sh
  local arguments=""
  if [ $# -gt 0 ]; then arguments=$(printf ' %q' "$@"); fi
  local sudo="sudo "
  [ "$DEPLOY_USER" != root ] || sudo=""
  step "On the VM: install-vm.sh $*"
  ( ssh_setup && ssh -t "${ssh_opts[@]}" "$target" "${sudo}bash deploy-$APP_NAME/install-vm.sh$arguments" )
}

ask_install() {
  local answer
  echo
  echo "Install it on the VM now?"
  echo "  r) new version only (usual case)"
  echo "  f) full installation (first time, or after changing the settings)"
  echo "  n) no, I will do it later"
  read -r -p "Choice [n]: " answer
  case $answer in
    r) on_vm release ;;
    f)
      warn "A full installation configures the VM $DEPLOY_HOST (SHARED_SERVER=${SHARED_SERVER:-no})."
      read -r -p "Type yes to continue: " answer
      if [ "$answer" = yes ]; then on_vm install; else info "Nothing installed."; fi
      ;;
    *) info "Not installed. On the VM: bash deploy-$APP_NAME/install-vm.sh release" ;;
  esac
}

# ---------------------------------------------------------------- tests
test_one() {
  local name
  read -r -p "Test class, or class#method (empty: cancel): " name
  [ -n "$name" ] || return 2
  (cd "$BACKEND_DIR" && sh ./mvnw -B test "-Dtest=$name")
}
test_backend()  { (cd "$BACKEND_DIR" && sh ./mvnw -B clean test); }
test_frontend() { (cd "$FRONTEND_DIR" && npm run lint && npm test -- --watch=false); }

# ---------------------------------------------------------------- advice
# Says what happened and what to do now
advise() { # exit code, action name, advice on success, advice on failure
  echo
  case $1 in
    0) ok "$2 succeeded."; info "Now: $3" ;;
    2 | 130) info "Cancelled." ;;
    *) warn "$2 FAILED."; info "Now: $4" ;;
  esac
}

need_server() {
  [ -n "${DEPLOY_HOST:-}" ] && [ -n "${DEPLOY_USER:-}" ] && return 0
  warn "Fill in DEPLOY_HOST and DEPLOY_USER in $server_conf, then start this menu again."
  return 1
}

build_and_send() { # build functions to run first
  local step_name
  need_server || return 1
  for step_name in "$@"; do "$step_name" || return $?; done
  send || return $?
  ask_install
}

fix_build="read the first [ERROR] above, fix it (test it with 1, 2 or 3), then try again. Nothing was sent."
fix_vm="check the VM address and password or SSH key, read the message above, then try again."

# ---------------------------------------------------------------- commands
usage() {
  cat <<'EOF'
Usage: bash deploy/deploy.sh [command]      without a command: the menu

  On your machine
    setup-ssh            SSH key login: no more password prompts
    doctor               check tools, settings and access to the VM
    test                 backend tests, frontend lint and tests
    build                build the jar and the web files
    send                 send the last build to the VM
    update-scripts       send the VM scripts only

  On the VM
    install              full installation
    release              install the newest upload
    status               how far the installation is
    check                health checks
    versions             installed versions
    rollback [version]   go back to a version
    restore [file]       list the backups, or restore one
    logs [-f]            application log
    clean                delete old releases
    report               state and logs in a file on the VM
    uninstall [--purge]  remove the application (--purge: its data too)
    harden-ssh           no SSH passwords, no root login

  --dry-run shows what uninstall, restore, rollback or clean would do.
EOF
}

run_command() {
  local command=$1
  shift
  case $command in
    help | -h | --help) usage ;;
    setup-ssh) bash "$script_dir/local/setup_ssh.sh" ;;
    doctor) bash "$script_dir/local/doctor.sh" ;;
    test) test_backend && test_frontend ;;
    build) build_backend && build_frontend ;;
    send) need_server && send ;;
    update-scripts) need_server && bash "$script_dir/local/3_send_to_vm.sh" scripts ;;
    install | release | status | check | versions | rollback | restore | logs | clean | report | uninstall | harden-ssh)
      need_server && on_vm "$command" "$@" ;;
    *) usage; die "unknown command: $command" ;;
  esac
}

if [ $# -gt 0 ]; then
  # A command does what it says without asking first; GUIDED=yes brings the explanations back
  export GUIDED=${GUIDED:-no}
  run_command "$@"
  exit $?
fi

# ---------------------------------------------------------------- menu
choose_mode                           # tips and confirmation before each step, or not
while true; do
  jars=("$BACKEND_DIR"/target/*.jar)
  printf '\n%s========== %s ==========%s\n' "$C_TITLE" "$APP_NAME" "$C_END"
  info "Server:     ${DEPLOY_USER:-?}@${DEPLOY_HOST:-?}   (deploy/deploy.env)"
  info "Jar:        $(built_on "${jars[0]}")"
  info "Web files:  $(built_on "$FRONTEND_DIR/$FRONTEND_DIST/$FRONTEND_INDEX")"
  cat <<'EOF'

  TEST (your machine)
    1) One backend test
    2) All backend tests
    3) Frontend: lint and tests
  DEPLOY
    4) Build everything, then send         (usual choice)
    5) Send the existing build, no rebuild
    6) Rebuild backend only, then send
    7) Rebuild frontend only, then send
    8) Build everything, do not send
   10) Build everything WITHOUT tests, then send
  SERVER
    9) On the VM: status, versions, rollback, logs, uninstall...
   11) Set up the SSH key (no more password prompts)
   12) Check this machine and the settings
    q) Quit
EOF
  read -r -p "Choice: " choice || break

  case $choice in
    1) test_one
       advise $? "Test" "run all tests (2) before deploying: one test can pass alone and fail with the others." \
         "read the error above, fix the code or the test, then run 1 again." ;;
    2) test_backend
       advise $? "Backend tests" "run the frontend checks (3), or deploy (4)." \
         "note the failing test named above, run it alone with 1, fix it." ;;
    3) test_frontend
       advise $? "Frontend checks" "deploy with 4." "fix the lint or test error shown above, then run 3 again." ;;
    4) build_and_send build_backend build_frontend
       advise $? "Deployment" "open the application and check it." "$fix_build" ;;
    5) if [ ! -f "${jars[0]}" ] || [ ! -f "$FRONTEND_DIR/$FRONTEND_DIST/$FRONTEND_INDEX" ]; then
         warn "Nothing built yet (see Jar and Web files above): choose 4."
       else
         build_and_send
         advise $? "Deployment" "open the application and check it." "$fix_vm"
       fi ;;
    6) build_and_send build_backend
       advise $? "Deployment" "open the application and check it." "$fix_build" ;;
    7) build_and_send build_frontend
       advise $? "Deployment" "open the application and check it." "$fix_build" ;;
    8) build_backend && build_frontend
       advise $? "Build" "send it with 5." "$fix_build" ;;
    10) warn "Tests will not run: a broken application can reach the server."
        read -r -p "Type yes to continue: " answer
        if [ "$answer" = yes ]; then
          export SKIP_TESTS=yes
          build_and_send build_backend build_frontend
          advise $? "Deployment without tests" "check the application carefully; fix the failing tests soon." "$fix_build"
          unset SKIP_TESTS
        else
          info "Cancelled."
        fi ;;
    9) need_server || continue
       info "status, check, release, versions, rollback, restore, logs, clean, report, uninstall"
       info "If the VM says \"unknown command\", run update-scripts first (below)."
       read -r -p "Command, or update-scripts (empty: cancel): " action
       case $action in
         update-scripts)
           run_command update-scripts
           advise $? "$action" "choose 9 again." "$fix_vm" ;;
         release | check | status | versions | rollback | restore | logs | clean | report | uninstall)
           # menu removals keep the data: --purge is typed as a command, on purpose
           on_vm "$action"
           advise $? "$action" "read the result above." "$fix_vm" ;;
         *) info "Cancelled." ;;
       esac ;;
    11) bash "$script_dir/local/setup_ssh.sh"
        advise $? "SSH setup" "deploy with 4." "read the message above, then try again." ;;
    12) bash "$script_dir/local/doctor.sh"
        advise $? "Machine check" "deploy with 4." "fix the FAIL lines above." ;;
    q) break ;;
    *) warn "Type a number from 1 to 12, or q." ;;
  esac
done
info "Bye."
