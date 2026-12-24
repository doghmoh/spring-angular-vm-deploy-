#!/usr/bin/env bash
# Checks this machine and the settings before a deployment. Changes nothing.
# Run alone:  bash deploy/local/doctor.sh
. "$(dirname "$0")/lib.sh"

problems=0
bad() { printf '%s[FAIL]%s    %s\n' "$C_ERR" "$C_END" "$*"; problems=$((problems + 1)); }
has() { command -v "$1" > /dev/null 2>&1; }

intro "Checks the tools, the project and the access to the VM."

step "Tools"
for tool in git ssh ssh-keygen tar node npm java; do
  if has "$tool"; then ok "$tool"; else bad "$tool not found"; fi
done
if has java; then
  java_major=$(java -version 2>&1 | sed -n 's/.*version "\([0-9]*\).*/\1/p' | head -n 1)
  if [ "${java_major:-0}" -ge "${JAVA_VERSION:-0}" ]; then ok "Java $java_major"; else bad "Java ${java_major:-?} found, $JAVA_VERSION needed"; fi
fi

step "Project"
if [ -f "$BACKEND_DIR/mvnw" ] && [ -f "$BACKEND_DIR/pom.xml" ]; then ok "backend: $BACKEND_DIR"; else bad "no mvnw and pom.xml in $BACKEND_DIR"; fi
if [ -f "$FRONTEND_DIR/angular.json" ]; then ok "frontend: $FRONTEND_DIR"; else bad "no angular.json in $FRONTEND_DIR"; fi
if [ -f "$FRONTEND_DIR/package-lock.json" ]; then ok "package-lock.json"; else bad "no package-lock.json: npm ci needs it"; fi
if [[ $APP_NAME =~ ^[a-z][a-z0-9-]*$ ]]; then ok "APP_NAME=$APP_NAME"; else bad "invalid APP_NAME: $APP_NAME"; fi
if [ "$APP_NAME" = myapp ]; then warn "APP_NAME is still the example value: edit project.conf"; fi

step "VM"
if [ ! -f "$server_conf" ]; then
  bad "$server_conf not found: copy deploy.env.example to deploy.env"
elif [ -z "${DEPLOY_HOST:-}" ] || [ "$DEPLOY_HOST" = 192.0.2.10 ] || [ -z "${DEPLOY_USER:-}" ]; then
  bad "set DEPLOY_HOST and DEPLOY_USER in $server_conf"
else
  ssh_setup
  if key_login_works; then
    ok "SSH key login to $target"
  else
    warn "No key login to $target: run  bash deploy/deploy.sh setup-ssh"
  fi
fi

echo
[ "$problems" -eq 0 ] || die "$problems problem(s) to fix"
ok "Ready to deploy"
