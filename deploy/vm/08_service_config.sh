#!/usr/bin/env bash
# Creates the systemd service that runs the jar.
# Starts at boot, restarts after a crash, sandboxed.
# Run alone:  sudo bash vm/08_service_config.sh
. "$(dirname "$0")/lib.sh"

setup_service() {
  step "Service"
  if explain "Write the service file" \
      "systemd starts the jar at boot, restarts it after a crash and limits what it can touch" \
      "/etc/systemd/system/$APP_NAME.service"; then
    cat > "/etc/systemd/system/$APP_NAME.service" <<EOF
[Unit]
Description=$APP_DESCRIPTION
After=network-online.target $PG_SERVICE.service
Wants=network-online.target

[Service]
User=$APP_NAME
Group=$APP_NAME
WorkingDirectory=$DATA_DIR
EnvironmentFile=$ENV_FILE
ExecStart=/usr/bin/java $JAVA_OPTS -jar $APP_DIR/current/app.jar
# 143 is a normal stop of a Java program
SuccessExitStatus=143
TimeoutStopSec=45
Restart=on-failure
RestartSec=10

# Sandbox: a compromised application cannot write outside its data folder
NoNewPrivileges=true
PrivateTmp=true
PrivateDevices=true
ProtectSystem=strict
ProtectHome=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
ReadWritePaths=$DATA_DIR

[Install]
WantedBy=multi-user.target
EOF
  fi
  if explain "Register the service" \
      "daemon-reload reads the new file, enable starts it at every boot" \
      "systemctl daemon-reload; systemctl enable $APP_NAME"; then
    systemctl daemon-reload
    systemctl enable "$APP_NAME"
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Creates the service '$APP_NAME' that runs the jar and starts at boot."
setup_service
info "It starts when a release is installed (step 11)."
finish "Service created." "sudo bash vm/09_nginx_https_config.sh"
