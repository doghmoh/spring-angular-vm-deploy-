#!/usr/bin/env bash
# Automatic security updates, SSH protection (fail2ban), log retention.
# Needs the packages of step 03.
# Run alone:  sudo bash vm/04_system_security_config.sh
. "$(dirname "$0")/lib.sh"

config_system_security() {
  step "Automatic updates, SSH protection, logs"
  if [ "$SHARED_SERVER" = yes ]; then
    warn "Shared server: system settings are left to the server administrator. Nothing changed."
    return
  fi
  if explain "Turn on automatic security updates" \
      "fixes are installed without waiting for a person; crond runs the nightly tasks" \
      "sed automatic.conf; systemctl enable --now"; then
    # Security fixes are installed without waiting for a person
    sed -i -e 's/^upgrade_type.*/upgrade_type = security/' -e 's/^apply_updates.*/apply_updates = yes/' /etc/dnf/automatic.conf
    systemctl enable --now dnf-automatic.timer crond
  fi
  if explain "Protect SSH with fail2ban" \
      "it blocks addresses that keep guessing passwords" \
      "systemctl enable and restart fail2ban"; then
    # fail2ban blocks addresses that keep failing to log in over SSH
    printf '[sshd]\nenabled = true\n' > /etc/fail2ban/jail.d/sshd.local
    systemctl enable fail2ban
    systemctl restart fail2ban
  fi
  if explain "Keep the system logs" \
      "logs survive a reboot and stay under 1 GB" \
      "journald.conf.d; systemctl restart systemd-journald"; then
    # Keep logs after a reboot, without filling the disk
    mkdir -p /etc/systemd/journald.conf.d
    printf '[Journal]\nStorage=persistent\nSystemMaxUse=1G\n' > /etc/systemd/journald.conf.d/limits.conf
    systemctl restart systemd-journald
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Turns on automatic security updates and SSH brute-force protection." \
  "Keeps system logs after a reboot (1 GB maximum)."
config_system_security
finish "Updates, fail2ban and logs configured." "sudo bash vm/05_firewall_config.sh"
