#!/usr/bin/env bash
# Opens SSH, HTTP and HTTPS only.
# The application and the database are never reachable from outside.
# Run alone:  sudo bash vm/05_firewall_config.sh
. "$(dirname "$0")/lib.sh"

setup_firewall() {
  step "Firewall"
  if [ "$SHARED_SERVER" = yes ]; then
    if ! systemctl is-active --quiet firewalld; then
      warn "firewalld is not running: left as it is, starting it could cut other applications."
      return
    fi
    if explain "Open port $WEB_PORT" \
        "users reach the application there; --permanent keeps it after a reboot, without reloading the rules of others" \
        "firewall-cmd --add-port=$WEB_PORT/tcp"; then
      # now and after reboot, without a reload that would drop the temporary rules of others
      # recorded only when it was closed: uninstall must not close a port of somebody else
      if ! firewall-cmd --permanent --query-port="$WEB_PORT/tcp" > /dev/null; then record port "$WEB_PORT"; fi
      firewall-cmd --add-port="$WEB_PORT/tcp"
      firewall-cmd --permanent --add-port="$WEB_PORT/tcp"
    fi
    return
  fi
  if explain "Start the firewall and open SSH, HTTP, HTTPS" \
      "everything not listed is refused; SSH is opened first so you are not locked out" \
      "firewall-cmd --permanent --add-service=..."; then
    systemctl enable --now firewalld
    firewall-cmd --permanent --add-service=ssh --add-service=http --add-service=https
    # Keep SSH reachable when it listens on another port, or you are locked out
    local port
    for port in $(sshd -T | awk '$1 == "port" {print $2}'); do
      [ "$port" = 22 ] || firewall-cmd --permanent --add-port="$port/tcp"
    done
  fi
  if explain "Close the Cockpit web console" \
      "fewer open doors; skip it if you use Cockpit" \
      "firewall-cmd --permanent --remove-service=cockpit"; then
    firewall-cmd --permanent --remove-service=cockpit
  fi
  if explain "Apply the firewall rules" \
      "permanent rules only become active after a reload" \
      "firewall-cmd --reload"; then
    firewall-cmd --reload
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Opens SSH, HTTP and HTTPS. Everything else stays closed."
setup_firewall
if [ "$SHARED_SERVER" != yes ]; then warn "The Cockpit web console (port 9090) is closed."; fi
finish "Firewall configured." "sudo bash vm/06_env_secrets_config.sh"
