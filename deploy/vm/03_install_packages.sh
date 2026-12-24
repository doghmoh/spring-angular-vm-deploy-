#!/usr/bin/env bash
# Updates the VM and installs Java, PostgreSQL, Nginx and the tools.
# Runtime only: nothing is compiled on the production VM.
# Run alone:  sudo bash vm/03_install_packages.sh
. "$(dirname "$0")/lib.sh"

setup_packages() {
  step "Packages"
  if [ "$SHARED_SERVER" = yes ]; then
    # Never upgrade what the other applications use: add the missing packages only
    local package missing=()
    for package in "java-$JAVA_VERSION-openjdk-headless" nginx cronie openssl rsync; do
      rpm -q "$package" &> /dev/null || missing+=("$package")
    done
    if explain "Install the missing packages: ${missing[*]:-none}" \
        "only what is absent: upgrading would restart programs of the other applications" \
        "dnf install -y"; then
      if [ ${#missing[@]} -gt 0 ]; then dnf install -y "${missing[@]}"; fi
    fi
    warn "Shared server: no system upgrade, time zone unchanged."
    return
  fi
  if explain "Update the system" \
      "installs the latest security fixes; it can restart running services" \
      "dnf upgrade -y"; then
    dnf upgrade -y
  fi
  if explain "Add the extra repositories and choose versions" \
      "EPEL provides fail2ban and certbot; on AlmaLinux 9 the module avoids an old PostgreSQL" \
      "dnf install epel-release; crb enable; dnf module enable"; then
    dnf install -y epel-release          # extra repository: fail2ban, certbot
    /usr/bin/crb enable
    if [ "$ALMA" = 9 ]; then dnf module enable -y "postgresql:$PG_STREAM" "nginx:$NGINX_STREAM"; fi
  fi
  if explain "Install Java, PostgreSQL, Nginx and tools" \
      "the programs needed to run the application, no compiler on a production server" \
      "dnf install -y ..."; then
    # Runtime only (headless JRE): no compiler, no Node, no source code on a production VM
    dnf install -y "java-$JAVA_VERSION-openjdk-headless" postgresql-server postgresql-contrib nginx \
      firewalld fail2ban dnf-automatic cronie openssl rsync nano
  fi
  if explain "Set the time zone to UTC" \
      "one time zone makes logs of different servers comparable" \
      "timedatectl set-timezone UTC"; then
    timedatectl set-timezone UTC         # one time zone for logs and data on every server
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Updates the whole system, then installs Java, PostgreSQL, Nginx and tools." \
  "Needs Internet access to the package mirrors. It can take several minutes."
setup_packages
# A new kernel is only used after a reboot
newest=$(rpm -q --last kernel-core 2> /dev/null | awk 'NR == 1 {print $1}' || true)
if [ -n "$newest" ] && [ "$newest" != "kernel-core-$(uname -r)" ]; then
  warn "A newer kernel was installed: reboot when the installation is finished (sudo reboot)."
fi
finish "Packages installed." "sudo bash vm/04_system_security_config.sh"
