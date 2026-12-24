#!/usr/bin/env bash
# Messages shown by every script (sourced by local/lib.sh and vm/lib.sh).
#
#   intro   at the start: what the script is going to do
#   step    a new stage
#   info    neutral detail
#   ok      something succeeded
#   warn    continues, but you should read it
#   die     stops the script
#   finish  at the end: what was done and what to do next
#   tip     why something is done (information only)
#   explain the same, then asks: continue, skip or stop. Use it as:  if explain ...; then <commands>; fi
#
# GUIDED=no  runs everything without tips or questions. Without a terminal there is no question either.

# Colors only on a terminal, so that log files stay clean
if [ -t 1 ]; then
  C_TITLE=$'\e[1;36m' C_OK=$'\e[32m' C_WARN=$'\e[33m' C_ERR=$'\e[31m' C_END=$'\e[0m'
else
  C_TITLE="" C_OK="" C_WARN="" C_ERR="" C_END=""
fi

CURRENT_STEP=$(basename "$0")

step() { CURRENT_STEP=$1; printf '\n%s==> %s%s\n' "$C_TITLE" "$1" "$C_END"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '%s[OK]%s      %s\n' "$C_OK" "$C_END" "$*"; }
warn() { printf '%s[WARNING]%s %s\n' "$C_WARN" "$C_END" "$*"; }
die()  { printf '%s[ERROR]%s   %s\n' "$C_ERR" "$C_END" "$*" >&2; exit 1; }

intro() { # one line per thing the script does
  printf '\n%s---------- %s ----------%s\n' "$C_TITLE" "$(basename "$0")" "$C_END"
  local line
  for line in "$@"; do info "$line"; done
}

# Number of steps the user skipped in this script
SKIPPED=0

guided() { [ "${GUIDED:-yes}" = yes ] && [ -t 0 ]; }

# Asks once, at the start of a chain of scripts; the answer is passed on to them
choose_mode() {
  [ -z "${GUIDED:-}" ] && [ -t 0 ] || return 0
  local answer
  read -r -p "Explain each step and ask before running it? [Y/n]: " answer
  case $answer in [nN]*) GUIDED=no ;; *) GUIDED=yes ;; esac
  export GUIDED
}

tip() { # why
  [ "${GUIDED:-yes}" = yes ] || return 0
  printf '%s[TIP]%s     %s\n' "$C_TITLE" "$C_END" "$1"
}

# Returns 0 to run the step, 1 to skip it
explain() { # what, why, command shown to the user
  guided || return 0
  printf '\n%s[NEXT]%s    %s\n' "$C_TITLE" "$C_END" "$1"
  info "Why:     $2"
  info "Command: $3"
  [ -z "${RUN_REST:-}" ] || return 0
  local answer
  while true; do
    read -r -p "    [Enter] continue   s = skip   a = continue all of this script   q = stop : " answer
    case $answer in
      "") return 0 ;;
      a) RUN_REST=1; return 0 ;;
      s) SKIPPED=$((SKIPPED + 1)); warn "Skipped. A later step may fail if it needs this one."; return 1 ;;
      q) warn "Stopped by you. It is safe to run the script again."; exit 130 ;;
    esac
  done
}

finish() { # summary, next action
  if [ "$SKIPPED" -gt 0 ]; then
    warn "Finished with $SKIPPED step(s) skipped: run the script again to do them."
  else
    printf '%s[SUCCESS]%s %s\n' "$C_OK" "$C_END" "$1"
  fi
  # RUN_ALL is set by install-vm.sh and send-release.sh: they chain the scripts themselves
  if [ -z "${RUN_ALL:-}" ] && [ -n "${2:-}" ]; then info "Next: $2"; fi
}
